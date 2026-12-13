// Hisaab - personal money ledger. (c) 2026 BlackWolf.
package com.blackwolf.hisaab

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Channel "hisaab/island": a short Android 16+ Live Update after a bank SMS ("₹250 · Juice Center",
 * chip "₹750" = left today, a bar of today's budget used). Phones that show Live Updates in their
 * island (vivo Origin Island on some OriginOS builds) show it there; others show the status-bar chip.
 * It removes itself after the chosen seconds. Nothing here runs unless the setting is on.
 */
object Island {
    private const val CHANNEL_ID = "hisaab_live"
    private const val BAKLAVA = 36 // Android 16

    // Notification.EXTRA_REQUEST_PROMOTED_ONGOING: not public in the SDK 36 stubs Flutter compiles
    // against, so the key is written out (same value Android reads).
    private const val REQUEST_PROMOTED = "android.requestPromotedOngoing"

    fun register(messenger: BinaryMessenger, ctx: Context) {
        MethodChannel(messenger, "hisaab/island").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "supported" -> result.success(Build.VERSION.SDK_INT >= BAKLAVA)
                    "allowed" -> result.success(allowed(ctx))
                    "openSettings" -> {
                        openSettings(ctx)
                        result.success(null)
                    }
                    "show" -> {
                        show(
                            ctx,
                            id = call.argument<Number>("id")?.toInt() ?: 7400,
                            title = call.argument<String>("title") ?: "",
                            text = call.argument<String>("text") ?: "",
                            chip = call.argument<String>("chip") ?: "",
                            used = call.argument<Number>("used")?.toInt() ?: 0,
                            over = call.argument<Boolean>("over") == true,
                            seconds = call.argument<Number>("seconds")?.toInt() ?: 60,
                            gid = call.argument<String>("gid"),
                        )
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (t: Throwable) {
                result.success(null) // a Live Update must never break saving a payment
            }
        }
    }

    private fun allowed(ctx: Context): Boolean {
        if (Build.VERSION.SDK_INT < BAKLAVA) return false
        val nm = ctx.getSystemService(NotificationManager::class.java)
        return nm.areNotificationsEnabled() && nm.canPostPromotedNotifications()
    }

    private fun openSettings(ctx: Context) {
        val intent = if (Build.VERSION.SDK_INT >= BAKLAVA) {
            Intent(Settings.ACTION_APP_NOTIFICATION_PROMOTION_SETTINGS)
        } else {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
        }
        intent.putExtra(Settings.EXTRA_APP_PACKAGE, ctx.packageName)
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        ctx.startActivity(intent)
    }

    private fun show(
        ctx: Context,
        id: Int,
        title: String,
        text: String,
        chip: String,
        used: Int,
        over: Boolean,
        seconds: Int,
        gid: String?,
    ) {
        if (Build.VERSION.SDK_INT < BAKLAVA) return
        val nm = ctx.getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(CHANNEL_ID) == null) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, "Live in status bar", NotificationManager.IMPORTANCE_DEFAULT).apply {
                    description = "A short live note after a bank SMS: amount and what is left today"
                    setSound(null, null)
                    enableVibration(false)
                },
            )
        }
        val open = Intent(Intent.ACTION_VIEW, Uri.parse(if (gid == null) "hisaab://home" else "hisaab://entry/$gid"))
            .setPackage(ctx.packageName)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val tap = PendingIntent.getActivity(
            ctx,
            id,
            open,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val left = 100 - used.coerceIn(0, 100)
        val mint = 0xFF3BE3A6.toInt()
        val coral = 0xFFFF6B6B.toInt()
        val track = 0x33FFFFFF
        // Today's budget as one bar: used part, then what is left.
        val style = Notification.ProgressStyle()
            .setStyledByProgress(false)
            .setProgress(used.coerceIn(0, 100))
            .setProgressSegments(
                listOf(
                    Notification.ProgressStyle.Segment(used.coerceIn(1, 100)).setColor(if (over) coral else mint),
                    Notification.ProgressStyle.Segment(left.coerceAtLeast(1)).setColor(track),
                ),
            )
        val n = Notification.Builder(ctx, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_launcher_monochrome)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(style)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setAutoCancel(true)
            .setContentIntent(tap)
            .setTimeoutAfter(seconds.coerceIn(10, 3600) * 1000L)
            .setShortCriticalText(chip)
            .addExtras(Bundle().apply { putBoolean(REQUEST_PROMOTED, true) })
            .build()
        nm.notify(id, n)
    }
}
