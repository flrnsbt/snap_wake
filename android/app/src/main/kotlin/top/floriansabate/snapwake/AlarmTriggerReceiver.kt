package top.floriansabate.snapwake

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.PowerManager
import org.json.JSONObject

class AlarmTriggerReceiver : BroadcastReceiver() {
    companion object {
        /// Delay before a ringing alarm is resumed after a reboot/app update.
        private const val RESUME_AFTER_RESTART_DELAY_MS = 3_000L
    }

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            // LOCKED_BOOT_COMPLETED arrives before the first unlock, so alarms
            // are re-armed (and a ringing alarm resumed) even if the phone
            // rebooted overnight and nobody has unlocked it yet.
            Intent.ACTION_LOCKED_BOOT_COMPLETED,
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            -> {
                AlarmSchedulerNative.rescheduleAll(context)
                resumeRingingAfterRestart(context)
            }

            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            -> {
                AlarmSchedulerNative.rescheduleAll(context, recomputeFromWallClock = true)
            }

            AlarmSchedulerNative.ACTION_TRIGGER_ALARM -> {
                handleAlarmTrigger(context, intent)
            }

            AlarmSchedulerNative.ACTION_RINGING_WATCHDOG -> {
                handleRingingWatchdog(context, intent)
            }
        }
    }

    /// A reboot (or app update) must not end a ringing alarm: the active
    /// record survives in storage, so arm a watchdog shortly from now. The
    /// watchdog fires via setAlarmClock, which is allowed to start the
    /// foreground service — unlike starting a mediaPlayback FGS directly from
    /// a BOOT_COMPLETED receiver (blocked on Android 15+).
    private fun resumeRingingAfterRestart(context: Context) {
        val active = AlarmNativeStore.getActiveRingingAlarm(context) ?: return
        AlarmSchedulerNative.scheduleRingingWatchdog(
            context,
            active.alarmId,
            RESUME_AFTER_RESTART_DELAY_MS,
        )
    }

    /// Re-fires while an alarm is still ringing: restarts the foreground
    /// service (which re-posts the full-screen intent notification, pulling
    /// the app back to the foreground) and re-arms the next watchdog tick.
    /// Stops re-arming once the active ringing record is cleared, and cleans
    /// up anything a tick that lost the race with a dismissal left behind.
    private fun handleRingingWatchdog(context: Context, intent: Intent) {
        val alarmId = intent.getStringExtra(AlarmSchedulerNative.EXTRA_ALARM_ID)
        val active = AlarmNativeStore.getActiveRingingAlarm(context)
        if (active == null) {
            if (!alarmId.isNullOrEmpty()) {
                AlarmSchedulerNative.cancelRingingWatchdog(context, alarmId)
            }
            AlarmVolumeGuard.release(context)
            AlarmRingingService.cancelAlarmNotification(context)
            return
        }
        if (!alarmId.isNullOrEmpty() && active.alarmId != alarmId) {
            // Stale tick of a different alarm; the active alarm has its own.
            AlarmSchedulerNative.cancelRingingWatchdog(context, alarmId)
            return
        }

        AlarmSchedulerNative.scheduleRingingWatchdog(context, active.alarmId)
        startRingingWithFallback(context, active)
    }

    /// Starts the ringing foreground service; when the platform denies a
    /// background FGS start (Android 12+ restrictions, aggressive OEM
    /// battery policies) falls back to posting the full-screen-intent
    /// notification directly and relies on the watchdog to keep retrying
    /// until the service can run.
    private fun startRingingWithFallback(context: Context, record: NativeAlarmRecord) {
        // Max out STREAM_ALARM even when only the notification fallback is
        // active — released by AlarmRingingService.stop / clearActiveRinging.
        AlarmVolumeGuard.engage(context)
        try {
            AlarmRingingService.start(context, record)
        } catch (_: Exception) {
            AlarmSchedulerNative.scheduleRingingWatchdog(context, record.alarmId)
            try {
                AlarmRingingService.postAlarmNotification(context, record)
            } catch (_: Exception) {
            }
        }
    }

    private fun handleAlarmTrigger(context: Context, intent: Intent) {
        val powerManager = context.getSystemService(Context.POWER_SERVICE) as PowerManager
        val wakeLock = powerManager.newWakeLock(
            PowerManager.PARTIAL_WAKE_LOCK,
            "snapwake:AlarmTriggerWakeLock",
        )
        wakeLock.acquire(10_000L)

        try {
            val alarmId = intent.getStringExtra(AlarmSchedulerNative.EXTRA_ALARM_ID)
            val stored = if (!alarmId.isNullOrEmpty()) {
                AlarmNativeStore.getScheduledAlarm(context, alarmId)
            } else {
                null
            }
            val record = stored ?: intent.getStringExtra("alarmJson")?.let { raw ->
                try {
                    NativeAlarmRecord.fromJson(JSONObject(raw))
                } catch (_: Exception) {
                    null
                }
            } ?: return

            if (record.repeatDays.isNotEmpty()) {
                val nextTrigger = AlarmSchedulerNative.computeNextTriggerMillis(
                    record,
                    System.currentTimeMillis() + 1_000L,
                )
                AlarmSchedulerNative.scheduleAlarm(
                    context,
                    record.copy(triggerAtMillis = nextTrigger),
                )
            } else {
                AlarmNativeStore.removeScheduledAlarm(context, record.alarmId)
            }

            // A challenge alarm that is already ringing is never displaced by
            // this one; keep ringing (and watching) the active alarm instead.
            val effective = AlarmNativeStore.claimActiveRingingAlarm(context, record)
            if (effective.alarmId == record.alarmId) {
                AlarmEventBus.emit(record.toBridgeMap(isRinging = true, eventType = "fired"))
            }

            // Arm the watchdog up-front so a denied FGS start still retries.
            AlarmSchedulerNative.scheduleRingingWatchdog(context, effective.alarmId)
            startRingingWithFallback(context, effective)
        } finally {
            if (wakeLock.isHeld) {
                wakeLock.release()
            }
        }
    }
}
