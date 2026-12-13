package top.floriansabate.snapwake

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/**
 * Native alarm metadata stored in [SharedPreferences] so broadcasts, reboot
 * receivers, and the ringing service can run even when Flutter is terminated.
 */
data class NativeAlarmRecord(
    val alarmId: String,
    val label: String,
    val hour: Int,
    val minute: Int,
    val repeatDays: List<Int>,
    val challengeType: String?,
    val targetObjectId: String?,
    val targetObjectName: String?,
    val soundId: String?,
    val vibrate: Boolean,
    val vibrationPattern: List<Long>? = null,
    val soundPath: String? = null,
    val fadeIn: Boolean = false,
    val triggerAtMillis: Long,
) {
    fun toJson(): JSONObject {
        val repeatArray = JSONArray()
        repeatDays.forEach { repeatArray.put(it) }
        return JSONObject().apply {
            put("alarmId", alarmId)
            put("label", label)
            put("hour", hour)
            put("minute", minute)
            put("repeatDays", repeatArray)
            put("challengeType", challengeType ?: JSONObject.NULL)
            put("targetObjectId", targetObjectId ?: JSONObject.NULL)
            put("targetObjectName", targetObjectName ?: JSONObject.NULL)
            put("soundId", soundId ?: JSONObject.NULL)
            put("vibrate", vibrate)
            if (vibrationPattern != null) {
                val arr = JSONArray()
                vibrationPattern.forEach { arr.put(it) }
                put("vibrationPattern", arr)
            } else {
                put("vibrationPattern", JSONObject.NULL)
            }
            put("soundPath", soundPath ?: JSONObject.NULL)
            put("fadeIn", fadeIn)
            put("triggerAtMillis", triggerAtMillis)
        }
    }

    fun toBridgeMap(isRinging: Boolean = false, eventType: String? = null): HashMap<String, Any?> {
        return hashMapOf<String, Any?>(
            "alarmId" to alarmId,
            "challengeType" to challengeType,
            "targetObjectId" to targetObjectId,
            "soundId" to soundId,
            "triggerAtMillis" to triggerAtMillis,
            "isRinging" to isRinging,
        ).apply {
            if (eventType != null) {
                put("type", eventType)
            }
        }
    }

    companion object {
        fun fromJson(json: JSONObject): NativeAlarmRecord? {
            val alarmId = json.optString("alarmId", "")
            if (alarmId.isEmpty()) return null

            val repeatDays = mutableListOf<Int>()
            val repeatArray = json.optJSONArray("repeatDays")
            if (repeatArray != null) {
                for (i in 0 until repeatArray.length()) {
                    repeatArray.optInt(i).takeIf { it in 1..7 }?.let(repeatDays::add)
                }
            }

            fun optNullableString(key: String): String? {
                if (json.isNull(key)) return null
                val value = json.optString(key, "")
                return value.ifEmpty { null }
            }

            return NativeAlarmRecord(
                alarmId = alarmId,
                label = json.optString("label", ""),
                hour = json.optInt("hour", 7).coerceIn(0, 23),
                minute = json.optInt("minute", 0).coerceIn(0, 59),
                repeatDays = repeatDays,
                challengeType = optNullableString("challengeType"),
                targetObjectId = optNullableString("targetObjectId"),
                targetObjectName = optNullableString("targetObjectName"),
                soundId = optNullableString("soundId"),
                vibrate = json.optBoolean("vibrate", true),
                vibrationPattern = json.optJSONArray("vibrationPattern")?.let { arr ->
                    (0 until arr.length()).map { arr.optLong(it) }
                },
                soundPath = optNullableString("soundPath"),
                fadeIn = json.optBoolean("fadeIn", false),
                triggerAtMillis = json.optLong("triggerAtMillis", System.currentTimeMillis()),
            )
        }

        fun fromArguments(args: Map<*, *>): NativeAlarmRecord? {
            val alarmId = args["alarmId"] as? String ?: return null
            if (alarmId.isEmpty()) return null

            val rawDays = args["repeatDays"] as? List<*>
            val repeatDays = rawDays
                ?.mapNotNull { (it as? Number)?.toInt()?.takeIf { d -> d in 1..7 } }
                ?.distinct()
                ?: emptyList()

            return NativeAlarmRecord(
                alarmId = alarmId,
                label = args["label"] as? String ?: "",
                hour = ((args["hour"] as? Number)?.toInt() ?: 7).coerceIn(0, 23),
                minute = ((args["minute"] as? Number)?.toInt() ?: 0).coerceIn(0, 59),
                repeatDays = repeatDays,
                challengeType = args["challengeType"] as? String,
                targetObjectId = args["targetObjectId"] as? String,
                targetObjectName = args["targetObjectName"] as? String,
                soundId = args["soundId"] as? String,
                vibrate = args["vibrate"] as? Boolean ?: true,
                vibrationPattern = (args["vibrationPattern"] as? List<*>)
                    ?.mapNotNull { (it as? Number)?.toLong() },
                soundPath = (args["soundPath"] as? String)?.ifEmpty { null },
                fadeIn = args["fadeIn"] as? Boolean ?: false,
                triggerAtMillis = (args["triggerAtMillis"] as? Number)?.toLong()
                    ?: System.currentTimeMillis(),
            )
        }
    }
}

