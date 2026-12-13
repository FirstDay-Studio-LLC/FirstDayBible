package app.firstdaystudio.bible

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.security.KeyStore
import java.util.concurrent.Executors
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterActivity() {
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private var pendingResult: MethodChannel.Result? = null
    private var pendingContent: String? = null
    private var pendingMaxBytes: Int = DEFAULT_MAX_BYTES
    private var pendingCacheMaxBytes: Long = MAX_CACHE_FILE_BYTES

    private var pendingAuthResult: MethodChannel.Result? = null
    private var pendingCallbackScheme: String? = null
    private var authPaused: Boolean = false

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
                "openBinaryFileToCache" -> {
                    val maxBytes = call.argument<Number>("maxBytes")?.toLong() ?: MAX_CACHE_FILE_BYTES
                    pendingCacheMaxBytes = maxBytes.coerceIn(1L, MAX_CACHE_FILE_BYTES)
                    startOpenFile(Int.MAX_VALUE, REQUEST_OPEN_FILE_TO_CACHE, textOnly = false, result = result)
                }
                "freeSpaceBytes" -> result.success(filesDir.usableSpace)
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            AUTH_CHANNEL_NAME,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "authorize" -> {
                    val authUrl = call.argument<String>("authUrl") ?: ""
                    val callbackScheme = call.argument<String>("callbackScheme") ?: ""
                    startOAuthSession(authUrl, callbackScheme, result)
                }
                "readRefreshToken" -> result.success(readEncryptedToken())
                "writeRefreshToken" -> {
                    val token = call.argument<String>("token") ?: ""
                    if (writeEncryptedToken(token)) {
                        result.success(null)
                    } else {
                        result.error("STORAGE_ERROR", "Could not store Google Drive token.", null)
                    }
                }
                "deleteRefreshToken" -> {
                    deleteEncryptedToken()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun startOAuthSession(
        authUrl: String,
        callbackScheme: String,
        result: MethodChannel.Result,
    ) {
        if (pendingAuthResult != null) {
            result.error("BUSY", "Google sign-in is already open.", null)
            return
        }
        if (authUrl.isBlank() || callbackScheme.isBlank()) {
            result.error("INVALID_ARGS", "Missing authorization parameters.", null)
            return
        }
        pendingAuthResult = result
        pendingCallbackScheme = callbackScheme
        authPaused = false
        try {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(authUrl))
            startActivity(intent)
        } catch (e: Exception) {
            pendingAuthResult = null
            pendingCallbackScheme = null
            result.error("UNAVAILABLE", "No browser is available for sign-in.", e.message)
        }
    }

    override fun onNewIntent(intent: Intent) {
        val data = intent.data
        val expectedScheme = pendingCallbackScheme
        val authResult = pendingAuthResult
        if (authResult != null && expectedScheme != null && data?.scheme == expectedScheme) {
            pendingAuthResult = null
            pendingCallbackScheme = null
            authPaused = false
            authResult.success(data.toString())
            return
        }
        super.onNewIntent(intent)
    }

    override fun onPause() {
        super.onPause()
        if (pendingAuthResult != null) {
            authPaused = true
        }
    }

    override fun onResume() {
        super.onResume()
        if (authPaused && pendingAuthResult != null) {
            val authResult = pendingAuthResult
            pendingAuthResult = null
            pendingCallbackScheme = null
            authPaused = false
            authResult?.success(null)
        }
    }

    private fun getOrCreateAesKey(): SecretKey {
        val keyStore = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
        val existing = keyStore.getKey(KEY_ALIAS, null) as? SecretKey
        if (existing != null) return existing
        val spec = KeyGenParameterSpec.Builder(
            KEY_ALIAS,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .build()
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, ANDROID_KEYSTORE).run {
            init(spec)
            generateKey()
        }
    }

    private fun writeEncryptedToken(token: String): Boolean {
        return try {
            val cipher = Cipher.getInstance(AES_GCM_TRANSFORMATION)
            cipher.init(Cipher.ENCRYPT_MODE, getOrCreateAesKey())
            val iv = cipher.iv
            val ciphertext = cipher.doFinal(token.toByteArray(Charsets.UTF_8))
            val combined = ByteArray(iv.size + ciphertext.size)
            System.arraycopy(iv, 0, combined, 0, iv.size)
            System.arraycopy(ciphertext, 0, combined, iv.size, ciphertext.size)
            val encoded = Base64.encodeToString(combined, Base64.NO_WRAP)
            getSharedPreferences(AUTH_PREFS, Context.MODE_PRIVATE)
                .edit()
                .putString(AUTH_TOKEN_KEY, encoded)
                .apply()
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun readEncryptedToken(): String? {
        val encoded = getSharedPreferences(AUTH_PREFS, Context.MODE_PRIVATE)
            .getString(AUTH_TOKEN_KEY, null) ?: return null
        return try {
            val combined = Base64.decode(encoded, Base64.NO_WRAP)
            if (combined.size <= GCM_IV_LENGTH) return null
            val iv = combined.copyOfRange(0, GCM_IV_LENGTH)
            val ciphertext = combined.copyOfRange(GCM_IV_LENGTH, combined.size)
            val cipher = Cipher.getInstance(AES_GCM_TRANSFORMATION)
            cipher.init(Cipher.DECRYPT_MODE, getOrCreateAesKey(), GCMParameterSpec(128, iv))
            cipher.doFinal(ciphertext).toString(Charsets.UTF_8)
        } catch (_: Exception) {
            null
        }
    }

    private fun deleteEncryptedToken() {
        getSharedPreferences(AUTH_PREFS, Context.MODE_PRIVATE)
            .edit()
            .remove(AUTH_TOKEN_KEY)
            .apply()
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
        private const val AUTH_CHANNEL_NAME = "app.firstdaystudio.bible/google_drive_auth"
        private const val ANDROID_KEYSTORE = "AndroidKeyStore"
        private const val KEY_ALIAS = "firstday_drive_token_key"
        private const val AES_GCM_TRANSFORMATION = "AES/GCM/NoPadding"
        private const val GCM_IV_LENGTH = 12
        private const val AUTH_PREFS = "firstday_drive_auth"
        private const val AUTH_TOKEN_KEY = "refresh_token_enc"
        private const val REQUEST_SAVE_FILE = 4101
        private const val REQUEST_OPEN_FILE = 4102
        private const val REQUEST_OPEN_BINARY_FILE = 4103
        private const val REQUEST_OPEN_FILE_TO_CACHE = 4104
        private const val DEFAULT_MAX_BYTES = 48 * 1024 * 1024
        private const val MAX_CACHE_FILE_BYTES = 512L * 1024 * 1024
        private const val SPACE_MARGIN_BYTES = 64L * 1024 * 1024
    }
}
