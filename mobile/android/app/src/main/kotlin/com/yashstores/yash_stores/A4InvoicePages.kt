package com.yashstores.yash_stores

import android.graphics.Color
import android.graphics.pdf.PdfDocument
import android.os.Bundle
import android.os.CancellationSignal
import android.os.OperationCanceledException
import android.os.ParcelFileDescriptor
import android.print.PageRange
import android.print.PrintAttributes
import android.print.PrintDocumentAdapter
import android.print.PrintDocumentInfo
import android.webkit.WebView
import java.io.OutputStream
import kotlin.math.roundToInt

/** Capture the exact same measured sheets for sharing and Android printing. */
internal class A4InvoicePages(
    private val view: WebView,
    private val count: Int,
    val contentHeight: Int
) {
    init {
        require(count > 0 && contentHeight > 0 && contentHeight % count == 0)
    }

    // Use the CSS document height, excluding the WebView's extra capture space.
    private val sheetHeight = (contentHeight / count) * view.resources.displayMetrics.density
    private fun points(mils: Int) = mils * 72f / 1000

    fun writeTo(
        output: OutputStream,
        attributes: PrintAttributes? = null,
        ranges: Array<out PageRange> = arrayOf(PageRange.ALL_PAGES),
        cancel: CancellationSignal? = null
    ): Array<PageRange> {
        val paper = attributes?.mediaSize ?: PrintAttributes.MediaSize.ISO_A4
        val width = points(paper.widthMils).roundToInt()
        val height = points(paper.heightMils).roundToInt()
        val margins = attributes?.minMargins ?: PrintAttributes.Margins.NO_MARGINS
        val left = points(margins.leftMils)
        val top = points(margins.topMils)
        val availableWidth = width - left - points(margins.rightMils)
        val availableHeight = height - top - points(margins.bottomMils)
        val scale = minOf(availableWidth / view.width, availableHeight / sheetHeight)
        require(scale > 0)
        val x = left + (availableWidth - view.width * scale) / 2
        val y = top + (availableHeight - sheetHeight * scale) / 2

        val written = mutableListOf<PageRange>()
        val document = PdfDocument()
        try {
            for (index in 0 until count) {
                if (ranges.none { index in it.start..it.end }) continue
                cancel?.throwIfCanceled()
                val info = PdfDocument.PageInfo.Builder(width, height, index + 1).create()
                val page = document.startPage(info)
                try {
                    val canvas = page.canvas
                    canvas.drawColor(Color.WHITE)
                    canvas.save()
                    canvas.translate(x, y)
                    canvas.scale(scale, scale)
                    canvas.clipRect(0f, 0f, view.width.toFloat(), sheetHeight)
                    canvas.translate(0f, -index * sheetHeight)
                    view.draw(canvas)
                    canvas.restore()
                } finally {
                    document.finishPage(page)
                }
                written.add(PageRange(index, index))
            }
            cancel?.throwIfCanceled()
            document.writeTo(output)
        } finally {
            document.close()
        }
        return written.toTypedArray()
    }

    fun printAdapter(name: String): PrintDocumentAdapter = object : PrintDocumentAdapter() {
        private lateinit var attributes: PrintAttributes

        override fun onLayout(
            oldAttributes: PrintAttributes?, newAttributes: PrintAttributes,
            cancellationSignal: CancellationSignal, callback: LayoutResultCallback, extras: Bundle?
        ) {
            if (cancellationSignal.isCanceled) return callback.onLayoutCancelled()
            attributes = newAttributes
            val info = PrintDocumentInfo.Builder(name)
                .setContentType(PrintDocumentInfo.CONTENT_TYPE_DOCUMENT)
                .setPageCount(count)
                .build()
            callback.onLayoutFinished(info, oldAttributes != newAttributes)
        }

        override fun onWrite(
            pages: Array<out PageRange>, destination: ParcelFileDescriptor,
            cancellationSignal: CancellationSignal, callback: WriteResultCallback
        ) {
            try {
                val written = ParcelFileDescriptor.AutoCloseOutputStream(destination).use {
                    writeTo(it, attributes, pages, cancellationSignal)
                }
                callback.onWriteFinished(written)
            } catch (_: OperationCanceledException) {
                callback.onWriteCancelled()
            } catch (_: Exception) {
                callback.onWriteFailed("Could not print the complete invoice.")
            }
        }
    }
}
