package com.madebykunal.doon.desktop

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.madebykunal.doon.data.Db
import com.madebykunal.doon.lib.Dates
import com.madebykunal.doon.state.Prefs
import com.madebykunal.doon.ui.components.Choice
import com.madebykunal.doon.ui.components.Ic
import com.madebykunal.doon.ui.components.Icon
import com.madebykunal.doon.ui.components.OptionRow
import com.madebykunal.doon.ui.components.SwitchOptionRow
import com.madebykunal.doon.ui.components.Txt
import com.madebykunal.doon.ui.components.tap
import com.madebykunal.doon.ui.theme.Accents
import com.madebykunal.doon.ui.theme.FONTS
import com.madebykunal.doon.ui.theme.GUTTER
import com.madebykunal.doon.ui.theme.Space
import com.madebykunal.doon.ui.theme.Type
import com.madebykunal.doon.ui.theme.colors
import com.madebykunal.doon.ui.theme.headingSample

private val PAGES = listOf(
    "account" to "Account",
    "general" to "General",
    "appearance" to "Appearance",
    "todos" to "To-dos",
    "lists" to "Lists",
    "soon" to "Soon",
    "habits" to "Habits",
    "about" to "About",
)

private val THEMES = listOf("system" to "System", "light" to "Light", "dark" to "Dark", "black" to "Pure black")

@Composable
fun DesktopSettings() {
    val c = colors
    var page by remember { mutableStateOf("general") }
    Row(Modifier.fillMaxSize()) {
        Column(
            Modifier.width(300.dp).fillMaxHeight().drawBehind {
                drawLine(c.hairline, Offset(size.width - 0.5f, 0f), Offset(size.width - 0.5f, size.height), 1f)
            }.padding(top = 44.dp),
        ) {
            Txt("SETTINGS", Type.display.copy(fontSize = 34.sp, lineHeight = 38.sp), modifier = Modifier.padding(horizontal = GUTTER).padding(bottom = Space.xl))
            PAGES.forEach { (id, label) ->
                val on = page == id
                Row(
                    Modifier.fillMaxWidth().tap(pressedColor = c.hairline, label = label) { page = id }
                        .heightIn(min = 52.dp).padding(horizontal = GUTTER),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Txt(label.uppercase(), Type.listName.copy(fontSize = 24.sp, lineHeight = 28.sp), if (on) c.ink else c.inkMuted, Modifier.weight(1f), maxLines = 1)
                    if (on) Icon(Ic.ChevronRight, c.accentText, 18.dp)
                }
            }
        }
        AnimatedContent(page, transitionSpec = { fadeIn(tween(160)) togetherWith fadeOut(tween(100)) }, label = "page") { id ->
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
                Column(Modifier.widthIn(max = 640.dp).fillMaxSize().verticalScroll(rememberScrollState()).padding(top = 44.dp, bottom = 120.dp)) {
                    Txt(PAGES.first { it.first == id }.second.uppercase(), Type.display, modifier = Modifier.padding(horizontal = GUTTER).padding(bottom = Space.s))
                    when (id) {
                        "account" -> com.madebykunal.doon.ui.account.AccountRows()
                        "general" -> General()
                        "appearance" -> Appearance()
                        "todos" -> Todos()
                        "lists" -> {
                            Label("Counts")
                            SwitchOptionRow("Count on lists", Prefs.listCounts, null, Prefs::setListCounts)
                            SwitchOptionRow("Count on closed folders", Prefs.listFolderCounts, null, Prefs::setListFolderCounts)
                            SwitchOptionRow("Big counts", Prefs.listBigCounts, null, Prefs::setListBigCounts)
                        }
                        "soon" -> SwitchOptionRow("Show past countdowns", Prefs.soonShowPast, null, Prefs::setSoonShowPast)
                        "habits" -> SwitchOptionRow("Show the last 7 days", Prefs.habitWeekDots, null, Prefs::setHabitWeekDots)
                        "about" -> About()
                    }
                }
            }
        }
    }
}

@Composable
private fun Label(text: String) {
    Txt(text.uppercase(), Type.label, colors.inkMuted, Modifier.padding(horizontal = GUTTER).padding(top = Space.xl, bottom = Space.xs))
}

@Composable
private fun General() {
    val c = colors
    Label("Calendar")
    OptionRow("Week starts on", right = { Txt(Dates.format(Dates.addDays("2026-11-01", Prefs.weekStart), "EEEE"), Type.secondary, c.accentText) }) {
        Prefs.setWeekStartsOn((Prefs.weekStart + 1) % 7)
    }
    Label("Reminders")
    Txt(
        "Reminders and countdown alerts show as ${if (isMac) "macOS" else "Windows"} notifications while Doon is open.",
        Type.secondary, c.inkMuted, Modifier.padding(horizontal = GUTTER, vertical = Space.s),
    )
}

