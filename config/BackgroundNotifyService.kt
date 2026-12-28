package com.yueheyuan.yueheyuan_paiban

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/// 后台新消息提醒保活服务。
///
/// 作用：App 退到后台后，系统会把普通进程降级并冻结 Dart Timer，
/// 导致「有信息不响，只有打开 App 才响」。启动前台服务后进程保持活跃，
/// Dart 侧 20 秒一次的 poll 轮询继续运行，新消息照样语音播报 + 桌面角标。
///
/// 通知栏常驻一条「静默、最低优先级」通知（无声音、无震动、不弹横幅），
/// 用户基本无感；下拉可点开 App，或在通知设置里关闭该渠道。
class BackgroundNotifyService : Service() {
    companion object {
        private const val CHANNEL_ID = "yhy_bg_keepalive"
        private const val NOTIFICATION_ID = 1002
        private const val EXTRA_TITLE = "title"
        private const val EXTRA_TEXT = "text"

        fun start(context: Context, title: String, text: String) {
            val intent = Intent(context, BackgroundNotifyService::class.java).apply {
                putExtra(EXTRA_TITLE, title)
                putExtra(EXTRA_TEXT, text)
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (_: Throwable) {
                // 个别 ROM 限制后台启动前台服务时静默降级，不崩溃
            }
        }

        fun stop(context: Context) {
            try {
                context.stopService(Intent(context, BackgroundNotifyService::class.java))
            } catch (_: Throwable) {}
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val title = intent?.getStringExtra(EXTRA_TITLE) ?: "悦和园巡查派单"
        val text = intent?.getStringExtra(EXTRA_TEXT) ?: "后台新消息提醒运行中"
        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val ch = NotificationChannel(
                    CHANNEL_ID,
                    "后台消息提醒",
                    NotificationManager.IMPORTANCE_MIN
                ).apply {
                    description = "保持后台接收新派单、待验收、审批等语音提醒"
                    setSound(null, null)
                    enableVibration(false)
                    setShowBadge(false)
                }
                nm?.createNotificationChannel(ch)
            }
            val notification = buildNotification(title, text)
            if (Build.VERSION.SDK_INT >= 34) {
                startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (_: Throwable) {
            // Android 13+ 未授权 POST_NOTIFICATIONS 时 startForeground 可能抛异常，
            // 此时服务仍可运行（但保活能力会下降），绝不能让 App 崩。
            try { stopSelf() } catch (_: Throwable) {}
        }
        // 被系统回收后自动重建；Dart 侧会根据登录态决定是否继续轮询
        return START_STICKY
    }

    private fun buildNotification(title: String, text: String): Notification {
        val intent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val piFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val pi = PendingIntent.getActivity(this, 0, intent, piFlags)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION") Notification.Builder(this)
                .setPriority(Notification.PRIORITY_MIN)
        }
        return builder
            .setSmallIcon(android.R.drawable.stat_notify_chat)
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(pi)
            .setOngoing(true)
            .setAutoCancel(false)
            .setCategory(Notification.CATEGORY_SERVICE)
            .build()
    }

    override fun onDestroy() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION") stopForeground(true)
            }
        } catch (_: Throwable) {}
        super.onDestroy()
    }
}
