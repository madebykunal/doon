package com.madebykunal.doon.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.Typeface
import com.madebykunal.doon.R
import kotlin.math.ceil
import kotlin.math.roundToInt

object WidgetArt {
    private var condensed: Typeface? = null

    private fun font(context: Context): Typeface =
        condensed ?: runCatching { context.resources.getFont(R.font.barlow_condensed_medium) }.getOrDefault(Typeface.DEFAULT_BOLD).also { condensed = it }

    private fun px(context: Context, dp: Float) = dp * context.resources.displayMetrics.density

    fun text(context: Context, value: String, sizeDp: Float, spacing: Float = 0.01f): Bitmap {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
            typeface = font(context)
            textSize = px(context, sizeDp)
            color = Color.WHITE
            letterSpacing = spacing
        }
        val bounds = Rect()
        paint.getTextBounds(value, 0, value.length, bounds)
        val pad = px(context, 1f)
        val width = maxOf(1, ceil(paint.measureText(value) + pad * 2).toInt())
        val height = maxOf(1, ceil(bounds.height() + pad * 2).toInt())
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        Canvas(bitmap).drawText(value, pad, pad - bounds.top, paint)
        return bitmap
    }

    fun box(context: Context, sizeDp: Float, filled: Boolean, heightDp: Float = sizeDp): Bitmap {
        val side = px(context, sizeDp).roundToInt()
        val tall = px(context, heightDp).roundToInt()
        val bitmap = Bitmap.createBitmap(side, tall, Bitmap.Config.ARGB_8888)
        val stroke = px(context, 1.75f)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            style = if (filled) Paint.Style.FILL else Paint.Style.STROKE
            strokeWidth = stroke
        }
        val inset = if (filled) 0f else stroke / 2
        Canvas(bitmap).drawRect(inset, inset, side - inset, tall - inset, paint)
        return bitmap
    }

    fun check(context: Context, sizeDp: Float): Bitmap {
        val side = px(context, sizeDp).roundToInt()
        val bitmap = Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888)
        val u = side / 22f
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            style = Paint.Style.STROKE
            strokeWidth = 2.4f * u
            strokeCap = Paint.Cap.SQUARE
            strokeJoin = Paint.Join.MITER
        }
        val path = android.graphics.Path().apply {
            moveTo(6.2f * u, 11.4f * u)
            lineTo(9.7f * u, 14.8f * u)
            lineTo(15.9f * u, 7.9f * u)
        }
        Canvas(bitmap).drawPath(path, paint)
        return bitmap
    }

    fun plus(context: Context, sizeDp: Float): Bitmap {
        var side = px(context, sizeDp).roundToInt()
        var w = maxOf(2, (side * 0.12f).roundToInt())
        if ((side - w) % 2 != 0) side += 1
        val bitmap = Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888)
        val paint = Paint().apply { color = Color.WHITE; isAntiAlias = false }
        val canvas = Canvas(bitmap)
        val start = (side - w) / 2
        canvas.drawRect(0f, start.toFloat(), side.toFloat(), (start + w).toFloat(), paint)
        canvas.drawRect(start.toFloat(), 0f, (start + w).toFloat(), side.toFloat(), paint)
        return bitmap
    }

    fun segments(context: Context, total: Int, from: Int, until: Int, widthDp: Float, heightDp: Float): Bitmap {
        val width = px(context, widthDp).roundToInt()
        val height = maxOf(1, px(context, heightDp).roundToInt())
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        if (total <= 0) return bitmap
        val gap = px(context, 3f)
        val cell = (width - gap * (total - 1)) / total
        val paint = Paint().apply { color = Color.WHITE }
        val canvas = Canvas(bitmap)
        for (i in from until minOf(until, total)) {
            val left = i * (cell + gap)
            canvas.drawRect(left, 0f, left + cell, height.toFloat(), paint)
        }
        return bitmap
    }
}
