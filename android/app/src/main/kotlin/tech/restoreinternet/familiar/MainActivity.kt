package tech.restoreinternet.familiar

import android.content.ClipData
import android.content.Intent
import androidx.core.content.FileProvider
import java.io.File
import java.util.UUID
import java.util.concurrent.Executors
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyInfo
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.security.KeyFactory
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.MessageDigest
import java.security.PrivateKey
import java.security.Signature
import java.security.spec.ECGenParameterSpec

// Intentionally off in every current build; a separately reviewed physical
// lab build must explicitly open this gate. No intent extra or Dart flag.
private const val ENABLE_HARDWARE_KEY_LAB = false
private const val CHANNEL = "tech.restoreinternet.familiar/pairing_key_v1"

class MainActivity : FlutterActivity() {
    private var keyChannel: MethodChannel? = null
    private var diagnosticChannel: MethodChannel? = null
    private var appearanceChannel: MethodChannel? = null
    private val appearanceExecutor = Executors.newSingleThreadExecutor()
    private var keyBridge: PairingKeyBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        diagnosticChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger,
            "tech.restoreinternet.familiar/diagnostic_share_v1").also {
            it.setMethodCallHandler { call, result ->
                val bytes = call.arguments as? ByteArray
                if (call.method != "share" || bytes == null || bytes.isEmpty() ||
                    bytes.size > 48 * 1024 || isFinishing || isDestroyed || !hasWindowFocus()) {
                    result.success(false)
                } else {
                    var created: File? = null
                    val launched = try {
                        val folder = File(cacheDir, "diagnostic-shares")
                        check(folder.isDirectory || folder.mkdir())
                        // Limit previous temp reports. Never traverse outside this private directory.
                        val now = System.currentTimeMillis()
                        val files = folder.listFiles() ?: error("unavailable")
                        files.filter { it.isFile && it.name.matches(Regex("report-[a-f0-9-]{36}\\.json")) &&
                            now - it.lastModified() > 60 * 60 * 1000 }.forEach { it.delete() }
                        check((folder.listFiles()?.size ?: Int.MAX_VALUE) < 8)
                        val file = File(folder, "report-" + UUID.randomUUID().toString() + ".json")
                        check(file.createNewFile())
                        created = file
                        file.writeBytes(bytes)
                        val uri = FileProvider.getUriForFile(this, packageName + ".diagnostic-share", file)
                        val send = Intent(Intent.ACTION_SEND).apply {
                            type = "application/json"
                            putExtra(Intent.EXTRA_STREAM, uri)
                            clipData = ClipData.newRawUri("Familiar diagnostics", uri)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        check(!isFinishing && !isDestroyed && hasWindowFocus())
                        startActivity(Intent.createChooser(send, null))
                        true
                    } catch (_: Exception) {
                        // Only the file owned by this attempt; never remove a
                        // prior report that an accepted chooser may still read.
                        try { created?.delete() } catch (_: Exception) {}
                        false
                    }
                    result.success(launched)
                }
            }
        }
        if (packageName == "tech.restoreinternet.familiar.demo") {
            appearanceChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger,
                "tech.restoreinternet.familiar/appearance_preference_v1").also { channel ->
                channel.setMethodCallHandler { call, result ->
                    val mode = call.arguments as? String
                    val valid = setOf("system", "light", "dark")
                    if (isFinishing || isDestroyed) {
                        result.error("unavailable", null, null)
                    } else if (call.method != "read" && call.method != "write") {
                        result.notImplemented()
                    } else if ((call.method == "read" && call.arguments != null) ||
                        (call.method == "write" && (mode == null || mode !in valid))) {
                        result.error("invalid", null, null)
                    } else {
                        try {
                            appearanceExecutor.execute {
                                try {
                                    val prefs = applicationContext.getSharedPreferences("familiar_appearance_v1", MODE_PRIVATE)
                                    val key = "familiar.appearance.mode.v1"
                                    val value = if (call.method == "read") {
                                        prefs.getString(key, null)?.takeIf { it in valid }
                                    } else {
                                        prefs.edit().putString(key, mode).commit()
                                    }
                                    runOnUiThread { result.success(value) }
                                } catch (_: Exception) {
                                    runOnUiThread { result.error("unavailable", null, null) }
                                }
                            }
                        } catch (_: Exception) { result.error("unavailable", null, null) }
                    }
                }
            }
        }
        val bridge = PairingKeyBridge(this)
        keyBridge = bridge
        keyChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).also {
            it.setMethodCallHandler(bridge::handle)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        diagnosticChannel?.setMethodCallHandler(null)
        diagnosticChannel = null
        appearanceChannel?.setMethodCallHandler(null)
        appearanceChannel = null
        keyBridge?.close()
        keyChannel?.setMethodCallHandler(null)
        keyBridge = null
        keyChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onDestroy() {
        appearanceExecutor.shutdown()
        keyBridge?.close()
        super.onDestroy()
    }
}

