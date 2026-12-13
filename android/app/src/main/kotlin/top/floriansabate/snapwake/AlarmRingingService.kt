package top.floriansabate.snapwake

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.core.app.NotificationCompat
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream

class AlarmRingingService : Service() {
    companion object {
        const val CHANNEL_ID = "snapwake_alarm_ringing"
        const val NOTIFICATION_ID = 4201
        const val ACTION_START_RINGING = "top.floriansabate.snapwake.ACTION_START_RINGING"
        const val ACTION_STOP_RINGING = "top.floriansabate.snapwake.ACTION_STOP_RINGING"
        private const val FADE_IN_MS = 2500f

        fun start(
            context: Context,
            record: NativeAlarmRecord,
        ) {
            val intent = Intent(context, AlarmRingingService::class.java).apply {
                action = ACTION_START_RINGING
                putExtra(AlarmSchedulerNative.EXTRA_ALARM_ID, record.alarmId)
                putExtra("alarmJson", record.toJson().toString())
            }
            androidx.core.content.ContextCompat.startForegroundService(context, intent)
        }

        fun stop(context: Context, alarmId: String? = null) {
            val intent = Intent(context, AlarmRingingService::class.java).apply {
                action = ACTION_STOP_RINGING
                if (alarmId != null) {
                    putExtra(AlarmSchedulerNative.EXTRA_ALARM_ID, alarmId)
                }
            }
            context.stopService(intent)
        }
    }

    private var mediaPlayer: MediaPlayer? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var activeRecord: NativeAlarmRecord? = null
    private val fadeInHandler = Handler(Looper.getMainLooper())
    private var fadeInRunnable: Runnable? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP_RINGING -> {
                val alarmId = intent.getStringExtra(AlarmSchedulerNative.EXTRA_ALARM_ID)
                    ?: activeRecord?.alarmId
                stopRinging(alarmId = alarmId, clearActiveStore = true)
                return START_NOT_STICKY
            }

