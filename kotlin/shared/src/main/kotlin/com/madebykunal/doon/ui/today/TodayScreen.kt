package com.madebykunal.doon.ui.today

import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.foundation.layout.offset
import com.madebykunal.doon.ui.theme.HIT_TARGET
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.Shape
import androidx.compose.animation.togetherWith
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.gestures.snapping.rememberSnapFlingBehavior
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.madebykunal.doon.data.Home
import com.madebykunal.doon.data.Live
import com.madebykunal.doon.data.SeriesRepo
import com.madebykunal.doon.data.T
import com.madebykunal.doon.data.TodoRepo
import com.madebykunal.doon.lib.DateStr
import com.madebykunal.doon.lib.Dates
import com.madebykunal.doon.lib.pad2
import com.madebykunal.doon.state.Prefs
import com.madebykunal.doon.state.DialogAction
import com.madebykunal.doon.state.Dialogs
import com.madebykunal.doon.state.Editor
import com.madebykunal.doon.state.Nav
import com.madebykunal.doon.state.SheetRoute
import com.madebykunal.doon.state.TodoActions
import com.madebykunal.doon.state.Ui
import com.madebykunal.doon.ui.components.DatePicker
import com.madebykunal.doon.ui.components.Ic
import com.madebykunal.doon.ui.components.Icon
import com.madebykunal.doon.ui.components.SettingsButton
import com.madebykunal.doon.ui.components.Txt
import com.madebykunal.doon.ui.components.tap
import com.madebykunal.doon.ui.theme.GUTTER
import com.madebykunal.doon.ui.theme.Space
import com.madebykunal.doon.ui.theme.Type
import com.madebykunal.doon.ui.theme.colors
import com.madebykunal.doon.ui.todos.ItemList
import com.madebykunal.doon.ui.todos.RowDrag
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.abs

private const val PAGES = 200_000
private const val CENTER = PAGES / 2
private val HEADER = 72.dp
private const val STRIP_CELLS = 5

@Composable
fun TodayScreen() {
    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize()) {
            DayHeader(Ui.selectedDate)
            if (Prefs.weekStripHidden) {
                AnimatedVisibility(
                    Ui.stripOpen,
                    enter = expandVertically(tween(260, easing = androidx.compose.animation.core.FastOutSlowInEasing), Alignment.Top) + androidx.compose.animation.fadeIn(tween(200)),
                    exit = shrinkVertically(tween(200), Alignment.Top) + androidx.compose.animation.fadeOut(tween(140)),
                ) { WeekStripBar() }
            } else if (Prefs.weekStripTop) WeekStripBar()
            DayPager()
        }
        TodayPill()
    }
}

@Composable
private fun ColumnScope.DayPager() {
    val anchor = remember { Dates.dayNumber(Ui.selectedDate) }
    fun dateOf(page: Int) = Dates.fromDayNumber(anchor + (page - CENTER))
    fun pageOf(date: DateStr) = CENTER + (Dates.dayNumber(date) - anchor).toInt()
    val pager = rememberPagerState(initialPage = pageOf(Ui.selectedDate)) { PAGES }
    val selected = Ui.selectedDate

    LaunchedEffect(selected) {
        val target = pageOf(selected)
        if (pager.currentPage == target && !pager.isScrollInProgress) return@LaunchedEffect
        if (abs(pager.currentPage - target) > 1) pager.scrollToPage(target) else pager.animateScrollToPage(target)
    }
    LaunchedEffect(pager) {
        snapshotFlow { pager.settledPage }.collect { page ->
            val date = dateOf(page)
            if (date != Ui.selectedDate) Ui.selectedDate = date
        }
    }

    val enabled = Editor.composer == null && !Ui.calendarOpen && RowDrag.draggingId == null
    HorizontalPager(
        state = pager,
        modifier = Modifier.weight(1f).fillMaxWidth(),
        userScrollEnabled = enabled,
        key = { it },
    ) { page ->
        val date = dateOf(page)
        LaunchedEffect(date) { SeriesRepo.materialize(date, date) }
        ItemList(Home.Day(date), "Tomorrow", TodoActions::moveToTomorrow, "Nothing planned. Tap anywhere to add.")
    }
}

