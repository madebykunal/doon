package com.madebykunal.doon.notify

import com.madebykunal.doon.data.Countdown
import com.madebykunal.doon.data.CountdownRepo
import com.madebykunal.doon.data.Db
import com.madebykunal.doon.data.TodoRepo
import com.madebykunal.doon.lib.CountdownMath
import com.madebykunal.doon.lib.DateStr
import com.madebykunal.doon.lib.Dates
import com.madebykunal.doon.lib.Markdown
import com.madebykunal.doon.lib.parseTime
import java.util.Timer
import java.util.TimerTask

data class PlannedAlert(val offset: Int, val at: Long)

object Reminders {
    private const val DEFAULT_ALERT_HOUR = 9
    private var timer: Timer? = null
    private var fired = HashSet<String>()

    fun syncTodo(id: String, ask: Boolean = false) = reschedule()
    fun cancelTodo(id: String) = reschedule()
    fun syncCountdown(id: String, ask: Boolean = false) = reschedule()

    fun setTodoReminder(id: String, remindAt: Long?, ask: Boolean = false) {
        TodoRepo.update(id, "remind_at" to remindAt)
        reschedule()
    }

    fun planCountdownAlerts(item: Countdown, today: DateStr, now: Long): List<PlannedAlert> {
        if (item.kind == "since" || item.archivedAt != null || item.deletedAt != null) return emptyList()
        val target = CountdownMath.nextOccurrence(item.dates, today)
        return item.notify.map { offset ->
            val (h, m) = parseTime(if (offset == 0) item.targetTime else null, DEFAULT_ALERT_HOUR)
            PlannedAlert(offset, Dates.toMillis(Dates.addDays(target, -offset), h, m))
        }.filter { it.at > now }.sortedBy { it.at }
    }

    private class Due(val key: String, val at: Long, val title: String, val body: String)

    private fun upcoming(now: Long): List<Due> {
        val todos = Db.query(
            "SELECT id, text, remind_at FROM todos WHERE remind_at > ? AND completed_at IS NULL AND deleted_at IS NULL ORDER BY remind_at LIMIT 20",
            listOf(now),
        ) { Due("todo:" + it.getString(0), it.getLong(2), "Reminder", Markdown.plainText(it.getString(1))) }
        val today = Dates.today()
        val countdowns = CountdownRepo.all().flatMap { item ->
            planCountdownAlerts(item, today, now).map { alert ->
                val body = when (alert.offset) {
                    0 -> "It’s today"
                    1 -> "Tomorrow"
                    else -> "In ${alert.offset} days"
                }
                Due("countdown:${item.id}:${alert.offset}:${alert.at}", alert.at, item.title, body)
            }
        }
        return (todos + countdowns).sortedBy { it.at }
    }

    fun reschedule() {
        timer?.cancel()
        val now = System.currentTimeMillis()
        val next = runCatching { upcoming(now) }.getOrDefault(emptyList()).firstOrNull { it.key !in fired } ?: return
        timer = Timer("doon-reminders", true).apply {
            schedule(object : TimerTask() {
                override fun run() {
                    val due = runCatching { upcoming(now - 1) }.getOrDefault(emptyList())
                        .filter { it.at <= System.currentTimeMillis() + 500 && it.key !in fired }
                    due.forEach {
                        fired.add(it.key)
                        notify(it.title, it.body)
                    }
                    reschedule()
                }
            }, maxOf(0L, next.at - now))
        }
    }

    private fun notify(title: String, body: String) {
        val os = System.getProperty("os.name").lowercase()
        runCatching {
            if (os.contains("mac")) {
                val script = "display notification \"${escape(body)}\" with title \"${escape(title)}\" sound name \"Glass\""
                ProcessBuilder("osascript", "-e", script).start()
            } else {
                trayIcon()?.displayMessage(title, body, java.awt.TrayIcon.MessageType.NONE)
            }
        }
    }

    private var tray: java.awt.TrayIcon? = null

    private fun trayIcon(): java.awt.TrayIcon? {
        tray?.let { return it }
        if (!java.awt.SystemTray.isSupported()) return null
        val image = Thread.currentThread().contextClassLoader.getResourceAsStream("doon-icon.png")
            ?.use { javax.imageio.ImageIO.read(it) }
            ?: java.awt.image.BufferedImage(16, 16, java.awt.image.BufferedImage.TYPE_INT_ARGB)
        return java.awt.TrayIcon(image, "Doon").also {
            it.isImageAutoSize = true
            java.awt.SystemTray.getSystemTray().add(it)
            tray = it
        }
    }

    private fun escape(text: String) = text.replace("\\", "\\\\").replace("\"", "\\\"")
}
