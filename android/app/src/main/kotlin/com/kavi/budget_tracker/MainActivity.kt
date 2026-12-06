package com.kavi.budget_tracker

import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity: local_auth's fingerprint prompt needs a FragmentActivity.
class MainActivity : FlutterFragmentActivity() {
    private var payResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "budget_tracker/upi").setMethodCallHandler { call, result ->
            when (call.method) {
                "apps" -> result.success(upiApps())
                "pay" -> pay(call.argument<String>("uri"), call.argument<String>("package"), result)
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "budget_tracker/whatsapp").setMethodCallHandler { call, result ->
            when (call.method) {
                "open" -> result.success(openWhatsApp(call.argument<String>("phone"), call.argument<String>("text")))
                else -> result.notImplemented()
            }
        }
    }

    /** Opens the chat with [phone] (digits with country code) and [text] typed in. WhatsApp first, then Business. */
    private fun openWhatsApp(phone: String?, text: String?): Boolean {
        if (phone.isNullOrEmpty() || !phone.all { it.isDigit() }) return false
        val uri = Uri.parse("https://api.whatsapp.com/send?phone=$phone&text=" + Uri.encode(text ?: ""))
        for (pkg in listOf("com.whatsapp", "com.whatsapp.w4b")) {
            try {
                startActivity(Intent(Intent.ACTION_VIEW, uri).setPackage(pkg))
                return true
            } catch (e: ActivityNotFoundException) {
                // not installed, try the next one
            }
        }
        return false
    }

    /** UPI apps installed on the phone (needs the <queries> entry in the manifest on Android 11+). */
    private fun upiApps(): List<Map<String, String>> {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse("upi://pay"))
        val found = if (Build.VERSION.SDK_INT >= 33) {
            packageManager.queryIntentActivities(intent, PackageManager.ResolveInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION") packageManager.queryIntentActivities(intent, 0)
        }
        return found
            .map { mapOf("package" to it.activityInfo.packageName, "name" to it.loadLabel(packageManager).toString()) }
            .distinctBy { it["package"] }
    }

    /** Opens the UPI app; replies with its "response" text, or null when it sent none. */
    private fun pay(uri: String?, pkg: String?, result: MethodChannel.Result) {
        if (uri == null || !uri.startsWith("upi://pay")) {
            result.error("bad_uri", "Not a UPI payment link", null); return
        }
        if (payResult != null) {
            result.error("busy", "A payment is already open", null); return
        }
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(uri))
        if (!pkg.isNullOrEmpty()) intent.setPackage(pkg)
        try {
            payResult = result
            @Suppress("DEPRECATION") startActivityForResult(intent, REQ_PAY)
        } catch (e: ActivityNotFoundException) {
            payResult = null
            result.error("no_app", "No UPI app found", null)
        }
    }

    @Deprecated("Activity result API; fine for a single request code")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQ_PAY) return
        val r = payResult ?: return
        payResult = null
        r.success(data?.getStringExtra("response") ?: data?.getStringExtra("Status")?.let { "Status=$it" })
    }

    private companion object {
        const val REQ_PAY = 4242
    }
}
