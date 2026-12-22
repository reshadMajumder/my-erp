package com.myerp.my_erp

import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaDataSource
import android.media.MediaPlayer
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.view.View
import androidx.core.content.ContextCompat
import androidx.core.graphics.Insets
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

class MainActivity : FlutterFragmentActivity() {
    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private var pendingText: String? = null
    private var ttsChannel: MethodChannel? = null
    private var mediaPlayer: MediaPlayer? = null

    private var overlayChannel: MethodChannel? = null
    private var pendingOpenAiChat = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        configureKeyboardInsets()
        handleIncomingIntent(intent)
    }

    private fun configureKeyboardInsets() {
        WindowCompat.setDecorFitsSystemWindows(window, false)
        val rootView = window.decorView.findViewById<View>(android.R.id.content)
        ViewCompat.setOnApplyWindowInsetsListener(rootView) { view, windowInsets ->
            val imeInsets = windowInsets.getInsets(WindowInsetsCompat.Type.ime())
            val imeVisible = windowInsets.isVisible(WindowInsetsCompat.Type.ime()) && imeInsets.bottom > 0
            if (imeVisible) {
                view.setPadding(0, 0, 0, imeInsets.bottom)
                val nav = windowInsets.getInsets(WindowInsetsCompat.Type.navigationBars())
                val tappable = windowInsets.getInsets(WindowInsetsCompat.Type.tappableElement())
                WindowInsetsCompat.Builder(windowInsets)
                    .setInsets(WindowInsetsCompat.Type.ime(), Insets.NONE)
                    .setInsets(
                        WindowInsetsCompat.Type.navigationBars(),
                        Insets.of(nav.left, nav.top, nav.right, 0),
                    )
                    .setInsets(
                        WindowInsetsCompat.Type.tappableElement(),
                        Insets.of(tappable.left, tappable.top, tappable.right, 0),
                    )
                    .build()
            } else {
                view.setPadding(0, 0, 0, 0)
                windowInsets
            }
        }
        ViewCompat.requestApplyInsets(rootView)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingIntent(intent)
    }

    private fun handleIncomingIntent(intent: Intent?) {
        if (intent?.getBooleanExtra(AiOverlayService.EXTRA_OPEN_AI_CHAT, false) == true) {
            pendingOpenAiChat = true
            intent.removeExtra(AiOverlayService.EXTRA_OPEN_AI_CHAT)
            try {
                stopService(Intent(this, AiOverlayService::class.java))
            } catch (_: Exception) {
            }
            overlayChannel?.invokeMethod("openAiChat", null)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        configureTtsChannel(flutterEngine)
        configureOverlayChannel(flutterEngine)
        configureShareChannel(flutterEngine)
    }

    private fun configureShareChannel(flutterEngine: FlutterEngine) {
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.myerp/share")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "shareText" -> {
                    val text = (call.argument<String>("text") ?: "").trim()
                    if (text.isEmpty()) {
                        result.success(false)
                    } else {
                        try {
                            val sendIntent = Intent(Intent.ACTION_SEND).apply {
                                type = "text/plain"
                                putExtra(Intent.EXTRA_TEXT, text)
                                val subject = call.argument<String>("subject")?.trim()
                                if (!subject.isNullOrEmpty()) {
                                    putExtra(Intent.EXTRA_SUBJECT, subject)
                                }
                            }
                            val chooser = Intent.createChooser(sendIntent, "Share via")
                            startActivity(chooser)
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun configureOverlayChannel(flutterEngine: FlutterEngine) {
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.myerp/overlay")
        overlayChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "isSupported" -> result.success(true)
                "hasOverlayPermission" -> result.success(Settings.canDrawOverlays(this))
                "requestOverlayPermission" -> {
                    try {
                        val intent = Intent(
                            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.parse("package:$packageName"),
                        )
                        startActivity(intent)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
                "showOverlay" -> {
                    if (!Settings.canDrawOverlays(this)) {
                        result.success(false)
                    } else {
                        val unread = call.argument<Int>("unreadCount") ?: 0
                        val preview = call.argument<String>("previewText") ?: ""
                        val playTone = call.argument<Boolean>("playTone") ?: false
                        AiBubblePrefs.setUserDismissed(this, false)
                        try {
                            ContextCompat.startForegroundService(
                                this,
                                AiOverlayService.showIntent(this, unread, preview, playTone),
                            )
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                }
                "hideOverlay" -> {
                    try {
                        stopService(Intent(this, AiOverlayService::class.java))
                    } catch (_: Exception) {
                    }
                    result.success(null)
                }
                "setAlwaysOnEnabled" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: true
                    AiBubblePrefs.setAlwaysOnEnabled(this, enabled)
                    result.success(null)
                }
                "scheduleAiCheckins" -> {
                    val items = call.argument<List<Map<String, Any>>>("items") ?: emptyList()
                    val jsonArr = JSONArray()
                    for (item in items) {
                        val obj = JSONObject()
                        obj.put("id", (item["id"] as? Number)?.toInt() ?: 0)
                        obj.put("triggerAtMillis", (item["triggerAtMillis"] as? Number)?.toLong() ?: 0L)
                        obj.put("title", item["title"]?.toString() ?: "AI Chief of Staff")
                        obj.put("message", item["message"]?.toString() ?: "")
                        jsonArr.put(obj)
                    }
                    AiBubblePrefs.scheduleAllAlarms(this, jsonArr.toString())
                    result.success(null)
                }
                "consumePendingOpenChat" -> {
                    val value = pendingOpenAiChat
                    pendingOpenAiChat = false
                    result.success(value)
                }
                "minimizeToBubble" -> {
                    moveTaskToBack(true)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun configureTtsChannel(flutterEngine: FlutterEngine) {
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.myerp/tts")
        ttsChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "speak" -> {
                    stopMediaPlayer()
                    val text = (call.argument<String>("text") ?: "").trim()
                    if (text.isEmpty()) {
                        channel.invokeMethod("onComplete", null)
                        result.success(null)
                    } else {
                        speakText(text)
                        result.success(null)
                    }
                }
                "playAudioBytes" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    if (bytes == null || bytes.isEmpty()) {
                        channel.invokeMethod("onComplete", null)
                        result.success(null)
                    } else {
                        playAudioBytes(bytes, channel)
                        result.success(null)
                    }
                }
                "stop" -> {
                    pendingText = null
                    tts?.stop()
                    stopMediaPlayer()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun speakText(text: String) {
        if (tts == null) {
            pendingText = text
            tts = TextToSpeech(applicationContext) { status ->
                if (status == TextToSpeech.SUCCESS) {
                    ttsReady = true
                    tts?.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                        override fun onStart(utteranceId: String?) {}
                        override fun onDone(utteranceId: String?) {
                            runOnUiThread { ttsChannel?.invokeMethod("onComplete", null) }
                        }

                        @Deprecated("Deprecated in Java")
                        override fun onError(utteranceId: String?) {
                            runOnUiThread { ttsChannel?.invokeMethod("onComplete", null) }
                        }

                        override fun onError(utteranceId: String?, errorCode: Int) {
                            runOnUiThread { ttsChannel?.invokeMethod("onComplete", null) }
                        }
                    })
                    val queued = pendingText
                    pendingText = null
                    if (!queued.isNullOrEmpty()) {
                        tts?.speak(queued, TextToSpeech.QUEUE_FLUSH, null, UUID.randomUUID().toString())
                    }
                } else {
                    pendingText = null
                    runOnUiThread { ttsChannel?.invokeMethod("onError", null) }
                }
            }
        } else if (ttsReady) {
            tts?.speak(text, TextToSpeech.QUEUE_FLUSH, null, UUID.randomUUID().toString())
        } else {
            pendingText = text
        }
    }

    private fun playAudioBytes(bytes: ByteArray, channel: MethodChannel) {
        pendingText = null
        tts?.stop()
        stopMediaPlayer()
        try {
            val player = MediaPlayer()
            player.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build(),
            )
            player.setDataSource(ByteArrayMediaDataSource(bytes))
            player.setOnCompletionListener { mp ->
                if (mediaPlayer === mp) {
                    stopMediaPlayer()
                    runOnUiThread { channel.invokeMethod("onComplete", null) }
                }
            }
            player.setOnErrorListener { mp, _, _ ->
                if (mediaPlayer === mp) {
                    stopMediaPlayer()
                    runOnUiThread { channel.invokeMethod("onError", null) }
                }
                true
            }
            mediaPlayer = player
            player.prepare()
            player.start()
        } catch (_: Exception) {
            stopMediaPlayer()
            runOnUiThread { channel.invokeMethod("onError", null) }
        }
    }

    private fun stopMediaPlayer() {
        val player = mediaPlayer ?: return
        mediaPlayer = null
        try {
            if (player.isPlaying) player.stop()
        } catch (_: Exception) {
        }
        try {
            player.reset()
            player.release()
        } catch (_: Exception) {
        }
    }

    override fun onDestroy() {
        stopMediaPlayer()
        tts?.stop()
        tts?.shutdown()
        tts = null
        super.onDestroy()
    }

    private class ByteArrayMediaDataSource(private val data: ByteArray) : MediaDataSource() {
        override fun readAt(position: Long, buffer: ByteArray, offset: Int, size: Int): Int {
            if (position >= data.size) return -1
            val remaining = data.size - position.toInt()
            val toRead = if (size > remaining) remaining else size
            System.arraycopy(data, position.toInt(), buffer, offset, toRead)
            return toRead
        }

        override fun getSize(): Long = data.size.toLong()

        override fun close() {}
    }
}
