package com.alaber.app

import android.app.Activity
import android.content.*
import android.os.*
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

/** Private Messenger/Binder ownership; the service dies with this app owner. */
class MobileHostBridge(private val activity: Activity, engine: FlutterEngine) {
    private val main = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "alaber/native_host")
    private var service: Messenger? = null
    private var connection: ServiceConnection? = null
    private var startResult: MethodChannel.Result? = null
    private var stopResult: MethodChannel.Result? = null
    private var remotePid: Int? = null
    private var stopping = false
    private val reply = Messenger(Handler(Looper.getMainLooper()) { message ->
        if (message.what != 10 || message.sendingUid != Process.myUid()) return@Handler true
        try {
            val value = JSONObject(message.data.getString("result") ?: "{}")
            remotePid = if (value.has("pid")) value.getInt("pid") else null
            val map = value.keys().asSequence().associateWith { value.get(it) }
            startResult?.success(map); startResult = null
        } catch (_: Exception) { fail("native_host_invalid_reply") }
        true
    })
    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "buildInfo" -> result.success(mapOf("manifestPin" to BuildConfig.MOBILE_HOST_PIN, "platform" to "android", "authorityReady" to false))
                "start" -> {
                    if (BuildConfig.MOBILE_HOST_PIN.isEmpty()) { result.error("runtime_not_bundled", "Runtime is not included in this build", null); return@setMethodCallHandler }
                    if (connection != null || startResult != null) { result.error("native_host_already_owned", "Host already owned", null); return@setMethodCallHandler }
                    val pin = call.argument<String>("manifestPin") ?: ""
                    val workspace = call.argument<String>("workspaceId") ?: ""
                    val nonce = call.argument<String>("launchNonce") ?: ""
                    if (pin != BuildConfig.MOBILE_HOST_PIN || !workspace.matches(Regex("[a-f0-9]{64}")) || !nonce.matches(Regex("[a-f0-9]{64}"))) {
                        result.error("native_host_invalid_launch", "Invalid build or scope", null); return@setMethodCallHandler
                    }
                    startResult = result
                    val link = object : ServiceConnection {
                        override fun onServiceConnected(name: ComponentName, binder: IBinder) {
                            if (connection !== this) return
                            service = Messenger(binder)
                            try {
                              binder.linkToDeath({ main.post { disconnected(this) } }, 0)
                              if (stopping) { service!!.send(Message.obtain(null, 2)); return }
                              service!!.send(Message.obtain(null, 1).apply {
                                replyTo = reply; data = Bundle().apply {
                                    putString("pin", pin); putString("workspaceId", workspace); putString("launchNonce", nonce)
                                }
                            }) } catch (_: Exception) { fail("native_host_connection_failed") }
                        }
                        override fun onServiceDisconnected(name: ComponentName) { disconnected(this) }
                        override fun onBindingDied(name: ComponentName) { disconnected(this) }
                        override fun onNullBinding(name: ComponentName) { fail("native_host_connection_failed") }
                    }
                    connection = link
                    try {
                        val intent = Intent(activity, MobileHostService::class.java)
                        if (Build.VERSION.SDK_INT >= 26) activity.startForegroundService(intent) else activity.startService(intent)
                        check(activity.bindService(intent, link, Context.BIND_AUTO_CREATE))
                        main.postDelayed({ if (startResult != null) { fail("native_host_start_timeout"); requestStop(null) } }, 60000)
                    } catch (_: Exception) { fail("native_host_start_not_allowed"); release() }
                }
                "stop" -> requestStop(result)
                else -> result.notImplemented()
            }
        }
    }
    private fun fail(code: String) { startResult?.error(code, "Local host operation could not complete", null); startResult = null }
    private fun requestStop(result: MethodChannel.Result?) {
        if (connection == null) { result?.success(null); return }
        if (stopResult != null) { result?.error("native_host_stop_pending", "Stop already pending", null); return }
        stopping = true
        stopResult = result
        try { service?.send(Message.obtain(null, 2)) } catch (_: Exception) { /* Binder death confirms stop below. */ }
        val expected = connection
        main.postDelayed({
            if (connection === expected && connection != null) {
                // PID comes exclusively from the non-exported service. Kill only
                // while its Binder is still alive, preventing PID reuse races.
                val binder = service?.binder
                val pid = remotePid
                if (binder?.isBinderAlive == true && pid != null) Process.killProcess(pid)
                main.postDelayed({ if (connection === expected && connection != null) {
                    stopResult?.error("native_host_stop_unconfirmed", "Ownership retained until process termination", null)
                    stopResult = null
                } }, 3000)
            }
        }, 8000)
    }
    private fun disconnected(expected: ServiceConnection) {
        if (connection !== expected) return
        fail("native_host_process_stopped")
        release(); stopResult?.success(null); stopResult = null
    }
    private fun release() {
        val link = connection; connection = null; service = null; remotePid = null; stopping = false
        if (link != null) try { activity.unbindService(link) } catch (_: Exception) {}
    }
    fun close() { channel.setMethodCallHandler(null); requestStop(null) }
}
