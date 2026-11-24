package com.madebykunal.doon.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import android.os.Build
import android.util.TypedValue
import android.content.Intent
import android.text.SpannableString
import android.text.Spanned
import android.text.style.StrikethroughSpan
import android.view.View
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import com.madebykunal.doon.DoonApp
import com.madebykunal.doon.R
import com.madebykunal.doon.data.CountdownRepo
import com.madebykunal.doon.data.Habit
import com.madebykunal.doon.data.HabitRepo
import com.madebykunal.doon.data.Home
import com.madebykunal.doon.data.Todo
import com.madebykunal.doon.data.TodoRepo
import com.madebykunal.doon.lib.CountdownMath
import com.madebykunal.doon.lib.Dates
import com.madebykunal.doon.lib.DayLog
import com.madebykunal.doon.lib.HabitMath
import com.madebykunal.doon.lib.Markdown
import com.madebykunal.doon.state.Prefs

class WidgetListService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory = when (intent.getStringExtra("kind")) {
        "soon" -> SoonFactory(applicationContext, card = true, widgetId = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, 0))
        "soonList" -> SoonFactory(applicationContext, card = false)
        "habits" -> HabitFactory(applicationContext)
        else -> TodoFactory(applicationContext)
    }
}

private const val MAX_COUNTDOWNS = 12

private abstract class Factory(val context: Context) : RemoteViewsService.RemoteViewsFactory {
    protected var look = Look.current()
    override fun onCreate() = Unit
    override fun onDestroy() = Unit
    override fun getLoadingView(): RemoteViews? = null
    override fun getViewTypeCount() = 1
    override fun hasStableIds() = true
    abstract fun load()
    override fun onDataSetChanged() {
        if (!DoonApp.ready) return
        look = Look.current()
        runCatching { load() }
    }
}

private class SoonRow(val id: String, val title: String, val date: String, val value: String, val unit: String, val numeric: Boolean)

private class SoonFactory(context: Context, private val card: Boolean, private val widgetId: Int = 0) : Factory(context) {
    private var rows = emptyList<SoonRow>()
    private var cardHeight = 0

    override fun load() {
        if (card) cardHeight = Widgets.heightOf(context, AppWidgetManager.getInstance(context), widgetId)
        val today = Dates.today()
        val live = CountdownRepo.all().filter { it.showInWidget && it.archivedAt == null && !CountdownMath.isPast(it.dates, today) }
        rows = CountdownMath.sort(live, today) { it.dates }.take(MAX_COUNTDOWNS).map { item ->
            val display = CountdownMath.display(item.dates, today)
            val value = if (display.numeric) display.value.padStart(2, '0') else display.value.removeSuffix(" 🎉").uppercase()
            SoonRow(item.id, item.title, CountdownMath.dateLine(item.dates, today), value, display.unit, display.numeric)
        }
    }

    override fun getCount() = rows.size
    override fun getItemId(position: Int) = rows.getOrNull(position)?.id?.hashCode()?.toLong() ?: position.toLong()

    override fun getViewAt(position: Int): RemoteViews {
        val row = rows.getOrNull(position) ?: return RemoteViews(context.packageName, if (card) R.layout.widget_soon_card else R.layout.widget_soon_row)
        val v = RemoteViews(context.packageName, if (card) R.layout.widget_soon_card else R.layout.widget_soon_row)
        v.setTextViewText(R.id.title, row.title)
        v.ink(context, R.id.title, look.ink)
        v.setTextViewText(R.id.date, row.date)
        v.ink(context, R.id.date, look.muted)
        val size = if (card) (if (row.numeric) 96f else 40f) else (if (row.numeric) 30f else 16f)
        v.art(context, R.id.value, WidgetArt.text(context, row.value, size), look.accent)
        if (card) {
            if (cardHeight > 0 && Build.VERSION.SDK_INT >= 31) v.setViewLayoutHeight(R.id.card, cardHeight.toFloat(), TypedValue.COMPLEX_UNIT_DIP)
            v.paint(context, R.id.bg, look.card)
            v.setTextViewText(R.id.unit, row.unit)
            v.ink(context, R.id.unit, look.muted)
            v.setViewVisibility(R.id.unit, if (row.unit.isEmpty()) View.GONE else View.VISIBLE)
            v.setOnClickFillInIntent(R.id.card, Intent().putExtra("open", "countdown:${row.id}"))
        } else {
            v.setOnClickFillInIntent(R.id.row, Intent().putExtra("open", "countdown:${row.id}"))
        }
        return v
    }
}

private class TodoFactory(context: Context) : Factory(context) {
    private var rows = emptyList<Todo>()

