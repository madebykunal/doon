package com.madebykunal.doon

import com.madebykunal.doon.lib.Vault
import com.madebykunal.doon.lib.VaultKeys
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Test
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.PBEKeySpec

class VaultTest {
    @Test
    fun deriveMatchesPlatformPbkdf2() {
        val salt = Vault.newSalt()
        val expected = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256")
            .generateSecret(PBEKeySpec("correct horse".toCharArray(), Vault.decode(salt), 1000, 256)).encoded
        assertArrayEquals(expected, Vault.derive("correct horse", salt, 1000))
    }

    @Test
    fun sealOpensOnlyWithSameKey() {
        val keys = VaultKeys(Vault.derive("pässword", Vault.newSalt(), 10))
        val other = VaultKeys(Vault.derive("pässword", Vault.newSalt(), 10))
        val sealed = Vault.seal(keys.seal, "Buy milk 🥛")
        assertNotEquals(sealed, Vault.seal(keys.seal, "Buy milk 🥛"))
        assertEquals("Buy milk 🥛", Vault.open(keys.seal, sealed))
        assertNull(Vault.open(other.seal, sealed))
        assertNull(Vault.open(keys.seal, sealed.dropLast(4) + "AAAA"))
    }

    @Test
    fun namesAreStableAndKeyed() {
        val a = VaultKeys(ByteArray(32) { 1 })
        val b = VaultKeys(ByteArray(32) { 2 })
        assertEquals(Vault.name(a.name, "todos|x"), Vault.name(a.name, "todos|x"))
        assertNotEquals(Vault.name(a.name, "todos|x"), Vault.name(b.name, "todos|x"))
        assertEquals(32, Vault.name(a.name, "todos|x").length)
    }
}
