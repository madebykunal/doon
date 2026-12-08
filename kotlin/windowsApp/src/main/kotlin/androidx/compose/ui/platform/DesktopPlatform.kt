package androidx.compose.ui.platform

import androidx.compose.runtime.staticCompositionLocalOf

class DesktopView {
    fun performHapticFeedback(constant: Int): Boolean = false
}

class Configuration(val screenWidthDp: Int, val screenHeightDp: Int)

val LocalView = staticCompositionLocalOf { DesktopView() }
val LocalConfiguration = staticCompositionLocalOf { Configuration(1200, 800) }
