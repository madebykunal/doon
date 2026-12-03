package com.madebykunal.doon.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import com.madebykunal.doon.DoonApp
import com.madebykunal.doon.MainActivity
import com.madebykunal.doon.R
import com.madebykunal.doon.data.HabitRepo
import com.madebykunal.doon.data.SeriesRepo
import com.madebykunal.doon.data.TodoRepo
import com.madebykunal.doon.lib.ColorMath
import com.madebykunal.doon.lib.Dates
import com.madebykunal.doon.lib.HabitMath
import com.madebykunal.doon.notify.Reminders
import com.madebykunal.doon.state.Prefs
import com.madebykunal.doon.state.TodoActions
import com.madebykunal.doon.ui.theme.accentHex
import java.util.concurrent.ConcurrentHashMap

class Tone(val light: Int, val dark: Int)

class Look(
    val card: Tone,
    val ink: Tone,
    val muted: Tone,
    val line: Tone,
    val accent: Tone,
    val onAccent: Tone,
    val deep: Tone,
) {
    companion object {
        private const val CARD_LIGHT = "#FFFFFF"
        private const val CARD_DARK = "#1E1F23"
        private const val INK_LIGHT = "#17171A"
        private const val INK_DARK = "#F2F1EE"
        private const val MUTED_LIGHT = "#6E6C67"
        private const val MUTED_DARK = "#9A9894"

        private fun argb(hex: String) = ColorMath.toArgb(hex)

        fun current(): Look {
            val base = accentHex()
            val light = ColorMath.ensureContrast(base, CARD_LIGHT, 3.0)
            val dark = ColorMath.ensureContrast(base, CARD_DARK, 3.0)
            return Look(
                card = Tone(argb(CARD_LIGHT), argb(CARD_DARK)),
                ink = Tone(argb(INK_LIGHT), argb(INK_DARK)),
                muted = Tone(argb(MUTED_LIGHT), argb(MUTED_DARK)),
                line = Tone(argb(ColorMath.mix(CARD_LIGHT, INK_LIGHT, 0.1)), argb(ColorMath.mix(CARD_DARK, INK_DARK, 0.11))),
                accent = Tone(argb(light), argb(dark)),
                onAccent = Tone(argb(ColorMath.readableOn(light)), argb(ColorMath.readableOn(dark))),
                deep = Tone(argb(ColorMath.mix(light, "#000000", 0.3)), argb(ColorMath.mix(dark, "#000000", 0.3))),
            )
        }
    }
}

