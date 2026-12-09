package com.madebykunal.doon.state

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.madebykunal.doon.data.Incoming
import com.madebykunal.doon.data.Live
import com.madebykunal.doon.data.SyncRepo
import com.madebykunal.doon.lib.Vault
import com.madebykunal.doon.lib.VaultKeys
import io.github.jan.supabase.SupabaseClient
import io.github.jan.supabase.auth.Auth
import io.github.jan.supabase.auth.MemoryCodeVerifierCache
import io.github.jan.supabase.auth.SessionManager
import io.github.jan.supabase.auth.auth
import io.github.jan.supabase.auth.exception.AuthRestException
import io.github.jan.supabase.auth.providers.builtin.Email
import io.github.jan.supabase.auth.user.UserSession
import io.github.jan.supabase.createSupabaseClient
import io.github.jan.supabase.exceptions.HttpRequestException
import io.github.jan.supabase.logging.LogLevel
import io.github.jan.supabase.postgrest.Postgrest
import io.github.jan.supabase.postgrest.from
import io.github.jan.supabase.postgrest.query.Columns
import io.github.jan.supabase.postgrest.query.Order
import io.github.jan.supabase.realtime.Realtime
import io.github.jan.supabase.realtime.RealtimeChannel
import io.github.jan.supabase.realtime.broadcast.BroadcastPayload
import io.github.jan.supabase.realtime.channel
import io.github.jan.supabase.realtime.realtime
import io.ktor.client.engine.cio.CIO
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.time.Instant
import java.time.OffsetDateTime

sealed interface AuthResult {
    data object Done : AuthResult
    data object ConfirmEmail : AuthResult
    data class Failed(val message: String) : AuthResult
}

object Account {
    private const val URL = "https://jsnbnbcteqhiuyklvxzs.supabase.co"
    private const val KEY = "sb_publishable_vADSMySXyv6CzgqNzzZYZQ_3OxPF323"
    private const val PUSH_DELAY_MS = 500L
    private const val PUSH_BATCH = 200
    private const val PULL_PAGE = 500L
    private const val OVERLAP_SECONDS = 5L
    private const val CHANGED = "changed"
    private const val RELOG = "Log in again to keep syncing."
    private const val OFFLINE = "Offline. Changes will sync when you're back online."

    var email by mutableStateOf<String?>(null); private set
    var syncing by mutableStateOf(false); private set
    var problem by mutableStateOf<String?>(null); private set
    var lastSynced by mutableLongStateOf(0L); private set

    val signedIn: Boolean get() = email != null
    val needsLogIn: Boolean get() = problem == RELOG

    var onRemoteChange: (Set<String>) -> Unit = {}

    private lateinit var prefs: SharedPreferences
    private var seal: SecretSeal = SecretSeal.None
    private lateinit var scope: CoroutineScope
    private val json = Json { ignoreUnknownKeys = true }
    private var client: SupabaseClient? = null
    private var keys: VaultKeys? = null
    private var foreground = false
    private var channel: RealtimeChannel? = null
    private var listening: Job? = null
    private var debounce: Job? = null
    private var running = false
    private var again = false
    private var wantPull = false
    private var applying = false

    fun init(context: Context, main: CoroutineDispatcher, secrets: SecretSeal = SecretSeal.None) {
        scope = CoroutineScope(SupervisorJob() + main)
        seal = secrets
        prefs = context.getSharedPreferences("account", Context.MODE_PRIVATE)
        val stored = prefs.getString("key", null)
        val savedKey = stored?.let { seal.open(it) }
        if (savedKey == null) {
            prefs.edit().remove("key").remove("session").apply()
        } else {
            keys = VaultKeys(Vault.decode(savedKey))
            if (!seal.isSealed(stored)) reseal(savedKey)
        }
        email = prefs.getString("email", null)?.takeIf { savedKey != null }
        lastSynced = prefs.getString("lastSynced", null)?.toLongOrNull() ?: 0L
        Live.listen { if (signedIn && !applying) requestSync(PUSH_DELAY_MS) }
        if (signedIn) requestSync(pull = true)
    }

    fun setForeground(on: Boolean) {
        foreground = on
        if (!signedIn) return
        requestSync(pull = on)
        if (on) listen() else stopListening()
    }

    fun requestSync(wait: Long = 0, pull: Boolean = false) {
        if (keys == null) return
        if (pull) wantPull = true
        debounce?.cancel()
        debounce = scope.launch {
            delay(wait)
            scope.launch { run() }
        }
    }

    fun flushThen(done: () -> Unit) {
        if (keys == null) return done()
        debounce?.cancel()
        scope.launch {
            withTimeoutOrNull(4000) {
                while (running) delay(50)
                run()
            }
            done()
        }
    }

    suspend fun logIn(address: String, password: String): AuthResult = guard {
        val c = client()
        c.auth.awaitInitialization()
        c.auth.signInWith(Email) {
            this.email = address
            this.password = password
        }
        unlock(c, address, password)
    }