@Composable
private fun DayHeader(date: DateStr) {
    val openMenu = {
        Dialogs.show(
            Dates.format(date, "EEEE, d MMMM"),
            actions = listOf(
                DialogAction("Complete all") { TodoActions.completeAll(date) },
                DialogAction("Move unfinished to…") { Nav.openSheet(SheetRoute.MoveTo(fromDate = date)) },
                DialogAction("Cancel", "cancel"),
            ),
        )
    }
    Box(Modifier.fillMaxWidth().windowInsetsPadding(WindowInsets.statusBars)) {
        Row(Modifier.fillMaxWidth().height(HEADER).padding(start = GUTTER, end = GUTTER - 10.dp), verticalAlignment = Alignment.CenterVertically) {
            if (Prefs.weekStripHidden) StripToggle()
            val mode = Prefs.dayLine % 3
            val local = java.time.LocalDate.parse(date)
            val yearDays = local.lengthOfYear()
            val line = when (mode) {
                1 -> "Day ${local.dayOfYear} of $yearDays"
                2 -> (yearDays - local.dayOfYear).let { left -> "$left ${if (left == 1) "day" else "days"} left in ${local.year}" }
                else -> Dates.format(date, "EEEE, d MMMM")
            }
            androidx.compose.animation.AnimatedContent(
                targetState = line,
                modifier = Modifier.weight(1f).tap(label = "Show more about this day", onLongClick = openMenu) { Prefs.setDayLine((mode + 1) % 3) },
                transitionSpec = {
                    (androidx.compose.animation.slideInVertically(tween(260)) { it / 2 } + androidx.compose.animation.fadeIn(tween(200))) togetherWith
                        (androidx.compose.animation.slideOutVertically(tween(200)) { -it / 2 } + androidx.compose.animation.fadeOut(tween(140)))
                },
                label = "dayLine",
            ) { text -> Txt(text.uppercase(), Type.display, maxLines = 1) }
            SettingsButton()
        }
        Box(Modifier.matchParentSize()) { ClearedBanner() }
    }
}

@Composable
fun WeekStripBar() {
    val c = colors
    val selected = Ui.selectedDate
    val today = Ui.today
    val base = remember { Dates.dayNumber(today) }
    fun dateOf(i: Int) = Dates.fromDayNumber(base + (i - CENTER))
    fun indexOf(date: DateStr) = CENTER + (Dates.dayNumber(date) - base).toInt()
    val state = rememberLazyListState(initialFirstVisibleItemIndex = indexOf(selected) - 2)
    val fling = rememberSnapFlingBehavior(state)

    LaunchedEffect(selected, Ui.recenter) {
        val target = indexOf(selected) - 2
        if (abs(state.firstVisibleItemIndex - target) > 10) state.scrollToItem(target) else state.animateScrollToItem(target)
    }
    var first by remember { mutableStateOf(dateOf(state.firstVisibleItemIndex)) }
    LaunchedEffect(state) {
        snapshotFlow { state.firstVisibleItemIndex to state.firstVisibleItemScrollOffset }.collect { (index, offset) ->
            first = dateOf(index)
            RowDrag.stripFirstDay = first
            RowDrag.stripOffsetPx = offset.toFloat()
        }
    }
    LaunchedEffect(first) { SeriesRepo.materialize(Dates.addDays(first, -2), Dates.addDays(first, 7)) }

    val density = LocalDensity.current
    Column(
        Modifier.fillMaxWidth().background(c.accent).pointerInput(Unit) {
            var dragged = 0f
            detectVerticalDragGestures(onDragStart = { dragged = 0f }, onDragEnd = {
                val threshold = with(density) { 24.dp.toPx() }
                val opening = if (Prefs.weekStripTop || Prefs.weekStripHidden) dragged > threshold else dragged < -threshold
                val closing = if (Prefs.weekStripTop || Prefs.weekStripHidden) dragged < -threshold else dragged > threshold
                if (opening && !Ui.calendarOpen) {
                    Editor.commitAll()
                    Ui.calendarOpen = true
                } else if (closing && Ui.calendarOpen) Ui.calendarOpen = false
            }) { _, amount -> dragged += amount }
        },
    ) {
        BoxWithConstraints(
            Modifier.fillMaxWidth().height(80.dp).onGloballyPositioned {
                RowDrag.stripBounds = it.boundsInRoot()
                RowDrag.stripCellPx = it.size.width / STRIP_CELLS.toFloat()
            },
        ) {
            val cell = maxWidth / STRIP_CELLS
            LazyRow(state = state, flingBehavior = fling, modifier = Modifier.fillMaxSize()) {
                items(PAGES, key = { it }) { i ->
                    val date = dateOf(i)
                    DayCell(date, cell, date == selected, date == today, date == RowDrag.dropDay)
                }
            }
        }
        AnimatedVisibility(Ui.calendarOpen, enter = expandVertically(tween(200), Alignment.Top), exit = shrinkVertically(tween(180), Alignment.Top)) {
            StripCalendar(selected, today)
        }
    }
}

