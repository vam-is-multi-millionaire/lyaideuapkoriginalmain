package com.lyaideu.app

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Bundle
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
 * And it receives the Google sign-in callback as an App Link, which is the only
 * way the account chooser can be run by real Chrome — the browser that actually
 * knows which Google accounts are on the phone — and still log the user in
 * inside the WebView. See `lib/src/web/google_sign_in.dart` for the whole round
 * trip; this side only carries the URL across.
 *
 * `FlutterActivity` extends `android.app.Activity` rather than a
 * `ComponentActivity`, so the activity result contract is used instead of
 * `registerForActivityResult`.
 */
class MainActivity : FlutterActivity() {

    private var pendingResult: MethodChannel.Result? = null

    private var googleSignInChannel: MethodChannel? = null

    /**
     * A Google callback that arrived before Dart asked for it.
     *
     * An App Link can cold-start the app, so the intent can be there before the
     * Flutter engine exists and there is nobody to hand the URL to yet. Holding
     * it here is also what makes the handoff race-free: Dart installs its
     * handler and then drains this, so a callback is either drained here or
     * pushed, never lost in between.
     */
    private var pendingGoogleCallback: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FILE_PICKER_CHANNEL)
            .setMethodCallHandler(::onMethodCall)

        googleSignInChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            GOOGLE_SIGN_IN_CHANNEL
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "takePendingCallback" -> {
                        val pending = pendingGoogleCallback
                        pendingGoogleCallback = null
                        result.success(pending)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // FlutterActivity registers the channels from inside its own onCreate,
        // so this runs once they exist.
        super.onCreate(savedInstanceState)
        captureGoogleCallback(intent)
    }

    /**
     * Receives the Google callback from the App Link.
     *
     * `launchMode="singleTop"` keeps this the existing activity rather than a
     * second copy of it, which is what preserves the WebView, the engine and the
     * page the user was on.
     */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureGoogleCallback(intent)
    }

    /**
     * Hands the callback to Dart, or keeps it until Dart asks for it.
     *
     * The URL is deliberately not validated here. It arrives in an `Intent` that
     * any installed app is free to send, and the only thing the app does with it
     * is load it in the WebView, so the check belongs on the Dart side that
     * makes that decision — one rule, one place, and `GoogleSignIn.isCallback`
     * is unit tested.
     *
     * Both the store and the push happen on purpose, and they cannot deliver the
     * same callback twice:
     *
     * * Storing it covers the cold start, where `onCreate` runs before the Dart
     *   isolate exists and the push would arrive at a channel with no handler.
     * * Pushing it covers the warm case, where the Custom Tab was opened from a
     *   running engine and nothing will ask for a pending callback again —
     *   Dart drains it exactly once, in `GoogleSignIn.attach`.
     *
     * So the callback is drained once when Dart attaches, and pushed once after,
     * which is exactly one delivery. There is deliberately no "clear the stored
     * copy once the push succeeds": an unanswered channel call also completes,
     * so that would throw the callback away on the cold start it exists for.
     */
    private fun captureGoogleCallback(intent: Intent?) {
        val url = intent
            ?.takeIf { it.action == Intent.ACTION_VIEW }
            ?.dataString
            ?: return
        pendingGoogleCallback = url

        // Consume it on the Intent itself. The activity is recreated on a
        // configuration change with the same Intent object, and a Google
        // authorization code is single use: replaying the callback into the new
        // WebView would ask the server to redeem a code that is already spent.
        intent.data = null

        googleSignInChannel?.invokeMethod("onGoogleCallback", url)
    }

    override fun onDestroy() {
        // Dart is gone by now, so release a picker the user never returned from.
        pendingResult?.success(emptyList<String>())
        pendingResult = null
        googleSignInChannel?.setMethodCallHandler(null)
        googleSignInChannel = null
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
        const val GOOGLE_SIGN_IN_CHANNEL = "com.lyaideu.app/google_sign_in"
        const val PICK_FILES_REQUEST_CODE = 0x1A1D
    }
}