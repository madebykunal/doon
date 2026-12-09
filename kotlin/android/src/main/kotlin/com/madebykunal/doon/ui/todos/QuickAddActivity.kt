package com.madebykunal.doon.ui.todos

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import com.madebykunal.doon.DoonApp
import com.madebykunal.doon.data.Home
import com.madebykunal.doon.data.Where
import com.madebykunal.doon.lib.Dates
import com.madebykunal.doon.state.Editor
import com.madebykunal.doon.ui.theme.DoonTheme
import kotlinx.coroutines.delay

class QuickAddActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        if (!DoonApp.ready) {
            finish()
            return
        }
        if (savedInstanceState == null) Editor.openComposer(Home.Day(Dates.today()), Where.Bottom)
        setContent {
            DoonTheme {
                var shown by remember { mutableStateOf(false) }
                val open = Editor.composer
                LaunchedEffect(open) {
                    if (open != null) shown = true
                    else if (shown) {
                        delay(180)
                        finish()
                    }
                }
                BackHandler { Editor.closeComposer(true) }
                Box(Modifier.fillMaxSize()) { QuickAdd() }
            }
        }
    }

    override fun onStop() {
        super.onStop()
        if (!isChangingConfigurations && !isFinishing) {
            Editor.commitAll()
            finish()
        }
    }

    override fun finish() {
        super.finish()
        @Suppress("DEPRECATION")
        overridePendingTransition(0, 0)
    }
}
