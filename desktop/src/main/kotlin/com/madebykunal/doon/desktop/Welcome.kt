package com.madebykunal.doon.desktop

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.madebykunal.doon.state.Nav
import com.madebykunal.doon.state.Prefs
import com.madebykunal.doon.state.SheetRoute
import com.madebykunal.doon.ui.components.Txt
import com.madebykunal.doon.ui.components.blockTaps
import com.madebykunal.doon.ui.components.tap
import com.madebykunal.doon.ui.theme.Space
import com.madebykunal.doon.ui.theme.Type
import com.madebykunal.doon.ui.theme.colors
import kotlinx.coroutines.launch

@Composable
fun Welcome() {
    val c = colors
    val scope = rememberCoroutineScope()
    val parts = remember { List(3) { Animatable(0f) } }
    val leave = remember { Animatable(0f) }
    LaunchedEffect(Unit) {
        parts.forEachIndexed { i, a -> launch { a.animateTo(1f, tween(520, delayMillis = 110 * i, easing = FastOutSlowInEasing)) } }
    }
    fun Modifier.rise(i: Int) = graphicsLayer {
        alpha = parts[i].value
        translationY = (1f - parts[i].value) * 28.dp.toPx()
    }
    Box(
        Modifier.fillMaxSize().graphicsLayer { alpha = 1f - leave.value }.background(c.accentDeep).blockTaps().padding(64.dp),
        contentAlignment = Alignment.Center,
    ) {
        Column(Modifier.widthIn(max = 420.dp).fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(Space.s)) {
            Txt("DOON", Type.display.copy(fontSize = 96.sp, lineHeight = 98.sp), c.onAccentDeep, Modifier.rise(0), unscaled = true)
            Txt("Make every day count.", Type.body.copy(fontSize = 22.sp, lineHeight = 28.sp), c.onAccentDeep.copy(alpha = 0.85f), Modifier.rise(1))
            Column(Modifier.fillMaxWidth().padding(top = 48.dp).rise(2), verticalArrangement = Arrangement.spacedBy(Space.s)) {
                Box(
                    Modifier.fillMaxWidth().heightIn(min = 56.dp).background(Color.White)
                        .tap(pressedScale = 0.96f, label = "Begin") {
                            scope.launch {
                                leave.animateTo(1f, tween(320, easing = FastOutSlowInEasing))
                                Prefs.setOnboarded(true)
                            }
                        },
                    contentAlignment = Alignment.Center,
                ) {
                    Txt("BEGIN", Type.nav.copy(fontSize = 22.sp, lineHeight = 26.sp), c.accentDeep, unscaled = true)
                }
                Box(
                    Modifier.fillMaxWidth().heightIn(min = 52.dp).border(1.5.dp, Color.White.copy(alpha = 0.7f))
                        .tap(pressedScale = 0.96f, label = "Log in") { Nav.openSheet(SheetRoute.Account(fromOnboarding = true)) },
                    contentAlignment = Alignment.Center,
                ) {
                    Txt("LOG IN", Type.nav.copy(fontSize = 20.sp, lineHeight = 24.sp), Color.White, unscaled = true)
                }
            }
        }
    }
}