    suspend fun createAccount(address: String, password: String): AuthResult = guard {
        val c = client()
        c.auth.awaitInitialization()
        c.auth.signUpWith(Email) {
            this.email = address
            this.password = password
        }
        if (c.auth.currentSessionOrNull() == null) AuthResult.ConfirmEmail else unlock(c, address, password)
    }

    fun logOut() {
        val c = client
        stopListening()
        scope.launch { runCatching { c?.auth?.signOut() } }
        keys = null
        email = null
        problem = null
        lastSynced = 0L
        prefs.edit().remove("key").remove("email").remove("cursor").remove("lastSynced").remove("session").apply()
        SyncRepo.forgetSeen()
    }

    private fun sealed(plain: String): String? = runCatching { seal.seal(plain) }.getOrNull()

    private fun reseal(key: String) {
        val sealedKey = sealed(key) ?: return
        val session = prefs.getString("session", null)
        prefs.edit().putString("key", sealedKey).putString("session", session?.let(::sealed)).apply()
    }

    private fun client(): SupabaseClient = client ?: createSupabaseClient(URL, KEY) {
        httpEngine = CIO.create()
        defaultLogLevel = LogLevel.NONE
        install(Auth) {
            sessionManager = PrefsSessions(prefs, json, ::sealed) { seal.open(it) }
            codeVerifierCache = MemoryCodeVerifierCache()
            enableLifecycleCallbacks = false
            alwaysAutoRefresh = true
        }
        install(Postgrest)
        install(Realtime)
    }.also { client = it }

    private suspend fun unlock(c: SupabaseClient, address: String, password: String): AuthResult {
        val userId = c.auth.currentUserOrNull()?.id ?: return AuthResult.Failed("Couldn't log in. Try again.")
        val vault = JSONArray(c.from("vaults").select(Columns.raw("salt,check_blob")).data).optJSONObject(0)
        val master: ByteArray
        if (vault == null) {
            val salt = Vault.newSalt()
            master = withContext(Dispatchers.Default) { Vault.derive(password, salt) }
            c.from("vaults").insert(buildJsonArray {
                add(buildJsonObject {
                    put("user_id", userId)
                    put("salt", salt)
                    put("check_blob", Vault.seal(VaultKeys(master).seal, Vault.CHECK))
                })
            })
        } else {
            master = withContext(Dispatchers.Default) { Vault.derive(password, vault.getString("salt")) }
            if (Vault.open(VaultKeys(master).seal, vault.getString("check_blob")) != Vault.CHECK) {
                runCatching { c.auth.signOut() }
                return AuthResult.Failed("This password can't unlock the data synced to this account.")
            }
        }
        val hasData = JSONArray(c.from("records").select(Columns.raw("rid")) { limit(1) }.data).length() > 0
        if (hasData) SyncRepo.dropUntouchedSeeds()
        SyncRepo.forgetSeen()
        SyncRepo.enqueueAll()
        keys = VaultKeys(master)
        prefs.edit().putString("key", sealed(Vault.encode(master))).putString("email", address).remove("cursor").apply()
        email = address
        problem = null
        requestSync(pull = true)
        listen()
        return AuthResult.Done
    }

    private suspend fun guard(block: suspend () -> AuthResult): AuthResult = try {
        block()
    } catch (e: CancellationException) {
        throw e
    } catch (e: AuthRestException) {
        runCatching { client?.auth?.signOut() }
        AuthResult.Failed(authMessage(e.error))
    } catch (e: HttpRequestException) {
        AuthResult.Failed("Can't reach the server. Check your connection.")
    } catch (e: IOException) {
        AuthResult.Failed("Can't reach the server. Check your connection.")
    } catch (e: Exception) {
        AuthResult.Failed("Something went wrong (${e.javaClass.simpleName}). Try again.")
    }

    private fun authMessage(code: String): String = when (code) {
        "invalid_credentials" -> "That email and password don't match."
        "email_not_confirmed" -> "Confirm your email first, using the link we sent."
        "user_already_exists", "email_exists" -> "There's already an account with this email. Log in instead."
        "weak_password" -> "Choose a longer password."
        "email_address_invalid", "validation_failed" -> "Check the email address."
        "over_request_rate_limit", "over_email_send_rate_limit" -> "Too many tries. Wait a minute and try again."
        "signup_disabled" -> "New accounts are turned off right now."
        else -> "Couldn't log in. Try again."
    }

    private fun listen() {
        if (!foreground || keys == null || listening != null) return
        val c = client()
        listening = scope.launch {
            try {
                c.auth.awaitInitialization()
                val userId = c.auth.currentSessionOrNull()?.user?.id ?: c.auth.currentUserOrNull()?.id ?: return@launch
                val ch = c.channel("sync:$userId") { isPrivate = true }
                channel = ch
                launch { ch.broadcastFlow(CHANGED).collect { requestSync(pull = true) } }
                var joined = false
                launch {
                    ch.status.collect { status ->
                        if (status != RealtimeChannel.Status.SUBSCRIBED) return@collect
                        if (joined) requestSync(pull = true)
                        joined = true
                    }
                }
                ch.subscribe()
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                listening = null
            }
        }
    }

