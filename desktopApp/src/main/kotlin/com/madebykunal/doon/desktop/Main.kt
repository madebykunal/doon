package com.madebykunal.doon.desktop

import android.content.Context
import androidx.compose.animation.AnimatedContent
import kotlinx.coroutines.launch
import androidx.compose.ui.graphics.toArgb
import androidx.compose.foundation.border
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.withFrameNanos
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.runtime.setValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEvent
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isMetaPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.Configuration
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Window
import androidx.compose.ui.window.application
import androidx.compose.ui.window.rememberWindowState
import com.madebykunal.doon.data.CountdownRepo
import com.madebykunal.doon.data.Db
import com.madebykunal.doon.data.HabitRepo
import com.madebykunal.doon.data.Home
import com.madebykunal.doon.data.ListRepo
import com.madebykunal.doon.data.Live
import com.madebykunal.doon.data.T
import com.madebykunal.doon.data.TodoRepo
import com.madebykunal.doon.data.Where
import com.madebykunal.doon.lib.Dates
import com.madebykunal.doon.notify.Reminders
import com.madebykunal.doon.state.Account
import com.madebykunal.doon.state.DialogAction
import java.awt.EventQueue
import java.util.concurrent.Executor
import kotlinx.coroutines.asCoroutineDispatcher
import com.madebykunal.doon.state.Dialogs
import com.madebykunal.doon.state.Editor
import com.madebykunal.doon.state.Nav
import com.madebykunal.doon.state.Prefs
import com.madebykunal.doon.state.Route
import com.madebykunal.doon.state.SheetRoute
import com.madebykunal.doon.state.Snack
import com.madebykunal.doon.state.Ui
import com.madebykunal.doon.ui.components.DialogHost
import com.madebykunal.doon.ui.components.EmptyState
import com.madebykunal.doon.ui.components.SheetHost
import com.madebykunal.doon.ui.components.SnackbarHost
import com.madebykunal.doon.ui.components.Txt
import com.madebykunal.doon.ui.components.tap
import com.madebykunal.doon.ui.countdowns.CountdownDetailScreen
import com.madebykunal.doon.ui.countdowns.CountdownsScreen
import com.madebykunal.doon.ui.habits.HabitDetailScreen
import com.madebykunal.doon.ui.habits.HabitsScreen
import com.madebykunal.doon.ui.lists.ListDetailScreen
import com.madebykunal.doon.ui.lists.ListsScreen
import com.madebykunal.doon.ui.sheets.SheetContent
import com.madebykunal.doon.ui.theme.DoonTheme
import com.madebykunal.doon.ui.theme.Space
import com.madebykunal.doon.ui.theme.Type
import com.madebykunal.doon.ui.theme.colors
import com.madebykunal.doon.ui.today.TodayScreen
import com.madebykunal.doon.ui.today.WeekStripBar
import com.madebykunal.doon.ui.todos.DragGhost
import com.madebykunal.doon.ui.todos.QuickAdd
import kotlinx.coroutines.delay
import java.awt.Dimension
import kotlin.math.roundToInt

val isMac = System.getProperty("os.name").lowercase().contains("mac")
val DESKTOP_VERSION: String = System.getProperty("doon.version") ?: "dev"
private val TABS = listOf("Today", "Lists", "Soon", "Habits")
private var stripHeight by mutableStateOf(0.dp)

private fun bottomStrip() = !Prefs.weekStripTop && !Prefs.weekStripHidden

fun pressPlus() {
    when (val route = Nav.stacks[Nav.tab].lastOrNull()) {
        is Route.ListDetail -> Editor.openComposer(Home.InList(route.id), Where.Bottom)
        else -> when (Nav.tab) {
            0 -> Editor.openComposer(Home.Day(Ui.selectedDate), Where.Bottom)
            1 -> Dialogs.show(
                "Create",
                actions = listOf(
                    DialogAction("New list", "primary") { Nav.openSheet(SheetRoute.ListEditor(mode = "list")) },
                    DialogAction("New folder") { Nav.openSheet(SheetRoute.ListEditor(mode = "group")) },
                    DialogAction("Cancel", "cancel"),
                ),
            )
            2 -> Nav.openSheet(SheetRoute.CountdownEditor())
            else -> Nav.openSheet(SheetRoute.HabitEditor())
        }
    }
}

private fun openSettings() {
    if (Nav.overlay.isEmpty()) Nav.push(Route.Settings)
}

