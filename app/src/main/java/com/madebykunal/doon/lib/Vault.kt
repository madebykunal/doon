package com.madebykunal.doon.lib

import java.security.SecureRandom
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.Mac
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

class VaultKeys(val master: ByteArray) {
    val seal: ByteArray = Vault.hmac(master, "doon-seal".toByteArray())
    val name: ByteArray = Vault.hmac(master, "doon-name".toByteArray())
}

object Vault {
    const val ITERATIONS = 310_000
    const val CHECK = "doon-vault-1"
    private val random = SecureRandom()

    fun newSalt(): String = encode(ByteArray(16).also(random::nextBytes))

    fun encode(bytes: ByteArray): String = Base64.getEncoder().encodeToString(bytes)

    fun decode(text: String): ByteArray = Base64.getDecoder().decode(text)

    fun hmac(key: ByteArray, data: ByteArray): ByteArray {
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(key, "HmacSHA256"))
        return mac.doFinal(data)
    }

    fun derive(password: String, salt: String, iterations: Int = ITERATIONS): ByteArray {
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(password.toByteArray(Charsets.UTF_8), "HmacSHA256"))
        mac.update(decode(salt))
        mac.update(byteArrayOf(0, 0, 0, 1))
        var u = mac.doFinal()
        val out = u.copyOf()
        repeat(iterations - 1) {
            u = mac.doFinal(u)
            for (i in out.indices) out[i] = (out[i].toInt() xor u[i].toInt()).toByte()
        }
        return out
    }

    fun seal(key: ByteArray, plain: String): String {
        val iv = ByteArray(12).also(random::nextBytes)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, SecretKeySpec(key, "AES"), GCMParameterSpec(128, iv))
        return encode(iv + cipher.doFinal(plain.toByteArray(Charsets.UTF_8)))
    }

    fun open(key: ByteArray, sealed: String): String? = runCatching {
        val bytes = decode(sealed)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, SecretKeySpec(key, "AES"), GCMParameterSpec(128, bytes, 0, 12))
        String(cipher.doFinal(bytes, 12, bytes.size - 12), Charsets.UTF_8)
    }.getOrNull()

    fun name(key: ByteArray, plain: String): String =
        hmac(key, plain.toByteArray(Charsets.UTF_8)).take(16).joinToString("") { "%02x".format(it) }
}
