package com.yashstores.yash_stores

import android.content.Intent
import android.print.PrintManager
import android.text.TextUtils
import android.webkit.WebView
import android.webkit.WebViewClient
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var printView: WebView? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yash_stores/invoices")
            .setMethodCallHandler { call, result ->
                val invoice = call.arguments as? String
                if (invoice.isNullOrBlank()) {
                    result.error("EMPTY", "Invoice required", null)
                    return@setMethodCallHandler
                }
                try {
                    when (call.method) {
                        "share" -> {
                            val send = Intent(Intent.ACTION_SEND).apply {
                                type = "text/plain"
                                putExtra(Intent.EXTRA_TEXT, invoice)
                            }
                            startActivity(Intent.createChooser(send, "Share invoice"))
                            result.success(null)
                        }
                        "print" -> printInvoice(invoice, false, result)
                        "printHtml" -> printInvoice(invoice, true, result)
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("ANDROID", "Cannot open the requested action", null)
                }
            }
    }

    private fun printInvoice(invoice: String, isHtml: Boolean, result: MethodChannel.Result) {
        printView?.destroy()
        val page = WebView(this)
        printView = page
        page.settings.apply {
            javaScriptEnabled = false
            allowFileAccess = false
            allowContentAccess = false
            blockNetworkLoads = true
        }
        page.webViewClient = object : WebViewClient() {
            private var started = false
            override fun onPageFinished(view: WebView, url: String) {
                if (started) return
                started = true
                try {
                    val manager = getSystemService(PRINT_SERVICE) as PrintManager
                    val name = "Yash Stores invoice"
                    manager.print(name, view.createPrintDocumentAdapter(name), null)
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