private fun shortcut(event: KeyEvent): Boolean {
    if (event.type != KeyEventType.KeyDown) return false
    val command = if (isMac) event.isMetaPressed else event.isCtrlPressed
    if (!command) {
        if (event.key == Key.Escape && Nav.canGoBack()) {
            Nav.back()
            return true
        }
        return false
    }
    when (event.key) {
        Key.N -> pressPlus()
        Key.T -> {
            Nav.open(0)
            Ui.selectedDate = Ui.today
        }
        Key.One -> Nav.open(0)
        Key.Two -> Nav.open(1)
        Key.Three -> Nav.open(2)
        Key.Four -> Nav.open(3)
        Key.Comma -> openSettings()
        Key.LeftBracket -> if (Nav.tab == 0) Ui.selectedDate = Dates.addDays(Ui.selectedDate, -1) else return false
        Key.RightBracket -> if (Nav.tab == 0) Ui.selectedDate = Dates.addDays(Ui.selectedDate, 1) else return false
        else -> return false
    }
    return true
}

private fun eraseDeleted() {
    val before = System.currentTimeMillis() - Snack.UNDO_WINDOW_MS * 2
    runCatching {
        TodoRepo.eraseDeletedText(before)
        HabitRepo.eraseDeleted(before)
    }
}

private fun dayChanged() {
    Ui.refreshToday()
    if (Prefs.rollover) TodoRepo.rollover(Dates.today())
    Reminders.reschedule()
}

fun main() {
    if (isMac) System.setProperty("apple.awt.application.appearance", "system")
    Prefs.load(Context())
    Ui.settingsInHeader = false
    Db.open()
    runCatching { ListRepo.seedDefaults() }
    if (Prefs.rollover) TodoRepo.rollover(Dates.today())
    Account.init(Context(), Executor { EventQueue.invokeLater(it) }.asCoroutineDispatcher())
    if (System.getenv("DOON_TRAIN") == null) Account.setForeground(true)
    application {
        val state = rememberWindowState(width = 1180.dp, height = 800.dp)
        Window(
            onCloseRequest = {
                Editor.commitAll()
                eraseDeleted()
                Account.flushThen(::exitApplication)
            },
            state = state,
            title = "Doon",
            icon = if (isMac) null else appIcon?.let { androidx.compose.ui.graphics.painter.BitmapPainter(it) },
            undecorated = !isMac,
            onPreviewKeyEvent = ::shortcut,
        ) {
            LaunchedEffect(Unit) {
                window.minimumSize = Dimension(940, 620)
                window.addWindowFocusListener(object : java.awt.event.WindowAdapter() {
                    override fun windowGainedFocus(e: java.awt.event.WindowEvent?) = Account.requestSync(pull = true)
                })
                if (isMac) {
                    window.rootPane.putClientProperty("apple.awt.fullWindowContent", true)
                    window.rootPane.putClientProperty("apple.awt.transparentTitleBar", true)
                    window.rootPane.putClientProperty("apple.awt.windowTitleVisible", false)
                }
            }
            LaunchedEffect(Unit) {
                delay(400)
                eraseDeleted()
                Reminders.reschedule()
                Live.listen { tables -> if (T.TODOS in tables || T.COUNTDOWNS in tables) Reminders.reschedule() }
                if (System.getenv("DOON_TRAIN") != null) {
                    Nav.open(1); delay(500); Nav.open(2); delay(500); Nav.open(3); delay(500); Nav.open(0)
                    Nav.push(Route.Settings); delay(500); Nav.overlay.clear(); delay(800)
                    exitApplication()
                }
            }
            LaunchedEffect(Unit) {
                while (true) {
                    delay(Dates.msUntilNextMidnight() + 50)
                    dayChanged()
                }
            }
            DoonTheme {
                val bg = colors.bg
                SideEffect {
                    val awt = java.awt.Color(bg.toArgb(), true)
                    window.background = awt
                    window.contentPane.background = awt
                    window.rootPane.background = awt
                }
                BoxWithConstraints(Modifier.fillMaxSize()) {
                    val config = Configuration(maxWidth.value.roundToInt(), maxHeight.value.roundToInt())
                    CompositionLocalProvider(LocalConfiguration provides config) { Root() }
                }
            }
        }
    }
}