    override fun load() {
        val today = Dates.today()
        val keep = Prefs.widgetKeepDone
        rows = TodoRepo.items(Home.Day(today)).filter { !it.isHeading && (!it.completed || keep || Widgets.recentlyDone.containsKey(it.id)) }
    }

    override fun getCount() = rows.size
    override fun getItemId(position: Int) = rows.getOrNull(position)?.id?.hashCode()?.toLong() ?: position.toLong()

    override fun getViewAt(position: Int): RemoteViews {
        val v = RemoteViews(context.packageName, R.layout.widget_todo_row)
        val todo = rows.getOrNull(position) ?: return v
        val text = Markdown.plainText(todo.text)
        if (todo.completed) {
            val struck = SpannableString(text).apply { setSpan(StrikethroughSpan(), 0, length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE) }
            v.setTextViewText(R.id.text, struck)
            v.ink(context, R.id.text, look.muted)
            v.art(context, R.id.box, WidgetArt.box(context, 20f, filled = true), look.accent)
            v.art(context, R.id.check, WidgetArt.check(context, 20f), look.onAccent)
            v.setViewVisibility(R.id.check, View.VISIBLE)
        } else {
            v.setTextViewText(R.id.text, text)
            v.ink(context, R.id.text, look.ink)
            v.art(context, R.id.box, WidgetArt.box(context, 20f, filled = false), look.muted)
            v.setViewVisibility(R.id.check, View.GONE)
        }
        v.paint(context, R.id.line, look.line)
        v.setViewVisibility(R.id.line, if (position == rows.lastIndex) View.INVISIBLE else View.VISIBLE)
        v.setOnClickFillInIntent(R.id.row, Intent().putExtra("act", "tick").putExtra("id", todo.id))
        return v
    }
}

private class HabitRow(val habit: Habit, val logs: List<DayLog>)

private class HabitFactory(context: Context) : Factory(context) {
    private var rows = emptyList<HabitRow>()
    private var today = Dates.today()

    override fun load() {
        today = Dates.today()
        val all = HabitRepo.all().filter { it.archivedAt == null }
        val build = all.filter { it.kind == "build" && HabitMath.isScheduled(it.days, today) }.map { HabitRow(it, HabitRepo.logs(it.id)) }
        val (done, due) = build.partition { HabitMath.countOn(it.logs, today) >= it.habit.target }
        val quit = all.filter { it.kind == "quit" }.map { HabitRow(it, HabitRepo.logs(it.id)) }
        rows = due + done + quit
    }

    override fun getCount() = rows.size
    override fun getItemId(position: Int) = rows.getOrNull(position)?.habit?.id?.hashCode()?.toLong() ?: position.toLong()

    override fun getViewAt(position: Int): RemoteViews {
        val v = RemoteViews(context.packageName, R.layout.widget_habit_row)
        val row = rows.getOrNull(position) ?: return v
        val h = row.habit
        val s = h.schedule
        val streak = HabitMath.currentStreak(s, row.logs, today)
        v.setTextViewText(R.id.title, h.title)
        v.ink(context, R.id.title, look.ink)
        val sub = h.cue?.takeIf { it.isNotBlank() }
            ?: if (streak > 0 && h.kind == "build") "$streak in a row" else HabitMath.scheduleLine(s, Prefs.weekStart)
        v.setTextViewText(R.id.sub, sub)
        v.ink(context, R.id.sub, look.muted)
        v.paint(context, R.id.line, look.line)
        v.setViewVisibility(R.id.line, if (position == rows.lastIndex) View.INVISIBLE else View.VISIBLE)
        if (h.kind == "quit") {
            v.setViewVisibility(R.id.block, View.GONE)
            v.setViewVisibility(R.id.free, View.VISIBLE)
            v.art(context, R.id.days, WidgetArt.text(context, streak.toString().padStart(2, '0'), 32f), look.accent)
            return v
        }
        v.setViewVisibility(R.id.block, View.VISIBLE)
        v.setViewVisibility(R.id.free, View.GONE)
        val count = HabitMath.countOn(row.logs, today)
        val done = count >= h.target
        val label = when {
            done -> "DONE"
            h.target > 1 -> "$count/${h.target}"
            else -> "DO IT"
        }
        v.art(context, R.id.block_bg, WidgetArt.box(context, 72f, filled = done, heightDp = 38f), if (done) look.accent else look.line)
        v.art(context, R.id.block_text, WidgetArt.text(context, label, 22f, 0.03f), if (done) look.onAccent else look.ink)
        v.setOnClickFillInIntent(R.id.row, Intent().putExtra("act", "habit").putExtra("id", h.id))
        return v
    }
}
