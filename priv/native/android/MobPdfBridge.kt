// mob_pdf plugin: Android bridge.
//
// One entry point for the NIF: callBridge(json, token) -> json. Command:
//   extract  {"cmd":"extract","source": path | file:// URI | content:// URI}
//            -> {"ok":true,"title":null,"pages":[text, ...]}
//             | {"ok":false,"error":"unsupported"|"no_text"|"locked"|"unreadable"}
//
// Text comes from PdfRenderer.Page.getTextContents(): PdfRenderer on Android 15
// (API 35), PdfRendererPreV on API 30-34 with SDK extension S 13. The platform
// exposes no document metadata, so "title" is always null.
//
// callBridge runs on the calling thread, a BEAM dirty I/O scheduler, never the
// main thread. It reports progress through nativeProgress(token, page, pages)
// (token 0: nobody asked), which the C NIF sends as {mob_pdf_progress, P, N}.
//
// The generated MobPluginBootstrap.registerAll calls register() (the C NIF
// caches this class while the app class loader is on the stack) and then
// setActivity().
package io.mob.pdf

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.graphics.pdf.PdfRenderer
import android.graphics.pdf.PdfRendererPreV
import android.net.Uri
import android.os.Build
import android.os.ParcelFileDescriptor
import android.os.SystemClock
import android.os.ext.SdkExtensions
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.IOException

object MobPdfBridge : io.mob.plugin.MobActivityAware {
    private const val TAG = "MobPdf"
    private const val PROGRESS_MS = 250L

    @Volatile private var appContext: Context? = null

    @JvmStatic external fun nativeRegister()
    @JvmStatic external fun nativeProgress(token: Long, page: Int, pages: Int)

    @JvmStatic
    fun register() {
        nativeRegister()
    }

    override fun setActivity(activity: Activity) {
        appContext = activity.applicationContext
    }

    @JvmStatic
    fun callBridge(req: ByteArray, token: Long): ByteArray {
        val reply = try {
            val o = JSONObject(String(req, Charsets.UTF_8))
            when (val cmd = o.getString("cmd")) {
                "extract" -> extract(o.getString("source"), token)
                else -> err("unknown_cmd: $cmd")
            }
        } catch (e: Throwable) {
            Log.e(TAG, "call failed", e)
            err("unreadable")
        }
        return reply.toString().toByteArray(Charsets.UTF_8)
    }

    private fun err(reason: String) = JSONObject().put("ok", false).put("error", reason)

    private enum class Api { V, PRE_V }

    private fun api(): Api? = when {
        Build.VERSION.SDK_INT >= 35 -> Api.V
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
            SdkExtensions.getExtensionVersion(Build.VERSION_CODES.S) >= 13 -> Api.PRE_V
        else -> null
    }

    private fun extract(source: String, token: Long): JSONObject {
        val api = api() ?: return err("unsupported")
        val pages = try {
            open(source).use { fd ->
                when (api) {
                    Api.V -> pagesV(fd, token)
                    Api.PRE_V -> pagesPreV(fd, token)
                }
            }
        } catch (e: SecurityException) {
            // PdfRenderer's answer to a password-protected document, and the
            // ContentResolver's to a URI this app may not read.
            Log.w(TAG, "extract: $e")
            return err(if (e.message?.contains("password", ignoreCase = true) == true) "locked" else "unreadable")
        } catch (e: IOException) {
            // Missing file, not a PDF, damaged, or a pipe that can't seek.
            Log.w(TAG, "extract: $e")
            return err("unreadable")
        } catch (e: IllegalArgumentException) {
            Log.w(TAG, "extract: $e")
            return err("unreadable")
        }
        if (pages.all { it.isBlank() }) return err("no_text")
        return JSONObject().put("ok", true).put("title", JSONObject.NULL).put("pages", JSONArray(pages))
    }

    private fun open(source: String): ParcelFileDescriptor {
        val uri = Uri.parse(source)
        return when (uri.scheme?.lowercase()) {
            "content" -> {
                val ctx = appContext ?: throw IOException("no context for $source")
                ctx.contentResolver.openFileDescriptor(uri, "r") ?: throw IOException("no descriptor for $source")
            }
            "file" -> ParcelFileDescriptor.open(File(uri.path ?: source), ParcelFileDescriptor.MODE_READ_ONLY)
            else -> ParcelFileDescriptor.open(File(source), ParcelFileDescriptor.MODE_READ_ONLY)
        }
    }

    // PdfPageTextContent pieces of a page, one string, line breaks as "\n".
    private fun pageText(contents: List<android.graphics.pdf.content.PdfPageTextContent>): String =
        contents.joinToString("\n") { it.text }.replace("\r\n", "\n").replace('\r', '\n')

    // Callers check the API level (api()); PdfRenderer owns fd from here and
    // closes it with itself.
    @SuppressLint("NewApi")
    private fun pagesV(fd: ParcelFileDescriptor, token: Long): List<String> =
        PdfRenderer(fd).use { renderer ->
            val count = renderer.pageCount
            val progress = Progress(token, count)
            List(count) { i ->
                renderer.openPage(i).use { page -> pageText(page.textContents) }.also { progress.page(i + 1) }
            }
        }

    @SuppressLint("NewApi")
    private fun pagesPreV(fd: ParcelFileDescriptor, token: Long): List<String> =
        PdfRendererPreV(fd).use { renderer ->
            val count = renderer.pageCount
            val progress = Progress(token, count)
            List(count) { i ->
                renderer.openPage(i).use { page -> pageText(page.textContents) }.also { progress.page(i + 1) }
            }
        }

    // At most one report every PROGRESS_MS, and always the last page.
    private class Progress(private val token: Long, private val pages: Int) {
        private var last = 0L

        fun page(done: Int) {
            if (token == 0L) return
            val now = SystemClock.elapsedRealtime()
            if (done == pages || now - last >= PROGRESS_MS) {
                last = now
                nativeProgress(token, done, pages)
            }
        }
    }
}
