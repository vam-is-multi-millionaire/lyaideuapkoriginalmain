package com.lyaideu.app

import android.app.Activity
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Hosts the LyaiDeu WebView wrapper.
 *
 * It also serves the `<input type="file">` requests raised by the website,
 * because `webview_flutter` leaves those unhandled by default. Files are chosen
 * through the Storage Access Framework, which grants read access to the picked
 * document without any storage permission and hands back `content://` URIs the
 * WebView can read directly.
 *
 * `FlutterActivity` extends `android.app.Activity` rather than a
 * `ComponentActivity`, so the activity result contract is used instead of
 * `registerForActivityResult`.
 */
class MainActivity : FlutterActivity() {

    private var pendingResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FILE_PICKER_CHANNEL)
            .setMethodCallHandler(::onMethodCall)
    }

    override fun onDestroy() {
        // Dart is gone by now, so release a picker the user never returned from.
        pendingResult?.success(emptyList<String>())
        pendingResult = null
        super.onDestroy()
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pickFiles" -> pickFiles(call, result)
            else -> result.notImplemented()
        }
    }

    private fun pickFiles(call: MethodCall, result: MethodChannel.Result) {
        if (pendingResult != null) {
            // A second request arrived before the first was answered. Report the
            // new one as cancelled rather than dropping it silently.
            result.success(emptyList<String>())
            return
        }

        pendingResult = result

        val mimeTypes = call.argument<List<String>>("mimeTypes").orEmpty()
        val allowMultiple = call.argument<Boolean>("allowMultiple") ?: false

        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            if (mimeTypes.isNotEmpty()) {
                putExtra(Intent.EXTRA_MIME_TYPES, mimeTypes.toTypedArray())
            }
            if (allowMultiple) {
                putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
            }
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
        }

        try {
            startActivityForResult(intent, PICK_FILES_REQUEST_CODE)
        } catch (e: Exception) {
            // No document provider on the device, or the intent was rejected.
            pendingResult = null
            result.success(emptyList<String>())
        }
    }

    @Deprecated("Deprecated in Android, but the replacement is unavailable on Activity.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != PICK_FILES_REQUEST_CODE) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }

        val result = pendingResult
        pendingResult = null
        result?.success(
            if (resultCode == Activity.RESULT_OK) collectUris(data) else emptyList()
        )
    }

    /** Collects the picked document(s) and keeps our read grant on them. */
    private fun collectUris(data: Intent?): List<String> {
        if (data == null) return emptyList()

        val uris = mutableListOf<Uri>()
        data.clipData?.let { clip ->
            for (index in 0 until clip.itemCount) {
                clip.getItemAt(index).uri?.let(uris::add)
            }
        } ?: data.data?.let(uris::add)

        uris.forEach(::persistReadAccess)
        return uris.map { it.toString() }
    }

    private fun persistReadAccess(uri: Uri) {
        try {
            contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION
            )
        } catch (e: SecurityException) {
            // Not every provider offers a persistable grant. The one-off read
            // permission from the picker is enough for the upload to complete.
        }
    }

    private companion object {
        const val FILE_PICKER_CHANNEL = "com.lyaideu.app/file_picker"
        const val PICK_FILES_REQUEST_CODE = 0x1A1D
    }
}