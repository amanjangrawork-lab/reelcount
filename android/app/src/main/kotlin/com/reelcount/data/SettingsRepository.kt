package com.reelcount.data

import android.content.Context
import android.content.SharedPreferences
import android.util.Log
import com.reelcount.db.ReelCountDatabase
import com.reelcount.db.Settings
import com.reelcount.util.PerAppCounts
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.util.concurrent.Executors

/**
 * Single write path for settings.
 *
 * Room is the authoritative, documented store (the `settings` table). The
 * accessibility service needs the settings synchronously on every scroll event
 * and must not touch disk there, so this repository keeps one in-memory
 * snapshot and a small private SharedPreferences cache that survives process
 * death. Writes update the snapshot and the cache immediately, and the Room row
 * asynchronously; a failed Room write is logged rather than crashing a UI
 * toggle, and the next app launch reloads the snapshot from Room.
 */
class SettingsRepository private constructor(context: Context) {
    private val appContext = context.applicationContext
    private val prefs: SharedPreferences =
        appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    /** Serialises write generations so an older write cannot clear a newer one. */
    private val generationLock = Any()

    @Volatile
    private var writeGeneration = 0L

    @Volatile
    private var cached: ReelCountSettings = readFromPrefs(prefs)

    /**
     * Single-threaded mirror queue. Each write launches its own IO coroutine,
     * so two Room mirrors could complete out of order and leave the older
     * snapshot in the database; a FIFO single thread preserves write order.
     * Lives for the process lifetime, like the repository singleton.
     */
    private val mirrorScope =
        CoroutineScope(SupervisorJob() + Executors.newSingleThreadExecutor().asCoroutineDispatcher())

    /**
     * Set when a snapshot could not be mirrored to Room. [refreshFromDatabase]
     * then pushes the in-memory snapshot instead of adopting the stale row, so a
     * failed database write cannot silently revert a setting the user changed.
     */
    @Volatile
    private var pendingDbWrite: Boolean = false

    /** Persisted mirror of [pendingDbWrite], so a process death cannot make
     *  [refreshFromDatabase] adopt a stale Room row after a failed/interrupted
     *  write. */
    private fun isPendingDbWritePersisted(): Boolean = prefs.getBoolean(KEY_PENDING_DB_WRITE, false)

    private fun setPendingDbWritePersisted(value: Boolean) {
        prefs.edit().putBoolean(KEY_PENDING_DB_WRITE, value).apply()
    }

    fun current(): ReelCountSettings = cached

    fun updateLimit(limit: Int) {
        write(cached.copy(limit = ReelCountSettings.coerceLimit(limit)))
    }

    fun setBlockEnabled(enabled: Boolean) {
        write(cached.copy(blockEnabled = enabled))
    }

    fun setOverlayEnabled(enabled: Boolean) {
        write(cached.copy(overlayEnabled = enabled))
    }

    fun setPerAppEnabled(
        pkg: String,
        enabled: Boolean,
    ) {
        val toggles = cached.perAppEnabled.toMutableMap()
        toggles[pkg] = enabled
        write(cached.copy(perAppEnabled = toggles))
    }

    fun setAllDayLockUntil(untilEpochMillis: Long) {
        write(cached.copy(allDayLockUntil = untilEpochMillis.coerceAtLeast(0L)))
    }

    fun clearAllDayLock() {
        write(cached.copy(allDayLockUntil = 0L))
    }

    /** Called at boot so an expired lock does not linger in the store. */
    fun clearExpiredLockIfNeeded() {
        val until = cached.allDayLockUntil
        if (until > 0L && until <= System.currentTimeMillis()) {
            clearAllDayLock()
        }
    }

