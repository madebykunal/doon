package com.madebykunal.doon.desktop

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

object Prefs {
    @set:JvmName("assign_themeMode")
    var themeMode by mutableStateOf(Settings.get("themeMode", "system"))
        private set
    @set:JvmName("assign_accent")
    var accent by mutableStateOf(Settings.get("accent", "lagoon"))
        private set
    @set:JvmName("assign_customColor")
    var customColor by mutableStateOf(Settings.get("customColor", "#3B5BDB"))
        private set
    @set:JvmName("assign_font")
    var font by mutableStateOf(Settings.get("font", "condensed"))
        private set
    @set:JvmName("assign_sinkCompleted")
    var sinkCompleted by mutableStateOf(Settings.get("sinkCompleted", "false") == "true")
        private set

    fun setThemeMode(v: String) { themeMode = v; Settings.put("themeMode", v) }
    fun setAccent(v: String) { accent = v; Settings.put("accent", v) }
    fun setFont(v: String) { font = v; Settings.put("font", v) }
    fun setSinkCompleted(v: Boolean) { sinkCompleted = v; Settings.put("sinkCompleted", v.toString()) }
}
