package com.alaber.app

import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.alaber.app/app_launch_connector"
    private var channel: MethodChannel? = null
    private var mobileHost: MobileHostBridge? = null
    private var identityKeys: DeviceIdentityBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        ChatDownloads.attach(this, flutterEngine)
        identityKeys = DeviceIdentityBridge(this, flutterEngine)
        mobileHost = MobileHostBridge(this, flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "discover" -> result.success(discover(call.argument<List<Map<String, Any>>>("providers") ?: emptyList()))
                "launch" -> launch(call.argument<String>("packageName"), call.argument<String>("uri"), result)
                else -> result.notImplemented()
            }
        }
        intent?.data?.let { emitReturn(it) }
    }

    private fun discover(providers: List<Map<String, Any>>): List<Map<String, Any>> {
        if (providers.isEmpty()) {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse("alaberpay://pay"))
            return packageManager.queryIntentActivities(intent, 0).map { info ->
                mapOf("id" to info.activityInfo.packageName, "label" to info.loadLabel(packageManager).toString(), "packageName" to info.activityInfo.packageName)
            }
        }
        return providers.mapNotNull { provider ->
            val packageName = provider["packageName"]?.toString() ?: return@mapNotNull null
            val uriText = provider["uriTemplate"]?.toString() ?: return@mapNotNull null
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(uriText)).setPackage(packageName)
            val resolved = packageManager.resolveActivity(intent, 0) ?: return@mapNotNull null
            mapOf("id" to (provider["id"]?.toString() ?: packageName), "label" to (provider["label"]?.toString() ?: resolved.loadLabel(packageManager).toString()), "packageName" to packageName)
        }
    }

    private fun launch(packageName: String?, uriText: String?, result: MethodChannel.Result) {
        if (packageName.isNullOrBlank() || uriText.isNullOrBlank()) { result.error("INVALID_REQUEST", "A provider package and URI are required", null); return }
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(uriText)).setPackage(packageName)
        if (packageManager.resolveActivity(intent, 0) == null) { result.error("APP_NOT_AVAILABLE", "The selected payment app is not installed or does not support this operation", null); return }
        try { startActivity(intent); result.success(mapOf("status" to "awaiting_verification")) }
        catch (error: Exception) { result.error("LAUNCH_FAILED", error.message, null) }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) { identityKeys?.close(); identityKeys = null; mobileHost?.close(); mobileHost = null; super.cleanUpFlutterEngine(flutterEngine) }

    override fun onStop() { identityKeys?.cancel(); super.onStop() }

    override fun onNewIntent(intent: Intent) { super.onNewIntent(intent); setIntent(intent); intent.data?.let { emitReturn(it) } }
    private fun emitReturn(uri: Uri) { if (uri.scheme == "alaberpay" && uri.host == "return") channel?.invokeMethod("onReturn", uri.toString()) }
}
