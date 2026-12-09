import Foundation
import Observation

public enum AuthResult: Equatable {
    case done
    case confirmEmail
    case failed(String)
}

private struct HttpError: Error {
    let status: Int
    let code: String?
}

private struct Offline: Error {}

/// Optional account and sync, wire-compatible with the Kotlin apps. Local edits are pushed half a second after they
/// happen and announced on the private realtime channel `sync:<user id>`; other devices pull when they hear it,
/// when they come to the front, and on launch. Talks to Supabase's REST and realtime APIs directly.
@MainActor @Observable
public final class Account {
    public static let shared = Account()

    private static let url = "https://jsnbnbcteqhiuyklvxzs.supabase.co"
    private static let key = "sb_publishable_vADSMySXyv6CzgqNzzZYZQ_3OxPF323"
    private static let pushDelay: Duration = .milliseconds(500)
    private static let pushBatch = 200
    private static let pullPage = 500
    private static let overlapSeconds: TimeInterval = 5
    private static let relog = "Log in again to keep syncing."
    private static let offline = "Offline. Changes will sync when you're back online."

    public private(set) var email: String?
    public private(set) var syncing = false
    public private(set) var problem: String?
    public private(set) var lastSynced: Int64 = 0

    public var signedIn: Bool { email != nil }
    public var needsLogIn: Bool { problem == Self.relog }

    @ObservationIgnored public var onRemoteChange: (Set<String>) -> Void = { _ in }
    @ObservationIgnored private var store: Store!
    @ObservationIgnored private var keys: VaultKeys?
    @ObservationIgnored private var session: [String: Any]?
    @ObservationIgnored private var foreground = false
    @ObservationIgnored private var debounce: Task<Void, Never>?
    @ObservationIgnored private var running = false
    @ObservationIgnored private var again = false
    @ObservationIgnored private var wantPull = false
    @ObservationIgnored private var applying = false
    @ObservationIgnored private var realtime: RealtimeSocket?
    @ObservationIgnored private let http: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 20
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()

