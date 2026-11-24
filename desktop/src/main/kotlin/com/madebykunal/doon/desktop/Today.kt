package com.madebykunal.doon.desktop

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.madebykunal.doon.lib.DateStr
import com.madebykunal.doon.lib.Dates
import com.madebykunal.doon.lib.SmartInput
import kotlinx.coroutines.delay

private val TEXT_INSET = HIT_TARGET

object DesktopUi {
    var today by mutableStateOf(Dates.today())
    var selected by mutableStateOf(today)
    val addFocus = FocusRequester()
    var snack by mutableStateOf<Snack?>(null)

    fun shiftDay(by: Int) { selected = Dates.addDays(selected, by) }
    fun goToday() { selected = today }
    fun refreshDay() {
        val now = Dates.today()
        if (now == today) return
        val wasToday = selected == today
        today = now
        if (wasToday) selected = now
    }
}

class Snack(val message: String, val id: Long = System.nanoTime(), val onUndo: (() -> Unit)? = null, val onExpire: (() -> Unit)? = null)

private fun dayLabel(date: DateStr, today: DateStr): String = when (Dates.diffDays(today, date)) {
    0 -> "Today"
    1 -> "Tomorrow"
    -1 -> "Yesterday"
    else -> Dates.format(date, "EEE, d MMM")
}

private fun addFrom(input: String, day: DateStr) {
    val text = input.trim()
    if (text.isEmpty()) return
    val smart = SmartInput.parse(text, DesktopUi.today)
    val onlyDate = smart.date != null && smart.time == null && smart.rule == null
    val target = if (onlyDate) smart.date!! else day
    Todos.add(target, if (onlyDate) smart.title.ifEmpty { text } else text)
    if (target != day) DesktopUi.snack = Snack("Added to ${dayLabel(target, DesktopUi.today)}")
}

private fun remove(todo: Todo) {
    Todos.delete(todo.id)
    DesktopUi.snack = Snack("To-do deleted", onUndo = { Todos.restore(todo.id) }, onExpire = { Todos.erase(todo.id) })
}

@Composable
fun TodayScreen(modifier: Modifier = Modifier) {
    val c = colors
    val date = DesktopUi.selected
    val today = DesktopUi.today
    val version = Live.version("todos")
    val todos = remember(version, date, Prefs.sinkCompleted) {
        val all = Todos.on(date)
        if (Prefs.sinkCompleted) all.filter { !it.completed } + all.filter { it.completed } else all
    }
    LaunchedEffect(Unit) {
        while (true) {
            delay(Dates.msUntilNextMidnight() + 50)
            DesktopUi.refreshDay()
        }
    }
    Box(modifier.fillMaxSize().background(c.bg)) {
        Column(Modifier.fillMaxSize()) {
            Header(date, today)
            WeekStrip(date, today)
            Box(Modifier.fillMaxWidth().height(1.dp).background(c.hairline))
            Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
                LazyColumn(Modifier.widthIn(max = 760.dp).fillMaxSize().padding(horizontal = 40.dp)) {
                    item("top") { Box(Modifier.height(Space.l)) }
                    items(todos, key = { it.id }) { TodoRow(it, Modifier.animateItem()) }
                    item("add") { AddRow(date) }
                    if (todos.isEmpty()) item("empty") {
                        Txt("Nothing planned. Type above and press Return.", Type.secondary, c.inkMuted, Modifier.padding(start = TEXT_INSET, top = Space.l))
                    }
                    item("bottom") { Box(Modifier.height(120.dp)) }
                }
            }
        }
        SnackHost(Modifier.align(Alignment.BottomCenter))
    }
}