            else -> {
                val record = resolveRecord(intent)
                if (record == null) {
                    stopSelf()
                    return START_NOT_STICKY
                }
                startRinging(record)
                return START_STICKY
            }
        }
    }

    private fun resolveRecord(intent: Intent?): NativeAlarmRecord? {
        val rawJson = intent?.getStringExtra("alarmJson")
        if (!rawJson.isNullOrEmpty()) {
            try {
                NativeAlarmRecord.fromJson(JSONObject(rawJson))?.let { return it }
            } catch (_: Exception) {
            }
        }
        val alarmId = intent?.getStringExtra(AlarmSchedulerNative.EXTRA_ALARM_ID)
        if (!alarmId.isNullOrEmpty()) {
            AlarmNativeStore.getScheduledAlarm(this, alarmId)?.let { return it }
            val active = AlarmNativeStore.getActiveRingingAlarm(this)
            if (active?.alarmId == alarmId) return active
        }
        return AlarmNativeStore.getActiveRingingAlarm(this)
    }

    private fun startRinging(record: NativeAlarmRecord) {
        // Watchdog ticks re-enter here while the same alarm is already
        // ringing — re-post the notification (re-fires the full-screen
        // intent) without restarting audio/vibration.
        val alreadyRinging = activeRecord?.alarmId == record.alarmId
        activeRecord = record
        AlarmNativeStore.setActiveRingingAlarm(this, record)
        AlarmSchedulerNative.scheduleRingingWatchdog(this, record.alarmId)
        AlarmVolumeGuard.engage(this)
        ensureChannel()
        acquireWakeLock()

        val notification = buildAlarmNotification(record)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK,
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }

        if (!alreadyRinging) {
            startLoopingAlarmAudio(record.soundId, record.soundPath, record.fadeIn)
            if (record.vibrate) {
                startAlarmVibration()
            }
        }

        AlarmEventBus.emit(record.toBridgeMap(isRinging = true, eventType = "ringing"))
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return

        val channel = NotificationChannel(
            CHANNEL_ID,
            "Alarm Ringing",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Active alarm notifications and full-screen wake alerts."
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            setBypassDnd(true)
            // MediaPlayer outputs directly onto STREAM_ALARM so notification sound stays silent.
            setSound(null, null)
            enableVibration(false)
        }
        manager.createNotificationChannel(channel)
    }

    private fun buildAlarmNotification(record: NativeAlarmRecord): Notification {
        val fullScreenIntent = AlarmSchedulerNative.buildShowIntent(this, record)
        val isScan = record.challengeType == "scan"
        val title = record.label.ifEmpty { "SnapWake Alarm" }
        val text = if (isScan) {
            val target = record.targetObjectName?.takeIf { it.isNotEmpty() } ?: "registered object"
            "Scan $target to dismiss alarm"
        } else {
            "Alarm ringing"
        }

        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(text)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setAutoCancel(false)
            .setContentIntent(fullScreenIntent)
            .setFullScreenIntent(fullScreenIntent, true)

        if (!isScan) {
            val stopIntent = Intent(this, AlarmRingingService::class.java).apply {
                action = ACTION_STOP_RINGING
                putExtra(AlarmSchedulerNative.EXTRA_ALARM_ID, record.alarmId)
            }
            val stopPendingIntent = PendingIntent.getService(
                this,
                AlarmSchedulerNative.requestCodeFor("stop_${record.alarmId}"),
                stopIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            builder.addAction(0, "Dismiss", stopPendingIntent)
        }

        return builder.build()
    }

    private fun startLoopingAlarmAudio(
        soundId: String?,
        soundPath: String? = null,
        fadeIn: Boolean = false,
    ) {
        stopAudioPlayer()

        // Custom ringtones are materialized to a stable file by the Dart side
        // at schedule time; MediaPlayer handles any length/container.
        if (!soundPath.isNullOrEmpty()) {
            try {
                val player = MediaPlayer().apply {
                    setAudioAttributes(alarmAudioAttributes())
                    setDataSource(soundPath)
                    isLooping = true
                    prepare()
                }
                mediaPlayer = player
                startPlayback(player, fadeIn)
                return
            } catch (_: Exception) {
                // Fall through to bundled asset resolution.
            }
        }

        val flutterAssetKey = flutterAssetKeyForSound(soundId)
        val fallbackKey = flutterAssetKeyForSound(null)

        if (tryStartMediaPlayerFromFlutterAsset(flutterAssetKey, fadeIn)) return
        if (flutterAssetKey != fallbackKey &&
            tryStartMediaPlayerFromFlutterAsset(fallbackKey, fadeIn)
        ) {
            return
        }

        try {
            val alarmUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM) ?: return
            val player = MediaPlayer().apply {
                setAudioAttributes(alarmAudioAttributes())
                setDataSource(this@AlarmRingingService, alarmUri)
                isLooping = true
                prepare()
            }
            mediaPlayer = player
            startPlayback(player, fadeIn)
        } catch (_: Exception) {
        }
    }

    private fun tryStartMediaPlayerFromFlutterAsset(
        assetKey: String,
        fadeIn: Boolean,
    ): Boolean {
        val attributes = alarmAudioAttributes()
        try {
            assets.openFd(assetKey).use { afd ->
                val player = MediaPlayer().apply {
                    setAudioAttributes(attributes)
                    setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
                    isLooping = true
                    prepare()
                }
                mediaPlayer = player
                startPlayback(player, fadeIn)
                return true
            }
        } catch (_: Exception) {
            // Fallback for compressed APK assets: copy stream once into cacheDir.
        }

        return try {
            val fileName = assetKey.substringAfterLast('/')
            val cacheFile = File(cacheDir, "ringtone_$fileName")
            if (!cacheFile.exists() || cacheFile.length() == 0L) {
                assets.open(assetKey).use { input ->
                    FileOutputStream(cacheFile).use { output ->
                        input.copyTo(output)
                    }
                }
            }
            val player = MediaPlayer().apply {
                setAudioAttributes(attributes)
                setDataSource(cacheFile.absolutePath)
                isLooping = true
                prepare()
            }
            mediaPlayer = player
            startPlayback(player, fadeIn)
            true
        } catch (_: Exception) {
            false
        }
    }

    // Starts playback, optionally ramping volume from silence to full over
    // FADE_IN_MS when [fadeIn] is set.
    private fun startPlayback(player: MediaPlayer, fadeIn: Boolean) {
        if (!fadeIn) {
            player.start()
            return
        }
        player.setVolume(0f, 0f)
        player.start()
        fadeInRunnable?.let { fadeInHandler.removeCallbacks(it) }
        val startTime = SystemClock.uptimeMillis()
        val runnable = object : Runnable {
            override fun run() {
                val progress =
                    ((SystemClock.uptimeMillis() - startTime).toFloat() / FADE_IN_MS)
                        .coerceIn(0f, 1f)
                player.setVolume(progress, progress)
                if (progress < 1f) {
                    fadeInHandler.postDelayed(this, 50L)
                }
            }
        }
        fadeInRunnable = runnable
        fadeInHandler.post(runnable)
    }

    private fun alarmAudioAttributes(): AudioAttributes {
        return AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
    }

    private fun flutterAssetKeyForSound(soundId: String?): String {
        // Built-in ids follow `builtin_<file>` and map to `assets/ringtones/<file>.mp3`.
        val fileName = if (soundId != null && soundId.startsWith("builtin_")) {
            "${soundId.removePrefix("builtin_")}.mp3"
        } else {
            "miku_alarm.mp3"
        }
        return "flutter_assets/assets/ringtones/$fileName"
    }

    private fun startAlarmVibration() {
        val pattern = activeRecord?.vibrationPattern
            ?.takeIf { it.isNotEmpty() }
            ?.toLongArray()
            ?: longArrayOf(0, 500, 350, 500, 700)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
                vm.defaultVibrator.vibrate(VibrationEffect.createWaveform(pattern, 0))
            } else {
                @Suppress("DEPRECATION")
                val vibrator = getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    vibrator.vibrate(VibrationEffect.createWaveform(pattern, 0))
                } else {
                    @Suppress("DEPRECATION")
                    vibrator.vibrate(pattern, 0)
                }
            }
        } catch (_: Exception) {
        }
    }

    private fun stopAlarmVibration() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
                vm.defaultVibrator.cancel()
            } else {
                @Suppress("DEPRECATION")
                val vibrator = getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
                vibrator.cancel()
            }
        } catch (_: Exception) {
        }
    }

    private fun stopAudioPlayer() {
        fadeInRunnable?.let { fadeInHandler.removeCallbacks(it) }
        fadeInRunnable = null
        try {
            mediaPlayer?.apply {
                if (isPlaying) stop()
                reset()
                release()
            }
        } catch (_: Exception) {
        } finally {
            mediaPlayer = null
        }
    }

    private fun acquireWakeLock() {
        if (wakeLock?.isHeld == true) return
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = pm.newWakeLock(
            PowerManager.PARTIAL_WAKE_LOCK,
            "snapwake:AlarmRingingServiceWakeLock",
        ).apply {
            acquire(10 * 60 * 1000L)
        }
    }

    private fun releaseWakeLock() {
        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
            }
        } catch (_: Exception) {
        } finally {
            wakeLock = null
        }
    }

    private fun stopRinging(alarmId: String?, clearActiveStore: Boolean) {
        stopAudioPlayer()
        AlarmVolumeGuard.release(this)
        stopAlarmVibration()
        releaseWakeLock()
        val id = alarmId ?: activeRecord?.alarmId
        if (id != null) {
            AlarmSchedulerNative.cancelRingingWatchdog(this, id)
        }
        if (clearActiveStore && id != null) {
            AlarmNativeStore.clearActiveRingingAlarm(this, id)
        }
        val stoppedRecord = activeRecord
        activeRecord = null
        if (id != null) {
            AlarmEventBus.emit(
                stoppedRecord?.toBridgeMap(isRinging = false, eventType = "stopped")
                    ?: hashMapOf(
                        "type" to "stopped",
                        "alarmId" to id,
                        "isRinging" to false,
                    ),
            )
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
    }

    override fun onDestroy() {
        val strayRecord = activeRecord
        activeRecord = null
        stopAudioPlayer()
        AlarmVolumeGuard.release(this)
        stopAlarmVibration()
        releaseWakeLock()
        if (strayRecord != null) {
            AlarmEventBus.emit(strayRecord.toBridgeMap(isRinging = false, eventType = "stopped"))
        }
        super.onDestroy()
    }
}
