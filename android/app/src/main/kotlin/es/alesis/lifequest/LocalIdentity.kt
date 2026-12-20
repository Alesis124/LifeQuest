package es.alesis.lifequest

import android.app.KeyguardManager
import android.content.Context
import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import io.flutter.plugin.common.MethodCall
import java.security.KeyFactory
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.MessageDigest
import java.security.PrivateKey
import java.security.SecureRandom
import java.security.Signature
import java.security.spec.ECGenParameterSpec
import java.security.spec.X509EncodedKeySpec
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.PBEKeySpec

/** The local startup password is separate from Firebase and from the public card. */
class LocalIdentity(private val context: Context) {
    private val prefs = context.getSharedPreferences("private_lq", Context.MODE_PRIVATE)
    private val flags = Base64.NO_PADDING or Base64.NO_WRAP or Base64.URL_SAFE
    private fun encode(b: ByteArray) = Base64.encodeToString(b, flags)
    private fun decode(s: String) = Base64.decode(s, flags)
    private val alias = "lifequest.friends.1"
    private val store by lazy { KeyStore.getInstance("AndroidKeyStore").apply { load(null) } }

    private fun derive(password: String, salt: ByteArray): ByteArray {
        require(Build.VERSION.SDK_INT >= 26 && password.length <= 256)
        val spec = PBEKeySpec(password.toCharArray(), salt, 600000, 256)
        return try {
            SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).encoded
        } finally { spec.clearPassword() }
    }

    private fun matches(password: String): Boolean {
        val record = prefs.getString("lock", null) ?: return false
        val pieces = record.split('.')
        return MessageDigest.isEqual(decode(pieces[1]), derive(password, decode(pieces[0])))
    }

    fun clearLock() = prefs.edit().remove("lock").commit()

    private fun keyId(): String {
        if (!store.containsAlias(alias)) {
            KeyPairGenerator.getInstance(KeyProperties.KEY_ALGORITHM_EC, "AndroidKeyStore").apply {
                initialize(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_SIGN or KeyProperties.PURPOSE_VERIFY)
                    .setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1"))
                    .setDigests(KeyProperties.DIGEST_SHA256).build())
                generateKeyPair()
            }
        }
        return encode(store.getCertificate(alias).publicKey.encoded)
    }

    private fun sign(body: String): String {
        require(body.length in 1..900)
        val header = "LQ2." + keyId() + "." + encode(body.toByteArray())
        val proof = Signature.getInstance("SHA256withECDSA").run {
            initSign(store.getKey(alias, null) as PrivateKey)
            update(header.toByteArray())
            sign()
        }
        return header + "." + encode(proof)
    }

    private fun readCard(value: String): Map<String, String> {
        require(value.length in 1..2200)
        val p = value.split('.')
        require(p.size == 4 && p[0] == "LQ2" && p[1].length <= 180 && p[3].length <= 120)
        val key = KeyFactory.getInstance("EC").generatePublic(X509EncodedKeySpec(decode(p[1])))
        val canonical = encode(key.encoded)
        require(canonical == p[1] && canonical != keyId())
        check(Signature.getInstance("SHA256withECDSA").run {
            initVerify(key)
            update(value.substringBeforeLast('.').toByteArray())
            verify(decode(p[3]))
        })
        return mapOf("id" to canonical, "data" to String(decode(p[2]), Charsets.UTF_8))
    }

    // Invoked on the serial I/O executor. Never log MethodCall arguments.
    fun handle(call: MethodCall): Any = when (call.method) {
        "hasLock" -> prefs.contains("lock")
        "unlock" -> matches(call.arguments as String)
        "setLock" -> {
            val old = call.argument<String>("old") ?: ""
            val next = call.argument<String>("next") ?: ""
            if (prefs.contains("lock") && !matches(old)) false
            else if (next.isEmpty()) clearLock()
            else {
                check(context.getSystemService(KeyguardManager::class.java).isDeviceSecure) { "lockscreen" }
                require(next.length in 8..256)
                val salt = ByteArray(16).also { SecureRandom().nextBytes(it) }
                val record = encode(salt) + "." + encode(derive(next, salt))
                check(prefs.edit().putString("lock", record).commit()) { "storage" }
                true
            }
        }
        "signCard" -> sign(call.arguments as String)
        "readCard" -> readCard(call.arguments as String)
        else -> throw IllegalArgumentException()
    }
}