@Composable
private fun Header(date: DateStr, today: DateStr) {
    val c = colors
    Row(
        Modifier.fillMaxWidth().padding(start = 48.dp, end = 32.dp, top = 44.dp, bottom = Space.l),
        verticalAlignment = Alignment.Bottom,
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(Space.xs)) {
            Txt(dayLabel(date, today).uppercase(), Type.label, c.accentText)
            Txt(Dates.format(date, "EEEE, d MMMM").uppercase(), Type.display.copy(fontSize = 44.sp, lineHeight = 48.sp), maxLines = 1)
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Space.xs)) {
            Box(Modifier.size(HIT_TARGET).tap(pressedScale = 0.85f, hoverColor = c.hairline) { DesktopUi.shiftDay(-1) }, contentAlignment = Alignment.Center) {
                Icon(Ic.ChevronLeft, c.ink, 22.dp)
            }
            Box(
                Modifier.heightIn(min = 36.dp).tap(enabled = date != today, pressedScale = 0.94f, hoverColor = c.hairline) { DesktopUi.goToday() }
                    .padding(horizontal = Space.m),
                contentAlignment = Alignment.Center,
            ) { Txt("TODAY", Type.nav.copy(fontSize = 17.sp, lineHeight = 20.sp), if (date == today) c.inkMuted else c.ink) }
            Box(Modifier.size(HIT_TARGET).tap(pressedScale = 0.85f, hoverColor = c.hairline) { DesktopUi.shiftDay(1) }, contentAlignment = Alignment.Center) {
                Icon(Ic.ChevronRight, c.ink, 22.dp)
            }
        }
    }
}

@Composable
private fun WeekStrip(selected: DateStr, today: DateStr) {
    val c = colors
    val weekStart = Dates.startOfWeek(selected, Dates.localeWeekStart())
    val days = Dates.weekDays(weekStart)
    val version = Live.version("todos")
    val open = remember(version, weekStart) { Todos.openDates(days.first(), days.last()) }
    Row(Modifier.fillMaxWidth().padding(horizontal = 32.dp).padding(bottom = Space.m)) {
        days.forEach { day ->
            val isSelected = day == selected
            val fill by animateColorAsState(if (isSelected) c.accent else Color.Transparent, tween(180), label = "day")
            Column(
                Modifier.weight(1f).tap(pressedScale = 0.94f, hoverColor = if (isSelected) null else c.hairline) { DesktopUi.selected = day }
                    .padding(vertical = Space.s),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Txt(Dates.format(day, "EEE").uppercase(), Type.label, if (day == today) c.accentText else c.inkMuted)
                Box(Modifier.size(44.dp).background(fill, CircleShape), contentAlignment = Alignment.Center) {
                    Txt(
                        Dates.format(day, "d"), Type.nav.copy(fontSize = 22.sp, lineHeight = 24.sp),
                        when {
                            isSelected -> c.onAccent
                            day == today -> c.accentText
                            else -> c.ink
                        },
                        tabularNums = true,
                    )
                }
                Box(Modifier.size(4.dp).background(if (day in open && !isSelected) c.inkMuted else Color.Transparent, CircleShape))
            }
        }
    }
}