@Composable
private fun androidx.compose.ui.window.FrameWindowScope.Root() {
    val c = colors
    val shown = remember { Animatable(0f) }
    LaunchedEffect(Unit) {
        if (System.getenv("DOON_TIMING") != null) {
            withFrameNanos { }
            val start = ProcessHandle.current().info().startInstant().orElse(null)
            if (start != null) println("first frame ms=" + java.time.Duration.between(start, java.time.Instant.now()).toMillis())
        }
    }
    LaunchedEffect(Unit) { shown.animateTo(1f, tween(260, easing = FastOutSlowInEasing)) }
    Box(Modifier.fillMaxSize().background(c.bg).graphicsLayer { alpha = shown.value }) {
        Row(Modifier.fillMaxSize()) {
            Sidebar()
            Box(Modifier.weight(1f).fillMaxHeight().padding(top = TITLE_BAR)) {
                AnimatedContent(
                    targetState = Nav.overlay.isNotEmpty(),
                    transitionSpec = {
                        if (targetState) slideInVertically(tween(320, easing = FastOutSlowInEasing)) { -it / 6 } + fadeIn(tween(240)) togetherWith fadeOut(tween(160))
                        else fadeIn(tween(220)) togetherWith slideOutVertically(tween(260, easing = FastOutSlowInEasing)) { -it / 6 } + fadeOut(tween(200))
                    },
                    label = "settings",
                ) { settings -> if (settings) DesktopSettings() else Content() }
                val lift = if (Nav.overlay.isEmpty() && Nav.tab == 0 && bottomStrip()) stripHeight else 0.dp
                if (Nav.overlay.isEmpty() && Editor.composer == null) AddButton(Modifier.align(Alignment.BottomEnd).padding(bottom = lift))
                SnackbarHost(32.dp + lift)
                QuickAdd()
            }
        }
        DragGhost()
        if (!Prefs.onboarded) Welcome()
        Box(Modifier.fillMaxSize().padding(start = if (Prefs.onboarded) 232.dp else 0.dp)) {
            SheetHost { SheetContent(it) }
            DialogHost()
        }
        TitleBar()
        if (!isMac) Box(Modifier.fillMaxSize().border(1.dp, c.hairline))
    }
}

@Composable
private fun tabCounts(): List<Int> {
    val today = Ui.today
    val todos = Live.version(T.TODOS)
    val countdowns = Live.version(T.COUNTDOWNS)
    val habits = Live.version(T.HABITS)
    val logs = Live.version(T.HABIT_LOGS)
    val onToday = remember(todos, today) { TodoRepo.countOpenOn(today) }
    val inLists = remember(todos) { ListRepo.counts().values.sum() }
    val soon = remember(countdowns, today) { CountdownRepo.countUpcoming(today) }
    val due = remember(habits, logs, today) { HabitRepo.countDue(today) }
    return listOf(onToday, inLists, soon, due)
}

@Composable
private fun Sidebar() {
    val c = colors
    val counts = tabCounts()
    val settings = Nav.overlay.isNotEmpty()
    Column(
        Modifier.width(232.dp).fillMaxHeight().background(c.accentDeep)
            .padding(top = if (isMac) 56.dp else 32.dp, start = 28.dp, end = 20.dp, bottom = 24.dp),
    ) {
        Txt("DOON", Type.display.copy(fontSize = 38.sp, lineHeight = 42.sp), c.onAccentDeep)
        Box(Modifier.height(40.dp))
        TABS.forEachIndexed { index, label ->
            val selected = !settings && Nav.tab == index
            NavItem(label, selected, counts[index]) {
                Nav.overlay.clear()
                if (Nav.tab == index) Nav.stacks[index].clear()
                Nav.selectTab(index)
            }
        }
        Box(Modifier.weight(1f))
        NavItem("Settings", settings, 0) { if (settings) Nav.overlay.clear() else openSettings() }
    }
}

@Composable
private fun NavItem(label: String, selected: Boolean, count: Int, onClick: () -> Unit) {
    val c = colors
    val on by animateFloatAsState(if (selected) 1f else 0f, spring(dampingRatio = 0.6f, stiffness = 500f), label = "nav")
    Row(
        Modifier.fillMaxWidth().tap(pressedScale = 0.95f, label = label, onClick = onClick).padding(vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.width(14.dp * on).height(3.dp).background(c.onAccentDeep))
        Box(Modifier.width(10.dp * on))
        Txt(label.uppercase(), Type.nav.copy(fontSize = 24.sp, lineHeight = 28.sp), c.onAccentDeep.copy(alpha = 0.6f + 0.4f * on), maxLines = 1)
        if (count > 0) {
            Txt(if (count > 99) "99+" else count.toString(), Type.micro, c.onAccentDeep.copy(alpha = 0.6f + 0.4f * on), Modifier.padding(start = 3.dp, bottom = 14.dp), tabularNums = true)
        }
    }
}

