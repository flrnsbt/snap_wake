package top.floriansabate.snapwake

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import android.view.KeyEvent
import android.view.WindowManager
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val ALARM_CHANNEL = "top.floriansabate.snapwake/alarm"
        private const val ALARM_EVENTS_CHANNEL = "top.floriansabate.snapwake/alarm_events"
        private const val PERMISSIONS_CHANNEL = "top.floriansabate.snapwake/permissions"
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        configureLockScreenWindow(intent)
        super.onCreate(savedInstanceState)
        dispatchIntentLaunchIfAlarm(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        configureLockScreenWindow(intent)
        dispatchIntentLaunchIfAlarm(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ALARM_CHANNEL)
            .setMethodCallHandler { call, result ->
                handleAlarmCall(call, result)
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, ALARM_EVENTS_CHANNEL)
            .setStreamHandler(AlarmEventBus)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PERMISSIONS_CHANNEL)
            .setMethodCallHandler { call, result ->
                handlePermissionsCall(call, result)
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        // Prevent dismissing active scan-challenge alarms with system Back until completed.
        if (AlarmNativeStore.shouldBlockBackDismiss(this)) {
            return
        }
        @Suppress("DEPRECATION")
        super.onBackPressed()
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        // Alarms cannot be silenced via the volume keys while they ring —
        // the volume guard forces STREAM_ALARM to max and restores it on
        // stop, so key presses are swallowed for every active alarm.
        val isVolumeKey = when (event.keyCode) {
            KeyEvent.KEYCODE_VOLUME_UP,
            KeyEvent.KEYCODE_VOLUME_DOWN,
            KeyEvent.KEYCODE_VOLUME_MUTE -> true
            else -> false
        }
        if (isVolumeKey && AlarmNativeStore.getActiveRingingAlarm(this) != null) {
            return true
        }
        return super.dispatchKeyEvent(event)
    }

    private fun configureLockScreenWindow(intent: Intent?) {
        val activeAlarm = AlarmNativeStore.getActiveRingingAlarm(this)
        val launchedForAlarm =
            intent?.getBooleanExtra(AlarmSchedulerNative.EXTRA_FROM_ALARM_NOTIFICATION, false) == true ||
                activeAlarm != null

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(launchedForAlarm)
            setTurnScreenOn(launchedForAlarm)
        } else if (launchedForAlarm) {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON,
            )
        }
    }

    private fun dispatchIntentLaunchIfAlarm(intent: Intent?) {
        if (intent == null) return
        val fromAlarm = intent.getBooleanExtra(AlarmSchedulerNative.EXTRA_FROM_ALARM_NOTIFICATION, false)
        val alarmId = intent.getStringExtra(AlarmSchedulerNative.EXTRA_ALARM_ID)
        if (!fromAlarm || alarmId.isNullOrEmpty()) return

        val record = AlarmNativeStore.getActiveRingingAlarm(this)
            ?: AlarmNativeStore.getScheduledAlarm(this, alarmId)
        val payload = record?.toBridgeMap(
            isRinging = AlarmNativeStore.getActiveRingingAlarm(this) != null,
            eventType = "notification_opened",
        ) ?: hashMapOf(
            "type" to "notification_opened",
            "alarmId" to alarmId,
            "challengeType" to intent.getStringExtra(AlarmSchedulerNative.EXTRA_CHALLENGE_TYPE),
            "isRinging" to (AlarmNativeStore.getActiveRingingAlarm(this) != null),
        )
        AlarmEventBus.emit(payload)
    }

    private fun handleAlarmCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "scheduleAlarm" -> {
                val args = call.arguments as? Map<*, *>
                val record = args?.let(NativeAlarmRecord::fromArguments)
                if (record == null) {
                    result.error("INVALID_ARGS", "Missing valid alarm payload", null)
                    return
                }
                result.success(AlarmSchedulerNative.scheduleAlarm(this, record))
            }

            "cancelAlarm" -> {
                val alarmId = call.argument<String>("alarmId")
                if (alarmId.isNullOrEmpty()) {
                    result.success(false)
                    return
                }
                result.success(AlarmSchedulerNative.cancelAlarm(this, alarmId))
            }

            "startRingingAudio" -> {
                val alarmId = call.argument<String>("alarmId")
                if (alarmId.isNullOrEmpty()) {
                    result.success(false)
                    return
                }
                val soundId = call.argument<String>("soundId")
                val soundPath = call.argument<String>("soundPath")
                val existing = AlarmNativeStore.getActiveRingingAlarm(this)
                    ?: AlarmNativeStore.getScheduledAlarm(this, alarmId)
                val record = existing?.copy(
                    soundId = soundId ?: existing.soundId,
                    soundPath = soundPath ?: existing.soundPath,
                )
                    ?: NativeAlarmRecord(
                        alarmId = alarmId,
                        label = "",
                        hour = 0,
                        minute = 0,
                        repeatDays = emptyList(),
                        challengeType = null,
                        targetObjectId = null,
                        targetObjectName = null,
                        soundId = soundId,
                        vibrate = true,
                        soundPath = soundPath,
                        triggerAtMillis = System.currentTimeMillis(),
                    )
                AlarmRingingService.start(this, record)
                result.success(true)
            }

            "stopRingingAudio" -> {
                val alarmId = call.argument<String>("alarmId")
                AlarmRingingService.stop(this, alarmId)
                AlarmNativeStore.clearActiveRingingAlarm(this, alarmId)
                configureLockScreenWindow(intent)
                result.success(true)
            }

            "completeAlarmChallenge" -> {
                val alarmId = call.argument<String>("alarmId")
                AlarmNativeStore.clearActiveRingingAlarm(this, alarmId)
                AlarmRingingService.stop(this, alarmId)
                configureLockScreenWindow(intent)
                result.success(true)
            }

            "getActiveRingingAlarm" -> {
                val active = AlarmNativeStore.getActiveRingingAlarm(this)
                result.success(active?.toBridgeMap(isRinging = true))
            }

            else -> result.notImplemented()
        }
    }

    private fun handlePermissionsCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "checkCapabilities" -> {
                result.success(checkCapabilitiesMap())
            }

            "openExactAlarmSettings" -> {
                result.success(openExactAlarmSettings())
            }

            "openFullScreenIntentSettings" -> {
                result.success(openFullScreenIntentSettings())
            }

            "requestIgnoreBatteryOptimizations" -> {
                result.success(openBatteryOptimizationPrompt())
            }

            "openAppSettings" -> {
                result.success(openPackageDetailsSettings())
            }

            else -> result.notImplemented()
        }
    }

    private fun checkCapabilitiesMap(): HashMap<String, Any> {
        val notificationsGranted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            true
        }

        val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val exactAlarmGranted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            alarmManager.canScheduleExactAlarms()
        } else {
            true
        }

        val notificationManager =
            getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val fullScreenIntentGranted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            notificationManager.canUseFullScreenIntent()
        } else {
            true
        }

        val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
        val ignoreBatteryOptimizationsGranted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            powerManager.isIgnoringBatteryOptimizations(packageName)
        } else {
            true
        }

        val cameraGranted =
            ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) ==
                PackageManager.PERMISSION_GRANTED

        return hashMapOf(
            "notifications" to notificationsGranted,
            "exactAlarm" to exactAlarmGranted,
            "fullScreenIntent" to fullScreenIntentGranted,
            "ignoreBatteryOptimizations" to ignoreBatteryOptimizationsGranted,
            "camera" to cameraGranted,
            "timeSensitiveNotifications" to notificationsGranted,
        )
    }

    private fun openExactAlarmSettings(): Boolean {
        return try {
            val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM).apply {
                    data = Uri.parse("package:$packageName")
                }
            } else {
                packageDetailsIntent()
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            openPackageDetailsSettings()
        }
    }

    private fun openFullScreenIntentSettings(): Boolean {
        return try {
            val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT).apply {
                    data = Uri.parse("package:$packageName")
                }
            } else {
                packageDetailsIntent()
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            openPackageDetailsSettings()
        }
    }

    private fun openBatteryOptimizationPrompt(): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                    data = Uri.parse("package:$packageName")
                }
                startActivity(intent)
                true
            } else {
                false
            }
        } catch (_: Exception) {
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                    true
                } else {
                    false
                }
            } catch (_: Exception) {
                openPackageDetailsSettings()
            }
        }
    }

    private fun openPackageDetailsSettings(): Boolean {
        return try {
            startActivity(packageDetailsIntent())
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun packageDetailsIntent(): Intent {
        return Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
            data = Uri.fromParts("package", packageName, null)
        }
    }
}