    public func initialize() {
        store = Store("account")
        if let saved = store.string("key"), let master = Vault.decode(saved) { keys = VaultKeys(master: master) }
        email = keys == nil ? nil : store.string("email")
        lastSynced = Int64(store.string("lastSynced") ?? "") ?? 0
        if let raw = store.string("session"), let s = try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any] { session = s }
        Live.listen { [weak self] _ in
            guard let self, self.signedIn, !self.applying else { return }
            self.requestSync(wait: Self.pushDelay)
        }
        if signedIn { requestSync(pull: true) }
    }

    public func setForeground(_ on: Bool) {
        foreground = on
        guard signedIn else { return }
        requestSync(pull: on)
        if on { listen() } else { stopListening() }
    }

    public func requestSync(wait: Duration = .zero, pull: Bool = false) {
        guard keys != nil else { return }
        if pull { wantPull = true }
        debounce?.cancel()
        debounce = Task { [weak self] in
            if wait > .zero { try? await Task.sleep(for: wait) }
            guard !Task.isCancelled, let self else { return }
            Task { await self.run() }
        }
    }

    /// Pushes pending edits (up to 4 s) before `done` runs, so quitting doesn't lose them.
    public func flushThen(_ done: @escaping () -> Void) {
        guard keys != nil else { return done() }
        debounce?.cancel()
        Task {
            let deadline = Date().addingTimeInterval(4)
            while running && Date() < deadline { try? await Task.sleep(for: .milliseconds(50)) }
            if Date() < deadline { await run() }
            done()
        }
    }

    // MARK: Auth

    public func logIn(_ address: String, _ password: String) async -> AuthResult {
        await guarded {
            let s = try await self.auth("token?grant_type=password", ["email": address, "password": password])
            self.saveSession(s)
            return try await self.unlock(address, password)
        }
    }

    public func createAccount(_ address: String, _ password: String) async -> AuthResult {
        await guarded {
            let s = try await self.auth("signup", ["email": address, "password": password])
            if s["access_token"] == nil { return .confirmEmail }
            self.saveSession(s)
            return try await self.unlock(address, password)
        }
    }

    public func logOut() {
        let token = session?["access_token"] as? String
        stopListening()
        if let token {
            Task { _ = try? await self.request("POST", "/auth/v1/logout", body: nil, token: token) }
        }
        keys = nil
        session = nil
        email = nil
        problem = nil
        lastSynced = 0
        store.set(["key": nil, "email": nil, "cursor": nil, "lastSynced": nil, "session": nil])
        SyncRepo.forgetSeen()
    }

    private func auth(_ path: String, _ body: [String: Any]) async throws -> [String: Any] {
        let data = try await request("POST", "/auth/v1/\(path)", body: body, token: nil)
        return (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    private func saveSession(_ s: [String: Any]) {
        var saved = s
        if let expiresIn = (s["expires_in"] as? NSNumber)?.doubleValue {
            saved["expiresAt"] = ISO8601DateFormatter().string(from: Date().addingTimeInterval(expiresIn))
        }
        saved.removeValue(forKey: "expires_at")
        saved.removeValue(forKey: "weak_password")
        session = saved
        if let data = try? JSONSerialization.data(withJSONObject: saved), let text = String(data: data, encoding: .utf8) {
            store.set("session", text)
        }
        realtime?.updateToken(saved["access_token"] as? String)
    }

    private var userId: String? { (session?["user"] as? [String: Any])?["id"] as? String }

    /// A valid access token, refreshing the session when it is about to expire. Nil means the user must log in again.
    private func accessToken() async throws -> String? {
        guard let s = session, let refresh = s["refresh_token"] as? String else { return nil }
        let expiresAt = (s["expiresAt"] as? String).flatMap { ISO8601DateFormatter.flexible($0) } ?? .distantPast
        if expiresAt.timeIntervalSinceNow > 60, let token = s["access_token"] as? String { return token }
        do {
            let fresh = try await auth("token?grant_type=refresh_token", ["refresh_token": refresh])
            guard fresh["access_token"] != nil else { return nil }
            saveSession(fresh)
            return fresh["access_token"] as? String
        } catch let e as HttpError where (400..<500).contains(e.status) {
            return nil
        }
    }

    private func unlock(_ address: String, _ password: String) async throws -> AuthResult {
        guard let uid = userId, let token = session?["access_token"] as? String else { return .failed("Couldn't log in. Try again.") }
        let vaults = try await json("GET", "/rest/v1/vaults?select=salt,check_blob", token: token) as? [[String: Any]] ?? []
        let master: Data
        if let vault = vaults.first, let salt = vault["salt"] as? String, let check = vault["check_blob"] as? String {
            master = await Task.detached { Vault.derive(password: password, salt: salt) }.value
            if Vault.open(VaultKeys(master: master).seal, check) != Vault.check {
                _ = try? await request("POST", "/auth/v1/logout", body: nil, token: token)
                session = nil
                store.set("session", nil)
                return .failed("This password can't unlock the data synced to this account.")
            }
        } else {
            let salt = Vault.newSalt()
            master = await Task.detached { Vault.derive(password: password, salt: salt) }.value
            let body: [[String: Any]] = [["user_id": uid, "salt": salt, "check_blob": Vault.seal(VaultKeys(master: master).seal, Vault.check)]]
            _ = try await request("POST", "/rest/v1/vaults", body: body, token: token)
        }
        let existing = try await json("GET", "/rest/v1/records?select=rid&limit=1", token: token) as? [Any] ?? []
        if !existing.isEmpty { SyncRepo.dropUntouchedSeeds() }
        SyncRepo.forgetSeen()
        SyncRepo.enqueueAll()
        keys = VaultKeys(master: master)
        store.set(["key": Vault.encode(master), "email": address, "cursor": nil])
        email = address
        problem = nil
        requestSync(pull: true)
        listen()
        return .done
    }

    private func guarded(_ block: @escaping () async throws -> AuthResult) async -> AuthResult {
        do {
            return try await block()
        } catch let e as HttpError {
            if let token = session?["access_token"] as? String { _ = try? await request("POST", "/auth/v1/logout", body: nil, token: token) }
            return .failed(authMessage(e.code ?? ""))
        } catch is Offline {
            return .failed("Can't reach the server. Check your connection.")
        } catch {
            return .failed("Something went wrong. Try again.")
        }
    }

    private func authMessage(_ code: String) -> String {
        switch code {
        case "invalid_credentials": "That email and password don't match."
        case "email_not_confirmed": "Confirm your email first, using the link we sent."
        case "user_already_exists", "email_exists": "There's already an account with this email. Log in instead."
        case "weak_password": "Choose a longer password."
        case "email_address_invalid", "validation_failed": "Check the email address."
        case "over_request_rate_limit", "over_email_send_rate_limit": "Too many tries. Wait a minute and try again."
        case "signup_disabled": "New accounts are turned off right now."
        default: "Couldn't log in. Try again."
        }
    }

    // MARK: HTTP

    private func request(_ method: String, _ path: String, body: Any?, token: String?, prefer: String? = nil) async throws -> Data {
        var req = URLRequest(url: URL(string: Self.url + path)!)
        req.httpMethod = method
        req.setValue(Self.key, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(token ?? Self.key)", forHTTPHeaderField: "Authorization")
        if let prefer { req.setValue(prefer, forHTTPHeaderField: "Prefer") }
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await http.data(for: req)
        } catch {
            throw Offline()
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if !(200..<300).contains(status) {
            let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            throw HttpError(status: status, code: (o?["error_code"] ?? o?["code"] ?? o?["error"]) as? String)
        }
        return data
    }

    private func json(_ method: String, _ path: String, body: Any? = nil, token: String) async throws -> Any? {
        let data = try await request(method, path, body: body, token: token)
        return data.isEmpty ? nil : try JSONSerialization.jsonObject(with: data)
    }

    // MARK: Realtime

    private func listen() {
        guard foreground, keys != nil, realtime == nil else { return }
        let socket = RealtimeSocket(
            url: Self.url.replacingOccurrences(of: "https://", with: "wss://") + "/realtime/v1/websocket?apikey=\(Self.key)&vsn=1.0.0",
            onChanged: { [weak self] in self?.requestSync(pull: true) },
            onRejoin: { [weak self] in self?.requestSync(pull: true) }
        )
        realtime = socket
        Task {
            guard let token = try? await accessToken(), let uid = userId else {
                realtime = nil
                return
            }
            socket.start(topic: "realtime:sync:\(uid)", token: token)
        }
    }

    private func stopListening() {
        realtime?.stop()
        realtime = nil
    }

    // MARK: Sync

    private func run() async {
        if running {
            again = true
            return
        }
        running = true
        syncing = true
        var pull = false
        defer {
            running = false
            syncing = false
        }
        do {
            var ok: Bool
            repeat {
                again = false
                pull = wantPull
                wantPull = false
                ok = try await syncOnce(pull)
            } while again && ok
            if ok {
                problem = nil
                lastSynced = Db.now()
                store.set("lastSynced", String(lastSynced))
            } else if keys != nil {
                problem = Self.relog
            }
        } catch is Offline {
            wantPull = wantPull || pull
            problem = Self.offline
        } catch let e as HttpError where e.status == 401 {
            wantPull = wantPull || pull
            problem = Self.relog
        } catch {
            wantPull = wantPull || pull
            problem = "Couldn't sync. Doon will try again."
        }
    }

    private func syncOnce(_ pull: Bool) async throws -> Bool {
        guard let k = keys else { return true }
        guard let token = try await accessToken() else { return false }
        if try await push(k, token) { realtime?.broadcastChanged() }
        if pull { try await self.pull(k, token) }
        return true
    }

    private func push(_ k: VaultKeys, _ token: String) async throws -> Bool {
        var sent = false
        while true {
            let batch = SyncRepo.pending(Self.pushBatch)
            if batch.isEmpty { break }
            let body: [[String: Any]] = batch.compactMap { o in
                guard let row = o.row else { return nil }
                let payload: [String: Any] = ["t": o.table, "k": o.key, "r": row]
                guard let data = try? JSONSerialization.data(withJSONObject: payload), let text = String(data: data, encoding: .utf8) else { return nil }
                var record: [String: Any] = [
                    "rid": Vault.name(k.name, "\(o.table)|\(o.key)"),
                    "data": Vault.seal(k.seal, text),
                    "modified": NSNumber(value: o.changedAt),
                ]
                if let uid = userId { record["user_id"] = uid }
                return record
            }
            if !body.isEmpty {
                _ = try await request("POST", "/rest/v1/records?on_conflict=user_id,rid", body: body, token: token, prefer: "resolution=merge-duplicates,return=minimal")
                sent = true
            }
            SyncRepo.markPushed(batch)
            if batch.count < Self.pushBatch { break }
        }
        return sent
    }

    private func pull(_ k: VaultKeys, _ token: String) async throws {
        var from: Date = (store.string("cursor").flatMap { ISO8601DateFormatter.flexible($0) }?.addingTimeInterval(-Self.overlapSeconds)) ?? Date(timeIntervalSince1970: 0)
        let format = ISO8601DateFormatter()
        format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        while true {
            let since = format.string(from: from).addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._~:"))) ?? ""
            let page = try await json("GET", "/rest/v1/records?select=data,modified,server_at&server_at=gt.\(since)&order=server_at.asc&limit=\(Self.pullPage)", token: token) as? [[String: Any]] ?? []
            if page.isEmpty { break }
            var incoming: [Incoming] = []
            for r in page {
                guard let sealed = r["data"] as? String, let plain = Vault.open(k.seal, sealed),
                      let p = try? JSONSerialization.jsonObject(with: Data(plain.utf8)) as? [String: Any],
                      let t = p["t"] as? String, let key = p["k"] as? String, let row = p["r"] as? [String: Any] else { continue }
                let modified = (r["modified"] as? NSNumber)?.int64Value ?? Int64(r["modified"] as? String ?? "") ?? 0
                incoming.append(Incoming(table: t, key: key, modified: modified, row: row))
            }
            applying = true
            let changed = SyncRepo.apply(incoming)
            if !changed.isEmpty {
                Live.changed(changed)
                onRemoteChange(changed)
            }
            applying = false
            guard let cursor = page.last?["server_at"] as? String else { break }
            store.set("cursor", cursor)
            if page.count < Self.pullPage { break }
            from = ISO8601DateFormatter.flexible(cursor) ?? from
        }
    }
}

extension ISO8601DateFormatter {
    /// Parses timestamps with or without fractional seconds, and Postgres's `+00:00` offsets.
    static func flexible(_ text: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: text) { return d }
        f.formatOptions = [.withInternetDateTime]
        if let d = f.date(from: text) { return d }
        let trimmed = text.replacingOccurrences(of: #"\.(\d{3})\d+"#, with: ".$1", options: .regularExpression)
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: trimmed)
    }
}

/// A Phoenix channel on Supabase Realtime carrying only the empty "changed" broadcast.
@MainActor
final class RealtimeSocket {
    private let url: String
    private let onChanged: () -> Void
    private let onRejoin: () -> Void
    private var task: URLSessionWebSocketTask?
    private var topic = ""
    private var token = ""
    private var ref = 0
    private var joinedOnce = false
    private var stopped = false
    private var heartbeat: Task<Void, Never>?
    private var backoff: Double = 1

    init(url: String, onChanged: @escaping () -> Void, onRejoin: @escaping () -> Void) {
        self.url = url
        self.onChanged = onChanged
        self.onRejoin = onRejoin
    }

    func start(topic: String, token: String) {
        self.topic = topic
        self.token = token
        connect()
    }

    func stop() {
        stopped = true
        heartbeat?.cancel()
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
    }

    func updateToken(_ token: String?) {
        guard let token, task != nil else { return }
        self.token = token
        send(["topic": topic, "event": "access_token", "payload": ["access_token": token]])
    }

    func broadcastChanged() {
        send(["topic": topic, "event": "broadcast", "payload": ["type": "broadcast", "event": "changed", "payload": [String: Any]()]])
    }

    private func connect() {
        guard !stopped, let u = URL(string: url) else { return }
        let t = URLSession.shared.webSocketTask(with: u)
        task = t
        t.resume()
        receive(t)
        send([
            "topic": topic, "event": "phx_join",
            "payload": [
                "config": ["broadcast": ["self": false, "ack": false], "presence": ["key": ""], "postgres_changes": [Any](), "private": true],
                "access_token": token,
            ],
        ])
        heartbeat?.cancel()
        heartbeat = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(25))
                self?.send(["topic": "phoenix", "event": "heartbeat", "payload": [String: Any]()])
            }
        }
    }

    private func send(_ message: [String: Any]) {
        guard let task else { return }
        ref += 1
        var m = message
        m["ref"] = String(ref)
        if m["event"] as? String == "phx_join" { m["join_ref"] = String(ref) }
        guard let data = try? JSONSerialization.data(withJSONObject: m), let text = String(data: data, encoding: .utf8) else { return }
        task.send(.string(text)) { _ in }
    }

    private func receive(_ t: URLSessionWebSocketTask) {
        t.receive { [weak self] result in
            Task { @MainActor in
                guard let self, self.task === t else { return }
                switch result {
                case .failure:
                    self.reconnect()
                case .success(let message):
                    if case .string(let text) = message { self.handle(text) }
                    self.receive(t)
                }
            }
        }
    }

    private func handle(_ text: String) {
        guard let m = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], let event = m["event"] as? String else { return }
        let payload = m["payload"] as? [String: Any]
        if event == "broadcast", payload?["event"] as? String == "changed" {
            onChanged()
        } else if event == "phx_reply", m["topic"] as? String == topic, payload?["status"] as? String == "ok", (m["ref"] as? String) == (m["join_ref"] as? String) {
            backoff = 1
            if joinedOnce { onRejoin() }
            joinedOnce = true
        } else if event == "phx_error" || event == "phx_close", m["topic"] as? String == topic {
            reconnect()
        }
    }

    private func reconnect() {
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        heartbeat?.cancel()
        guard !stopped else { return }
        let wait = backoff
        backoff = min(backoff * 2, 30)
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            self?.connect()
        }
    }
}
