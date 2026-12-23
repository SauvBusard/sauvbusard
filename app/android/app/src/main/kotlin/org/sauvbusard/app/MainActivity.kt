package org.sauvbusard.app

import android.Manifest
import android.app.NotificationManager
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import com.google.firebase.FirebaseApp
import com.google.firebase.messaging.FirebaseMessaging
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var pendingPermission: MethodChannel.Result? = null
    private var launchRoute: String? = null
    private var dartReady = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        launchRoute = takeRoute(intent)
        PushNotifications.ensureChannel(this)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PushNotifications.CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "permission" -> result.success(permissionState())
                    "requestPermission" -> requestPermission(result)
                    "available" -> result.success(firebaseReady())
                    "register" -> result.success(register())
                    "unregister" -> {
                        if (firebaseReady()) FirebaseMessaging.getInstance().deleteToken()
                        result.success(null)
                    }
                    "initialRoute" -> {
                        dartReady = true
                        result.success(launchRoute)
                        launchRoute = null
                    }
                    "openSettings" -> {
                        openNotificationSettings()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        PushNotifications.dart = channel
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        PushNotifications.dart = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val route = takeRoute(intent) ?: return
        if (dartReady) channel?.invokeMethod("onTap", route) else launchRoute = route
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != PERMISSION_REQUEST) return
        pendingPermission?.success(permissionState())
        pendingPermission = null
    }

    private fun takeRoute(intent: Intent?): String? {
        val route = intent?.getStringExtra(PushNotifications.EXTRA_ROUTE) ?: return null
        intent.removeExtra(PushNotifications.EXTRA_ROUTE)
        return route
    }

    private fun firebaseReady(): Boolean = FirebaseApp.getApps(this).isNotEmpty()

    private fun register(): Boolean {
        if (!firebaseReady()) return false
        FirebaseMessaging.getInstance().token.addOnCompleteListener { task ->
            if (task.isSuccessful) {
                PushNotifications.send("onToken", task.result)
            } else {
                PushNotifications.send("onTokenError", task.exception?.message ?: "fcm")
            }
        }
        return true
    }

    private fun permissionState(): String =
        if (getSystemService(NotificationManager::class.java).areNotificationsEnabled()) "granted" else "denied"

    private fun requestPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33 ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        ) {
            result.success(permissionState())
            return
        }
        pendingPermission?.success(permissionState())
        pendingPermission = result
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), PERMISSION_REQUEST)
    }

    private fun openNotificationSettings() {
        val intent = if (Build.VERSION.SDK_INT >= 26) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        } else {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))
        }
        startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }

    private companion object {
        const val PERMISSION_REQUEST = 0x5B01
    }
}
