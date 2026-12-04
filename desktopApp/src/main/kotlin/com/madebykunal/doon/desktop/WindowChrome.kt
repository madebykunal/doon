package com.madebykunal.doon.desktop

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.window.WindowDraggableArea
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.toComposeImageBitmap
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.onPointerEvent
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.FrameWindowScope
import com.madebykunal.doon.ui.theme.colors
import java.awt.Rectangle
import java.awt.Toolkit
import java.awt.event.WindowEvent

/** Height of the custom title band on Windows and Linux; macOS uses its own transparent title bar. */
val TITLE_BAR = if (isMac) 0.dp else 32.dp

val appIcon: ImageBitmap? by lazy {
    runCatching {
        Thread.currentThread().contextClassLoader.getResourceAsStream("doon-icon.png")!!.use {
            org.jetbrains.skia.Image.makeFromEncoded(it.readBytes()).toComposeImageBitmap()
        }
    }.getOrNull()
}

private var restoreBounds by mutableStateOf<Rectangle?>(null)

private fun FrameWindowScope.toggleMaximized() {
    val saved = restoreBounds
    if (saved != null) {
        window.bounds = saved
        restoreBounds = null
        return
    }
    val config = window.graphicsConfiguration
    val screen = config.bounds
    val insets = Toolkit.getDefaultToolkit().getScreenInsets(config)
    restoreBounds = window.bounds
    window.bounds = Rectangle(
        screen.x + insets.left,
        screen.y + insets.top,
        screen.width - insets.left - insets.right,
        screen.height - insets.top - insets.bottom,
    )
}

@OptIn(ExperimentalComposeUiApi::class)
@Composable
fun FrameWindowScope.TitleBar() {
    if (isMac) return
    Box(Modifier.fillMaxWidth().height(TITLE_BAR)) {
        WindowDraggableArea(
            Modifier.fillMaxSize().onPointerEvent(PointerEventType.Press) { event ->
                if ((event.nativeEvent as? java.awt.event.MouseEvent)?.clickCount == 2) toggleMaximized()
            },
        ) { Box(Modifier.fillMaxSize()) }
        Row(Modifier.align(Alignment.TopEnd)) {
            CaptionButton(Glyph.Minimize) { window.isMinimized = true }
            CaptionButton(if (restoreBounds != null) Glyph.Restore else Glyph.Maximize) { toggleMaximized() }
            CaptionButton(Glyph.Close, close = true) {
                window.dispatchEvent(WindowEvent(window, WindowEvent.WINDOW_CLOSING))
            }
        }
    }
}

private enum class Glyph { Minimize, Maximize, Restore, Close }

@Composable
private fun CaptionButton(glyph: Glyph, close: Boolean = false, onClick: () -> Unit) {
    val c = colors
    val source = remember { MutableInteractionSource() }
    val hovered by source.collectIsHoveredAsState()
    val back = when {
        !hovered -> Color.Transparent
        close -> Color(0xFFC42B1C)
        else -> c.ink.copy(alpha = 0.08f)
    }
    val ink = if (hovered && close) Color.White else c.ink
    Box(
        Modifier.width(46.dp).height(TITLE_BAR).background(back).hoverable(source)
            .clickable(source, indication = null, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Canvas(Modifier.size(10.dp)) {
            val w = size.width
            val stroke = 1.dp.toPx()
            when (glyph) {
                Glyph.Minimize -> drawLine(ink, Offset(0f, w / 2), Offset(w, w / 2), stroke)
                Glyph.Maximize -> drawRect(ink, style = Stroke(stroke))
                Glyph.Restore -> {
                    val o = 2.dp.toPx()
                    drawRect(ink, Offset(0f, o), Size(w - o, w - o), style = Stroke(stroke))
                    drawLine(ink, Offset(o, 0f), Offset(w, 0f), stroke)
                    drawLine(ink, Offset(w, 0f), Offset(w, w - o), stroke)
                }
                Glyph.Close -> {
                    drawLine(ink, Offset(0f, 0f), Offset(w, w), stroke)
                    drawLine(ink, Offset(w, 0f), Offset(0f, w), stroke)
                }
            }
        }
    }
}
