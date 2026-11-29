package net.oxog.phonebox.deskpanel

import android.app.Activity
import android.app.ActivityManager
import android.app.admin.DeviceAdminReceiver
import android.app.admin.DevicePolicyManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log

/**
 * Kiosk mode. As the phone's device owner the app locks itself to the screen without asking: no Home, no Recents, no
 * status bar or notification shade (the power menu stays). Otherwise it falls back to Android's screen pinning, which
 * asks once and can be left with Back + Overview. Making the app device owner is done once, from the computer, on a
 * phone without accounts:
 *
 *     adb shell dpm set-device-owner net.oxog.phonebox.deskpanel/.KioskAdminReceiver
 *
 * and undone with [KioskReleaseReceiver].
 */
object Kiosk {
    private fun admin(c: Context) = ComponentName(c, KioskAdminReceiver::class.java)

    private fun policy(c: Context) = c.getSystemService(Context.DEVICE_POLICY_SERVICE) as DevicePolicyManager

    fun isOwner(c: Context): Boolean = policy(c).isDeviceOwnerApp(c.packageName)

    /** Locks or unlocks [activity]; call it while the activity is on screen. */
    @Suppress("DEPRECATION")
    fun apply(activity: Activity, on: Boolean) {
        val am = activity.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val state = if (Build.VERSION.SDK_INT >= 23) am.lockTaskModeState
            else if (am.isInLockTaskMode) ActivityManager.LOCK_TASK_MODE_LOCKED else ActivityManager.LOCK_TASK_MODE_NONE
        val locked = state != ActivityManager.LOCK_TASK_MODE_NONE
        try {
            val owner = isOwner(activity)
            if (on) {
                if (owner) {
                    val dpm = policy(activity)
                    dpm.setLockTaskPackages(admin(activity), arrayOf(activity.packageName))
                    if (Build.VERSION.SDK_INT >= 28)
                        dpm.setLockTaskFeatures(admin(activity), DevicePolicyManager.LOCK_TASK_FEATURE_GLOBAL_ACTIONS)
                    if (Build.VERSION.SDK_INT >= 23) dpm.setStatusBarDisabled(admin(activity), true)
                }
                // pinned from before the app became device owner: start again to get the full lock
                val upgrade = owner && Build.VERSION.SDK_INT >= 23 && state == ActivityManager.LOCK_TASK_MODE_PINNED
                if (upgrade) activity.stopLockTask()
                if (!locked || upgrade) activity.startLockTask()
            } else {
                if (locked) activity.stopLockTask()
                if (owner) unlockPolicy(activity)
            }
        } catch (e: Exception) {
            Log.w("PhoneBox", "kiosk mode could not be changed", e)
        }
    }

    private fun unlockPolicy(c: Context) {
        val dpm = policy(c)
        if (Build.VERSION.SDK_INT >= 23) dpm.setStatusBarDisabled(admin(c), false)
        dpm.setLockTaskPackages(admin(c), emptyArray())
    }

    /** Unlocks the phone and gives up device ownership. */
    @Suppress("DEPRECATION")
    fun release(c: Context) {
        if (!isOwner(c)) return
        unlockPolicy(c) // taking the package off the lock-task list also ends a running lock
        policy(c).clearDeviceOwnerApp(c.packageName)
    }
}

/** What Android needs to make the app a device owner; it asks for no policies of its own. */
class KioskAdminReceiver : DeviceAdminReceiver()

/**
 * The way out when the computer's settings page is not at hand. Only the adb shell can send it (the manifest asks for
 * the DUMP permission):
 *
 *     adb shell am broadcast -n net.oxog.phonebox.deskpanel/.KioskReleaseReceiver
 */
class KioskReleaseReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        Kiosk.release(context)
    }
}