object AlarmNativeStore {
    private const val PREFS_NAME = "snapwake_native_alarms"
    private const val KEY_SCHEDULED = "scheduled_alarms"
    private const val KEY_ACTIVE_RINGING = "active_ringing_alarm"

    private fun prefs(context: Context) = AlarmStorage.prefs(context, PREFS_NAME)

    @Synchronized
    fun saveScheduledAlarm(context: Context, record: NativeAlarmRecord) {
        val map = loadScheduledRoot(context)
        map.put(record.alarmId, record.toJson())
        prefs(context).edit().putString(KEY_SCHEDULED, map.toString()).commit()
    }

    @Synchronized
    fun getScheduledAlarm(context: Context, alarmId: String): NativeAlarmRecord? {
        val map = loadScheduledRoot(context)
        val obj = map.optJSONObject(alarmId) ?: return null
        return NativeAlarmRecord.fromJson(obj)
    }

    @Synchronized
    fun getAllScheduledAlarms(context: Context): List<NativeAlarmRecord> {
        val map = loadScheduledRoot(context)
        val result = mutableListOf<NativeAlarmRecord>()
        val keys = map.keys()
        while (keys.hasNext()) {
            val key = keys.next()
            val obj = map.optJSONObject(key) ?: continue
            NativeAlarmRecord.fromJson(obj)?.let(result::add)
        }
        return result
    }

    @Synchronized
    fun removeScheduledAlarm(context: Context, alarmId: String) {
        val map = loadScheduledRoot(context)
        map.remove(alarmId)
        prefs(context).edit().putString(KEY_SCHEDULED, map.toString()).commit()
    }

    @Synchronized
    fun setActiveRingingAlarm(context: Context, record: NativeAlarmRecord) {
        prefs(context).edit().putString(KEY_ACTIVE_RINGING, record.toJson().toString()).commit()
    }

    /// Registers [record] as the ringing alarm unless a *different* alarm that
    /// requires a challenge is already ringing: a later alarm (especially one
    /// without a challenge) must never displace it. Returns the record that is
    /// actually active, which callers must then ring.
    @Synchronized
    fun claimActiveRingingAlarm(context: Context, record: NativeAlarmRecord): NativeAlarmRecord {
        val current = getActiveRingingAlarm(context)
        if (current != null &&
            current.alarmId != record.alarmId &&
            current.challengeType != null
        ) {
            return current
        }
        setActiveRingingAlarm(context, record)
        return record
    }

    @Synchronized
    fun getActiveRingingAlarm(context: Context): NativeAlarmRecord? {
        val raw = prefs(context).getString(KEY_ACTIVE_RINGING, null) ?: return null
        return try {
            NativeAlarmRecord.fromJson(JSONObject(raw))
        } catch (_: Exception) {
            null
        }
    }

    @Synchronized
    fun clearActiveRingingAlarm(context: Context, alarmId: String? = null) {
        if (alarmId != null) {
            val current = getActiveRingingAlarm(context)
            if (current != null && current.alarmId != alarmId) return
        }
        prefs(context).edit().remove(KEY_ACTIVE_RINGING).commit()
    }

    fun shouldBlockBackDismiss(context: Context): Boolean {
        val active = getActiveRingingAlarm(context) ?: return false
        return active.challengeType != null
    }

    // True while an alarm that requires a challenge (scan or math) is
    // ringing — used to lock hardware volume keys.
    fun isChallengeAlarmRinging(context: Context): Boolean {
        val active = getActiveRingingAlarm(context) ?: return false
        return active.challengeType != null
    }

    private fun loadScheduledRoot(context: Context): JSONObject {
        val raw = prefs(context).getString(KEY_SCHEDULED, null) ?: return JSONObject()
        return try {
            JSONObject(raw)
        } catch (_: Exception) {
            JSONObject()
        }
    }
}
