package top.floriansabate.snapwake

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import java.util.Calendar
import java.util.zip.CRC32

object AlarmSchedulerNative {
    const val ACTION_TRIGGER_ALARM = "top.floriansabate.snapwake.ACTION_TRIGGER_ALARM"
    const val ACTION_RINGING_WATCHDOG = "top.floriansabate.snapwake.ACTION_RINGING_WATCHDOG"
    const val EXTRA_ALARM_ID = "alarmId"
    const val EXTRA_CHALLENGE_TYPE = "challengeType"
    const val EXTRA_FROM_ALARM_NOTIFICATION = "fromAlarmNotification"

    /// While an alarm is ringing, a watchdog alarm re-fires this often so a
    /// killed app/process is forced back to the ringing UI via the
    /// full-screen intent notification.
    const val RINGING_WATCHDOG_INTERVAL_MS = 20_000L

    fun scheduleAlarm(context: Context, record: NativeAlarmRecord): Boolean {
        val now = System.currentTimeMillis()
        val triggerAt = if (record.triggerAtMillis > now) {
            record.triggerAtMillis
        } else {
            computeNextTriggerMillis(record, now)
        }

        val updated = record.copy(triggerAtMillis = triggerAt)
        AlarmNativeStore.saveScheduledAlarm(context, updated)

        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

        // setAlarmClock is exempt from SCHEDULE_EXACT_ALARM / exact-alarm
        // capability checks — it always schedules, even when the user has
        // denied exact alarms. Never gate this behind canScheduleExactAlarms.
        val showIntent = buildShowIntent(context, updated)
        val operationIntent = buildTriggerIntent(context, updated)
        val clockInfo = AlarmManager.AlarmClockInfo(triggerAt, showIntent)
        alarmManager.setAlarmClock(clockInfo, operationIntent)
        return true
    }

