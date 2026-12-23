package com.cardwatch.app

import android.content.ContentUris
import android.content.ContentValues
import android.content.Intent
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.annotation.RequiresApi
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import kotlin.concurrent.thread

/** Classe a parte: altri plugin dichiarano gia' il FileProvider di base. */
class UpdateFileProvider : FileProvider()

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cardwatch/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "installApk" ->
                        reply(result) { installApk(File(call.argument<String>("path")!!)) }
                    "saveBackup" -> {
                        val name = call.argument<String>("name")!!
                        val content = call.argument<ByteArray>("content")!!
                        val keep = call.argument<Int>("keep")!!
                        // I backup grandi bloccherebbero lo schermo.
                        thread {
                            reply(result) {
                                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                                    false
                                } else {
                                    saveBackup(name, content, keep)
                                    true
                                }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun reply(result: MethodChannel.Result, action: () -> Any?) {
        val outcome = runCatching(action)
        runOnUiThread {
            outcome.fold(
                { result.success(if (it is Unit) null else it) },
                { result.error("device", it.toString(), null) },
            )
        }
    }

    /** Apre l'installazione di Android, che chiede conferma all'utente. */
    private fun installApk(apk: File) {
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", apk)
        startActivity(
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION),
        )
    }

    /** Scrive in Download/CardWatch, che sopravvive alla disinstallazione. */
    @RequiresApi(Build.VERSION_CODES.Q)
    private fun saveBackup(name: String, content: ByteArray, keep: Int) {
        val folder = "${Environment.DIRECTORY_DOWNLOADS}/CardWatch/"
        val downloads = MediaStore.Downloads.EXTERNAL_CONTENT_URI
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(MediaStore.MediaColumns.MIME_TYPE, "application/json")
            put(MediaStore.MediaColumns.RELATIVE_PATH, folder)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val uri = contentResolver.insert(downloads, values)
            ?: throw IOException("Backup non creato")
        try {
            contentResolver.openOutputStream(uri)!!.use { it.write(content) }
            values.clear()
            values.put(MediaStore.MediaColumns.IS_PENDING, 0)
            contentResolver.update(uri, values, null, null)
        } catch (error: Exception) {
            contentResolver.delete(uri, null, null)
            throw error
        }

        // Si vedono solo i file creati da questa installazione.
        val old = mutableListOf<Long>()
        contentResolver.query(
            downloads,
            arrayOf(MediaStore.MediaColumns._ID),
            "${MediaStore.MediaColumns.RELATIVE_PATH} = ? AND " +
                "${MediaStore.MediaColumns.DISPLAY_NAME} LIKE 'cardwatch-auto-%'",
            arrayOf(folder),
            "${MediaStore.MediaColumns._ID} DESC",
        )?.use { while (it.moveToNext()) old.add(it.getLong(0)) }
        for (id in old.drop(keep)) {
            contentResolver.delete(ContentUris.withAppendedId(downloads, id), null, null)
        }
    }
}