@Composable
private fun StripCalendar(selected: DateStr, today: DateStr) {
    val c = colors
    val ink = c.onAccent
    var shown by remember { mutableStateOf(Dates.makeDate(Dates.year(selected), Dates.month(selected), 1)) }
    val density = LocalDensity.current
    val cells = Dates.monthGrid(Dates.year(shown), Dates.month(shown), Prefs.weekStart)
    val month = Dates.month(shown)
    val rows = (0 until 6).map { cells.subList(it * 7, it * 7 + 7) }.filter { row -> row.any { Dates.month(it) == month } }
    LaunchedEffect(shown) { SeriesRepo.materialize(shown, Dates.addDays(shown, 41)) }
    Column(
        Modifier.fillMaxWidth().pointerInput(Unit) {
            var dragged = 0f
            detectHorizontalDragGestures(onDragStart = { dragged = 0f }, onDragEnd = {
                if (abs(dragged) > with(density) { 40.dp.toPx() }) shown = Dates.addMonths(shown, if (dragged < 0) 1 else -1)
            }) { change, amount ->
                change.consume()
                dragged += amount
            }
        }.padding(horizontal = Space.s).padding(top = Space.s, bottom = Space.l),
    ) {
        Txt(Dates.format(shown, "MMMM yyyy"), Type.secondaryStrong.copy(fontWeight = FontWeight.SemiBold), ink, Modifier.padding(start = Space.s, bottom = Space.l))
        Row {
            Dates.weekDays(cells[0]).forEach {
                Box(Modifier.weight(1f).height(28.dp), contentAlignment = Alignment.Center) {
                    Txt(Dates.format(it, "EEEEE"), Type.caption, ink.copy(alpha = 0.85f))
                }
            }
        }
        rows.forEach { row ->
            Row {
                row.forEach { date ->
                    Box(Modifier.weight(1f).height(46.dp), contentAlignment = Alignment.Center) {
                        if (Dates.month(date) == month) {
                            val isSelected = date == selected
                            Box(
                                Modifier.size(38.dp).background(if (isSelected) ink else Color.Transparent, markerShape).tap(label = Dates.format(date, "EEEE d MMMM")) {
                                    Ui.selectedDate = date
                                    Ui.calendarOpen = false
                                },
                                contentAlignment = Alignment.Center,
                            ) {
                                Txt(
                                    pad2(Dates.day(date)),
                                    Type.secondaryStrong.copy(fontWeight = FontWeight.SemiBold),
                                    if (isSelected) c.accent else ink,
                                    tabularNums = true,
                                    unscaled = true,
                                )
                                if (date == today && !isSelected) Box(Modifier.align(Alignment.BottomCenter).padding(bottom = 3.dp).size(4.dp).background(ink, markerShape))
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun DayCell(date: DateStr, width: Dp, isSelected: Boolean, isToday: Boolean, isDrop: Boolean) {
    val c = colors
    val ink = c.onAccent
    Box(Modifier.width(width).fillMaxHeight().tap(label = Dates.format(date, "EEEE d MMMM")) { Ui.selectedDate = date }, contentAlignment = Alignment.Center) {
        if (isSelected) Box(Modifier.size(54.dp).background(ink.copy(alpha = 0.18f), markerShape))
        if (isDrop) Box(Modifier.size(54.dp).border(2.dp, ink, markerShape))
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Txt(Dates.format(date, "dd/MM"), Type.micro.copy(fontSize = 10.sp, fontWeight = FontWeight.SemiBold), ink, unscaled = true, tabularNums = true)
            Txt(Dates.format(date, "EEE").uppercase(), Type.nav.copy(fontSize = 20.sp, lineHeight = 23.sp), ink, unscaled = true)
        }
        if (isToday && !isSelected) Box(Modifier.align(Alignment.BottomCenter).padding(bottom = 8.dp).size(4.dp).background(ink, markerShape))
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun TodayPill() {
    val c = colors
    val away = Ui.selectedDate != Ui.today && !Ui.calendarOpen && !WindowInsets.isImeVisible
    Box(Modifier.fillMaxSize().padding(bottom = Space.xl + 10.dp), contentAlignment = Alignment.BottomCenter) {
        AnimatedVisibility(away, enter = fadeIn(tween(110)), exit = fadeOut(tween(110))) {
            Box(
                Modifier.shadow(3.dp, RectangleShape).background(c.surface).border(1.dp, c.hairline)
                    .tap(pressedAlpha = 0.7f, label = "Jump to today") { Ui.selectedDate = Ui.today }
                    .padding(horizontal = Space.l, vertical = Space.s),
            ) {
                Txt("TODAY", Type.nav.copy(fontSize = 17.sp, lineHeight = 20.sp), c.accentText)
            }
        }
    }
}

@Composable
private fun StripToggle() {
    val c = colors
    val open by androidx.compose.animation.core.animateFloatAsState(
        if (Ui.stripOpen) 1f else 0f,
        androidx.compose.animation.core.spring(dampingRatio = 0.6f, stiffness = 500f),
        label = "strip",
    )
    val ink = lerp(c.ink, c.accentText, open)
    Box(
        Modifier.offset(x = (-14).dp).size(HIT_TARGET).tap(pressedScale = 0.85f, haptic = true, label = if (Ui.stripOpen) "Hide the week strip" else "Show the week strip") {
            Ui.stripOpen = !Ui.stripOpen
            if (!Ui.stripOpen) Ui.calendarOpen = false
        },
        contentAlignment = Alignment.Center,
    ) {
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Icon(Ic.Strip, ink, 22.dp, stroke = 1.8f)
            Icon(Ic.ChevronDown, ink, 12.dp, stroke = 2.6f, modifier = Modifier.offset(y = (-4).dp).graphicsLayer { rotationZ = 180f * open })
        }
    }
}

@Composable
private fun ClearedBanner() {
    val c = colors
    val view = androidx.compose.ui.platform.LocalView.current
    val cleared = Ui.cleared
    val seen = remember { mutableIntStateOf(cleared) }
    val enter = remember { Animatable(0f) }
    val leave = remember { Animatable(0f) }
    LaunchedEffect(cleared) {
        if (cleared == seen.intValue) return@LaunchedEffect
        seen.intValue = cleared
        leave.snapTo(0f)
        enter.snapTo(0f)
        view.performHapticFeedback(android.view.HapticFeedbackConstants.LONG_PRESS)
        enter.animateTo(1f, tween(320, easing = androidx.compose.animation.core.FastOutSlowInEasing))
        delay(1400)
        leave.animateTo(1f, tween(300, easing = androidx.compose.animation.core.FastOutSlowInEasing))
        enter.snapTo(0f)
    }
    if (enter.value == 0f) return
    Row(
        Modifier.fillMaxSize().drawWithContent {
            clipRect(left = size.width * leave.value, right = size.width * enter.value) { this@drawWithContent.drawContent() }
        }.background(c.accent).padding(horizontal = GUTTER),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Txt("DAY CLEARED", Type.display, c.onAccent, Modifier.weight(1f).graphicsLayer { translationX = (1f - enter.value) * -24.dp.toPx() }, maxLines = 1)
        Txt("NOTHING LEFT", Type.label, c.onAccent.copy(alpha = 0.8f), maxLines = 1)
    }
}

private val markerShape: Shape get() = if (Prefs.stripShape == "square") RectangleShape else CircleShape
