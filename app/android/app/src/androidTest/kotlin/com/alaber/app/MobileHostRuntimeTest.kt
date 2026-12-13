package com.alaber.app

import android.content.*
import android.os.*
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import java.net.HttpURLConnection
import java.net.URL
import java.security.SecureRandom
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit

/** Real Android runtime/schema/transport lifecycle only. No identities, orders,
 * payments, stock or other commercial data are generated from instrumentation. */
@RunWith(AndroidJUnit4::class)
class MobileHostRuntimeTest {
    @Test fun bundledNodeBootsSqliteQuarantineAndStops() {
        assertTrue(BuildConfig.MOBILE_HOST_PIN.matches(Regex("[a-f0-9]{64}")))
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val context = instrumentation.targetContext
        assertTrue("Probe must not install over the real application", context.packageName.endsWith(".hostprobe"))
        val activity = instrumentation.startActivitySync(Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        val queue = LinkedBlockingQueue<JSONObject>()
        val thread = HandlerThread("alaber-probe").apply { start() }
        val reply = Messenger(Handler(thread.looper) { message ->
            queue.offer(JSONObject(message.data.getString("result") ?: "{}")); true
        })
        val connected = LinkedBlockingQueue<Messenger>()
        val died = java.util.concurrent.CountDownLatch(1)
        val link = object : ServiceConnection {
            override fun onServiceConnected(name: ComponentName, binder: IBinder) {
                binder.linkToDeath({ died.countDown() }, 0); connected.offer(Messenger(binder))
            }
            override fun onServiceDisconnected(name: ComponentName) { died.countDown() }
        }
        val serviceIntent = Intent(context, MobileHostService::class.java)
        fun randomHex(): String = ByteArray(32).apply { SecureRandom().nextBytes(this) }.joinToString("") { "%02x".format(it) }
        var service: Messenger? = null
        try {
            instrumentation.runOnMainSync {
                if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(serviceIntent) else context.startService(serviceIntent)
                assertTrue(context.bindService(serviceIntent, link, Context.BIND_AUTO_CREATE))
            }
            service = connected.poll(15, TimeUnit.SECONDS) ?: error("native_service_not_connected")
            val workspace = randomHex()
            service.send(Message.obtain(null, 1).apply {
                replyTo = reply; data = Bundle().apply {
                    putString("pin", BuildConfig.MOBILE_HOST_PIN); putString("workspaceId", workspace); putString("launchNonce", randomHex())
                }
            })
            val value = queue.poll(65, TimeUnit.SECONDS) ?: error("native_host_health_timeout")
            assertEquals("stage=${value.optString("stage")} failureClass=${value.optString("failureClass")}",
                "running_quarantined", value.getString("code"))
            assertTrue(value.getBoolean("runtimeVerified")); assertFalse(value.getBoolean("authorityReady"))
            assertNotEquals(Process.myPid(), value.getInt("pid"))
            val endpoint = value.getString("endpoint")
            val health = URL(endpoint + "health").openConnection() as HttpURLConnection
            health.connectTimeout = 2000; health.readTimeout = 2000; health.instanceFollowRedirects = false
            val body = try { JSONObject(health.inputStream.bufferedReader().readText()) } finally { health.disconnect() }
            assertEquals("v24.20.0", body.getJSONObject("nativeHost").getJSONObject("runtime").getString("version"))
            val blocked = URL(endpoint + "sync/wait?deviceId=untrusted&cursor=0").openConnection() as HttpURLConnection
            try { assertEquals(423, blocked.responseCode) } finally { blocked.disconnect() }
            service.send(Message.obtain(null, 2))
            assertTrue("Host process must stop before ownership is released", died.await(15, TimeUnit.SECONDS))
        } finally {
            try { service?.send(Message.obtain(null, 2)) } catch (_: Exception) {}
            try { context.unbindService(link) } catch (_: Exception) {}
            instrumentation.runOnMainSync { activity.finish() }; thread.quitSafely()
        }
    }
}