@Composable
private fun TodoRow(todo: Todo, modifier: Modifier) {
    val c = colors
    val hover = remember { MutableInteractionSource() }
    val hovered by hover.collectIsHoveredAsState()
    var editing by remember { mutableStateOf(false) }
    val ink by animateColorAsState(if (todo.completed) c.inkMuted else c.ink, tween(220), label = "ink")
    Row(
        modifier.fillMaxWidth().hoverable(hover).hairlineBottom(c.hairline, TEXT_INSET).heightIn(min = 56.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Checkbox(todo.completed) { Todos.setDone(todo.id, !todo.completed) }
        Box(Modifier.weight(1f).padding(vertical = 16.dp)) {
            if (editing) {
                EditField(todo.text, onDone = { text ->
                    editing = false
                    val t = text.trim()
                    if (t.isEmpty()) remove(todo) else if (t != todo.text) Todos.rename(todo.id, t)
                })
            } else {
                Txt(
                    todo.text,
                    Type.body.copy(lineHeight = 24.sp, textDecoration = if (todo.completed) TextDecoration.LineThrough else null),
                    ink,
                    Modifier.fillMaxWidth().tap(role = null) { editing = true },
                )
            }
        }
        AnimatedVisibility(hovered && !editing, enter = fadeIn(tween(120)), exit = fadeOut(tween(120))) {
            Row {
                if (!todo.completed) {
                    Box(Modifier.size(HIT_TARGET).tap(pressedScale = 0.85f) { Todos.move(todo.id, Dates.addDays(DesktopUi.selected, 1)) }, contentAlignment = Alignment.Center) {
                        Icon(Ic.ArrowRight, c.inkMuted, 18.dp)
                    }
                }
                Box(Modifier.size(HIT_TARGET).tap(pressedScale = 0.85f) { remove(todo) }, contentAlignment = Alignment.Center) {
                    Icon(Ic.Trash, c.inkMuted, 18.dp)
                }
            }
        }
    }
}

@Composable
private fun EditField(initial: String, onDone: (String) -> Unit) {
    val c = colors
    var value by remember { mutableStateOf(initial) }
    val focus = remember { FocusRequester() }
    var focused by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { focus.requestFocus() }
    BasicTextField(
        value = value,
        onValueChange = { value = it },
        modifier = Modifier.fillMaxWidth().focusRequester(focus)
            .onFocusChanged { if (focused && !it.isFocused) onDone(value); focused = it.isFocused }
            .onPreviewKeyEvent {
                if (it.type == KeyEventType.KeyDown && it.key == Key.Escape) {
                    onDone(initial)
                    true
                } else false
            },
        textStyle = Type.body.copy(lineHeight = 24.sp, color = c.ink),
        cursorBrush = SolidColor(c.accent),
        singleLine = true,
        keyboardOptions = KeyboardOptions.Default,
        keyboardActions = KeyboardActions(onDone = { onDone(value) }),
    )
}

@Composable
private fun AddRow(date: DateStr) {
    val c = colors
    var value by remember { mutableStateOf("") }
    Row(Modifier.fillMaxWidth().heightIn(min = 56.dp).hairlineBottom(c.hairline, TEXT_INSET), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(HIT_TARGET), contentAlignment = Alignment.Center) {
            Box(Modifier.size(CHECKBOX_SIZE).background(c.hairline))
        }
        BasicTextField(
            value = value,
            onValueChange = { value = it },
            modifier = Modifier.weight(1f).padding(vertical = 16.dp).focusRequester(DesktopUi.addFocus)
                .onPreviewKeyEvent {
                    if (it.type == KeyEventType.KeyDown && it.key == Key.Enter) {
                        addFrom(value, date)
                        value = ""
                        true
                    } else if (it.type == KeyEventType.KeyDown && it.key == Key.Escape) {
                        value = ""
                        true
                    } else false
                },
            textStyle = Type.body.copy(lineHeight = 24.sp, color = c.ink),
            cursorBrush = SolidColor(c.accent),
            singleLine = true,
            decorationBox = { inner ->
                Box {
                    if (value.isEmpty()) Txt("Add a to-do", Type.body.copy(lineHeight = 24.sp), c.inkMuted)
                    inner()
                }
            },
        )
    }
}

@Composable
private fun SnackHost(modifier: Modifier) {
    val c = colors
    val snack = DesktopUi.snack
    var last by remember { mutableStateOf(snack) }
    if (snack != null) last = snack
    LaunchedEffect(snack?.id) {
        val s = snack ?: return@LaunchedEffect
        delay(6_000)
        if (DesktopUi.snack?.id == s.id) {
            DesktopUi.snack = null
            s.onExpire?.invoke()
        }
    }
    AnimatedVisibility(
        snack != null,
        modifier = modifier.padding(bottom = 32.dp),
        enter = fadeIn(tween(160)) + slideInVertically(tween(220)) { it },
        exit = fadeOut(tween(140)) + slideOutVertically(tween(160)) { it / 2 },
    ) {
        val s = last ?: return@AnimatedVisibility
        Row(
            Modifier.widthIn(min = 320.dp, max = 520.dp).background(c.ink).padding(horizontal = Space.xl, vertical = Space.m),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Space.xl),
        ) {
            Txt(s.message, Type.secondary, c.bg, Modifier.weight(1f, fill = false))
            val undo = s.onUndo
            if (undo != null) {
                Txt("UNDO", Type.nav.copy(fontSize = 18.sp, lineHeight = 20.sp), c.bg, Modifier.tap(pressedScale = 0.9f) {
                    DesktopUi.snack = null
                    undo()
                })
            }
        }
    }
}
