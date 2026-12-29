package com.yashstores.yash_stores

import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.pdf.PdfDocument
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.print.PrintAttributes
import android.print.PrintManager
import android.text.TextUtils
import android.view.View
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    private var printView: WebView? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yash_stores/invoices")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "sendWhatsAppBill" -> {
                            @Suppress("UNCHECKED_CAST")
                            val args = call.arguments as? Map<String, Any?>
                            val html = args?.get("html") as? String ?: ""
                            val text = args?.get("text") as? String
                            val phone = args?.get("phone") as? String
                            val fileName = (args?.get("fileName") as? String)?.ifBlank { "Kamlesh_Stores_Bill.png" }
                                ?: "Kamlesh_Stores_Bill.png"
                            if (html.isBlank()) {
                                result.error("EMPTY", "Invoice HTML required", null)
                                return@setMethodCallHandler
                            }
                            shareHtmlAsImage(html, 794, result, text, phone, fileName, true)
                            return@setMethodCallHandler
                        }
                        "sendWhatsAppPdf" -> {
                            @Suppress("UNCHECKED_CAST")
                            val args = call.arguments as? Map<String, Any?>
                            val html = args?.get("html") as? String ?: ""
                            val text = args?.get("text") as? String
                            val phone = args?.get("phone") as? String
                            val fileName = (args?.get("fileName") as? String)?.ifBlank { "Kamlesh_Stores_Invoice.pdf" }
                                ?: "Kamlesh_Stores_Invoice.pdf"
                            if (html.isBlank()) {
                                result.error("EMPTY", "Invoice HTML required", null)
                                return@setMethodCallHandler
                            }
                            shareHtmlAsPdf(html, 794, true, result, text, phone, fileName, true)
                            return@setMethodCallHandler
                        }
                        "sendWhatsAppText" -> {
                            @Suppress("UNCHECKED_CAST")
                            val args = call.arguments as? Map<String, Any?>
                            val phone = normalizeIndianPhone(args?.get("phone") as? String)
                            val text = args?.get("text") as? String ?: ""
                            val url = if (phone.isNotEmpty()) {
                                "https://api.whatsapp.com/send?phone=$phone&text=${Uri.encode(text)}"
                            } else {
                                "https://api.whatsapp.com/send?text=${Uri.encode(text)}"
                            }
                            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                            result.success(null)
                            return@setMethodCallHandler
                        }
                        "sendSms" -> {
                            @Suppress("UNCHECKED_CAST")
                            val args = call.arguments as? Map<String, Any?>
                            val phone = normalizeIndianPhone(args?.get("phone") as? String)
                            val text = args?.get("text") as? String ?: ""
                            val smsIntent = Intent(Intent.ACTION_SENDTO, Uri.parse("smsto:$phone")).apply {
                                putExtra("sms_body", text)
                            }
                            startActivity(smsIntent)
                            result.success(null)
                            return@setMethodCallHandler
                        }
                    }
                    val invoice = call.arguments as? String
                    if (invoice.isNullOrBlank()) {
                        result.error("EMPTY", "Invoice required", null)
                        return@setMethodCallHandler
                    }
                    when (call.method) {
                        "share" -> {
                            val send = Intent(Intent.ACTION_SEND).apply {
                                type = "text/plain"
                                putExtra(Intent.EXTRA_TEXT, invoice)
                            }
                            startActivity(Intent.createChooser(send, "Share invoice"))
                            result.success(null)
                        }
                        "sharePdfA4" -> shareHtmlAsPdf(invoice, 794, true, result)
                        "sharePdfThermal" -> shareHtmlAsPdf(invoice, 420, false, result)
                        "shareImage" -> shareHtmlAsImage(invoice, 794, result)
                        "shareThermalImage" -> shareHtmlAsImage(invoice, 420, result)
                        "print" -> printInvoice(invoice, false, false, result)
                        "printHtml" -> printInvoice(invoice, true, false, result)
                        "printThermal" -> printInvoice(invoice, true, true, result)
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("ANDROID", "Cannot open the requested action", null)
                }
            }
    }

    private fun normalizeIndianPhone(raw: String?): String {
        val digits = (raw ?: "").filter { it.isDigit() }
        return when {
            digits.length == 10 -> "91$digits"
            digits.length > 10 && digits.startsWith("91") -> digits
            digits.length > 10 && digits.startsWith("0") -> "91${digits.drop(1)}"
            else -> digits
        }
    }

    private fun findWhatsAppPackage(): String? {
        for (pkg in listOf("com.whatsapp.w4b", "com.whatsapp")) {
            try {
                packageManager.getPackageInfo(pkg, PackageManager.GET_ACTIVITIES)
                return pkg
            } catch (_: Exception) {
            }
        }
        return null
    }

    private fun shareHtmlAsPdf(
        html: String,
        cssWidthDp: Int,
        a4Fit: Boolean,
        result: MethodChannel.Result,
        captionText: String? = null,
        phone: String? = null,
        fileName: String = "Kamlesh_Stores_Invoice.pdf",
        preferWhatsApp: Boolean = false
    ) {
        printView?.destroy()
        val page = WebView(this)
        printView = page
        val density = resources.displayMetrics.density
        val renderW = (cssWidthDp * density).toInt()
        val initialH = (900 * density).toInt()
        page.setBackgroundColor(Color.WHITE)
        page.settings.apply {
            javaScriptEnabled = false
            allowFileAccess = false
            allowContentAccess = false
            blockNetworkLoads = true
            useWideViewPort = false
            loadWithOverviewMode = false
            textZoom = 100
        }
        page.layout(0, 0, renderW, initialH)
        page.webViewClient = object : WebViewClient() {
            private var started = false
            override fun onPageFinished(view: WebView, url: String) {
                if (started) return
                started = true
                Handler(Looper.getMainLooper()).postDelayed({
                    try {
                        val contentH = (view.contentHeight * density).toInt()
                        val minH = if (a4Fit) (renderW * 1.414f).toInt() else (180 * density).toInt()
                        val renderH = (contentH + (12 * density).toInt()).coerceAtLeast(minH)
                        view.measure(
                            View.MeasureSpec.makeMeasureSpec(renderW, View.MeasureSpec.EXACTLY),
                            View.MeasureSpec.makeMeasureSpec(renderH, View.MeasureSpec.EXACTLY)
                        )
                        view.layout(0, 0, renderW, renderH)

                        // Fit cleanly to standard mobile-friendly PDF width (595pt for A4, 420pt for receipt)
                        val pdfW = if (a4Fit) 595 else 420
                        val scaleFactor = pdfW.toFloat() / renderW.toFloat()
                        val pdfH = (renderH * scaleFactor).toInt().coerceAtLeast(320)

                        val pdf = PdfDocument()
                        val pageInfo = PdfDocument.PageInfo.Builder(pdfW, pdfH, 1).create()
                        val pdfPage = pdf.startPage(pageInfo)
                        pdfPage.canvas.drawColor(Color.WHITE)
                        pdfPage.canvas.scale(scaleFactor, scaleFactor)
                        view.draw(pdfPage.canvas)
                        pdf.finishPage(pdfPage)

                        val dir = File(cacheDir, "invoices").apply { mkdirs() }
                        val safeName = fileName.replace(Regex("[^a-zA-Z0-9._-]"), "_")
                        val outFile = File(dir, safeName)
                        FileOutputStream(outFile).use { stream ->
                            pdf.writeTo(stream)
                        }
                        pdf.close()

                        val uri = FileProvider.getUriForFile(
                            this@MainActivity,
                            "${packageName}.fileprovider",
                            outFile
                        )
                        val waPkg = if (preferWhatsApp) findWhatsAppPackage() else null
                        val waPhone = normalizeIndianPhone(phone)
                        val send = Intent(Intent.ACTION_SEND).apply {
                            type = "application/pdf"
                            putExtra(Intent.EXTRA_STREAM, uri)
                            if (!captionText.isNullOrBlank()) {
                                putExtra(Intent.EXTRA_TEXT, captionText)
                            }
                            if (waPkg != null) {
                                setPackage(waPkg)
                                if (waPhone.length >= 12) {
                                    putExtra("jid", "$waPhone@s.whatsapp.net")
                                }
                            }
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        if (waPkg != null) {
                            startActivity(send)
                        } else {
                            startActivity(Intent.createChooser(send, "Share invoice PDF"))
                        }
                        result.success(null)
                    } catch (e: Exception) {
                        result.error("PDF", "Could not generate invoice PDF", null)
                    }
                }, 400)
            }
        }
        page.loadDataWithBaseURL(null, html, "text/html", "UTF-8", null)
    }

    private fun shareHtmlAsImage(
        html: String,
        cssWidthDp: Int,
        result: MethodChannel.Result,
        captionText: String? = null,
        phone: String? = null,
        fileName: String = "Kamlesh_Stores_Invoice.png",
        preferWhatsApp: Boolean = false
    ) {
        printView?.destroy()
        val page = WebView(this)
        printView = page
        val density = resources.displayMetrics.density
        val renderW = (cssWidthDp * density).toInt()
        val initialH = (900 * density).toInt()
        page.setBackgroundColor(Color.WHITE)
        page.settings.apply {
            javaScriptEnabled = false
            allowFileAccess = false
            allowContentAccess = false
            blockNetworkLoads = true
            useWideViewPort = false
            loadWithOverviewMode = false
            textZoom = 100
        }
        page.layout(0, 0, renderW, initialH)
        page.webViewClient = object : WebViewClient() {
            private var started = false
            override fun onPageFinished(view: WebView, url: String) {
                if (started) return
                started = true
                Handler(Looper.getMainLooper()).postDelayed({
                    try {
                        val contentH = (view.contentHeight * density).toInt()
                        val minH = (renderW * 1.1f).toInt()
                        val renderH = (contentH + (12 * density).toInt()).coerceAtLeast(minH)
                        view.measure(
                            View.MeasureSpec.makeMeasureSpec(renderW, View.MeasureSpec.EXACTLY),
                            View.MeasureSpec.makeMeasureSpec(renderH, View.MeasureSpec.EXACTLY)
                        )
                        view.layout(0, 0, renderW, renderH)

                        val maxOutW = 1240
                        val scale = if (renderW > maxOutW) maxOutW.toFloat() / renderW.toFloat() else 1f
                        val outW = (renderW * scale).toInt()
                        val outH = (renderH * scale).toInt().coerceAtLeast(300)

                        val bitmap = Bitmap.createBitmap(outW, outH, Bitmap.Config.ARGB_8888)
                        val canvas = Canvas(bitmap)
                        canvas.drawColor(Color.WHITE)
                        canvas.scale(scale, scale)
                        view.draw(canvas)

                        val dir = File(cacheDir, "invoices").apply { mkdirs() }
                        val safeName = fileName.replace(Regex("[^a-zA-Z0-9._-]"), "_")
                        val outFile = File(dir, safeName)
                        FileOutputStream(outFile).use { stream ->
                            bitmap.compress(Bitmap.CompressFormat.PNG, 95, stream)
                        }
                        bitmap.recycle()

                        val uri = FileProvider.getUriForFile(
                            this@MainActivity,
                            "${packageName}.fileprovider",
                            outFile
                        )
                        val waPkg = if (preferWhatsApp) findWhatsAppPackage() else null
                        val waPhone = normalizeIndianPhone(phone)
                        val send = Intent(Intent.ACTION_SEND).apply {
                            type = "image/png"
                            putExtra(Intent.EXTRA_STREAM, uri)
                            if (!captionText.isNullOrBlank()) {
                                putExtra(Intent.EXTRA_TEXT, captionText)
                            }
                            if (waPkg != null) {
                                setPackage(waPkg)
                                if (waPhone.length >= 12) {
                                    putExtra("jid", "$waPhone@s.whatsapp.net")
                                }
                            }
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        if (waPkg != null) {
                            startActivity(send)
                        } else {
                            startActivity(Intent.createChooser(send, "Share invoice image"))
                        }
                        result.success(null)
                    } catch (e: Exception) {
                        result.error("SHARE", "Could not generate invoice image", null)
                    }
                }, 400)
            }
        }
        page.loadDataWithBaseURL(null, html, "text/html", "UTF-8", null)
    }

    private fun printInvoice(
        invoice: String,
        isHtml: Boolean,
        isThermalRoll: Boolean,
        result: MethodChannel.Result
    ) {
        printView?.destroy()
        val page = WebView(this)
        printView = page
        page.settings.apply {
            javaScriptEnabled = false
            allowFileAccess = false
            allowContentAccess = false
            blockNetworkLoads = true
            textZoom = 100
        }
        page.webViewClient = object : WebViewClient() {
            private var started = false
            override fun onPageFinished(view: WebView, url: String) {
                if (started) return
                started = true
                try {
                    val manager = getSystemService(PRINT_SERVICE) as PrintManager
                    val name = "Kamlesh Stores invoice"
                    val media = if (isThermalRoll) {
                        PrintAttributes.MediaSize("THERMAL_80MM", "80mm Thermal Roll", 3150, 7874)
                    } else {
                        PrintAttributes.MediaSize.ISO_A4
                    }
                    val attrs = PrintAttributes.Builder()
                        .setMediaSize(media)
                        .setMinMargins(PrintAttributes.Margins.NO_MARGINS)
                        .setColorMode(PrintAttributes.COLOR_MODE_COLOR)
                        .build()
                    manager.print(name, view.createPrintDocumentAdapter(name), attrs)
                    result.success(null)
                } catch (e: Exception) {
                    result.error("PRINT", "Could not open print service", null)
                }
            }
        }
        val html = if (isHtml) {
            invoice
        } else {
            "<html><head><meta charset='UTF-8'/></head>" +
                "<body style='padding:20px;font:16px/1.5 sans-serif;white-space:pre-wrap;overflow-wrap:anywhere'>" +
                TextUtils.htmlEncode(invoice) + "</body></html>"
        }
        page.loadDataWithBaseURL(null, html, "text/html", "UTF-8", null)
    }

    override fun onDestroy() {
        printView?.destroy()
        printView = null
        super.onDestroy()
    }
}
