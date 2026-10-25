package com.lyaideu.app

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Hosts the LyaiDeu WebView wrapper.
 *
 * It also serves the three things `webview_flutter` and the push SDK leave
 * unanswered on the Android WebView, all of which the website needs and all of
 * which are answered "no" by default somewhere in the stack:
 *
 * * `<input type="file">` requests. Files are chosen through the Storage Access
 *   Framework, which grants read access to the picked document without any
 *   storage permission and hands back `content://` URIs the WebView can read
 *   directly.
 * * Geolocation. The WebView raises a prompt and waits for the host app to
 *   answer; this asks Android for the location permission and reports back. See
 *   `lib/src/web/location_permission.dart`.
 * * The runtime permissions themselves — location and notifications — asked
 *   through one channel so that both go through exactly the same policy. See
 *   `lib/src/permissions/app_permissions.dart`.
 *
 * And it receives the Google sign-in callback, either as a verified App Link or
 * as the `com.lyaideu.app://oauth` hand-off from the website. Both are the only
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

    /** A runtime permission dialog this app opened and has not been answered for. */
    private var pendingPermission: PendingPermission? = null

    private var googleSignInChannel: MethodChannel? = null

    private var permissionsChannel: MethodChannel? = null

    /** A permission request in flight: which permission, and who is waiting. */
    private data class PendingPermission(
        val target: String,
        val result: MethodChannel.Result
    )

    /**
     * A Google callback that arrived before Dart asked for it.
     *
     * A callback link can cold-start the app, so the intent can be there before
     * the Flutter engine exists and there is nobody to hand the URL to yet. Holding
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

        permissionsChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            PERMISSIONS_CHANNEL
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "isGranted" -> result.success(hasPermission(targetOf(call)))
                    "canAsk" -> result.success(canAsk(targetOf(call)))
                    "request" -> requestPermission(targetOf(call), result)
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
     * Receives the Google callback from an App Link or the website's hand-off.
     *
     * `launchMode="singleTask"` keeps this the existing activity rather than a
     * second copy of it, which is what preserves the WebView, the engine and the
     * page the user was on. The callback arrives while Chrome's Custom Tab is
     * still on top, so this activity is not the top one of its task; singleTask
     * brings the task forward, drops the Custom Tab and delivers the URL here.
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
     * makes that decision — one rule, one place, and
     * `GoogleSignIn.callbackFrom` is unit tested. That matters more for the
     * `com.lyaideu.app://oauth` carrier, which is a custom scheme and cannot be
     * verified the way the https App Link is.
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
        // Same for a permission dialog the user never answered. Reporting "not
        // granted" rather than leaving the call open is what keeps the website's
        // getCurrentPosition from hanging until its own timeout, and stops a Dart
        // future from never completing.
        pendingPermission?.result?.success(false)
        pendingPermission = null
        googleSignInChannel?.setMethodCallHandler(null)
        googleSignInChannel = null
        permissionsChannel?.setMethodCallHandler(null)
        permissionsChannel = null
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

    /**
     * The Android permissions behind one of the app's named permissions.
     *
     * A named permission maps to a group because the system decides at the level
     * of the group: location is fine *or* coarse, and coarse alone is a real
     * grant. Asking about the group rather than one member is what makes
     * "Approximate" on Android 12+ count as a yes instead of looking like a no.
     */
    private fun permissionsFor(target: String?): Array<String> = when (target) {
        TARGET_LOCATION -> LOCATION_PERMISSIONS
        TARGET_NOTIFICATIONS -> NOTIFICATION_PERMISSIONS
        else -> emptyArray()
    }

    private fun targetOf(call: MethodCall): String? = call.argument("target")

    private fun hasPermission(target: String?): Boolean =
        permissionsFor(target).any {
            checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
        }

    /**
     * Whether the system will still put a dialog in front of the user.
     *
     * `shouldShowRequestPermissionRationale` is the only honest signal Android
     * gives, and its meaning is the reason this is separate from [hasPermission]:
     *
     * * `true` — the user has already declined once and the system will ask
     *   again. This is the case the app is built to keep asking in.
     * * `false` — either it was never asked, **or** the user declined for good
     *   and the system will now refuse silently forever.
     *
     * The two are indistinguishable from here, which is why the caller
     * remembers whether it has ever asked. On its own this would suppress the
     * very first prompt, because a permission nobody has asked about also
     * reports `false`.
     *
     * `Context.checkSelfPermission` and this both work without a support
     * library: the app supports API 24 and both are API 23.
     */
    private fun canAsk(target: String?): Boolean {
        val permissions = permissionsFor(target)
        if (permissions.isEmpty()) return false
        if (hasPermission(target)) return false
        return permissions.any { shouldShowRequestPermissionRationale(it) }
    }

    /**
     * Asks for [target] and answers [result] with whether it is granted.
     *
     * Answers without a dialog when the answer is already known, which is what
     * keeps a second launch from putting a system dialog in front of a user who
     * has already given their answer.
     */
    private fun requestPermission(target: String?, result: MethodChannel.Result) {
        val permissions = permissionsFor(target)
        if (permissions.isEmpty()) {
            result.success(false)
            return
        }
        if (hasPermission(target)) {
            result.success(true)
            return
        }
        if (pendingPermission != null) {
            // Two dialogs cannot be open at once, and stacking a second one on
            // the first produces a queue the user cannot read. Answering no is
            // better than a request that quietly never happens.
            result.success(false)
            return
        }

        pendingPermission = PendingPermission(target!!, result)
        requestPermissions(permissions, PERMISSION_REQUEST_CODE)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != PERMISSION_REQUEST_CODE) return

        val pending = pendingPermission
        pendingPermission = null
        // Re-read rather than trusting grantResults: a dismissed dialog and
        // "don't ask again" both come back empty, and so does a grant that was
        // already held from an earlier version.
        if (pending != null) {
            pending.result.success(hasPermission(pending.target))
        }
    }

    private companion object {
        const val FILE_PICKER_CHANNEL = "com.lyaideu.app/file_picker"
        const val GOOGLE_SIGN_IN_CHANNEL = "com.lyaideu.app/google_sign_in"
        const val PERMISSIONS_CHANNEL = "com.lyaideu.app/permissions"
        const val PICK_FILES_REQUEST_CODE = 0x1A1D
        const val PERMISSION_REQUEST_CODE = 0x10C5

        const val TARGET_LOCATION = "location"
        const val TARGET_NOTIFICATIONS = "notifications"

        val LOCATION_PERMISSIONS = arrayOf(
            Manifest.permission.ACCESS_FINE_LOCATION,
            Manifest.permission.ACCESS_COARSE_LOCATION
        )
        val NOTIFICATION_PERMISSIONS = arrayOf(Manifest.permission.POST_NOTIFICATIONS)
    }
}