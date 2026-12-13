package com.alaber.app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.*
import android.system.Os
import android.system.OsConstants
import org.json.JSONObject
import java.io.File
import java.io.RandomAccessFile
import java.net.HttpURLConnection
import java.net.InetAddress
import java.net.ServerSocket
import java.net.URL
import java.nio.channels.FileLock
import java.security.MessageDigest
import java.util.concurrent.atomic.AtomicBoolean

/** One Node lifetime in a separate, non-exported process. No LAN exposure or
 * authority promotion until identity/data conversion has its own acceptance. */
class MobileHostService : Service() {
    private val started = AtomicBoolean(false)
    private var owner: IBinder? = null
    private var lock: FileLock? = null
    private var lockFile: RandomAccessFile? = null
    private val main = Handler(Looper.getMainLooper())
    private external fun runNode(root: String, config: String, cache: String): Int
    private val messenger = Messenger(Handler(Looper.getMainLooper()) { message ->
        if (message.sendingUid != Process.myUid()) return@Handler true
        when (message.what) {
            1 -> start(message)
            2 -> shutdown()
        }
        true
    })
    override fun onBind(intent: Intent): IBinder = messenger.binder
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int = START_NOT_STICKY
    override fun onCreate() {
        super.onCreate()
        val id = "alaber_local_host"
        val manager = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) manager.createNotificationChannel(NotificationChannel(id, "AlABER local server", NotificationManager.IMPORTANCE_LOW))
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        val builder = if (Build.VERSION.SDK_INT >= 26) android.app.Notification.Builder(this, id) else android.app.Notification.Builder(this)
        val notice = builder
            .setContentTitle("AlABER — خادم محلي خاص")
            .setContentText("تشغيل محلي معزول؛ لم يُعتمد ربط بيانات العمل بعد")
            .setSmallIcon(applicationInfo.icon).setContentIntent(open).setOngoing(true).build()
        if (Build.VERSION.SDK_INT >= 29) startForeground(5901, notice, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        else startForeground(5901, notice)
        // A client that dies during startup cannot leave an orphan authority.
        main.postDelayed({ if (owner == null) shutdown() }, 15000)
    }
    private fun answer(target: Messenger?, value: JSONObject) {
        main.post { try { target?.send(Message.obtain(null, 10).apply { data = Bundle().apply { putString("result", value.toString()) } }) } catch (_: Exception) { shutdown() } }
    }
    private fun start(message: Message) {
        if (!started.compareAndSet(false, true)) {
            answer(message.replyTo, JSONObject().put("code", "native_host_already_owned")); return
        }
        val target = message.replyTo
        val pin = message.data.getString("pin") ?: ""
        val workspace = message.data.getString("workspaceId") ?: ""
        val nonce = message.data.getString("launchNonce") ?: ""
        if (target == null || !pin.matches(Regex("[a-f0-9]{64}")) || pin != BuildConfig.MOBILE_HOST_PIN ||
            !workspace.matches(Regex("[a-f0-9]{64}")) || !nonce.matches(Regex("[a-f0-9]{64}"))) {
            answer(target, JSONObject().put("code", "native_host_invalid_launch")); shutdown(); return
        }
        owner = target.binder
        try { owner!!.linkToDeath({ shutdown() }, 0) } catch (_: Exception) { shutdown(); return }
        Thread({
            var stage = "bundle_verification"
            try {
                val root = MobileHostBundle.install(this, pin)
                stage = "workspace_binding"
                val data = File(noBackupFilesDir.canonicalFile, "native-host/$workspace").apply { mkdirs() }
                require(data.absolutePath == data.canonicalPath)
                Os.chmod(data.path, 448)
                lockFile = RandomAccessFile(File(data, "host.workspace.lock"), "rw")
                lock = lockFile!!.channel.tryLock() ?: error("native_host_workspace_owned")
                val port = ServerSocket(0, 1, InetAddress.getByName("127.0.0.1")).use { it.localPort }
                val configuration = File(data, "launch-$nonce.json")
                check(configuration.createNewFile()); Os.chmod(configuration.path, 384)
                configuration.writeText(JSONObject().put("schema", 1).put("workspaceId", workspace)
                    .put("launchNonce", nonce).put("dataDirectory", data.path).put("port", port).toString())
                stage = "native_library_load"
                System.loadLibrary("alaber_mobile_host")
                Thread({
                    try { runNode(root.path, configuration.path, cacheDir.path) }
                    finally { shutdown() }
                }, "alaber-node").start()
                stage = "health_handshake"
                val proof = MessageDigest.getInstance("SHA-256").digest(nonce.toByteArray()).joinToString("") { "%02x".format(it) }
                var verified: JSONObject? = null
                val deadline = SystemClock.elapsedRealtime() + 45000
                while (SystemClock.elapsedRealtime() < deadline) {
                    try {
                        val http = URL("http://127.0.0.1:$port/v1/health").openConnection() as HttpURLConnection
                        http.connectTimeout = 500; http.readTimeout = 500; http.instanceFollowRedirects = false
                        try {
                            val body = http.inputStream.use { JSONObject(it.bufferedReader().readText()) }
                            val native = body.getJSONObject("nativeHost")
                            val runtime = native.getJSONObject("runtime")
                            if (body.getString("status") == "ok" && native.getString("launchProof") == proof &&
                                !native.getBoolean("authorityReady") && runtime.getString("version") == "v24.20.0" &&
                                runtime.getString("mobile") == "24.20.0-0") { verified = body; break }
                        } finally { http.disconnect() }
                    } catch (_: Exception) { /* bounded local health probe only */ }
                    Thread.sleep(200)
                }
                check(verified != null)
                configuration.delete() // Launch nonce only, never workspace/keys/data.
                answer(target, JSONObject().put("code", "running_quarantined").put("endpoint", "http://127.0.0.1:$port/v1/")
                    .put("pid", Process.myPid()).put("launchProof", proof).put("manifestPin", pin)
                    .put("runtimeVerified", true).put("authorityReady", false))
            } catch (error: Throwable) {
                // A bounded code/class only: never exception messages, config,
                // secrets, private filesystem paths or native stdout/stderr.
                val failure = error.javaClass.simpleName.take(80)
                android.util.Log.e("AlaberNativeHost", "stage=$stage failureClass=$failure")
                answer(target, JSONObject().put("code", "native_runtime_start_failed")
                    .put("stage", stage).put("failureClass", failure))
                main.postDelayed({ shutdown() }, 200)
            }
        }, "alaber-host-bootstrap").start()
    }
    private fun shutdown() {
        // Node/Nest handles SIGTERM, closes SQLite then exits this service process.
        try { Os.kill(Process.myPid(), OsConstants.SIGTERM) }
        catch (_: Exception) { Process.killProcess(Process.myPid()) }
    }
    override fun onDestroy() { shutdown(); super.onDestroy() }
}
