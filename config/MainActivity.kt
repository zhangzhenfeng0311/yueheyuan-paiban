package com.yueheyuan.yueheyuan_paiban

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.AudioManager
import android.media.Ringtone
import android.media.RingtoneManager
import android.os.Bundle
import android.speech.tts.TextToSpeech
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.PrintWriter
import java.io.StringWriter
import java.util.Locale

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "yhy/notify"
        private const val PHOTO_CHANNEL = "yhy/photo"
        private const val CRASH_CHANNEL = "yhy/crash"
        private const val BROWSER_CHANNEL = "yhy/browser"
        private const val BADGE_CHANNEL = "yhy_msg_badge"
        private const val KEEPALIVE_CHANNEL = "yhy/keepalive"
        private const val BADGE_NOTIFICATION_ID = 1001
        private var appContext: Context? = null
        private var lastRingtone: Ringtone? = null
        private var tts: TextToSpeech? = null          // 系统中文 TTS（不打包语音文件，包体不变）
        private var ttsReady = false
        private var pendingSpeech: String? = null   // TTS 初始化异步期间暂存播报词

        // 全局崩溃捕获：把崩溃栈写到 files/crash.log，下次启动由 Dart 读出来显示。
        // 装在 companion init 里，类一加载就生效，尽量早。
        private var crashLogFile: File? = null
        init {
            try {
                val defaultHandler = Thread.getDefaultUncaughtExceptionHandler()
                Thread.setDefaultUncaughtExceptionHandler { thread, throwable ->
                    try {
                        val sw = StringWriter()
                        throwable.printStackTrace(PrintWriter(sw))
                        crashLogFile?.writeText(
                            "线程: ${thread.name}\n时间: ${java.text.SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.getDefault()).format(java.util.Date())}\n\n${sw.toString()}"
                        )
                    } catch (_: Throwable) {}
                    defaultHandler?.uncaughtException(thread, throwable)
                }
            } catch (_: Throwable) {}
        }
    }

    private fun crashFile(): File {
        if (crashLogFile == null) crashLogFile = File(filesDir, "crash.log")
        return crashLogFile!!
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        appContext = applicationContext
        // 后台新消息提醒保活：进入后台时启动前台服务，回前台时停止
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, KEEPALIVE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        ensureNotificationPermission()
                        BackgroundNotifyService.start(
                            applicationContext,
                            call.argument<String>("title") ?: "悦和园巡查派单",
                            call.argument<String>("text") ?: "后台新消息提醒运行中"
                        )
                        result.success(true)
                    }
                    "stop" -> {
                        BackgroundNotifyService.stop(applicationContext)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        // 崩溃日志：Dart 启动时读上次崩溃栈，看完可清空
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CRASH_CHANNEL)
            .setMethodCallHandler { call, result ->
                val f = crashFile()
                if (call.method == "readCrash") {
                    result.success(if (f.exists()) f.readText() else null)
                } else if (call.method == "clearCrash") {
                    try { if (f.exists()) f.delete() } catch (_: Exception) {}
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        // 系统浏览器打开外部链接（员工轨迹跳百度地图网页版），用系统浏览器，零额外依赖
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BROWSER_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "openUrl") {
                    val url = call.argument<String>("url")
                    if (url.isNullOrBlank()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    try {
                        val intent = Intent(Intent.ACTION_VIEW, android.net.Uri.parse(url))
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "playNewOrder") {
                    speakWorkOrder("您有新的工单，请及时处理")
                    result.success(null)
                } else if (call.method == "speak") {
                    speakWorkOrder(call.argument<String>("text") ?: "")
                    result.success(null)
                } else if (call.method == "setBadge") {
                    setBadge(call.argument<Int>("count") ?: 0)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        // 照片水印：PNG 字节 → 原生 JPEG 编码（比纯 Dart 的 image 包快 10 倍以上）
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PHOTO_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "pngToJpeg") {
                    val png = call.argument<ByteArray>("png")
                    val quality = call.argument<Int>("quality") ?: 82
                    if (png == null) {
                        result.error("NO_PNG", "empty png", null)
                        return@setMethodCallHandler
                    }
                    try {
                        val bitmap = BitmapFactory.decodeByteArray(png, 0, png.size)
                        if (bitmap == null) {
                            result.error("DECODE_FAIL", "decode png failed", null)
                            return@setMethodCallHandler
                        }
                        val bos = ByteArrayOutputStream()
                        val ok = bitmap.compress(Bitmap.CompressFormat.JPEG, quality, bos)
                        bitmap.recycle()
                        if (ok) result.success(bos.toByteArray()) else result.error("ENCODE_FAIL", "compress failed", null)
                    } catch (e: Exception) {
                        result.error("JPEG_ERR", e.message, null)
                    }
                } else {
                    result.notImplemented()
                }
            }
    }

    /// 仅在前台（用户可见）时申请通知权限，避免后台启动服务时弹权限请求
    private fun ensureNotificationPermission() {
        try {
            if (Build.VERSION.SDK_INT >= 33 &&
                checkSelfPermission("android.permission.POST_NOTIFICATIONS") != PackageManager.PERMISSION_GRANTED) {
                requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"), 2001)
            }
        } catch (_: Exception) {}
    }

    /// 有工单 → 中文语音播报；短震动保留。
    /// 手机缺中文语音包 / TTS 不可用时自动回退「系统通知铃声」，保证提醒不丢。
    /// 全部走 companion 静态上下文，后台保活时即使 Activity 被回收也能播报。
    private fun speakWorkOrder(text: String) = speakWorkOrderStatic(text)

    private fun speakWorkOrderStatic(text: String) {
        if (text.isBlank()) return
        val ctx = appContext ?: return
        vibrateShort()
        val engine = tts
        if (engine == null) {
            pendingSpeech = text
            try {
                tts = TextToSpeech(ctx) { status ->
                    if (status != TextToSpeech.SUCCESS) {
                        ttsReady = false
                        pendingSpeech = null
                        playToneOnly()
                        return@TextToSpeech
                    }
                    val e = tts
                    if (e == null) {
                        pendingSpeech = null
                        playToneOnly()
                        return@TextToSpeech
                    }
                    val lang = e.setLanguage(Locale.SIMPLIFIED_CHINESE)
                    if (lang == TextToSpeech.LANG_MISSING_DATA || lang == TextToSpeech.LANG_NOT_SUPPORTED) {
                        // 无中文语音包：不念英文，直接响铃兜底
                        ttsReady = false
                        pendingSpeech = null
                        try { e.shutdown() } catch (_: Exception) {}
                        tts = null
                        playToneOnly()
                        return@TextToSpeech
                    }
                    ttsReady = true
                    e.setSpeechRate(0.95f)
                    val waiting = pendingSpeech
                    pendingSpeech = null
                    if (waiting != null) speakNow(e, waiting)
                }
            } catch (_: Exception) {
                pendingSpeech = null
                playToneOnly()
            }
            return
        }
        if (!ttsReady) {
            pendingSpeech = text   // TTS 还在初始化，等 onInit 后播最新一条
            return
        }
        speakNow(engine, text)
    }

    private fun speakNow(engine: TextToSpeech, text: String) {
        try {
            val params = Bundle().apply {
                // 跟随手机「来电、信息、通知」音量（截图里那条滑杆），不再跟媒体/听歌音量。
                // 之前用 STREAM_MUSIC：用户听歌调小媒体音量 → 工单播报也跟着变小，漏提醒。
                putInt(TextToSpeech.Engine.KEY_PARAM_STREAM, AudioManager.STREAM_NOTIFICATION)
                putString(TextToSpeech.Engine.KEY_PARAM_UTTERANCE_ID, "yhy_${System.currentTimeMillis()}")
            }
            // QUEUE_FLUSH：多条提醒合并成一句话，不排队念旧消息
            engine.speak(text, TextToSpeech.QUEUE_FLUSH, params, "yhy_work_order")
        } catch (_: Exception) {
            playToneOnly()
        }
    }

    /// 兜底：只响手机系统通知铃声（跟随用户铃声设置，不打包音频）
    private fun playToneOnly() {
        try {
            val ctx = appContext ?: return
            lastRingtone?.stop()
            val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            lastRingtone = RingtoneManager.getRingtone(ctx, uri)
            // 显式走通知音量，避免个别机型跟随媒体音量
            lastRingtone?.streamType = AudioManager.STREAM_NOTIFICATION
            lastRingtone?.play()
        } catch (_: Exception) {
            // 提示失败不能影响派单数据
        }
    }

    private fun vibrateShort() {
        try {
            val ctx = appContext ?: return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val manager = ctx.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                manager?.defaultVibrator?.vibrate(
                    VibrationEffect.createOneShot(280, VibrationEffect.DEFAULT_AMPLITUDE)
                )
            } else {
                @Suppress("DEPRECATION")
                val vibrator = ctx.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                vibrator?.vibrate(VibrationEffect.createOneShot(280, VibrationEffect.DEFAULT_AMPLITUDE))
            }
        } catch (_: Exception) {
            // 静默
        }
    }

    /// 桌面图标角标：借通知数量实现（不引第三方库，兼容各厂商桌面）。
    /// count<=0 撤销通知 = 角标消失；部分机型需在「设置-通知-桌面图标角标」里打开本应用。
    private fun setBadge(count: Int) {
        try {
            val ctx = appContext ?: return
            val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
            // Android 13+ 发通知需运行时授权；授权在 keepalive start（前台）时申请，
            // 这里只判断不申请，避免后台弹权限或崩溃。
            if (Build.VERSION.SDK_INT >= 33 &&
                ctx.checkSelfPermission("android.permission.POST_NOTIFICATIONS") != PackageManager.PERMISSION_GRANTED) {
                return
            }
            if (count <= 0) {
                nm.cancel(BADGE_NOTIFICATION_ID)
                return
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val ch = NotificationChannel(BADGE_CHANNEL, "新消息角标", NotificationManager.IMPORTANCE_LOW)
                ch.setSound(null, null)
                ch.enableVibration(false)
                ch.description = "派单与审核提醒的桌面角标"
                nm.createNotificationChannel(ch)
            }
            val intent = Intent(ctx, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val piFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val pi = PendingIntent.getActivity(ctx, 0, intent, piFlags)
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(ctx, BADGE_CHANNEL)
            } else {
                @Suppress("DEPRECATION") Notification.Builder(ctx)
            }
            val notification = builder
                .setSmallIcon(android.R.drawable.stat_notify_chat)
                .setContentTitle("悦和园巡查派单")
                .setContentText(if (count == 1) "有 1 条新消息" else "有 $count 条新消息")
                .setNumber(count)
                .setContentIntent(pi)
                .setOngoing(false)
                .setAutoCancel(false)
                .setCategory(Notification.CATEGORY_MESSAGE)
                .build()
            // 国产 ROM 数字角标适配：各厂商桌面读取不同的 extras key。
            // 全走 Bundle.putInt 静态方法，不反射、不初始化任何 SDK，老机器也绝不会崩。
            try {
                notification.extras.putInt("miui_msgCount", count)   // 小米 / 红米 / POCO
                notification.extras.putInt("hw_msgCount", count)     // 华为 / 荣耀
                notification.extras.putInt("oppo_msgCount", count)   // OPPO / realme / 一加
                notification.extras.putInt("vivo_msgCount", count)   // vivo / iQOO
            } catch (_: Exception) {}
            nm.notify(BADGE_NOTIFICATION_ID, notification)
        } catch (_: Exception) {
            // 角标失败不影响派单与审核
        }
    }

    override fun onDestroy() {
        // 不在 Activity 销毁时 shutdown TTS：后台保活期间 Activity 可能被系统回收，
        // 保留共享 TTS 实例，保证后台语音提醒不中断（进程退出时由系统统一回收）。
        super.onDestroy()
    }
}
