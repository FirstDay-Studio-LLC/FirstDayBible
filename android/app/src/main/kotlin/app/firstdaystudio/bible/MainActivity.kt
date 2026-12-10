package app.firstdaystudio.bible

import android.app.Activity
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private var pendingResult: MethodChannel.Result? = null
    private var pendingContent: String? = null
    private var pendingMaxBytes: Int = DEFAULT_MAX_BYTES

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
                "openTextFile" -> {
                    val maxBytes = call.argument<Int>("maxBytes") ?: DEFAULT_MAX_BYTES
                    startOpenFile(maxBytes, REQUEST_OPEN_FILE, textOnly = true, result = result)
                }
                "openBinaryFile" -> {
                    val maxBytes = call.argument<Int>("maxBytes") ?: DEFAULT_MAX_BYTES
                    startOpenFile(maxBytes, REQUEST_OPEN_BINARY_FILE, textOnly = false, result = result)
                }
                else -> result.notImplemented()
            }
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

    private fun startOpenFile(
        maxBytes: Int,
        requestCode: Int,
        textOnly: Boolean,
        result: MethodChannel.Result,
    ) {
        if (pendingResult != null) {
            result.error("BUSY", "Another file picker is already open.", null)
            return
        }
        pendingResult = result
        pendingMaxBytes = maxBytes.coerceAtLeast(1)
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            if (textOnly) {
                putExtra(
                    Intent.EXTRA_MIME_TYPES,
                    arrayOf("application/json", "text/plain", "application/octet-stream"),
                )
            }
        }
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, requestCode)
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
            REQUEST_OPEN_FILE -> handleOpenResult(resultCode, data?.data, asText = true)
            REQUEST_OPEN_BINARY_FILE -> handleOpenResult(resultCode, data?.data, asText = false)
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
                contentResolver.openOutputStream(uri)?.use { out ->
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

    private fun handleOpenResult(resultCode: Int, uri: Uri?, asText: Boolean) {
        val result = pendingResult ?: return
        val maxBytes = pendingMaxBytes
        pendingResult = null
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        ioExecutor.execute {
            try {
                val bytes = readBounded(uri, maxBytes)
                if (bytes == null) {
                    runOnUiThread {
                        result.error("TOO_LARGE", "Backup file is too large.", null)
                    }
                    return@execute
                }
                if (asText) {
                    val text = bytes.toString(Charsets.UTF_8)
                    runOnUiThread { result.success(text) }
                } else {
                    runOnUiThread { result.success(bytes) }
                }
            } catch (e: Exception) {
                runOnUiThread {
                    result.error("IO_ERROR", "Could not read backup file.", e.message)
                }
            }
        }
    }

    private fun readBounded(uri: Uri, maxBytes: Int): ByteArray? {
        contentResolver.openInputStream(uri)?.use { input ->
            val output = ByteArrayOutputStream()
            val buffer = ByteArray(16 * 1024)
            var total = 0
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                total += count
                if (total > maxBytes) return null
                output.write(buffer, 0, count)
            }
            return output.toByteArray()
        } ?: throw IllegalStateException("Could not open selected file.")
    }

    override fun onDestroy() {
        ioExecutor.shutdown()
        super.onDestroy()
    }

    companion object {
        private const val CHANNEL_NAME = "app.firstdaystudio.bible/files"
        private const val REQUEST_SAVE_FILE = 4101
        private const val REQUEST_OPEN_FILE = 4102
        private const val REQUEST_OPEN_BINARY_FILE = 4103
        private const val DEFAULT_MAX_BYTES = 48 * 1024 * 1024
    }
}