private class PairingKeyBridge(private val activity: FlutterActivity) {
    private val aliasPattern = Regex("^familiar\\.pairing\\.v1\\.[a-f0-9]{32}$")
    private val digestPattern = Regex("^[a-f0-9]{64}$")
    private val prefix = "Assistessa/Familiar/Pairing/v1\u0000".toByteArray(Charsets.US_ASCII)
    private var pending: MethodChannel.Result? = null
    private var cancellation: CancellationSignal? = null

    private class Denied(val code: String) : Exception()
    private data class KeyRef(val privateKey: PrivateKey, val publicDer: ByteArray)

    fun close() {
        val result = pending
        pending = null
        cancellation?.cancel()
        cancellation = null
        result?.error("cancelled", null, null)
    }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (!ENABLE_HARDWARE_KEY_LAB || Build.VERSION.SDK_INT < 30 ||
            activity.isFinishing || activity.isDestroyed || !activity.hasWindowFocus()
        ) {
            result.error("unavailable", null, null)
            return
        }
        if (pending != null) {
            result.error("busy", null, null)
            return
        }
        try {
            val method = call.method
            val args = call.arguments as? Map<*, *> ?: throw Denied("invalid")
            val expectedFields = when (method) {
                "create" -> setOf("alias")
                "publicKey", "delete" -> setOf("alias", "expected_fingerprint")
                "sign" -> setOf("alias", "expected_fingerprint", "payload")
                else -> throw Denied("invalid")
            }
            if (args.keys != expectedFields) throw Denied("invalid")
            val alias = args["alias"] as? String ?: throw Denied("invalid")
            if (!aliasPattern.matches(alias)) throw Denied("invalid")
            val expected = args["expected_fingerprint"] as? String
            if (method != "create" && (expected == null || !digestPattern.matches(expected))) {
                throw Denied("invalid")
            }
            val payload = if (method == "sign") {
                val bytes = args["payload"] as? ByteArray ?: throw Denied("invalid")
                if (bytes.size <= prefix.size || bytes.size > 2048 ||
                    !bytes.copyOfRange(0, prefix.size).contentEquals(prefix)
                ) throw Denied("invalid")
                bytes.copyOf()
            } else null
            val manager = activity.getSystemService(BiometricManager::class.java)
            if (manager.canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_STRONG) !=
                BiometricManager.BIOMETRIC_SUCCESS
            ) throw Denied("unavailable")
            val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
            if (method == "create" && store.containsAlias(alias)) throw Denied("exists")
            val existing = if (method == "create") null else checkedKey(store, alias, expected!!)
            if (method == "publicKey") {
                result.success(publicResult(alias, existing!!.publicDer))
                return
            }
            val signature = if (method == "sign") {
                Signature.getInstance("SHA256withECDSA").apply { initSign(existing!!.privateKey) }
            } else null
            val prompt = BiometricPrompt.Builder(activity)
                .setTitle("Familiar pairing key")
                .setSubtitle(when (method) {
                    "create" -> "Create a hardware-protected pairing key"
                    "delete" -> "Delete the selected pairing key"
                    else -> "Authorize this pairing signature"
                })
                .setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG)
                .setNegativeButton("Cancel", activity.mainExecutor) { _, _ -> close() }
                .build()
            val signal = CancellationSignal()
            pending = result
            cancellation = signal
            val callback = object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                    if (pending !== result) return
                    pending = null
                    cancellation = null
                    result.error("cancelled", null, null)
                }
                override fun onAuthenticationSucceeded(auth: BiometricPrompt.AuthenticationResult) {
                    if (pending !== result) return
                    pending = null
                    cancellation = null
                    try {
                        if (activity.isFinishing || activity.isDestroyed) throw Denied("cancelled")
                        val response = when (method) {
                            "create" -> {
                                if (store.containsAlias(alias)) throw Denied("exists")
                                var created = false
                                try {
                                    val generator = KeyPairGenerator.getInstance("EC", "AndroidKeyStore")
                                    generator.initialize(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_SIGN)
                                        .setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1"))
                                        .setDigests(KeyProperties.DIGEST_SHA256)
                                        .setUserAuthenticationRequired(true)
                                        .setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG)
                                        .setInvalidatedByBiometricEnrollment(true)
                                        .build())
                                    generator.generateKeyPair()
                                    created = true
                                    publicResult(alias, checkedKey(store, alias, null).publicDer)
                                } catch (e: Exception) {
                                    if (created) store.deleteEntry(alias)
                                    throw e
                                }
                            }
                            "delete" -> {
                                checkedKey(store, alias, expected!!)
                                store.deleteEntry(alias)
                                if (store.containsAlias(alias)) throw Denied("unavailable")
                                mapOf("alias" to alias, "deleted" to true)
                            }
                            "sign" -> {
                                if (auth.cryptoObject?.signature !== signature || signature == null) {
                                    throw Denied("denied")
                                }
                                signature.update(payload!!)
                                val der = signature.sign()
                                if (der.size !in 8..72) throw Denied("unavailable")
                                publicResult(alias, existing!!.publicDer) + ("signature_der" to der)
                            }
                            else -> throw Denied("invalid")
                        }
                        result.success(response)
                    } catch (e: Exception) {
                        fail(result, e)
                    } finally {
                        payload?.fill(0)
                    }
                }
            }
            if (signature != null) {
                prompt.authenticate(BiometricPrompt.CryptoObject(signature), signal, activity.mainExecutor, callback)
            } else {
                prompt.authenticate(signal, activity.mainExecutor, callback)
            }
        } catch (e: Exception) {
            if (pending === result) {
                pending = null
                cancellation?.cancel()
                cancellation = null
            }
            fail(result, e)
        }
    }

    private fun checkedKey(store: KeyStore, alias: String, expected: String?): KeyRef {
        val privateKey = store.getKey(alias, null) as? PrivateKey ?: throw Denied("missing")
        val info = KeyFactory.getInstance(privateKey.algorithm, "AndroidKeyStore")
            .getKeySpec(privateKey, KeyInfo::class.java)
        // Do not accept a software-backed key or a non-per-use auth policy.
        if (info.keySize != 256 || info.purposes != KeyProperties.PURPOSE_SIGN ||
            !info.isInsideSecureHardware || !info.isUserAuthenticationRequired ||
            !info.isUserAuthenticationRequirementEnforcedBySecureHardware ||
            info.userAuthenticationValidityDurationSeconds > 0 ||
            info.userAuthenticationType != KeyProperties.AUTH_BIOMETRIC_STRONG ||
            info.digests.toSet() != setOf(KeyProperties.DIGEST_SHA256)
        ) throw Denied("unavailable")
        val key = store.getCertificate(alias)?.publicKey ?: throw Denied("missing")
        val der = key.encoded ?: throw Denied("unavailable")
        val header = byteArrayOf(0x30,0x59,0x30,0x13,0x06,0x07,0x2a,0x86.toByte(),0x48,0xce.toByte(),
            0x3d,0x02,0x01,0x06,0x08,0x2a,0x86.toByte(),0x48,0xce.toByte(),0x3d,0x03,0x01,0x07,
            0x03,0x42,0x00,0x04)
        if (key.algorithm != "EC" || der.size != 91 ||
            !der.copyOfRange(0, header.size).contentEquals(header)
        ) throw Denied("unavailable")
        val fingerprint = MessageDigest.getInstance("SHA-256").digest(der)
            .joinToString("") { "%02x".format(it.toInt() and 0xff) }
        if (expected != null && fingerprint != expected) throw Denied("mismatch")
        return KeyRef(privateKey, der)
    }

    private fun publicResult(alias: String, der: ByteArray): Map<String, Any> =
        mapOf("alias" to alias, "public_spki_der" to der)

    private fun fail(result: MethodChannel.Result, exception: Exception) {
        val code = when (exception) {
            is Denied -> exception.code
            is KeyPermanentlyInvalidatedException -> "invalidated"
            else -> "unavailable"
        }
        result.error(code, null, null)
    }
}
