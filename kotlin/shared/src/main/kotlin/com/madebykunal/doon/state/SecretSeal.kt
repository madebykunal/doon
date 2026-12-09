package com.madebykunal.doon.state

interface SecretSeal {
    fun seal(plain: String): String
    fun open(stored: String): String?
    fun isSealed(stored: String): Boolean

    object None : SecretSeal {
        override fun seal(plain: String): String = plain
        override fun open(stored: String): String = stored
        override fun isSealed(stored: String): Boolean = true
    }
}
