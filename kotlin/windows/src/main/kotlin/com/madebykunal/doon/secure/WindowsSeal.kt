package com.madebykunal.doon.secure

import com.madebykunal.doon.state.SecretSeal
import com.sun.jna.Library
import com.sun.jna.Memory
import com.sun.jna.Native
import com.sun.jna.Pointer
import com.sun.jna.Structure
import java.util.Base64

object WindowsSeal : SecretSeal {
    private const val PREFIX = "dp1:"
    private const val UI_FORBIDDEN = 0x1
    private val entropy = "doon.account".toByteArray(Charsets.UTF_8)
    private val crypt32: Crypt32 by lazy { Native.load("crypt32", Crypt32::class.java) }
    private val kernel32: Kernel32 by lazy { Native.load("kernel32", Kernel32::class.java) }

    override fun seal(plain: String): String =
        PREFIX + Base64.getEncoder().encodeToString(transform(plain.toByteArray(Charsets.UTF_8), protect = true))

    override fun isSealed(stored: String): Boolean = stored.startsWith(PREFIX)

    override fun open(stored: String): String? {
        if (!isSealed(stored)) return stored
        return runCatching {
            String(transform(Base64.getDecoder().decode(stored.removePrefix(PREFIX)), protect = false), Charsets.UTF_8)
        }.getOrNull()
    }

    private fun transform(input: ByteArray, protect: Boolean): ByteArray {
        val source = Blob.of(input)
        val salt = Blob.of(entropy)
        val result = Blob()
        try {
            val ok = if (protect) {
                crypt32.CryptProtectData(source, null, salt, null, null, UI_FORBIDDEN, result)
            } else {
                crypt32.CryptUnprotectData(source, null, salt, null, null, UI_FORBIDDEN, result)
            }
            check(ok) { "DPAPI failed: ${Native.getLastError()}" }
            val data = result.pbData ?: error("DPAPI returned no data")
            return data.getByteArray(0, result.cbData)
        } finally {
            source.wipe()
            result.pbData?.let { it.clear(result.cbData.toLong()); kernel32.LocalFree(it) }
        }
    }

    @Suppress("FunctionName")
    private interface Crypt32 : Library {
        fun CryptProtectData(dataIn: Blob, description: Pointer?, entropy: Blob?, reserved: Pointer?, prompt: Pointer?, flags: Int, dataOut: Blob): Boolean
        fun CryptUnprotectData(dataIn: Blob, description: Pointer?, entropy: Blob?, reserved: Pointer?, prompt: Pointer?, flags: Int, dataOut: Blob): Boolean
    }

    @Suppress("FunctionName")
    private interface Kernel32 : Library {
        fun LocalFree(memory: Pointer?): Pointer?
    }
}

@Structure.FieldOrder("cbData", "pbData")
class Blob : Structure() {
    @JvmField var cbData: Int = 0
    @JvmField var pbData: Pointer? = null
    private var memory: Memory? = null

    fun wipe() {
        memory?.clear()
    }

    companion object {
        fun of(bytes: ByteArray): Blob = Blob().apply {
            val block = Memory(bytes.size.coerceAtLeast(1).toLong())
            block.write(0, bytes, 0, bytes.size)
            memory = block
            pbData = block
            cbData = bytes.size
        }
    }
}
