package com.madebykunal.doon.desktop

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.text.selection.LocalTextSelectionColors
import androidx.compose.foundation.text.selection.TextSelectionColors
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.platform.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.madebykunal.doon.lib.ColorMath

object Space {
    val xs = 4.dp
    val s = 8.dp
    val m = 12.dp
    val l = 16.dp
    val xl = 20.dp
    val xxl = 24.dp
    val xxxl = 32.dp
}

val GUTTER = 20.dp
val ROW_MIN_HEIGHT = 52.dp
val HIT_TARGET = 44.dp
val CHECKBOX_SIZE = 20.dp
val RADIUS_CARD = 16.dp
val RADIUS_DOCK = 24.dp
val DOCK_HEIGHT = 60.dp
val DOCK_SIDE = 16.dp
val TOOLBAR_HEIGHT = 52.dp

object Accents {
    val presets = linkedMapOf(
        "lagoon" to ("Lagoon" to "#12A594"),
        "cobalt" to ("Cobalt" to "#4C6EF5"),
        "sky" to ("Sky" to "#2E9BF0"),
        "iris" to ("Iris" to "#7C5CFA"),
        "rose" to ("Rose" to "#F0487D"),
        "coral" to ("Coral" to "#FF6B4A"),
        "marigold" to ("Marigold" to "#F5A524"),
        "lime" to ("Lime" to "#C5F04A"),
        "mint" to ("Mint" to "#3CCB8E"),
        "ink" to ("Ink" to "#2B2B30"),
    )
    val renamed = mapOf("tomato" to "coral", "sage" to "mint", "plum" to "rose", "moss" to "lime")
}

fun accentHex(): String = if (Prefs.accent == "custom") Prefs.customColor
else Accents.presets[Accents.renamed[Prefs.accent] ?: Prefs.accent]?.second ?: "#12A594"

val highlightIds = listOf("yellow", "green", "blue", "pink")
private val highlightBars = mapOf("yellow" to "#E3B341", "green" to "#6DB585", "blue" to "#6C9EE0", "pink" to "#E88BB0")

fun hex(value: String): Color = Color(ColorMath.toArgb(value))

private class Base(val bg: String, val surface: String, val ink: String, val inkMuted: String, val hairline: Color)

private val LIGHT = Base("#FAF8F5", "#FFFFFF", "#17171A", "#6E6C67", Color(23, 23, 26, (0.11f * 255).toInt()))
private val DARK = Base("#141416", "#1E1F23", "#F2F1EE", "#9A9894", Color(255, 255, 255, (0.11f * 255).toInt()))
private val BLACK = Base("#000000", "#111113", "#F2F1EE", "#9A9894", Color(255, 255, 255, (0.12f * 255).toInt()))

@Immutable
data class DoonColors(
    val kind: String,
    val bg: Color,
    val surface: Color,
    val ink: Color,
    val inkMuted: Color,
    val hairline: Color,
    val accent: Color,
    val accentTint: Color,
    val accentWash: Color,
    val accentText: Color,
    val onAccent: Color,
    val accentDeep: Color,
    val onAccentDeep: Color,
    val danger: Color,
    val dangerText: Color,
    val onDanger: Color,
    val bgHex: String,
) {
    val dark get() = kind != "light"

    fun highlightBar(id: String): Color = hex(highlightBars[id] ?: "#E3B341")

    fun highlightTint(id: String): Color =
        hex(ColorMath.mix(bgHex, highlightBars[id] ?: "#E3B341", if (kind == "light") 0.13 else 0.14))

    fun accentFor(hexValue: String): Pair<Color, Color> {
        val base = when (kind) {
            "dark" -> DARK
            "black" -> BLACK
            else -> LIGHT
        }
        val a = ColorMath.ensureContrast(ColorMath.ensureContrast(hexValue, base.bg, 3.0), base.surface, 3.0)
        return hex(a) to hex(ColorMath.readableOn(a))
    }
}

fun buildColors(kind: String, accentHex: String): DoonColors {
    val base = when (kind) {
        "dark" -> DARK
        "black" -> BLACK
        else -> LIGHT
    }
    val light = kind == "light"
    val accent = ColorMath.ensureContrast(ColorMath.ensureContrast(accentHex, base.bg, 3.0), base.surface, 3.0)
    val danger = "#C62F35"
    return DoonColors(
        kind = kind,
        bg = hex(base.bg),
        surface = hex(base.surface),
        ink = hex(base.ink),
        inkMuted = hex(base.inkMuted),
        hairline = base.hairline,
        accent = hex(accent),
        accentTint = hex(ColorMath.mix(base.bg, accent, if (light) 0.1 else 0.18)),
        accentWash = hex(ColorMath.mix(base.bg, accent, if (light) 0.05 else 0.08)),
        accentText = hex(ColorMath.ensureContrast(ColorMath.ensureContrast(accent, base.bg, 4.5), base.surface, 4.5)),
        onAccent = hex(ColorMath.readableOn(accent)),
        accentDeep = hex(ColorMath.mix(accent, "#000000", 0.3)),
        onAccentDeep = hex(ColorMath.readableOn(ColorMath.mix(accent, "#000000", 0.3))),
        danger = hex(danger),
        dangerText = hex(ColorMath.ensureContrast(ColorMath.ensureContrast(danger, base.bg, 4.5), base.surface, 4.5)),
        onDanger = Color.White,
        bgHex = base.bg,
    )
}