@Composable
private fun Appearance() {
    val c = colors
    Label("Colour")
    Row(Modifier.fillMaxWidth().padding(horizontal = GUTTER, vertical = Space.s), horizontalArrangement = Arrangement.spacedBy(Space.m)) {
        Accents.presets.forEach { (id, pair) ->
            val selected = (Accents.renamed[Prefs.accent] ?: Prefs.accent) == id
            val (fill, on) = c.accentFor(pair.second)
            Box(
                Modifier.size(40.dp).then(if (selected) Modifier.border(2.dp, c.ink, CircleShape).padding(4.dp) else Modifier)
                    .tap(pressedScale = 0.9f, label = pair.first) { Prefs.setAccent(id) },
                contentAlignment = Alignment.Center,
            ) {
                Box(Modifier.fillMaxSize().background(fill, CircleShape), contentAlignment = Alignment.Center) {
                    if (selected) Icon(Ic.Check, on, 16.dp, stroke = 3f)
                }
            }
        }
    }
    Label("Theme")
    Row(Modifier.fillMaxWidth().padding(horizontal = GUTTER, vertical = Space.s), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        THEMES.forEach { (mode, label) -> Choice(label, Prefs.themeMode == mode, Modifier.weight(1f)) { Prefs.setThemeMode(mode) } }
    }
    Label("Font")
    Row(Modifier.fillMaxWidth().padding(horizontal = GUTTER, vertical = Space.s), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        FONTS.forEach { (id, label) ->
            Choice(label, (FONTS.firstOrNull { it.first == Prefs.font }?.first ?: "condensed") == id, Modifier.weight(1f), style = headingSample(id).copy(fontSize = 18.sp, lineHeight = 22.sp)) {
                Prefs.setFont(id)
            }
        }
    }
    Label("Add button")
    Row(Modifier.fillMaxWidth().padding(horizontal = GUTTER, vertical = Space.s), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        listOf("circle" to "Circle", "square" to "Square", "block" to "Block").forEach { (id, label) ->
            Choice(label, Prefs.plusShape == id, Modifier.weight(1f)) { Prefs.setPlusShape(id) }
        }
    }
    Label("Week strip")
    val place = when {
        Prefs.weekStripHidden -> "hidden"
        Prefs.weekStripTop -> "top"
        else -> "bottom"
    }
    Row(Modifier.fillMaxWidth().padding(horizontal = GUTTER, vertical = Space.s), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        listOf("bottom" to "Bottom", "top" to "Top", "hidden" to "Hidden").forEach { (id, label) ->
            Choice(label, place == id, Modifier.weight(1f)) {
                Prefs.setWeekStripHidden(id == "hidden")
                if (id != "hidden") Prefs.setWeekStripTop(id == "top")
            }
        }
    }
    Row(Modifier.fillMaxWidth().padding(horizontal = GUTTER, vertical = Space.s), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        listOf("circle" to "Round days", "square" to "Square days").forEach { (id, label) ->
            Choice(label, Prefs.stripShape == id, Modifier.weight(1f)) { Prefs.setStripShape(id) }
        }
    }
}

@Composable
private fun Todos() {
    Label("Finished to-dos")
    SwitchOptionRow("Hide finished to-dos", Prefs.hideCompleted, null, Prefs::setHideCompleted)
    if (!Prefs.hideCompleted) SwitchOptionRow("Move finished to the bottom", Prefs.sinkCompleted, null, Prefs::setSinkCompleted)
    SwitchOptionRow("Celebrate a cleared day", Prefs.celebration, null, Prefs::setCelebration)
    Label("Notes on to-dos")
    Row(Modifier.fillMaxWidth().padding(horizontal = GUTTER, vertical = Space.s), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Choice("Show the note", Prefs.todoNote == "text", Modifier.weight(1f)) { Prefs.setTodoNote("text") }
        Choice("Show a mark", Prefs.todoNote == "icon", Modifier.weight(1f)) { Prefs.setTodoNote("icon") }
    }
    Label("New day")
    SwitchOptionRow("Roll over unfinished to-dos", Prefs.rollover, null, Prefs::setRollover)
}

@Composable
private fun About() {
    val c = colors
    Label("Doon")
    OptionRow("Version", right = { Txt(DESKTOP_VERSION, Type.secondary, c.inkMuted) })
    OptionRow("Your data", "Everything stays on this ${if (isMac) "Mac" else "PC"} unless you log in. Synced data is encrypted with your password first, so only your devices can read it. No tracking, no ads.")
    OptionRow("Show data folder", right = { Icon(Ic.ChevronRight, c.inkMuted, 20.dp) }) {
        runCatching { java.awt.Desktop.getDesktop().open(Db.dataDir()) }
    }
    Spacer(Modifier.height(Space.l))
    Label("Shortcuts")
    val mod = if (isMac) "⌘" else "Ctrl+"
    listOf(
        "${mod}N" to "Add",
        "${mod}T" to "Go to today",
        "$mod[  $mod]" to "Previous or next day",
        "${mod}1 – ${mod}4" to "Today, Lists, Soon, Habits",
        "$mod," to "Settings",
        "Esc" to "Close or go back",
    ).forEach { (keys, what) -> OptionRow(what, right = { Txt(keys, Type.secondaryStrong, c.inkMuted) }) }
}