private fun night(context: Context) =
    (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES

fun RemoteViews.paint(context: Context, id: Int, tone: Tone) {
    if (Build.VERSION.SDK_INT >= 31) setColorInt(id, "setColorFilter", tone.light, tone.dark)
    else setInt(id, "setColorFilter", if (night(context)) tone.dark else tone.light)
}

fun RemoteViews.ink(context: Context, id: Int, tone: Tone) {
    if (Build.VERSION.SDK_INT >= 31) setColorInt(id, "setTextColor", tone.light, tone.dark)
    else setTextColor(id, if (night(context)) tone.dark else tone.light)
}

fun RemoteViews.art(context: Context, id: Int, bitmap: Bitmap, tone: Tone) {
    setImageViewBitmap(id, bitmap)
    paint(context, id, tone)
}

private val mutable = if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0

object Widgets {
    private val handler = Handler(Looper.getMainLooper())
    private val pending = Runnable { runCatching { updateAll(DoonApp.context) } }
    val recentlyDone = ConcurrentHashMap<String, Long>()
    const val FADE_MS = 900L

    fun requestSync() {
        handler.removeCallbacks(pending)
        handler.postDelayed(pending, 300)
    }

    private fun ids(context: Context, manager: AppWidgetManager, cls: Class<*>) = manager.getAppWidgetIds(ComponentName(context, cls))

    fun updateAll(context: Context) {
        if (!DoonApp.ready) return
        val manager = AppWidgetManager.getInstance(context)
        val soon = ids(context, manager, CountdownSingleWidget::class.java)
        val soonList = ids(context, manager, CountdownListWidget::class.java)
        val todos = ids(context, manager, TodayTodosWidget::class.java)
        val habits = ids(context, manager, HabitsWidget::class.java)
        val add = ids(context, manager, AddWidget::class.java)
        if (soon.isEmpty() && soonList.isEmpty() && todos.isEmpty() && habits.isEmpty() && add.isEmpty()) return
        val look = Look.current()
        val today = Dates.today()
        soon.forEach { manager.updateAppWidget(it, soonViews(context, manager, it, look)) }
        soonList.forEach { manager.updateAppWidget(it, soonListViews(context, it, look)) }
        if (todos.isNotEmpty()) {
            SeriesRepo.materialize(today, today)
            val open = TodoRepo.countOpenOn(today)
            todos.forEach { manager.updateAppWidget(it, todoViews(context, it, look, open)) }
        }
        if (habits.isNotEmpty()) {
            val all = HabitRepo.all().filter { it.archivedAt == null && it.kind == "build" && HabitMath.isScheduled(it.days, today) }
            val done = all.count { h -> HabitMath.countOn(HabitRepo.logs(h.id), today) >= h.target }
            habits.forEach { manager.updateAppWidget(it, habitViews(context, it, look, done, all.size)) }
        }
        add.forEach { manager.updateAppWidget(it, addViews(context, manager, it, look)) }
        refreshLists(context)
    }

    fun refreshLists(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        @Suppress("DEPRECATION")
        run {
            manager.notifyAppWidgetViewDataChanged(ids(context, manager, CountdownListWidget::class.java), R.id.list)
            manager.notifyAppWidgetViewDataChanged(ids(context, manager, TodayTodosWidget::class.java), R.id.list)
            manager.notifyAppWidgetViewDataChanged(ids(context, manager, HabitsWidget::class.java), R.id.list)
        }
    }

    private fun open(context: Context, target: String): PendingIntent = PendingIntent.getActivity(
        context, 0,
        Intent(context, MainActivity::class.java).setAction(Intent.ACTION_VIEW).setData(Uri.parse("doon-open://widget/$target"))
            .putExtra("open", target).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    fun quickAdd(context: Context): PendingIntent = PendingIntent.getActivity(
        context, 1,
        Intent(context, com.madebykunal.doon.ui.todos.QuickAddActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun openTemplate(context: Context, widgetId: Int): PendingIntent = PendingIntent.getActivity(
        context, widgetId,
        Intent(context, MainActivity::class.java).setAction(Intent.ACTION_VIEW).setData(Uri.parse("doon-open://template/$widgetId"))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        PendingIntent.FLAG_UPDATE_CURRENT or mutable,
    )

    private fun actionTemplate(context: Context, widgetId: Int): PendingIntent = PendingIntent.getBroadcast(
        context, widgetId,
        Intent(context, WidgetActionReceiver::class.java).setAction(WidgetActionReceiver.ACT).setData(Uri.parse("doon-act://template/$widgetId")),
        PendingIntent.FLAG_UPDATE_CURRENT or mutable,
    )

    @Suppress("DEPRECATION")
    private fun RemoteViews.adapter(context: Context, viewId: Int, kind: String, widgetId: Int) {
        setRemoteAdapter(
            viewId,
            Intent(context, WidgetListService::class.java).putExtra("kind", kind)
                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
                .setData(Uri.parse("doon-list://$kind/$widgetId")),
        )
    }

    private fun soonViews(context: Context, manager: AppWidgetManager, id: Int, look: Look): RemoteViews {
        val v = RemoteViews(context.packageName, R.layout.widget_soon)
        v.paint(context, R.id.bg, look.card)
        val width = widthOf(context, manager, id)
        val height = heightOf(context, manager, id)
        val side = if (width > 0 && height > 0) minOf(width, height) - 12 else 0
        if (side > 0 && Build.VERSION.SDK_INT >= 31) {
            v.setViewLayoutWidth(R.id.card, side.toFloat(), TypedValue.COMPLEX_UNIT_DIP)
            v.setViewLayoutHeight(R.id.card, side.toFloat(), TypedValue.COMPLEX_UNIT_DIP)
            v.setViewLayoutHeight(R.id.value, maxOf(36f, side * 0.34f), TypedValue.COMPLEX_UNIT_DIP)
        }
        val row = soonRows(1).firstOrNull()
        v.setViewVisibility(R.id.content, if (row != null) View.VISIBLE else View.GONE)
        v.setViewVisibility(R.id.empty, if (row == null) View.VISIBLE else View.GONE)
        v.setOnClickPendingIntent(R.id.root, open(context, if (row != null) "countdown:${row.id}" else "countdowns"))
        if (row == null) return v
        v.setTextViewText(R.id.title, row.title)
        v.ink(context, R.id.title, look.ink)
        v.setTextViewText(R.id.date, row.date)
        v.ink(context, R.id.date, look.muted)
        v.art(context, R.id.value, WidgetArt.text(context, row.value, if (row.numeric) 96f else 40f), look.accent)
        v.setTextViewText(R.id.unit, row.unit)
        v.ink(context, R.id.unit, look.muted)
        v.setViewVisibility(R.id.unit, if (row.unit.isEmpty()) View.GONE else View.VISIBLE)
        return v
    }

    private fun soonListViews(context: Context, id: Int, look: Look): RemoteViews {
        val v = RemoteViews(context.packageName, R.layout.widget_soon_list)
        v.paint(context, R.id.bg, look.card)
        v.adapter(context, R.id.list, "soonList", id)
        v.setEmptyView(R.id.list, R.id.empty)
        v.setTextViewText(R.id.empty, "Add a countdown in Doon")
        v.setPendingIntentTemplate(R.id.list, openTemplate(context, id))
        v.setOnClickPendingIntent(R.id.header, open(context, "countdowns"))
        v.setOnClickPendingIntent(R.id.empty, open(context, "countdowns"))
        return v
    }

    private fun todoViews(context: Context, id: Int, look: Look, open: Int): RemoteViews {
        val v = RemoteViews(context.packageName, R.layout.widget_todos)
        v.paint(context, R.id.bg, look.card)
        v.art(context, R.id.count, WidgetArt.text(context, open.toString().padStart(2, '0'), 40f), look.accent)
        v.art(context, R.id.label, WidgetArt.text(context, "TODAY", 24f, 0.03f), look.ink)
        v.paint(context, R.id.add_bg, look.accent)
        v.art(context, R.id.add_plus, WidgetArt.plus(context, 16f), look.onAccent)
        v.setOnClickPendingIntent(R.id.add, quickAdd(context))
        v.setOnClickPendingIntent(R.id.header, open(context, "today"))
        v.adapter(context, R.id.list, "todos", id)
        v.setEmptyView(R.id.list, R.id.empty)
        v.setTextViewText(R.id.empty, "Nothing left for today")
        v.setOnClickPendingIntent(R.id.empty, open(context, "today"))
        v.setPendingIntentTemplate(R.id.list, actionTemplate(context, id))
        return v
    }

    private fun habitViews(context: Context, id: Int, look: Look, done: Int, total: Int): RemoteViews {
        val v = RemoteViews(context.packageName, R.layout.widget_habits)
        v.paint(context, R.id.bg, look.card)
        v.art(context, R.id.count, WidgetArt.text(context, if (total > 0) "$done/$total" else "00", 40f), look.accent)
        v.art(context, R.id.label, WidgetArt.text(context, "HABITS TODAY", 24f, 0.03f), look.ink)
        v.art(context, R.id.seg_all, WidgetArt.segments(context, total, 0, total, 240f, 5f), look.line)
        v.art(context, R.id.seg_done, WidgetArt.segments(context, total, 0, done, 240f, 5f), look.accent)
        v.setOnClickPendingIntent(R.id.header, open(context, "habits"))
        v.adapter(context, R.id.list, "habits", id)
        v.setEmptyView(R.id.list, R.id.empty)
        v.setTextViewText(R.id.empty, "Add a habit in Doon")
        v.setOnClickPendingIntent(R.id.empty, open(context, "habits"))
        v.setPendingIntentTemplate(R.id.list, actionTemplate(context, id))
        return v
    }

    fun widthOf(context: Context, manager: AppWidgetManager, id: Int): Int {
        val o = manager.getAppWidgetOptions(id)
        val portrait = context.resources.configuration.orientation != Configuration.ORIENTATION_LANDSCAPE
        return o.getInt(if (portrait) AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH else AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, 0)
    }

    fun heightOf(context: Context, manager: AppWidgetManager, id: Int): Int {
        val o = manager.getAppWidgetOptions(id)
        val portrait = context.resources.configuration.orientation != Configuration.ORIENTATION_LANDSCAPE
        return o.getInt(if (portrait) AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT else AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
    }

    private const val ROUND_UNDER_DP = 140

    fun addViews(context: Context, manager: AppWidgetManager, id: Int, look: Look): RemoteViews {
        val shape = Prefs.plusShape
        val v = RemoteViews(context.packageName, if (shape == "block") R.layout.widget_add_block else R.layout.widget_add)
        val narrow = widthOf(context, manager, id) in 1 until ROUND_UNDER_DP
        if (narrow && Build.VERSION.SDK_INT >= 31) v.setViewLayoutWidth(R.id.bar, 52f, TypedValue.COMPLEX_UNIT_DIP)
        v.setImageViewResource(R.id.face, if (shape == "circle") R.drawable.widget_pill else R.drawable.widget_square)
        v.paint(context, R.id.face, look.accent)
        if (shape == "block") v.paint(context, R.id.shadow, look.deep)
        v.art(context, R.id.plus, WidgetArt.plus(context, 20f), look.onAccent)
        v.setOnClickPendingIntent(R.id.root, quickAdd(context))
        return v
    }
}

class WidgetActionReceiver : BroadcastReceiver() {
    companion object {
        const val ACT = "com.madebykunal.doon.WIDGET_ACT"
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (!DoonApp.ready) return
        when (intent.action) {
            ACT -> {
                val id = intent.getStringExtra("id") ?: return
                when (intent.getStringExtra("act")) {
                    "tick" -> tick(context, id)
                    "habit" -> {
                        val habit = HabitRepo.get(id) ?: return
                        val today = Dates.today()
                        val count = HabitMath.countOn(HabitRepo.logs(id), today)
                        HabitRepo.setCount(id, today, HabitMath.nextCount(habit.schedule, count))
                        Widgets.updateAll(context)
                    }
                }
            }
        }
    }

    private fun tick(context: Context, id: String) {
        val todo = TodoRepo.get(id) ?: return
        if (todo.completed) {
            if (!Prefs.widgetKeepDone) return
            TodoRepo.setCompleted(listOf(id), null)
            Reminders.syncTodo(id)
            Widgets.updateAll(context)
            return
        }
        if (!Prefs.widgetKeepDone) Widgets.recentlyDone[id] = System.currentTimeMillis()
        TodoActions.completeFromWidget(id)
        Widgets.updateAll(context)
        if (Prefs.widgetKeepDone) return
        val result = goAsync()
        Handler(Looper.getMainLooper()).postDelayed({
            Widgets.recentlyDone.remove(id)
            runCatching { Widgets.updateAll(context) }
            result.finish()
        }, Widgets.FADE_MS)
    }
}

open class DoonWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        Widgets.updateAll(context)
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) {
        Widgets.updateAll(context)
    }
}

class CountdownSingleWidget : DoonWidget()
class CountdownListWidget : DoonWidget()
class TodayTodosWidget : DoonWidget()
class HabitsWidget : DoonWidget()
class AddWidget : DoonWidget()
