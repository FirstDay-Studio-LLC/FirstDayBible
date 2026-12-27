package app.firstdaystudio.bible

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.security.KeyStore
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private var pendingResult: MethodChannel.Result? = null
    private var pendingContent: String? = null
    private var pendingCacheMaxBytes: Long = MAX_CACHE_FILE_BYTES

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "saveTextFile" -> {
                    val fileName = call.argument<String>("fileName") ?: "backup.fdbak.json"
                    val content = call.argument<String>("content") ?: ""
                    startSaveTextFile(fileName, content, result)
                }
                "openBinaryFileToCache" -> {
                    val maxBytes = call.argument<Number>("maxBytes")?.toLong() ?: MAX_CACHE_FILE_BYTES
                    pendingCacheMaxBytes = maxBytes.coerceIn(1L, MAX_CACHE_FILE_BYTES)
                    startOpenFile(result)
                }
                "freeSpaceBytes" -> result.success(filesDir.usableSpace)
                else -> result.notImplemented()
            }
        }
        ioExecutor.execute { removeOldGoogleDriveSignIn() }
    }

    /// Google Drive backup was removed in 1.1.1. Deletes the sign-in that
    /// earlier builds may have stored on this device.
    private fun removeOldGoogleDriveSignIn() {
        try {
            getSharedPreferences(OLD_DRIVE_PREFS, Context.MODE_PRIVATE).edit().clear().commit()
            deleteSharedPreferences(OLD_DRIVE_PREFS)
        } catch (_: Exception) {
        }
        try {
            val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
            if (keyStore.containsAlias(OLD_DRIVE_KEY_ALIAS)) {
                keyStore.deleteEntry(OLD_DRIVE_KEY_ALIAS)
            }
        } catch (_: Exception) {
        }
    }


    private fun startSaveTextFile(
        fileName: String,
        content: String,
        result: MethodChannel.Result,
    ) {
        if (pendingResult != null) {
            result.error("BUSY", "Another file picker is already open.", null)
            return
        }
        pendingResult = result
        pendingContent = content
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "application/json"
            putExtra(Intent.EXTRA_TITLE, fileName)
        }
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQUEST_SAVE_FILE)
        } catch (e: Exception) {
            pendingResult = null
            pendingContent = null
            result.error("UNAVAILABLE", "No file picker is available.", e.message)
        }
    }

    private fun startOpenFile(result: MethodChannel.Result) {
        if (pendingResult != null) {
            result.error("BUSY", "Another file picker is already open.", null)
            return
        }
        pendingResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
        }
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQUEST_OPEN_FILE_TO_CACHE)
        } catch (e: Exception) {
            pendingResult = null
            result.error("UNAVAILABLE", "No file picker is available.", e.message)
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            REQUEST_SAVE_FILE -> handleSaveResult(resultCode, data?.data)
            REQUEST_OPEN_FILE_TO_CACHE -> handleOpenToCacheResult(resultCode, data?.data)
        }
    }

    private fun handleSaveResult(resultCode: Int, uri: Uri?) {
        val result = pendingResult ?: return
        val content = pendingContent ?: ""
        pendingResult = null
        pendingContent = null
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(false)
            return
        }
        ioExecutor.execute {
            try {
                contentResolver.openOutputStream(uri, "wt")?.use { out ->
                    out.write(content.toByteArray(Charsets.UTF_8))
                    out.flush()
                } ?: throw IllegalStateException("Could not open destination file.")
                runOnUiThread { result.success(true) }
            } catch (e: Exception) {
                runOnUiThread {
                    result.error("IO_ERROR", "Could not save backup file.", e.message)
                }
            }
        }
    }

    /// Copies the picked file into cache/imports in 64 KB chunks, so files of
    /// hundreds of megabytes never sit in memory. Answers {path, size}.
    private fun handleOpenToCacheResult(resultCode: Int, uri: Uri?) {
        val result = pendingResult ?: return
        val maxBytes = pendingCacheMaxBytes
        pendingResult = null
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        ioExecutor.execute {
            val dir = File(cacheDir, "imports")
            var target: File? = null
            try {
                dir.mkdirs()
                // Earlier imports that were interrupted.
                dir.listFiles()?.forEach { it.delete() }
                val declared = declaredSize(uri)
                if (declared != null && declared > maxBytes) {
                    runOnUiThread { result.error("TOO_LARGE", "File is too large.", null) }
                    return@execute
                }
                if (declared != null && declared + SPACE_MARGIN_BYTES > dir.usableSpace) {
                    runOnUiThread { result.error("NO_SPACE", "Not enough free space.", null) }
                    return@execute
                }
                val file = File(dir, "import-${System.currentTimeMillis()}.bin")
                target = file
                var total = 0L
                contentResolver.openInputStream(uri)?.use { input ->
                    FileOutputStream(file).use { output ->
                        val buffer = ByteArray(64 * 1024)
                        while (true) {
                            val count = input.read(buffer)
                            if (count < 0) break
                            total += count
                            if (total > maxBytes) {
                                throw TooLargeException()
                            }
                            output.write(buffer, 0, count)
                        }
                        output.fd.sync()
                    }
                } ?: throw IllegalStateException("Could not open selected file.")
                val size = total
                val path = file.absolutePath
                runOnUiThread { result.success(mapOf("path" to path, "size" to size)) }
            } catch (e: TooLargeException) {
                target?.delete()
                runOnUiThread { result.error("TOO_LARGE", "File is too large.", null) }
            } catch (e: IOException) {
                target?.delete()
                val noSpace = dir.usableSpace < SPACE_MARGIN_BYTES
                runOnUiThread {
                    if (noSpace) {
                        result.error("NO_SPACE", "Not enough free space.", null)
                    } else {
                        result.error("IO_ERROR", "Could not read the file.", e.message)
                    }
                }
            } catch (e: Exception) {
                target?.delete()
                runOnUiThread { result.error("IO_ERROR", "Could not read the file.", e.message) }
            }
        }
    }

    private fun declaredSize(uri: Uri): Long? {
        return try {
            contentResolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)?.use { cursor ->
                val column = cursor.getColumnIndex(OpenableColumns.SIZE)
                if (column >= 0 && cursor.moveToFirst() && !cursor.isNull(column)) {
                    cursor.getLong(column)
                } else {
                    null
                }
            }
        } catch (_: Exception) {
            null
        }
    }

    private class TooLargeException : Exception()

    override fun onDestroy() {
        ioExecutor.shutdown()
        super.onDestroy()
    }

    companion object {
        private const val CHANNEL_NAME = "app.firstdaystudio.bible/files"
        private const val OLD_DRIVE_PREFS = "firstday_drive_auth"
        private const val OLD_DRIVE_KEY_ALIAS = "firstday_drive_token_key"
        private const val REQUEST_SAVE_FILE = 4101
        private const val REQUEST_OPEN_FILE_TO_CACHE = 4104
        private const val MAX_CACHE_FILE_BYTES = 512L * 1024 * 1024
        private const val SPACE_MARGIN_BYTES = 64L * 1024 * 1024
    }
}
