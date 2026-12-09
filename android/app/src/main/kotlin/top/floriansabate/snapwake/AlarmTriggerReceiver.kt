package top.floriansabate.snapwake

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.PowerManager
import androidx.core.content.ContextCompat
import org.json.JSONObject

class AlarmTriggerReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            -> {
                AlarmSchedulerNative.rescheduleAll(context)
            }

            AlarmSchedulerNative.ACTION_TRIGGER_ALARM -> {
                handleAlarmTrigger(context, intent)
            }

            AlarmSchedulerNative.ACTION_RINGING_WATCHDOG -> {
                handleRingingWatchdog(context, intent)
            }
        }
    }

    /// Re-fires while an alarm is still ringing: restarts the foreground
    /// service (which re-posts the full-screen intent notification, pulling
    /// the app back to the foreground) and re-arms the next watchdog tick.
    /// Stops re-arming once the active ringing record is cleared.
    private fun handleRingingWatchdog(context: Context, intent: Intent) {
        val alarmId = intent.getStringExtra(AlarmSchedulerNative.EXTRA_ALARM_ID)
        val active = AlarmNativeStore.getActiveRingingAlarm(context) ?: return
        if (!alarmId.isNullOrEmpty() && active.alarmId != alarmId) return

        AlarmSchedulerNative.scheduleRingingWatchdog(context, active.alarmId)
        try {
            AlarmRingingService.start(context, active)
        } catch (_: Exception) {
            // Background FGS start can be denied on some OEM builds; the
            // next watchdog tick retries.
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

            AlarmNativeStore.setActiveRingingAlarm(context, record)
            AlarmEventBus.emit(record.toBridgeMap(isRinging = true, eventType = "fired"))

            val serviceIntent = Intent(context, AlarmRingingService::class.java).apply {
                action = AlarmRingingService.ACTION_START_RINGING
                putExtra(AlarmSchedulerNative.EXTRA_ALARM_ID, record.alarmId)
                putExtra("alarmJson", record.toJson().toString())
            }
            ContextCompat.startForegroundService(context, serviceIntent)
        } finally {
            if (wakeLock.isHeld) {
                wakeLock.release()
            }
        }
    }
}