val LocalColors = staticCompositionLocalOf { buildColors("light", "#1E9E9A") }

val colors: DoonColors @Composable get() = LocalColors.current

private val Condensed = FontFamily(Font("barlow_condensed_medium", resource("font/barlow_condensed_medium.ttf"), FontWeight.Medium))

private val Display = FontFamily(
    Font("bricolage_semibold", resource("font/bricolage_semibold.ttf"), FontWeight.SemiBold),
    Font("bricolage_bold", resource("font/bricolage_bold.ttf"), FontWeight.Bold),
)

private val TextFamily = FontFamily(
    Font("inter_regular", resource("font/inter_regular.ttf"), FontWeight.Normal),
    Font("inter_medium", resource("font/inter_medium.ttf"), FontWeight.Medium),
    Font("inter_semibold", resource("font/inter_semibold.ttf"), FontWeight.SemiBold),
)

private val trim = LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.None)

private fun style(family: FontFamily, weight: FontWeight, size: Int, line: Int) =
    TextStyle(fontFamily = family, fontWeight = weight, fontSize = size.sp, lineHeight = line.sp, lineHeightStyle = trim)

private class Headings(family: FontFamily, weight: FontWeight, spacing: Float) {
    val display = style(family, weight, 24, 28).copy(letterSpacing = spacing.sp)
    val listName = style(family, weight, 25, 30).copy(letterSpacing = spacing.sp)
    val nav = style(family, weight, 20, 24).copy(letterSpacing = spacing.sp)
}

val FONTS = listOf("condensed" to "Doon", "bricolage" to "Bricolage")

private val headings = mapOf(
    "condensed" to Headings(Condensed, FontWeight.Medium, 0.2f),
    "bricolage" to Headings(Display, FontWeight.SemiBold, -0.2f),
)

private val current: Headings get() = headings[Prefs.font] ?: headings.getValue("condensed")

private const val BRICOLAGE_SCALE = 0.92f

fun fitHeading(style: TextStyle): TextStyle {
    if (Prefs.font != "bricolage" || style.fontFamily != Display) return style
    return style.copy(fontSize = style.fontSize * BRICOLAGE_SCALE, lineHeight = style.lineHeight * BRICOLAGE_SCALE)
}

fun headingSample(id: String): TextStyle = (headings[id] ?: headings.getValue("condensed")).nav

object Type {
    val hero = style(Display, FontWeight.Bold, 88, 92)
    val numeral = style(Display, FontWeight.Bold, 56, 60)
    val title = style(Display, FontWeight.Bold, 28, 34)
    val h2 = style(Display, FontWeight.SemiBold, 20, 26)
    val body = style(TextFamily, FontWeight.Normal, 17, 23)
    val bodyStrong = style(TextFamily, FontWeight.SemiBold, 17, 23)
    val secondary = style(TextFamily, FontWeight.Normal, 15, 20)
    val secondaryStrong = style(TextFamily, FontWeight.Medium, 15, 20)
    val caption = style(TextFamily, FontWeight.Normal, 13, 17)
    val captionStrong = style(TextFamily, FontWeight.Medium, 13, 17)
    val micro = style(TextFamily, FontWeight.Medium, 11, 14)
    val display: TextStyle get() = current.display
    val listName: TextStyle get() = current.listName
    val nav: TextStyle get() = current.nav
    val heading = style(TextFamily, FontWeight.SemiBold, 14, 20).copy(letterSpacing = 0.8.sp)
    val label = style(TextFamily, FontWeight.SemiBold, 12, 16).copy(letterSpacing = 1.2.sp)
}

const val MAX_FONT_SCALE = 1.3f

@Composable
fun DoonTheme(content: @Composable () -> Unit) {
    val system = isSystemInDarkTheme()
    val kind = when (Prefs.themeMode) {
        "system" -> if (system) "dark" else "light"
        else -> Prefs.themeMode
    }
    val accent = accentHex()
    val target = remember(kind, accent) { buildColors(kind, accent) }
    val animated by animateColorAsState(target.accent, tween(220), label = "accent")
    val palette = target.copy(accent = animated)
    val density = LocalDensity.current
    val clamped = remember(density) { Density(density.density, minOf(density.fontScale, MAX_FONT_SCALE)) }
    CompositionLocalProvider(
        LocalColors provides palette,
        LocalDensity provides clamped,
        LocalTextSelectionColors provides TextSelectionColors(target.accent, target.accent.copy(alpha = 0.3f)),
        content = content,
    )
}

private fun resource(path: String): ByteArray =
    Prefs::class.java.classLoader.getResourceAsStream(path)!!.use { it.readBytes() }
