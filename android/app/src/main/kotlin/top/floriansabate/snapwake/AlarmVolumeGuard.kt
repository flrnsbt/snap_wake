package top.floriansabate.snapwake

import android.content.Context
import android.media.AudioManager

/**
 * While an alarm rings, forces STREAM_ALARM to its maximum volume and restores
 * the user's previous volume once ringing stops.
 *
 * The guard state is persisted in SharedPreferences so a killed service
 * process still restores the original volume, and [engage] is idempotent —
 * repeated calls (e.g. every ringing-watchdog tick) re-assert max volume
 * without overwriting the saved level.
 */
object AlarmVolumeGuard {
    private const val PREFS_NAME = "snapwake_volume_guard"
    private const val KEY_ACTIVE = "active"
    private const val KEY_SAVED_VOLUME = "saved_volume"

    fun engage(context: Context) {
        val app = context.applicationContext
        val audio = app.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val stream = AudioManager.STREAM_ALARM
        val max = audio.getStreamMaxVolume(stream)
        val prefs = app.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

        if (!prefs.getBoolean(KEY_ACTIVE, false)) {
            prefs.edit()
                .putBoolean(KEY_ACTIVE, true)
                .putInt(KEY_SAVED_VOLUME, audio.getStreamVolume(stream))
                .apply()
        }

        try {
            if (audio.getStreamVolume(stream) < max) {
                audio.setStreamVolume(stream, max, 0)
            }
        } catch (_: Exception) {
        }
    }

    fun release(context: Context) {
        val app = context.applicationContext
        val prefs = app.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (!prefs.getBoolean(KEY_ACTIVE, false)) return

        val saved = prefs.getInt(KEY_SAVED_VOLUME, -1)
        prefs.edit().clear().apply()
        if (saved < 0) return

        val audio = app.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val stream = AudioManager.STREAM_ALARM
        try {
            audio.setStreamVolume(
                stream,
                saved.coerceIn(0, audio.getStreamMaxVolume(stream)),
                0,
            )
        } catch (_: Exception) {
        }
    }
}
