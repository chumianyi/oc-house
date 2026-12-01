package com.ochouse.oc_house

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.SoundPool
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

/**
 * OC屋 原生桥接层。
 *
 * 只承担四件事：应用永久目录、音频播放、系统分享、文件选择。
 * 不包含任何网络请求、不包含任何凭证 —— 安全红线要求客户端零敏感信息。
 */
class MainActivity : FlutterActivity() {

    private val channelName = "ocm/native"
    private val pickRequestCode = 0x0C01

    private var pendingPick: MethodChannel.Result? = null
    private var bgmPlayer: MediaPlayer? = null
    private var bgmVolume: Float = 0.55f
    private var sfxVolume: Float = 0.8f
    private val soundPool: SoundPool by lazy {
        SoundPool.Builder()
            .setMaxStreams(8)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_GAME)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            )
            .build()
    }
    private val sfxIds = HashMap<String, Int>()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "dirs" -> result.success(dirsMap())
                        "playBgm" -> {
                            val path = call.argument<String>("path")
                            val volume = (call.argument<Double>("volume") ?: bgmVolume.toDouble()).toFloat()
                            val loop = call.argument<Boolean>("loop") ?: true
                            result.success(playBgm(path, volume, loop))
                        }
                        "stopBgm" -> { stopBgm(); result.success(true) }
                        "pauseBgm" -> { bgmPlayer?.let { if (it.isPlaying) it.pause() }; result.success(true) }
                        "resumeBgm" -> { bgmPlayer?.let { if (!it.isPlaying) it.start() }; result.success(true) }
                        "setBgmVolume" -> {
                            bgmVolume = (call.argument<Double>("volume") ?: 0.0).toFloat()
                            bgmPlayer?.setVolume(bgmVolume, bgmVolume)
                            result.success(true)
                        }
                        "setSfxVolume" -> {
                            sfxVolume = (call.argument<Double>("volume") ?: 0.0).toFloat()
                            result.success(true)
                        }
                        "playSfx" -> {
                            val path = call.argument<String>("path")
                            result.success(playSfx(path))
                        }
                        "shareFile" -> {
                            val path = call.argument<String>("path")
                            val mime = call.argument<String>("mime") ?: "application/octet-stream"
                            val title = call.argument<String>("title") ?: "分享"
                            val text = call.argument<String>("text")
                            result.success(shareFile(path, mime, title, text))
                        }
                        "shareBytes" -> {
                            val bytes = call.argument<ByteArray>("bytes")
                            val name = call.argument<String>("name") ?: "oc_export.png"
                            val mime = call.argument<String>("mime") ?: "image/png"
                            val text = call.argument<String>("text")
                            result.success(shareBytes(bytes, name, mime, text))
                        }
                        "pickFile" -> {
                            if (pendingPick != null) {
                                result.error("BUSY", "已有文件选择进行中", null)
                            } else {
                                pendingPick = result
                                openPicker()
                            }
                        }
                        "openUrl" -> {
                            val url = call.argument<String>("url")
                            result.success(openUrl(url))
                        }
                        "toast" -> {
                            val text = call.argument<String>("text") ?: ""
                            android.widget.Toast.makeText(this, text, android.widget.Toast.LENGTH_SHORT).show()
                            result.success(true)
                        }
                        "exitApp" -> {
                            mainHandler.post { finishAffinity() }
                            result.success(true)
                        }
                        else -> result.notImplemented()
                    }
                } catch (t: Throwable) {
                    result.error("NATIVE_ERROR", t.message ?: t.toString(), null)
                }
            }
    }

    private fun dirsMap(): Map<String, String> {
        val map = HashMap<String, String>()
        map["files"] = filesDir.absolutePath
        map["cache"] = cacheDir.absolutePath
        val external = getExternalFilesDir(null)
        map["external"] = external?.absolutePath ?: filesDir.absolutePath
        map["sdk"] = Build.VERSION.SDK_INT.toString()
        return map
    }

    // ---------------- 音频 ----------------

    private fun playBgm(path: String?, volume: Float, loop: Boolean): Boolean {
        if (path == null) return false
        val file = File(path)
        if (!file.exists()) return false
        stopBgm()
        return try {
            val player = MediaPlayer()
            player.setDataSource(file.absolutePath)
            player.isLooping = loop
            player.setVolume(volume, volume)
            player.setOnErrorListener { _, _, _ -> true }
            player.prepare()
            player.start()
            bgmPlayer = player
            bgmVolume = volume
            true
        } catch (t: Throwable) {
            bgmPlayer?.release()
            bgmPlayer = null
            false
        }
    }

    private fun stopBgm() {
        try {
            bgmPlayer?.stop()
        } catch (_: Throwable) {
        }
        try {
            bgmPlayer?.release()
        } catch (_: Throwable) {
        }
        bgmPlayer = null
    }

    private fun playSfx(path: String?): Boolean {
        if (path == null) return false
        val file = File(path)
        if (!file.exists()) return false
        return try {
            val id = sfxIds.getOrPut(path) { soundPool.load(file.absolutePath, 1) }
            soundPool.play(id, sfxVolume, sfxVolume, 1, 0, 1f)
            true
        } catch (t: Throwable) {
            false
        }
    }

    // ---------------- 分享 ----------------

    private fun shareFile(path: String?, mime: String, title: String, text: String?): Boolean {
        if (path == null) return false
        val file = File(path)
        if (!file.exists()) return false
        return try {
            val uri: Uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
            val intent = Intent(Intent.ACTION_SEND).apply {
                type = mime
                putExtra(Intent.EXTRA_STREAM, uri)
                if (!text.isNullOrEmpty()) putExtra(Intent.EXTRA_TEXT, text)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(Intent.createChooser(intent, title))
            true
        } catch (t: Throwable) {
            false
        }
    }

    private fun shareBytes(bytes: ByteArray?, name: String, mime: String, text: String?): Boolean {
        if (bytes == null) return false
        return try {
            val dir = File(cacheDir, "share")
            if (!dir.exists()) dir.mkdirs()
            val out = File(dir, name)
            FileOutputStream(out).use { it.write(bytes) }
            shareFile(out.absolutePath, mime, name, text)
        } catch (t: Throwable) {
            false
        }
    }

    // ---------------- 文件选择 ----------------

    private fun openPicker() {
        try {
            val intent = Intent(Intent.ACTION_GET_CONTENT).apply {
                type = "*/*"
                addCategory(Intent.CATEGORY_OPENABLE)
            }
            startActivityForResult(Intent.createChooser(intent, "选择OC屋资源包 (.zip)"), pickRequestCode)
        } catch (t: ActivityNotFoundException) {
            pendingPick?.error("NO_PICKER", "系统没有可用的文件选择器", null)
            pendingPick = null
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != pickRequestCode) return
        val result = pendingPick
        pendingPick = null
        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            result?.success(null)
            return
        }
        try {
            val uri = data.data!!
            val dir = File(cacheDir, "import")
            if (!dir.exists()) dir.mkdirs()
            val displayName = queryName(uri)
            val target = File(dir, "import_${System.currentTimeMillis()}_$displayName")
            contentResolver.openInputStream(uri).use { input ->
                if (input == null) {
                    result?.success(null)
                    return
                }
                FileOutputStream(target).use { output -> input.copyTo(output, 8192) }
            }
            result?.success(target.absolutePath)
        } catch (t: Throwable) {
            result?.error("PICK_FAILED", t.message ?: "读取文件失败", null)
        }
    }

    private fun queryName(uri: Uri): String {
        var name = "pack.zip"
        try {
            contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) {
                        val value = cursor.getString(idx)
                        if (!value.isNullOrEmpty()) name = value
                    }
                }
            }
        } catch (_: Throwable) {
        }
        return name.replace("/", "_").takeLast(80)
    }

    // ---------------- 其他 ----------------

    private fun openUrl(url: String?): Boolean {
        if (url == null) return false
        return try {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            true
        } catch (t: Throwable) {
            false
        }
    }

    override fun onDestroy() {
        stopBgm()
        try {
            soundPool.release()
        } catch (_: Throwable) {
        }
        super.onDestroy()
    }
}
