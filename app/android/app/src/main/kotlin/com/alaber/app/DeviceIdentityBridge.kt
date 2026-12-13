package com.alaber.app

import android.app.Activity
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyInfo
import android.security.keystore.KeyProperties
import android.security.keystore.KeyPermanentlyInvalidatedException
import java.security.UnrecoverableKeyException
import android.util.Base64
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.KeyFactory
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.Signature
import java.security.spec.ECGenParameterSpec
import java.util.concurrent.atomic.AtomicBoolean
import org.json.JSONObject

/** App-private Keystore keys only. No passwords, private-key export, network or financial actions. */
class DeviceIdentityBridge(private val activity: Activity, engine: FlutterEngine) {
    private val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "com.alaber.app/device_identity_v1")
    private val busy = AtomicBoolean(false)
    private var cancellation: CancellationSignal? = null
    private var pending: MethodChannel.Result? = null
    private val prefix = "alaber.identity.p256.v1."
    private val store get() = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    init {
        channel.setMethodCallHandler { call, result ->
            if (Build.VERSION.SDK_INT < 28) {
                result.error("device_identity_unavailable", "Biometric signing requires Android 9 or later", null)
            } else if (busy.get()) {
                result.error("device_identity_busy", "Another device authentication is active", null)
            } else {
                try {
                    val id = call.argument<String>("keyId") ?: ""
                    require(id.matches(Regex("[a-f0-9]{64}")))
                    val alias = prefix + id
                    when (call.method) {
                        "create" -> {
                            if (Build.VERSION.SDK_INT >= 30) {
                                val manager = activity.getSystemService(android.hardware.biometrics.BiometricManager::class.java)
                                when (manager.canAuthenticate(android.hardware.biometrics.BiometricManager.Authenticators.BIOMETRIC_STRONG)) {
                                    android.hardware.biometrics.BiometricManager.BIOMETRIC_SUCCESS -> Unit
                                    android.hardware.biometrics.BiometricManager.BIOMETRIC_ERROR_NONE_ENROLLED -> {
                                        result.error("device_identity_not_enrolled", "Set up biometrics", null)
                                        return@setMethodCallHandler
                                    }
                                    else -> {
                                        result.error("device_identity_unavailable", "Biometrics unavailable", null)
                                        return@setMethodCallHandler
                                    }
                                }
                            }
                            require(!store.containsAlias(alias))
                            val generator = KeyPairGenerator.getInstance(KeyProperties.KEY_ALGORITHM_EC, "AndroidKeyStore")
                            val builder = KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_SIGN or KeyProperties.PURPOSE_VERIFY)
                                .setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1"))
                                .setDigests(KeyProperties.DIGEST_SHA256)
                                .setUserAuthenticationRequired(true)
                                .setInvalidatedByBiometricEnrollment(true)
                            if (Build.VERSION.SDK_INT >= 30) {
                                builder.setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG or KeyProperties.AUTH_DEVICE_CREDENTIAL)
                            } else {
                                @Suppress("DEPRECATION")
                                builder.setUserAuthenticationValidityDurationSeconds(-1)
                            }
                            generator.initialize(builder.build())
                            val pair = generator.generateKeyPair()
                            require(pair.private.encoded == null)
                            val info = KeyFactory.getInstance(pair.private.algorithm, "AndroidKeyStore")
                                .getKeySpec(pair.private, KeyInfo::class.java)
                            result.success(mapOf("keyId" to id, "publicKey" to encode(pair.public.encoded),
                                "hardwareBacked" to info.isInsideSecureHardware,
                                "userAuthenticationRequired" to info.isUserAuthenticationRequired,
                                "privateKeyExported" to false))
                        }
                        "sign" -> {
                            val encoded = call.argument<String>("challenge") ?: ""
                            require(encoded.length in 1..4096)
                            val message = Base64.decode(encoded, Base64.NO_WRAP)
                            require(message.size in 1..2048 && encode(message) == encoded)
                            val text = message.toString(Charsets.UTF_8)
                            require(text.toByteArray(Charsets.UTF_8).contentEquals(message))
                            val challenge = JSONObject(text)
                            require(challenge.length() == 7 && challenge.getString("protocol") == "device-identity-challenge-v1")
                            require(challenge.getString("key_id") == id)
                            require(challenge.getString("account").matches(Regex("local-account:[a-f0-9]{64}")))
                            require(challenge.getString("action") in listOf("enroll", "login", "recover", "revoke", "rotate_recovery"))
                            require(challenge.get("revision") is Number && challenge.getLong("revision") > 0)
                            require(challenge.getString("nonce").matches(Regex("[a-f0-9]{64}")))
                            val remaining = challenge.getLong("expires_at") - System.currentTimeMillis()
                            require(remaining in 1L..120000L)
                            val signature = Signature.getInstance("SHA256withECDSA")
                            val privateKey = store.getKey(alias, null) as? java.security.PrivateKey
                            if (privateKey == null) {
                                result.error("device_identity_key_unavailable", "Device key unavailable", null)
                                return@setMethodCallHandler
                            }
                            signature.initSign(privateKey)
                            val publicKey = store.getCertificate(alias).publicKey.encoded
                            busy.set(true)
                            val signal = CancellationSignal()
                            cancellation = signal
                            pending = result
                            val promptBuilder = BiometricPrompt.Builder(activity)
                                .setTitle("تأكيد الدخول")
                            val pinAllowed = if (Build.VERSION.SDK_INT >= 30) {
                                val info = KeyFactory.getInstance(privateKey.algorithm, "AndroidKeyStore")
                                    .getKeySpec(privateKey, KeyInfo::class.java)
                                info.userAuthenticationType and KeyProperties.AUTH_DEVICE_CREDENTIAL != 0
                            } else false
                            if (Build.VERSION.SDK_INT >= 30 && pinAllowed) {
                                promptBuilder.setAllowedAuthenticators(
                                    android.hardware.biometrics.BiometricManager.Authenticators.BIOMETRIC_STRONG or
                                    android.hardware.biometrics.BiometricManager.Authenticators.DEVICE_CREDENTIAL)
                            } else {
                                if (Build.VERSION.SDK_INT >= 30) {
                                    promptBuilder.setAllowedAuthenticators(android.hardware.biometrics.BiometricManager.Authenticators.BIOMETRIC_STRONG)
                                }
                                promptBuilder.setNegativeButton("إلغاء", activity.mainExecutor) { _, _ ->
                                    fail("device_identity_cancelled", signal)
                                }
                            }
                            val prompt = promptBuilder.build()
                            prompt.authenticate(BiometricPrompt.CryptoObject(signature), signal, activity.mainExecutor,
                                object : BiometricPrompt.AuthenticationCallback() {
                                    override fun onAuthenticationError(code: Int, message: CharSequence) {
                                        fail(when (code) {
                                            BiometricPrompt.BIOMETRIC_ERROR_CANCELED, BiometricPrompt.BIOMETRIC_ERROR_USER_CANCELED -> "device_identity_cancelled"
                                            BiometricPrompt.BIOMETRIC_ERROR_LOCKOUT, BiometricPrompt.BIOMETRIC_ERROR_LOCKOUT_PERMANENT -> "device_identity_locked"
                                            BiometricPrompt.BIOMETRIC_ERROR_NO_BIOMETRICS -> "device_identity_not_enrolled"
                                            BiometricPrompt.BIOMETRIC_ERROR_HW_UNAVAILABLE, BiometricPrompt.BIOMETRIC_ERROR_HW_NOT_PRESENT -> "device_identity_unavailable"
                                            else -> "device_identity_authentication_failed"
                                        }, signal)
                                    }
                                    override fun onAuthenticationSucceeded(auth: BiometricPrompt.AuthenticationResult) {
                                        if (cancellation !== signal) return
                                        try {
                                            val signer = auth.cryptoObject?.signature ?: error("missing_crypto_operation")
                                            signer.update(message)
                                            val proof = signer.sign()
                                            complete(mapOf("keyId" to id, "publicKey" to encode(publicKey),
                                                "signature" to encode(proof)), signal)
                                        } catch (_: Exception) { fail("device_identity_signing_failed", signal) }
                                    }
                                })
                        }
                        "delete" -> {
                            store.deleteEntry(alias)
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: Exception) {
                    val unavailable = call.method == "sign" &&
                        (error is KeyPermanentlyInvalidatedException || error is UnrecoverableKeyException)
                    val code = if (unavailable) "device_identity_key_unavailable" else "device_identity_failed"
                    if (pending != null) fail(code)
                    else result.error(code, "Device identity operation failed", null)
                }
            }
        }
    }

    private fun encode(bytes: ByteArray) = Base64.encodeToString(bytes, Base64.NO_WRAP)
    // An older prompt can deliver callbacks after cancel() and a new request.
    // It must not finish the current request. All callbacks use the main executor.
    private fun complete(value: Map<String, Any>, signal: CancellationSignal) {
        if (cancellation !== signal || !busy.compareAndSet(true, false)) return
        val result = pending
        pending = null
        cancellation = null
        result?.success(value)
    }
    private fun fail(code: String, expected: CancellationSignal? = cancellation) {
        if (expected == null || cancellation !== expected || !busy.compareAndSet(true, false)) return
        val result = pending
        pending = null
        val signal = cancellation
        cancellation = null
        signal?.cancel()
        result?.error(code, "Device authentication did not complete", null)
    }
    fun cancel() { if (busy.get()) fail("device_identity_cancelled") }
    fun close() { cancel(); channel.setMethodCallHandler(null) }
}