@Composable
private fun Content() {
    val holder = rememberSaveableStateHolder()
    AnimatedContent(
        targetState = Nav.tab,
        transitionSpec = {
            val dir = if (targetState > initialState) 1 else -1
            (slideInVertically(tween(260, easing = FastOutSlowInEasing)) { it * dir / 14 } + fadeIn(tween(220))) togetherWith
                (slideOutVertically(tween(200)) { -it * dir / 14 } + fadeOut(tween(140)))
        },
        label = "section",
    ) { tab ->
        holder.SaveableStateProvider("tab$tab") {
            when (tab) {
                0 -> TodayPane()
                else -> TwoPane(tab)
            }
        }
    }
}

@Composable
private fun TodayPane() {
    Column(Modifier.fillMaxSize()) {
        Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
            Box(Modifier.widthIn(max = 860.dp).fillMaxHeight()) { TodayScreen() }
        }
        val density = LocalDensity.current
        if (bottomStrip()) Box(Modifier.onSizeChanged { stripHeight = with(density) { it.height.toDp() } }) { WeekStripBar() }
    }
}

@Composable
private fun TwoPane(tab: Int) {
    val c = colors
    val route = Nav.stacks[tab].lastOrNull()
    Row(Modifier.fillMaxSize()) {
        Box(Modifier.width(420.dp).fillMaxHeight().drawBehind {
            drawLine(c.hairline, Offset(size.width - 0.5f, 0f), Offset(size.width - 0.5f, size.height), 1f)
        }) {
            when (tab) {
                1 -> ListsScreen()
                2 -> CountdownsScreen()
                else -> HabitsScreen()
            }
        }
        Box(Modifier.weight(1f).fillMaxHeight(), contentAlignment = Alignment.TopCenter) {
            AnimatedContent(
                targetState = route,
                transitionSpec = {
                    when {
                        targetState != null && initialState == null -> (slideInHorizontally(tween(260, easing = FastOutSlowInEasing)) { it / 6 } + fadeIn(tween(220))) togetherWith fadeOut(tween(120))
                        targetState == null -> fadeIn(tween(180)) togetherWith (slideOutHorizontally(tween(220)) { it / 6 } + fadeOut(tween(160)))
                        else -> (slideInVertically(tween(240, easing = FastOutSlowInEasing)) { it / 20 } + fadeIn(tween(200))) togetherWith fadeOut(tween(120))
                    }
                },
                label = "detail",
            ) { r ->
                Box(Modifier.widthIn(max = 820.dp).fillMaxSize()) {
                    when (r) {
                        is Route.ListDetail -> ListDetailScreen(r.id)
                        is Route.CountdownDetail -> CountdownDetailScreen(r.id)
                        is Route.HabitDetail -> HabitDetailScreen(r.id)
                        else -> EmptyState(
                            when (tab) {
                                1 -> "Pick a list"
                                2 -> "Pick a countdown"
                                else -> "Pick a habit"
                            },
                            "It opens here.",
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun AddButton(modifier: Modifier) {
    val c = colors
    val shape = Prefs.plusShape
    val scope = rememberCoroutineScope()
    val spin = remember { Animatable(-90f) }
    val scale = remember { Animatable(0.6f) }
    LaunchedEffect(Nav.tab) {
        launch { scale.snapTo(0.6f); scale.animateTo(1f, spring(dampingRatio = 0.42f, stiffness = 420f)) }
        spin.snapTo(-90f)
        spin.animateTo(0f, spring(dampingRatio = 0.5f, stiffness = 260f))
    }
    Box(
        modifier.padding(28.dp).size(60.dp)
            .graphicsLayer { scaleX = scale.value; scaleY = scale.value }
            .then(
                when (shape) {
                    "square" -> Modifier.shadow(6.dp, RectangleShape).background(c.accent)
                    "block" -> Modifier.drawBehind { drawRect(c.accentDeep, Offset(6.dp.toPx(), 6.dp.toPx()), size) }.background(c.accent)
                    else -> Modifier.shadow(6.dp, CircleShape).background(c.accent, CircleShape)
                },
            )
            .tap(pressedScale = 0.88f, label = "Add") {
                scope.launch {
                    launch { scale.animateTo(0.82f, tween(70)); scale.animateTo(1f, spring(dampingRatio = 0.35f, stiffness = 500f)) }
                    spin.animateTo(Math.round(spin.targetValue / 90f) * 90f + 90f, spring(dampingRatio = 0.45f, stiffness = 320f))
                }
                pressPlus()
            },
        contentAlignment = Alignment.Center,
    ) {
        Canvas(Modifier.size(22.dp).graphicsLayer { rotationZ = spin.value }) {
            val w = 2.75.dp.toPx()
            val mid = size.width / 2
            drawLine(c.onAccent, Offset(0f, mid), Offset(size.width, mid), w)
            drawLine(c.onAccent, Offset(mid, 0f), Offset(mid, size.height), w)
        }
    }
}