    private fun stopListening() {
        listening?.cancel()
        listening = null
        val ch = channel ?: return
        channel = null
        val c = client ?: return
        scope.launch { runCatching { c.realtime.removeChannel(ch) } }
    }

    private suspend fun run() {
        if (running) {
            again = true
            return
        }
        running = true
        syncing = true
        var pull = false
        try {
            var ok: Boolean
            do {
                again = false
                pull = wantPull
                wantPull = false
                ok = syncOnce(pull)
            } while (again && ok)
            if (ok) {
                problem = null
                lastSynced = System.currentTimeMillis()
                prefs.edit().putString("lastSynced", lastSynced.toString()).apply()
            } else if (keys != null) {
                problem = RELOG
            }
        } catch (e: CancellationException) {
            wantPull = wantPull || pull
            throw e
        } catch (e: Exception) {
            wantPull = wantPull || pull
            problem = when (e) {
                is AuthRestException -> RELOG
                is HttpRequestException, is IOException -> OFFLINE
                else -> "Couldn't sync. Doon will try again."
            }
        } finally {
            running = false
            syncing = false
        }
    }

    private suspend fun syncOnce(pull: Boolean): Boolean {
        val k = keys ?: return true
        val c = client()
        c.auth.awaitInitialization()
        val session = c.auth.currentSessionOrNull() ?: return false
        val userId = session.user?.id ?: c.auth.currentUserOrNull()?.id
        if (push(c, k, userId)) {
            runCatching { channel?.broadcast(CHANGED, BroadcastPayload.Json(JsonObject(emptyMap()))) }
        }
        if (pull) pull(c, k)
        return true
    }

    private suspend fun push(c: SupabaseClient, k: VaultKeys, userId: String?): Boolean {
        var sent = false
        while (true) {
            val batch = SyncRepo.pending(PUSH_BATCH)
            if (batch.isEmpty()) break
            val body = buildJsonArray {
                batch.filter { it.row != null }.forEach { o ->
                    val payload = JSONObject().put("t", o.table).put("k", o.key).put("r", o.row).toString()
                    add(buildJsonObject {
                        if (userId != null) put("user_id", userId)
                        put("rid", Vault.name(k.name, "${o.table}|${o.key}"))
                        put("data", Vault.seal(k.seal, payload))
                        put("modified", JsonPrimitive(o.changedAt))
                    })
                }
            }
            if (body.size > 0) {
                c.from("records").upsert(body) { onConflict = "user_id,rid" }
                sent = true
            }
            SyncRepo.markPushed(batch)
            if (batch.size < PUSH_BATCH) break
        }
        return sent
    }

    private suspend fun pull(c: SupabaseClient, k: VaultKeys) {
        var from = prefs.getString("cursor", null)?.let { OffsetDateTime.parse(it).toInstant().minusSeconds(OVERLAP_SECONDS) } ?: Instant.EPOCH
        while (true) {
            val since = from.toString()
            val page = JSONArray(
                c.from("records").select(Columns.raw("data,modified,server_at")) {
                    filter { gt("server_at", since) }
                    order("server_at", Order.ASCENDING)
                    limit(PULL_PAGE)
                }.data,
            )
            if (page.length() == 0) break
            val incoming = ArrayList<Incoming>(page.length())
            for (i in 0 until page.length()) {
                val r = page.getJSONObject(i)
                val plain = Vault.open(k.seal, r.getString("data")) ?: continue
                val p = runCatching { JSONObject(plain) }.getOrNull() ?: continue
                incoming.add(Incoming(p.getString("t"), p.getString("k"), r.getLong("modified"), p.getJSONObject("r")))
            }
            applying = true
            try {
                val changed = SyncRepo.apply(incoming)
                if (changed.isNotEmpty()) {
                    Live.changed(*changed.toTypedArray())
                    onRemoteChange(changed)
                }
            } finally {
                applying = false
            }
            val cursor = page.getJSONObject(page.length() - 1).getString("server_at")
            prefs.edit().putString("cursor", cursor).apply()
            if (page.length() < PULL_PAGE) break
            from = OffsetDateTime.parse(cursor).toInstant()
        }
    }
}

private class PrefsSessions(
    private val prefs: SharedPreferences,
    private val json: Json,
    private val seal: (String) -> String?,
    private val open: (String) -> String?,
) : SessionManager {
    override suspend fun saveSession(session: UserSession) {
        prefs.edit().putString("session", seal(json.encodeToString(UserSession.serializer(), session))).apply()
    }

    override suspend fun loadSession(): UserSession =
        json.decodeFromString(UserSession.serializer(), prefs.getString("session", null)?.let(open) ?: error("none"))

    override suspend fun deleteSession() {
        prefs.edit().remove("session").apply()
    }
}
