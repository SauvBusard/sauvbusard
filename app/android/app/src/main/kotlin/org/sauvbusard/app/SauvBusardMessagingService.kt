package org.sauvbusard.app

import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage

class SauvBusardMessagingService : FirebaseMessagingService() {
    override fun onNewToken(token: String) {
        PushNotifications.send("onToken", token)
    }

    // Only reached while the app is in the foreground: in the background the system shows
    // the notification part itself and puts the data keys (route) in the launch intent.
    override fun onMessageReceived(message: RemoteMessage) {
        val body = message.notification?.body ?: message.data["body"] ?: return
        PushNotifications.show(
            this,
            message.notification?.title ?: message.data["title"],
            body,
            message.data["route"],
            message.data["type"],
            message.data["notification_id"],
        )
    }
}
