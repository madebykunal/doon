package com.madebykunal.doon.secure

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Test

class WindowsSealTest {
    @Before
    fun onlyOnWindows() {
        assumeTrue(System.getProperty("os.name").lowercase().contains("win"))
    }

    @Test
    fun sealsAndOpens() {
        val sealed = WindowsSeal.seal("master-key")
        assertTrue(WindowsSeal.isSealed(sealed))
        assertFalse(sealed.contains("master-key"))
        assertEquals("master-key", WindowsSeal.open(sealed))
    }

    @Test
    fun keepsLegacyPlainValues() {
        assertFalse(WindowsSeal.isSealed("plain"))
        assertEquals("plain", WindowsSeal.open("plain"))
    }

    @Test
    fun rejectsTamperedValues() {
        assertNull(WindowsSeal.open("dp1:AAAAAAAA"))
    }
}
