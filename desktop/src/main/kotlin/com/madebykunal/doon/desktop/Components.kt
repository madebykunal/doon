package com.madebykunal.doon.desktop

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathMeasure
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.input.pointer.PointerIcon
import androidx.compose.ui.input.pointer.pointerHoverIcon
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch

@Composable
fun Txt(
    text: String,
    style: TextStyle = Type.body,
    color: Color = colors.ink,
    modifier: Modifier = Modifier,
    maxLines: Int = Int.MAX_VALUE,
    align: TextAlign? = null,
    tabularNums: Boolean = false,
) {
    var s = fitHeading(style).copy(color = color, textAlign = align ?: TextAlign.Unspecified)
    if (tabularNums) s = s.copy(fontFeatureSettings = "tnum")
    BasicText(text, modifier, s, maxLines = maxLines, overflow = TextOverflow.Ellipsis)
}

fun Modifier.tap(
    enabled: Boolean = true,
    pressedScale: Float? = null,
    hoverColor: Color? = null,
    role: Role? = Role.Button,
    onClick: () -> Unit,
): Modifier = composed {
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val hovered by source.collectIsHoveredAsState()
    var m: Modifier = this
    if (hoverColor != null && (hovered || pressed)) m = m.background(hoverColor)
    if (pressedScale != null) {
        val scale by animateFloatAsState(if (pressed) pressedScale else 1f, spring(dampingRatio = 0.5f, stiffness = 900f), label = "press")
        m = m.graphicsLayer { scaleX = scale; scaleY = scale }
    }
    m.hoverable(source).pointerHoverIcon(PointerIcon.Hand).clickable(source, null, enabled = enabled, role = role, onClick = onClick)
}

fun Modifier.hairlineBottom(color: Color, start: Dp = 0.dp): Modifier = drawBehind {
    val w = 1.dp.toPx()
    drawLine(color, Offset(start.toPx(), size.height - w / 2), Offset(size.width, size.height - w / 2), w)
}

enum class Ic(vararg val d: String) {
    Check("M20 6 9 17l-5-5"),
    ChevronLeft("m15 18-6-6 6-6"),
    ChevronRight("m9 18 6-6-6-6"),
    Trash("M3 6h18", "M19 6v14c0 1-1 2-2 2H7c-1 0-2-1-2-2V6", "M8 6V4c0-1 1-2 2-2h4c1 0 2 1 2 2v2"),
    ArrowRight("M5 12h14", "m12 5 7 7-7 7");

    val paths: List<Path> by lazy { d.map { PathParser().parsePathString(it).toPath() } }
}

@Composable
fun Icon(ic: Ic, color: Color, size: Dp = 20.dp, stroke: Float = 2f, modifier: Modifier = Modifier) {
    Canvas(modifier.size(size)) {
        val s = this.size.width / 24f
        scale(s, s, Offset.Zero) {
            ic.paths.forEach { drawPath(it, color, style = Stroke(width = stroke, cap = StrokeCap.Round, join = StrokeJoin.Round)) }
        }
    }
}

private val checkPath: Path by lazy { PathParser().parsePathString("M6.2 11.4 L9.7 14.8 L15.9 7.9").toPath() }

@Composable
fun Checkbox(checked: Boolean, onToggle: () -> Unit) {
    val progress = remember { Animatable(if (checked) 1f else 0f) }
    val pop = remember { Animatable(1f) }
    var seen by remember { mutableStateOf(checked) }
    LaunchedEffect(checked) {
        if (checked == seen) return@LaunchedEffect
        seen = checked
        if (checked) {
            launch { pop.snapTo(0.78f); pop.animateTo(1f, spring(dampingRatio = 0.38f, stiffness = 520f)) }
            progress.animateTo(1f, tween(220, easing = FastOutSlowInEasing))
        } else progress.animateTo(0f, tween(140))
    }
    val c = colors
    Box(Modifier.size(HIT_TARGET).tap(pressedScale = 0.86f, role = Role.Checkbox, onClick = onToggle), contentAlignment = Alignment.Center) {
        Canvas(Modifier.size(CHECKBOX_SIZE).graphicsLayer { scaleX = pop.value; scaleY = pop.value }) {
            val unit = size.width / 22f
            val corner = CornerRadius(2.dp.toPx())
            drawRoundRect(c.accent.copy(alpha = if (c.dark) 0.28f else 0.18f), cornerRadius = corner)
            val p = progress.value
            if (p > 0f) {
                val side = size.width * minOf(1f, p * 1.6f)
                drawRoundRect(c.accent, Offset((size.width - side) / 2, (size.height - side) / 2), Size(side, side), corner)
                val t = maxOf(0f, p - 0.35f) / 0.65f
                if (t > 0f) {
                    val measure = PathMeasure()
                    measure.setPath(checkPath, false)
                    val segment = Path()
                    measure.getSegment(0f, measure.length * t, segment, true)
                    scale(unit, unit, Offset.Zero) {
                        drawPath(segment, c.onAccent, style = Stroke(2f, cap = StrokeCap.Round, join = StrokeJoin.Round))
                    }
                }
            }
        }
    }
}
