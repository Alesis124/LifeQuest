package es.alesis.lifequest

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import java.security.MessageDigest
import java.util.Locale

/** Only the installed app's public certificate. Never reads an account or a private key. */
internal object SignInSupport {
    @Suppress("DEPRECATION")
    fun signature(context: Context): Map<String, String> {
        val pm = context.packageManager
        val id = context.packageName
        val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            pm.getPackageInfo(id, PackageManager.GET_SIGNING_CERTIFICATES)
        } else {
            pm.getPackageInfo(id, PackageManager.GET_SIGNATURES)
        }
        val signatures = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.signingInfo?.apkContentsSigners
        } else info.signatures
        val signer = requireNotNull(signatures?.singleOrNull()).toByteArray()
        // Fingerprint format required for Google OAuth Android clients.
        val fingerprint = MessageDigest.getInstance("SHA-1").digest(signer)
            .joinToString(":") { String.format(Locale.ROOT, "%02X", it.toInt() and 0xff) }
        return mapOf("package" to id, "version" to (info.versionName ?: ""), "sha1" to fingerprint)
    }

    fun openSettings(context: Context, target: String?): Boolean {
        val page = when (target) {
            "app" -> "settings/general/android:es.alesis.lifequest"
            "providers" -> "authentication/providers"
            else -> return false
        }
        val url = Uri.parse("https://console.firebase.google.com/project/lifequest-alesis/$page")
        return try {
            context.startActivity(Intent(Intent.ACTION_VIEW, url).addCategory(Intent.CATEGORY_BROWSABLE))
            true
        } catch (_: android.content.ActivityNotFoundException) { false }
    }
}
