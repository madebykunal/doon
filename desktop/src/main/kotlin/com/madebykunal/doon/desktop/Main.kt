package com.madebykunal.doon.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEvent
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isMetaPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.type
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Window
import androidx.compose.ui.window.application
import androidx.compose.ui.window.rememberWindowState
import com.madebykunal.doon.lib.Dates
import java.awt.Dimension

private val isMac = System.getProperty("os.name").lowercase().contains("mac")

private fun shortcut(event: KeyEvent): Boolean {
    if (event.type != KeyEventType.KeyDown) return false
    val command = if (isMac) event.isMetaPressed else event.isCtrlPressed
    if (!command) return false
    when (event.key) {
        Key.N -> runCatching { DesktopUi.addFocus.requestFocus() }
        Key.T -> DesktopUi.goToday()
        Key.LeftBracket, Key.DirectionLeft -> DesktopUi.shiftDay(-1)
        Key.RightBracket, Key.DirectionRight -> DesktopUi.shiftDay(1)
        else -> return false
    }
    return true
}

fun main() {
    if (isMac) System.setProperty("apple.awt.application.appearance", "system")
    Db.open()
    application {
        val state = rememberWindowState(width = 1120.dp, height = 780.dp)
        Window(onCloseRequest = ::exitApplication, state = state, title = "Doon", onPreviewKeyEvent = ::shortcut) {
            LaunchedEffect(Unit) {
                window.minimumSize = Dimension(880, 600)
                if (isMac) {
                    window.rootPane.putClientProperty("apple.awt.fullWindowContent", true)
                    window.rootPane.putClientProperty("apple.awt.transparentTitleBar", true)
                    window.rootPane.putClientProperty("apple.awt.windowTitleVisible", false)
                }
            }
            DoonTheme { Shell() }
        }
    }
}

@Composable
private fun Shell() {
    Row(Modifier.fillMaxSize()) {
        Sidebar()
        TodayScreen(Modifier.weight(1f))
    }
}

@Composable
private fun Sidebar() {
    val c = colors
    val version = Live.version("todos")
    val today = DesktopUi.today
    val open = remember(version, today) { Todos.on(today).count { !it.completed } }
    Column(
        Modifier.width(232.dp).fillMaxHeight().background(c.accentDeep).padding(top = if (isMac) 56.dp else 32.dp, start = 28.dp, end = 20.dp, bottom = 28.dp),
    ) {
        Txt("DOON", Type.display.copy(fontSize = 36.sp, lineHeight = 40.sp), c.onAccentDeep)
        Box(Modifier.height(48.dp))
        Row(
            Modifier.fillMaxWidth().tap(pressedScale = 0.95f) { DesktopUi.goToday() }.padding(vertical = Space.s),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Space.s),
        ) {
            Box(Modifier.size(6.dp).background(c.onAccentDeep, CircleShape))
            Txt("TODAY", Type.nav.copy(fontSize = 24.sp, lineHeight = 28.sp), c.onAccentDeep)
            if (open > 0) Txt(open.toString(), Type.micro, c.onAccentDeep, Modifier.padding(bottom = 12.dp), tabularNums = true)
        }
        Box(Modifier.weight(1f))
        Txt(Dates.format(today, "d MMM yyyy").uppercase(), Type.label, c.onAccentDeep.copy(alpha = 0.6f))
    }
}
