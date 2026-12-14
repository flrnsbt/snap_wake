package top.floriansabate.snapwake

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.database.ContentObserver
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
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

        /// Stops ringing and cleans up every piece of native state — volume
        /// guard, watchdog, notification — even when the service itself is
        /// not running (e.g. an FGS start was denied and only the fallback
        /// notification was posted).
        fun stop(context: Context, alarmId: String? = null) {
            AlarmVolumeGuard.release(context)
            cancelAlarmNotification(context)
            if (alarmId != null) {
                AlarmSchedulerNative.cancelRingingWatchdog(context, alarmId)
            }
            val intent = Intent(context, AlarmRingingService::class.java).apply {
                action = ACTION_STOP_RINGING
                if (alarmId != null) {
                    putExtra(AlarmSchedulerNative.EXTRA_ALARM_ID, alarmId)
                }
            }
            context.stopService(intent)
        }

        /// The single dismissal path: clears the active record first (so a
        /// racing watchdog tick sees "not ringing"), then cancels the
        /// watchdog, releases the volume guard, removes the notification and
        /// stops the service. Returns false (and does nothing) when a
        /// *different* alarm than [alarmId] is the one ringing.
        fun dismiss(context: Context, alarmId: String? = null): Boolean {
            val active = AlarmNativeStore.getActiveRingingAlarm(context)
            if (alarmId != null && active != null && active.alarmId != alarmId) return false
            val id = alarmId ?: active?.alarmId
            AlarmNativeStore.clearActiveRingingAlarm(context, id)
            stop(context, id)
            return true
        }

        fun cancelAlarmNotification(context: Context) {
            val manager = context.applicationContext
                .getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.cancel(NOTIFICATION_ID)
        }

        /// Posts the alarm notification directly, without the foreground
        /// service. Used as a fallback when the platform refuses to start a
        /// foreground service from the background (Android 12+ OEM
        /// restrictions): the notification still carries the full-screen
        /// intent, which launches the activity and lets the app take over.
        fun postAlarmNotification(context: Context, record: NativeAlarmRecord) {
            val app = context.applicationContext
            ensureChannel(app)
            val manager = app.getSystemService(Context.NOTIFICATION_SERVICE)
                as NotificationManager
            manager.notify(
                NOTIFICATION_ID,
                buildAlarmNotification(app, record),
            )
        }

        fun ensureChannel(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val app = context.applicationContext
            val manager = app.getSystemService(Context.NOTIFICATION_SERVICE)
                as NotificationManager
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

        fun buildAlarmNotification(context: Context, record: NativeAlarmRecord): Notification {
            val app = context.applicationContext
            val fullScreenIntent = AlarmSchedulerNative.buildShowIntent(app, record)
            val isScan = record.challengeType == "scan"
            val title = record.label.ifEmpty { "SnapWake Alarm" }
            val text = if (isScan) {
                val target = record.targetObjectName?.takeIf { it.isNotEmpty() } ?: "registered object"
                "Scan $target to dismiss alarm"
            } else {
                "Alarm ringing"
            }

            // Ongoing + no actions: the alarm can only be silenced from inside
            // the app (challenge solve or in-app dismiss), never from the shade.
            return NotificationCompat.Builder(app, CHANNEL_ID)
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
                .build()
        }
    }

    private var mediaPlayer: MediaPlayer? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var activeRecord: NativeAlarmRecord? = null
    private var vibrationActive = false
    private val fadeInHandler = Handler(Looper.getMainLooper())
    private var fadeInRunnable: Runnable? = null
    private var volumeObserver: ContentObserver? = null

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

    private fun startRinging(requested: NativeAlarmRecord) {
        // A challenge alarm that is already ringing is never displaced by a
        // later alarm: ring whatever the store says is active.
        val record = AlarmNativeStore.claimActiveRingingAlarm(this, requested)
        // Watchdog ticks re-enter here while the same alarm is already
        // ringing — re-post the notification (re-fires the full-screen
        // intent) without restarting audio/vibration.
        val alreadyRinging = activeRecord?.alarmId == record.alarmId
        activeRecord = record
        AlarmSchedulerNative.scheduleRingingWatchdog(this, record.alarmId)
        AlarmVolumeGuard.engage(this)
        registerVolumeObserver()
        ensureChannel(this)
        acquireWakeLock()

        val notification = buildAlarmNotification(this, record)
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
        } else {
            // Watchdog re-entry: audio/vibration may have silently died
            // (player error, audio-focus loss, OEM killing playback). Verify
            // and restart so the alarm can never go quiet while "ringing".
            ensurePlaybackAlive(record)
        }

        AlarmEventBus.emit(record.toBridgeMap(isRinging = true, eventType = "ringing"))
    }

    /// Called on watchdog re-entry while the same alarm is already ringing:
    /// restarts audio playback if the player died and restarts vibration if
    /// it was cancelled, so "ringing" state always matches reality.
    private fun ensurePlaybackAlive(record: NativeAlarmRecord) {
        val playing = try {
            mediaPlayer?.isPlaying == true
        } catch (_: Exception) {
            false
        }
        if (!playing) {
            startLoopingAlarmAudio(record.soundId, record.soundPath, record.fadeIn)
        }
        if (record.vibrate && !vibrationActive) {
            startAlarmVibration()
        }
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
        // Built-in ids follow `builtin_<file>` and map to `assets/ringtones/<file>.audio`.
        val fileName = if (soundId != null && soundId.startsWith("builtin_")) {
            "${soundId.removePrefix("builtin_")}.audio"
        } else {
            "miku_alarm.audio"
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
            vibrationActive = true
        } catch (_: Exception) {
        }
    }

    /// Re-asserts max alarm volume the instant anything lowers it (volume
    /// panel, quick settings, another app), instead of waiting for the next
    /// watchdog tick. engage() only writes when the level is below max, so
    /// our own write cannot loop.
    private fun registerVolumeObserver() {
        if (volumeObserver != null) return
        val observer = object : ContentObserver(Handler(Looper.getMainLooper())) {
            override fun onChange(selfChange: Boolean) {
                if (activeRecord != null) {
                    AlarmVolumeGuard.engage(this@AlarmRingingService)
                }
            }
        }
        try {
            contentResolver.registerContentObserver(Settings.System.CONTENT_URI, true, observer)
            volumeObserver = observer
        } catch (_: Exception) {
        }
    }

    private fun unregisterVolumeObserver() {
        val observer = volumeObserver ?: return
        volumeObserver = null
        try {
            contentResolver.unregisterContentObserver(observer)
        } catch (_: Exception) {
        }
    }

    private fun stopAlarmVibration() {
        vibrationActive = false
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
        unregisterVolumeObserver()
        stopAudioPlayer()
        AlarmVolumeGuard.release(this)
        stopAlarmVibration()
        releaseWakeLock()
        cancelAlarmNotification(this)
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
        unregisterVolumeObserver()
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
