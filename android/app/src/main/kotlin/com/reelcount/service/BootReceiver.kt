package com.reelcount.service

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import com.reelcount.data.CountRepository
import com.reelcount.data.SettingsRepository
import com.reelcount.util.AccessibilityUtils
import com.reelcount.widget.ReelCountWidget
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/**
 * Restarts the counter service after a reboot or an app update.
 *
 * The accessibility service itself is restored by the system, so all that is
 * needed here is the foreground service and a settings refresh.
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(
        context: Context,
        intent: Intent?,
    ) {
        val action = intent?.action ?: return
        if (action != Intent.ACTION_BOOT_COMPLETED &&
            action != Intent.ACTION_MY_PACKAGE_REPLACED
        ) {
            return
        }

        try {
            SettingsRepository.get(context).clearExpiredLockIfNeeded()
        } catch (error: Exception) {
            Log.w(TAG, "Could not refresh settings on boot", error)
        }

        if (AccessibilityUtils.isServiceEnabled(context)) {
            ReelCountForegroundService.start(context)
        }

        // Both remaining jobs are async (Room mirror, widget paint). Without
        // goAsync() the process may be killed the moment onReceive returns,
        // before either finishes. Hold the broadcast open until they are done.
        val pending = goAsync()
        val appContext = context.applicationContext
        CoroutineScope(SupervisorJob() + Dispatchers.IO).launch {
            try {
                runCatching {
                    SettingsRepository.get(appContext).refreshFromDatabase()
                }.onFailure { Log.w(TAG, "Could not reload settings on boot", it) }
                // A new day or a new build can leave the widget stale.
                val total = CountRepository.get(appContext).todayTotal()
                ReelCountWidget.update(appContext, total)
            } catch (error: Exception) {
                Log.w(TAG, "Boot refresh failed", error)
            } finally {
                pending.finish()
            }
        }
    }

    private companion object {
        const val TAG = "ReelCountBoot"
    }
}