    /** Reloads the snapshot from Room, called at startup and on service connect. */
    suspend fun refreshFromDatabase() =
        withContext(Dispatchers.IO) {
            if (pendingDbWrite || isPendingDbWritePersisted()) {
                val ok = mirrorToRoom(cached)
                pendingDbWrite = !ok
                if (ok) setPendingDbWritePersisted(false)
                return@withContext
            }

            // Generation at read start: if a write landed while Room was
            // being read, adopting this older row would revert that write.
            val generationAtRead =
                synchronized(generationLock) { writeGeneration }
            val stored = ReelCountDatabase.get(appContext).settingsDao().get() ?: return@withContext
            val isNewest =
                synchronized(generationLock) { generationAtRead == writeGeneration }
            if (!isNewest || pendingDbWrite) {
                return@withContext
            }
            val snapshot =
                ReelCountSettings(
                    limit = ReelCountSettings.coerceLimit(stored.limit),
                    blockEnabled = stored.blockEnabled,
                    overlayEnabled = stored.overlayEnabled,
                    allDayLockUntil = stored.allDayLockUntil,
                    perAppEnabled = PerAppCounts.parseToggles(stored.perAppTogglesJson),
                )
            cached = snapshot
            persistToPrefs(snapshot)
        }

    private fun write(snapshot: ReelCountSettings) {
        cached = snapshot
        persistToPrefs(snapshot)

        // Mark the mirror as pending before launching, so a process death in
        // between cannot make refreshFromDatabase adopt a stale Room row.
        pendingDbWrite = true
        setPendingDbWritePersisted(true)
        val generation =
            synchronized(generationLock) {
                writeGeneration += 1
                writeGeneration
            }
        mirrorScope.launch {
            val ok = mirrorToRoom(snapshot)
            // Only the newest write may clear the pending flag.
            val isNewest = synchronized(generationLock) { generation == writeGeneration }
            if (isNewest) {
                pendingDbWrite = !ok
                if (ok) setPendingDbWritePersisted(false)
            }
        }
    }

    /** Returns true when the snapshot reached Room. */
    private suspend fun mirrorToRoom(snapshot: ReelCountSettings): Boolean {
        return try {
            ReelCountDatabase.get(appContext).settingsDao().upsert(
                Settings(
                    id = Settings.SINGLETON_ID,
                    limit = snapshot.limit,
                    blockEnabled = snapshot.blockEnabled,
                    overlayEnabled = snapshot.overlayEnabled,
                    allDayLockUntil = snapshot.allDayLockUntil,
                    perAppTogglesJson = PerAppCounts.serializeToggles(snapshot.perAppEnabled),
                ),
            )
            true
        } catch (error: Exception) {
            Log.w(TAG, "Could not mirror settings to Room", error)
            false
        }
    }

    private fun persistToPrefs(snapshot: ReelCountSettings) {
        prefs.edit()
            .putInt(KEY_LIMIT, snapshot.limit)
            .putBoolean(KEY_BLOCK_ENABLED, snapshot.blockEnabled)
            .putBoolean(KEY_OVERLAY_ENABLED, snapshot.overlayEnabled)
            .putLong(KEY_ALL_DAY_LOCK_UNTIL, snapshot.allDayLockUntil)
            .putString(KEY_PER_APP, PerAppCounts.serializeToggles(snapshot.perAppEnabled))
            .apply()
    }

    private fun readFromPrefs(prefs: SharedPreferences): ReelCountSettings {
        return ReelCountSettings(
            limit =
                ReelCountSettings.coerceLimit(
                    prefs.getInt(KEY_LIMIT, ReelCountSettings.DEFAULT_LIMIT),
                ),
            blockEnabled = prefs.getBoolean(KEY_BLOCK_ENABLED, false),
            overlayEnabled = prefs.getBoolean(KEY_OVERLAY_ENABLED, true),
            allDayLockUntil = prefs.getLong(KEY_ALL_DAY_LOCK_UNTIL, 0L),
            perAppEnabled = PerAppCounts.parseToggles(prefs.getString(KEY_PER_APP, null)),
        )
    }

    companion object {
        private const val TAG = "SettingsRepository"
        private const val PREFS_NAME = "reelcount_settings"

        private const val KEY_LIMIT = "limit"
        private const val KEY_BLOCK_ENABLED = "block_enabled"
        private const val KEY_OVERLAY_ENABLED = "overlay_enabled"
        private const val KEY_ALL_DAY_LOCK_UNTIL = "all_day_lock_until"
        private const val KEY_PER_APP = "per_app_toggles"
        private const val KEY_PENDING_DB_WRITE = "settings_pending_db_write"

        @Volatile
        private var instance: SettingsRepository? = null

        fun get(context: Context): SettingsRepository {
            return instance ?: synchronized(this) {
                instance ?: SettingsRepository(context).also { instance = it }
            }
        }
    }
}
