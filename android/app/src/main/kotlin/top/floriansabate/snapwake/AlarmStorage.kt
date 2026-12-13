package top.floriansabate.snapwake

import android.content.Context
import android.content.SharedPreferences
import android.os.Build
import android.os.UserManager

/**
 * SharedPreferences in device-protected storage, so alarms can be re-armed
 * and re-ring on LOCKED_BOOT_COMPLETED, before the user first unlocks the
 * phone after a reboot (credential-protected storage is unreadable until then).
 *
 * Existing credential-protected files are migrated the first time they are
 * reachable (i.e. once the user is unlocked).
 */
object AlarmStorage {
    private val migrated = HashSet<String>()

    @Synchronized
    fun prefs(context: Context, name: String): SharedPreferences {
        val app = context.applicationContext
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) {
            return app.getSharedPreferences(name, Context.MODE_PRIVATE)
        }
        val device = app.createDeviceProtectedStorageContext()
        if (name !in migrated && isUserUnlocked(app)) {
            try {
                device.moveSharedPreferencesFrom(app, name)
            } catch (_: Exception) {
            }
            migrated.add(name)
        }
        return device.getSharedPreferences(name, Context.MODE_PRIVATE)
    }

    private fun isUserUnlocked(app: Context): Boolean {
        return app.getSystemService(UserManager::class.java)?.isUserUnlocked != false
    }
}
