package es.alesis.lifequest

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Build
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import java.io.File

fun updateFile(context: Context) = File(context.cacheDir, "updates/lifequest.apk")

/** Comprueba el APK descargado antes de abrir el instalador de Android. */
@Suppress("DEPRECATION")
fun checkUpdate(context: Context): String {
    val manager = context.packageManager
    val flags = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES
        else PackageManager.GET_SIGNATURES
    val file = updateFile(context)
    val next = manager.getPackageArchiveInfo(file.path, flags) ?: return "invalid"
    if (next.packageName != context.packageName) return "invalid"
    fun signers(info: PackageInfo): Set<String> {
        val list = if (Build.VERSION.SDK_INT >= 28) info.signingInfo?.apkContentsSigners else info.signatures
        return list?.map { it.toCharsString() }?.toSet() ?: emptySet()
    }
    val offered = signers(next)
    val installed = signers(manager.getPackageInfo(context.packageName, flags))
    // Algunas versiones de Android no leen la firma de un APK sin instalar:
    // en ese caso decide el propio instalador.
    return if (offered.isNotEmpty() && installed.isNotEmpty() && offered != installed) "signature" else "ok"
}

/** Entrega al instalador, solo para leer, el único APK descargado. */
class UpdateProvider : ContentProvider() {
    override fun onCreate() = true
    override fun getType(uri: Uri) = "application/vnd.android.package-archive"
    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        if (mode != "r") throw SecurityException()
        return ParcelFileDescriptor.open(updateFile(context!!), ParcelFileDescriptor.MODE_READ_ONLY)
    }
    override fun query(uri: Uri, projection: Array<out String>?, selection: String?,
                       selectionArgs: Array<out String>?, sortOrder: String?): Cursor {
        val columns: Array<String> = projection?.map { it }?.toTypedArray()
            ?: arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
        val row: Array<Any?> = Array(columns.size) { i ->
            when (columns[i]) {
                OpenableColumns.DISPLAY_NAME -> "LifeQuest.apk"
                OpenableColumns.SIZE -> updateFile(context!!).length()
                else -> null
            }
        }
        return MatrixCursor(columns).apply { addRow(row) }
    }
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?) = 0
    override fun update(uri: Uri, values: ContentValues?, selection: String?,
                        selectionArgs: Array<out String>?) = 0
}
