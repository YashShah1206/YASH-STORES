package com.yashstores.yash_stores

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.pdf.PdfDocument
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.print.PrintAttributes
import android.print.PrintManager
import android.speech.RecognizerIntent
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
    private var rendering = false
    private var pendingVoiceResult: MethodChannel.Result? = null
    private val VOICE_REQUEST_CODE = 4201

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yash_stores/voice")
            .setMethodCallHandler { call, result ->
                if (call.method != "listen") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (pendingVoiceResult != null) {
                    result.error("BUSY", "Microphone is already listening.", null)
                    return@setMethodCallHandler
                }
                val lang = call.argument<String>("language") ?: "auto"
                val locale = if (lang == "auto") "en-IN" else lang
                val prompt = when (lang) {
                    "gu-IN" -> "બોલો: દા.ત. 5 બોક્સ મસાલા"
                    "hi-IN" -> "बोलें: उदा. 5 बॉक्स मसाला"
                    else -> "Speak items, e.g. 5 boxes masala"
                }
                val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                    putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                    putExtra(RecognizerIntent.EXTRA_LANGUAGE, locale)
                    putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, locale)
                    putExtra(RecognizerIntent.EXTRA_ONLY_RETURN_LANGUAGE_PREFERENCE, false)
                    putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
                    putExtra(RecognizerIntent.EXTRA_PROMPT, prompt)
                }
                try {
                    pendingVoiceResult = result
                    @Suppress("DEPRECATION")
                    startActivityForResult(intent, VOICE_REQUEST_CODE)
                } catch (_: ActivityNotFoundException) {
                    pendingVoiceResult = null
                    result.error("NO_SPEECH", "Voice recognition is not available on this phone.", null)
                } catch (_: Exception) {
                    pendingVoiceResult = null
                    result.error("MIC_ERROR", "Could not start the microphone.", null)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yash_stores/invoices")
            .setMethodCallHandler { call, result ->
                try {
                    if (rendering) {
                        result.error("BUSY", "Please wait for the current invoice.", null)
                        return@setMethodCallHandler
                    }
                    when (call.method) {
                        "sendWhatsAppBill", "sendWhatsAppPdf", "sendWhatsAppText" -> {
                            val phone = call.argument<String>("phone")
                            if (phone == null || !InvoiceSharing.validPhone(phone)) {
                                result.error("PHONE", "Enter a valid WhatsApp number.", null)
                                return@setMethodCallHandler
                            }
                            val text = call.argument<String>("text").orEmpty()
                            if (call.method == "sendWhatsAppText") {
                                InvoiceSharing.open(this, InvoiceSharing.textIntents(phone, text), result)
                            } else {
                                val html = call.argument<String>("html").orEmpty()
                                if (html.isBlank()) {
                                    result.error("EMPTY", "Invoice HTML required", null)
                                    return@setMethodCallHandler
                                }
                                shareHtml(
                                    html, 794, result, pdf = call.method == "sendWhatsAppPdf",
                                    caption = text, phone = phone, name = call.argument<String>("fileName"),
                                    copyCaption = call.method == "sendWhatsAppPdf" &&
                                        call.argument<Boolean>("copyCaption") == true
                                )
                            }
                            return@setMethodCallHandler
                        }
                        "sendSms" -> {
                            val phone = call.argument<String>("phone")
                            if (!InvoiceSharing.validPhone(phone)) {
                                result.error("PHONE", "Enter a valid mobile number.", null)
                                return@setMethodCallHandler
                            }
                            val text = call.argument<String>("text").orEmpty()
                            val smsIntent = Intent(Intent.ACTION_SENDTO, Uri.parse("smsto:+$phone")).apply {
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
                        "sharePdfA4" -> shareHtml(invoice, 794, result, pdf = true)
                        "sharePdfThermal" -> shareHtml(invoice, 420, result, pdf = true)
                        "shareImage" -> shareHtml(invoice, 794, result)
                        "shareThermalImage" -> shareHtml(invoice, 420, result)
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

    private fun shareHtml(
        html: String,
        cssWidthDp: Int,
        result: MethodChannel.Result,
        pdf: Boolean = false,
        caption: String? = null,
        phone: String? = null,
        name: String? = null,
        copyCaption: Boolean = false
    ) {
        printView?.destroy()
        val page = WebView(this)
        printView = page
        val density = resources.displayMetrics.density
        val width = (cssWidthDp * density).toInt()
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
        page.layout(0, 0, width, (900 * density).toInt())
        val handler = Handler(Looper.getMainLooper())
        fun release() {
            rendering = false
            printView = null
            page.destroy()
        }
        val timeout = Runnable {
            if (printView === page) {
                release()
                result.error("TIMEOUT", "The invoice took too long to render.", null)
            }
        }
        page.webViewClient = object : WebViewClient() {
            private var started = false
            override fun onPageFinished(view: WebView, url: String) {
                if (started || view !== printView) return
                started = true
                handler.postDelayed({
                    if (view !== printView) return@postDelayed
                    handler.removeCallbacks(timeout)
                    try {
                        val minimum = if (pdf && cssWidthDp == 794) (width * 1.414f).toInt()
                            else if (pdf) (180 * density).toInt() else (width * 1.1f).toInt()
                        val height = ((view.contentHeight + 12) * density).toInt().coerceAtLeast(minimum)
                        view.measure(
                            View.MeasureSpec.makeMeasureSpec(width, View.MeasureSpec.EXACTLY),
                            View.MeasureSpec.makeMeasureSpec(height, View.MeasureSpec.EXACTLY)
                        )
                        view.layout(0, 0, width, height)
                        val ext = if (pdf) "pdf" else "png"
                        val base = name?.substringBeforeLast('.')?.replace(Regex("[^a-zA-Z0-9_-]"), "_")
                            ?.takeIf { it.isNotEmpty() } ?: "Kamlesh_Stores_Invoice"
                        val dir = File(cacheDir, "invoices").apply { mkdirs() }
                        val file = File(dir, "$base.$ext")
                        FileOutputStream(file).use { stream ->
                            if (pdf) writePdf(view, stream, if (cssWidthDp == 794) 595 else 420)
                            else writeImage(view, stream)
                        }
                        val uri = FileProvider.getUriForFile(
                            this@MainActivity, "${packageName}.fileprovider", file
                        )
                        val mime = if (pdf) "application/pdf" else "image/png"
                        val send = InvoiceSharing.fileIntent(uri, mime, caption, phone)
                        if (phone == null) {
                            startActivity(Intent.createChooser(send, "Share invoice"))
                            result.success(null)
                        } else {
                            // Some WhatsApp builds ignore captions on documents. Only the
                            // explicit copy-and-share action may change the clipboard.
                            val copied = !copyCaption || caption.isNullOrBlank() || runCatching {
                                requireNotNull(getSystemService(ClipboardManager::class.java))
                                    .setPrimaryClip(ClipData.newPlainText("Kamlesh Stores", caption))
                            }.isSuccess
                            InvoiceSharing.open(
                                this@MainActivity, InvoiceSharing.directedFiles(send), result, copied
                            )
                        }
                    } catch (_: Exception) {
                        result.error(if (pdf) "PDF" else "IMAGE", "Could not prepare the invoice.", null)
                    } finally {
                        release()
                    }
                }, 400)
            }
        }
        rendering = true
        handler.postDelayed(timeout, 15000)
        try {
            page.loadDataWithBaseURL(null, html, "text/html", "UTF-8", null)
        } catch (e: Exception) {
            handler.removeCallbacks(timeout)
            release()
            throw e
        }
    }

    private fun writePdf(view: WebView, stream: FileOutputStream, width: Int) {
        val scale = width.toFloat() / view.width
        val height = (view.height * scale).toInt().coerceAtLeast(320)
        val doc = PdfDocument()
        try {
            val page = doc.startPage(PdfDocument.PageInfo.Builder(width, height, 1).create())
            try {
                page.canvas.drawColor(Color.WHITE)
                page.canvas.scale(scale, scale)
                view.draw(page.canvas)
            } finally {
                doc.finishPage(page)
            }
            doc.writeTo(stream)
        } finally {
            doc.close()
        }
    }

    private fun writeImage(view: WebView, stream: FileOutputStream) {
        val scale = minOf(1f, 1240f / view.width, 12000f / view.height)
        val width = (view.width * scale).toInt().coerceAtLeast(1)
        val height = (view.height * scale).toInt().coerceAtLeast(300)
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        try {
            val canvas = Canvas(bitmap)
            canvas.drawColor(Color.WHITE)
            canvas.scale(scale, scale)
            view.draw(canvas)
            check(bitmap.compress(Bitmap.CompressFormat.PNG, 95, stream))
        } finally {
            bitmap.recycle()
        }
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

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == VOICE_REQUEST_CODE) {
            val callback = pendingVoiceResult
            pendingVoiceResult = null
            if (resultCode == Activity.RESULT_OK && data != null) {
                val matches = data.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)
                callback?.success(matches?.firstOrNull()?.trim())
            } else {
                callback?.success(null)
            }
        }
    }

    override fun onDestroy() {
        printView?.destroy()
        printView = null
        super.onDestroy()
    }
}
