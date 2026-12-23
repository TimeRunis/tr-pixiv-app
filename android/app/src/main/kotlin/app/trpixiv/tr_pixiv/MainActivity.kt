package app.trpixiv.tr_pixiv

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel
import java.io.IOException

class MainActivity : FlutterActivity() {
    private var pendingSaveResult: MethodChannel.Result? = null
    private var pendingSaveBytes: ByteArray? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FILE_SAVER_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method != "saveFile") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (pendingSaveResult != null) {
                    result.error("SAVE_IN_PROGRESS", "已有文件保存操作正在进行。", null)
                    return@setMethodCallHandler
                }

                val bytes = call.argument<ByteArray>("bytes")
                val fileName = call.argument<String>("fileName")
                val mimeType = call.argument<String>("mimeType")
                if (bytes == null || fileName.isNullOrBlank() || mimeType.isNullOrBlank()) {
                    result.error("INVALID_ARGUMENT", "文件内容、名称或 MIME 类型无效。", null)
                    return@setMethodCallHandler
                }

                pendingSaveResult = result
                pendingSaveBytes = bytes
                val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = mimeType
                    putExtra(Intent.EXTRA_TITLE, fileName)
                }
                try {
                    startActivityForResult(intent, SAVE_FILE_REQUEST_CODE)
                } catch (error: Exception) {
                    clearPendingSave()
                    result.error("SAVE_DIALOG_FAILED", error.message, null)
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UPDATE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAbi" -> result.success(Build.SUPPORTED_ABIS.firstOrNull() ?: "arm64-v8a")
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("INVALID_ARGUMENT", "APK 路径为空。", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val file = java.io.File(path)
                            if (!file.isFile) throw IOException("APK 文件不存在。")
                            val uri = FileProvider.getUriForFile(
                                this,
                                "${applicationContext.packageName}.fileprovider",
                                file,
                            )
                            val intent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(uri, "application/vnd.android.package-archive")
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(null)
                        } catch (error: Exception) {
                            result.error("INSTALL_FAILED", error.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != SAVE_FILE_REQUEST_CODE) return

        val result = pendingSaveResult ?: return
        val bytes = pendingSaveBytes
        clearPendingSave()
        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            result.success(null)
            return
        }

        try {
            writeToUri(data.data!!, bytes ?: throw IOException("文件内容为空。"))
            result.success(data.data.toString())
        } catch (error: Exception) {
            result.error("SAVE_FILE_FAILED", error.message, null)
        }
    }

    private fun writeToUri(uri: Uri, bytes: ByteArray) {
        val output = contentResolver.openOutputStream(uri)
            ?: throw IOException("无法打开目标文件。")
        output.use { it.write(bytes) }
    }

    private fun clearPendingSave() {
        pendingSaveResult = null
        pendingSaveBytes = null
    }

    private companion object {
        const val FILE_SAVER_CHANNEL = "app.trpixiv/file_saver"
        const val SAVE_FILE_REQUEST_CODE = 1201
        const val UPDATE_CHANNEL = "app.trpixiv/update"
    }
}