    fun cancelAlarm(context: Context, alarmId: String): Boolean {
        AlarmNativeStore.removeScheduledAlarm(context, alarmId)
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context, AlarmTriggerReceiver::class.java).apply {
            action = ACTION_TRIGGER_ALARM
        }
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            requestCodeFor(alarmId),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        alarmManager.cancel(pendingIntent)
        pendingIntent.cancel()
        return true
    }

    /// Arms (or re-arms) the ringing watchdog for [alarmId] to fire after
    /// [delayMs]. Each firing reschedules itself while the alarm is still
    /// active, so it self-terminates once ringing stops.
    ///
    /// Uses setAlarmClock whenever the active record is known: it is exempt
    /// from Doze rate-limiting and exact-alarm permission checks, so ticks
    /// are never delayed. (While ringing it may show as the "next alarm".)
    fun scheduleRingingWatchdog(
        context: Context,
        alarmId: String,
        delayMs: Long = RINGING_WATCHDOG_INTERVAL_MS,
    ) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val triggerAt = System.currentTimeMillis() + delayMs
        val intent = Intent(context, AlarmTriggerReceiver::class.java).apply {
            action = ACTION_RINGING_WATCHDOG
            putExtra(EXTRA_ALARM_ID, alarmId)
        }
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            requestCodeFor("watchdog_$alarmId"),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val active = AlarmNativeStore.getActiveRingingAlarm(context)
            ?.takeIf { it.alarmId == alarmId }
        if (active != null) {
            alarmManager.setAlarmClock(
                AlarmManager.AlarmClockInfo(triggerAt, buildShowIntent(context, active)),
                pendingIntent,
            )
            return
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
            alarmManager.canScheduleExactAlarms()
        ) {
            alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pendingIntent)
        } else {
            alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pendingIntent)
        }
    }

    fun cancelRingingWatchdog(context: Context, alarmId: String) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context, AlarmTriggerReceiver::class.java).apply {
            action = ACTION_RINGING_WATCHDOG
        }
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            requestCodeFor("watchdog_$alarmId"),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        alarmManager.cancel(pendingIntent)
        pendingIntent.cancel()
    }

    /// How far in the past a missed trigger may be and still re-fire shortly
    /// after boot/reschedule instead of being skipped or pushed to next week.
    const val MISSED_ALARM_REFIRE_WINDOW_MS = 12L * 60 * 60 * 1000
    private const val MISSED_ALARM_REFIRE_DELAY_MS = 5_000L

    /// One-shot alarms further out than this keep their stored absolute time
    /// on wall-clock changes (they were scheduled for a specific date).
    private const val ONE_SHOT_RECOMPUTE_HORIZON_MS = 25L * 60 * 60 * 1000

    /// Re-arms every stored alarm.
    ///
    /// [recomputeFromWallClock] must be true for TIME_SET / TIMEZONE_CHANGED:
    /// stored absolute timestamps are stale then, so each alarm is recomputed
    /// from its hour/minute instead of keeping (or re-firing) the old instant.
    fun rescheduleAll(context: Context, recomputeFromWallClock: Boolean = false) {
        val alarms = AlarmNativeStore.getAllScheduledAlarms(context)
        val now = System.currentTimeMillis()
        for (alarm in alarms) {
            if (recomputeFromWallClock) {
                val dateSpecificOneShot = alarm.repeatDays.isEmpty() &&
                    alarm.triggerAtMillis - now > ONE_SHOT_RECOMPUTE_HORIZON_MS
                val next = if (dateSpecificOneShot) {
                    alarm.triggerAtMillis
                } else {
                    computeNextTriggerMillis(alarm, now)
                }
                scheduleAlarm(context, alarm.copy(triggerAtMillis = next))
                continue
            }

            val missedBy = now - alarm.triggerAtMillis
            if (alarm.triggerAtMillis <= now && missedBy < MISSED_ALARM_REFIRE_WINDOW_MS) {
                // Phone was off or the process was dead at trigger time:
                // re-fire shortly after boot instead of silently skipping.
                // For repeating alarms the trigger receiver reschedules the
                // next occurrence once this one fires.
                scheduleAlarm(
                    context,
                    alarm.copy(triggerAtMillis = now + MISSED_ALARM_REFIRE_DELAY_MS),
                )
                continue
            }
            if (alarm.repeatDays.isEmpty() && alarm.triggerAtMillis <= now) {
                // Stale one-shot alarm: skip firing long after the fact.
                AlarmNativeStore.removeScheduledAlarm(context, alarm.alarmId)
                continue
            }
            val nextTrigger = if (alarm.repeatDays.isNotEmpty() || alarm.triggerAtMillis <= now) {
                computeNextTriggerMillis(alarm, now)
            } else {
                alarm.triggerAtMillis
            }
            scheduleAlarm(context, alarm.copy(triggerAtMillis = nextTrigger))
        }
    }

    fun computeNextTriggerMillis(record: NativeAlarmRecord, nowMillis: Long): Long {
        val base = Calendar.getInstance().apply {
            timeInMillis = nowMillis
            set(Calendar.HOUR_OF_DAY, record.hour)
            set(Calendar.MINUTE, record.minute)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }

        if (record.repeatDays.isEmpty()) {
            if (base.timeInMillis <= nowMillis) {
                base.add(Calendar.DAY_OF_YEAR, 1)
            }
            return base.timeInMillis
        }

        val allowedIsoDays = record.repeatDays.toSet()
        for (offset in 0..7) {
            val candidate = (base.clone() as Calendar).apply {
                add(Calendar.DAY_OF_YEAR, offset)
            }
            val isoWeekday = toIsoWeekday(candidate.get(Calendar.DAY_OF_WEEK))
            if (allowedIsoDays.contains(isoWeekday) && candidate.timeInMillis > nowMillis) {
                return candidate.timeInMillis
            }
        }

        base.add(Calendar.DAY_OF_YEAR, 1)
        return base.timeInMillis
    }

    private fun toIsoWeekday(calendarDayOfWeek: Int): Int {
        return when (calendarDayOfWeek) {
            Calendar.MONDAY -> 1
            Calendar.TUESDAY -> 2
            Calendar.WEDNESDAY -> 3
            Calendar.THURSDAY -> 4
            Calendar.FRIDAY -> 5
            Calendar.SATURDAY -> 6
            Calendar.SUNDAY -> 7
            else -> 1
        }
    }

    fun buildShowIntent(context: Context, record: NativeAlarmRecord): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_ALARM_ID, record.alarmId)
            putExtra(EXTRA_CHALLENGE_TYPE, record.challengeType)
            putExtra(EXTRA_FROM_ALARM_NOTIFICATION, true)
        }
        return PendingIntent.getActivity(
            context,
            requestCodeFor("show_${record.alarmId}"),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun buildTriggerIntent(context: Context, record: NativeAlarmRecord): PendingIntent {
        val intent = Intent(context, AlarmTriggerReceiver::class.java).apply {
            action = ACTION_TRIGGER_ALARM
            putExtra(EXTRA_ALARM_ID, record.alarmId)
            putExtra("alarmJson", record.toJson().toString())
        }
        return PendingIntent.getBroadcast(
            context,
            requestCodeFor(record.alarmId),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    fun requestCodeFor(key: String): Int {
        val crc = CRC32()
        crc.update(key.toByteArray(Charsets.UTF_8))
        return (crc.value and 0x7fffffffL).toInt()
    }
}
