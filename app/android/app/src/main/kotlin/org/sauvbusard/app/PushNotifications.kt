package org.sauvbusard.app

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel

object PushNotifications {
    const val CHANNEL = "org.sauvbusard.app/push"
    const val EXTRA_ROUTE = "route"
    const val NOTIFICATION_CHANNEL = "admin_registrations"
    const val MESSAGES_CHANNEL = "admin_messages"
    private const val REGISTRATION_ID = 1
    private const val TEST_ID = 3

    @Volatile
    var dart: MethodChannel? = null

    fun send(method: String, argument: Any?) {
        Handler(Looper.getMainLooper()).post { dart?.invokeMethod(method, argument) }
    }

    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < 26) return
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(
                NOTIFICATION_CHANNEL,
                context.getString(R.string.push_channel_name),
                NotificationManager.IMPORTANCE_HIGH,
            ).apply { description = context.getString(R.string.push_channel_description) },
        )
        manager.createNotificationChannel(
            NotificationChannel(
                MESSAGES_CHANNEL,
                context.getString(R.string.push_channel_messages_name),
                NotificationManager.IMPORTANCE_HIGH,
            ).apply { description = context.getString(R.string.push_channel_messages_description) },
        )
    }

    fun show(
        context: Context,
        title: String?,
        body: String,
        route: String?,
        type: String?,
        notificationId: String?,
    ) {
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return
        ensureChannel(context)
        val id = when (type) {
            "admin_message" -> notificationId?.hashCode() ?: route.hashCode()
            "test" -> TEST_ID
            else -> REGISTRATION_ID
        }
        val channel = if (type == "admin_message" || type == "test") MESSAGES_CHANNEL else NOTIFICATION_CHANNEL
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(context, channel)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context).setPriority(Notification.PRIORITY_HIGH)
        }
        val open = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            if (!route.isNullOrEmpty()) putExtra(EXTRA_ROUTE, route)
        }
        val tap = PendingIntent.getActivity(
            context,
            id,
            open,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = builder
            .setSmallIcon(R.drawable.ic_stat_push)
            .setContentTitle(if (title.isNullOrEmpty()) "SauvBusard" else title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setCategory(Notification.CATEGORY_MESSAGE)
            .setAutoCancel(true)
            .setContentIntent(tap)
            .build()
        context.getSystemService(NotificationManager::class.java).notify(id, notification)
    }
}
