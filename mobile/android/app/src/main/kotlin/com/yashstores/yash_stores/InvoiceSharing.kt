package com.yashstores.yash_stores

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import io.flutter.plugin.common.MethodChannel

/** All recipient-specific intents stay within WhatsApp or WhatsApp Business. */
internal object InvoiceSharing {
    private val packages = listOf("com.whatsapp", "com.whatsapp.w4b")
    private val internationalNumber = Regex("[1-9][0-9]{7,14}")

    fun validPhone(phone: String?) = phone != null && internationalNumber.matches(phone)

    fun textIntents(phone: String, text: String): List<Intent> {
        require(validPhone(phone))
        val link = Uri.Builder().scheme("https").authority("wa.me")
            .appendPath(phone).appendQueryParameter("text", text).build()
        val appLink = Uri.Builder().scheme("whatsapp").authority("send")
            .appendQueryParameter("phone", phone).appendQueryParameter("text", text).build()
        return packages.flatMap { pkg ->
            listOf(link, appLink).map { Intent(Intent.ACTION_VIEW, it).setPackage(pkg) }
        }
    }

    fun fileIntent(uri: Uri, type: String, caption: String?, phone: String?): Intent {
        require(uri.scheme == "content")
        require(phone == null || validPhone(phone))
        return Intent(Intent.ACTION_SEND).apply {
            this.type = type
            putExtra(Intent.EXTRA_STREAM, uri)
            // Keep the caption with its stream for receivers that read ClipData.
            clipData = if (caption.isNullOrBlank()) {
                ClipData.newRawUri("Invoice", uri)
            } else {
                ClipData("Invoice", arrayOf(type, "text/plain"), ClipData.Item(caption, null, null, uri))
            }
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            if (!caption.isNullOrBlank()) putExtra(Intent.EXTRA_TEXT, caption)
            // A recipient hint for WhatsApp clients that accept directed file sharing.
            // Other versions can still require the user to choose the contact.
            if (phone != null) putExtra("jid", "$phone@s.whatsapp.net")
        }
    }

    fun directedFiles(send: Intent) = packages.map { Intent(send).setPackage(it) }

    fun open(
        activity: Activity,
        options: List<Intent>,
        result: MethodChannel.Result,
        captionCopied: Boolean = true
    ) {
        for (intent in options) {
            try {
                activity.startActivity(intent)
                if (captionCopied) result.success(null)
                else result.error("COPY", "The PDF opened but the caption could not be copied.", null)
                return
            } catch (_: ActivityNotFoundException) {
                // Try the other WhatsApp handler without dropping the recipient.
            } catch (_: SecurityException) {
                // A work profile or disabled handler can reject this action.
            }
        }
        result.error("NO_WHATSAPP", "WhatsApp could not open this bill.", null)
    }
}
