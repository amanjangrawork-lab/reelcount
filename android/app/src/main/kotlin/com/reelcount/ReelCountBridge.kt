package com.reelcount

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.drawable.Drawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.core.graphics.drawable.toBitmap
import com.reelcount.data.CountRepository
import com.reelcount.data.ReelCountSettings
import com.reelcount.data.SettingsRepository
import com.reelcount.ui.OverlayManager
import com.reelcount.update.AppUpdater
import com.reelcount.update.UpdateInfo
import com.reelcount.util.AccessibilityUtils
import com.reelcount.util.PerAppCounts
import com.reelcount.util.TimeUtils
import com.reelcount.util.TrackedApps
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import java.io.File
import java.time.LocalDate

/**
 * Flutter bridge to the Kotlin core (detection, blocking, Room, services).
 *
 * One method channel carries the calls and one event channel carries the three
 * native events (`reelCounted`, `limitReached`, `blockStateChanged`). The
 * launcher label and icon of each installed tracked app are read here as well,
 * which is why those packages must appear in `<queries>` in the manifest.
 */
class ReelCountBridge(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private val appContext = activity.applicationContext
    private val methodChannel = MethodChannel(messenger, METHOD_CHANNEL)
    private val eventChannel = EventChannel(messenger, EVENT_CHANNEL)
    private val mainScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val mainHandler = Handler(Looper.getMainLooper())

    private val settingsRepo = SettingsRepository.get(appContext)
    private val countRepo = CountRepository.get(appContext)

    @Volatile
    private var sink: EventChannel.EventSink? = null

    /** Set while the system permission dialog is open. */
    private var pendingNotificationResult: MethodChannel.Result? = null

    /** The downloaded APK waiting for the install step. */
    @Volatile
    private var lastDownloadedApk: File? = null

    private var updater: AppUpdater? = null

    fun attach() {
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
        updater =
            AppUpdater(activity) { received, total ->
                dispatchUpdateProgress(received, total)
            }
        ReelCountEvents.setEmitter { name, payload -> dispatch(name, payload) }
        mainScope.launch {
            runCatching { settingsRepo.refreshFromDatabase() }
        }
    }

    fun detach() {
        // A dialog that outlives the engine would never answer Dart.
        pendingNotificationResult?.success(false)
        pendingNotificationResult = null
        ReelCountEvents.setEmitter(null)
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        sink = null
        updater = null
        lastDownloadedApk = null
        mainScope.cancel()
    }

    // ------------------------------------------------------------- method calls

    override fun onMethodCall(
        call: MethodCall,
        result: MethodChannel.Result,
    ) {
        when (call.method) {
            "getTodayCount" -> io(result) { countRepo.todayTotal() }

            "getPerAppCounts" -> io(result) { trackedCounts(countRepo.perAppCounts()) }

            // Only the apps that are actually on this phone, with their icons.
            "getTrackedApps" -> io(result) { installedTrackedApps() }

            "getDailyTotals" -> {
                val days = (call.argument<Number>("days")?.toInt() ?: 7).coerceIn(1, 365)
                io(result) { dailyTotals(days) }
            }

            "getRangeSummary" -> {
                val days = (call.argument<Number>("days")?.toInt() ?: 30).coerceIn(1, 365)
                io(result) { rangeSummary(days) }
            }

            "setLimit" -> {
                val limit = call.argument<Number>("limit")?.toInt() ?: 0
                result.handleSettings { settingsRepo.updateLimit(limit) }
            }

            "setBlockEnabled" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                result.handleSettings { settingsRepo.setBlockEnabled(enabled) }
            }

            "setOverlayEnabled" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                result.handleSettings { settingsRepo.setOverlayEnabled(enabled) }
                // Apply the change now, not at the next counted reel.
                mainScope.launch {
                    withContext(Dispatchers.IO) {
                        runCatching { OverlayManager.get(appContext).refreshFromSettings() }
                    }
                }
            }

            "setPerAppEnabled" -> {
                val pkg = call.argument<String>("pkg") ?: ""
                val enabled = call.argument<Boolean>("enabled") ?: false
                result.handleSettings { settingsRepo.setPerAppEnabled(pkg, enabled) }
            }

            "setAllDayLockUntil" -> {
                val until = call.argument<Number>("epochMillis")?.toLong() ?: 0L
                result.handleSettings { settingsRepo.setAllDayLockUntil(until) }
            }

            "getSettings" ->
                result.handleSettings {
                    settingsToMap(settingsRepo.current())
                }

            "isAccessibilityServiceEnabled" ->
                result.success(AccessibilityUtils.isServiceEnabled(appContext))

            "openAccessibilitySettings" ->
                result.handlePermission {
                    AccessibilityUtils.openAccessibilitySettings(appContext)
                }

            "isOverlayPermissionGranted" ->
                result.success(AccessibilityUtils.canDrawOverlays(appContext))

            "requestOverlayPermission" ->
                result.handlePermission {
                    AccessibilityUtils.openOverlaySettings(appContext)
                }

            "areNotificationsEnabled" ->
                result.success(
                    NotificationManagerCompat.from(appContext).areNotificationsEnabled(),
                )

            "requestNotificationPermission" -> requestNotificationPermission(result)

            "checkForUpdate" -> checkForUpdate(result)

            "downloadUpdate" -> downloadUpdate(call, result)

            "installUpdate" -> installUpdate(result)

            else -> result.notImplemented()
        }
    }

    // ------------------------------------------------------- notifications

    /**
     * Asks for POST_NOTIFICATIONS on Android 13 and newer. Below 13 the
     * permission does not exist, so an enabled channel is all that matters.
     * The answer comes back through [onRequestPermissionsResult].
     */
    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU || notificationPermissionGranted()) {
            result.success(true)
            return
        }
        if (pendingNotificationResult != null) {
            result.success(false)
            return
        }
        pendingNotificationResult = result
        activity.requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            NOTIFICATION_REQUEST_CODE,
        )
    }

    private fun notificationPermissionGranted(): Boolean =
        ContextCompat.checkSelfPermission(
            appContext,
            Manifest.permission.POST_NOTIFICATIONS,
        ) == PackageManager.PERMISSION_GRANTED

    /** Called by MainActivity when the user answers the system dialog. */
    fun onRequestPermissionsResult(
        requestCode: Int,
        grantResults: IntArray,
    ) {
        if (requestCode != NOTIFICATION_REQUEST_CODE) return
        val pending = pendingNotificationResult ?: return
        pendingNotificationResult = null
        pending.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
    }

    // ------------------------------------------------------------- update flow

    /**
     * Asks GitHub for the latest release. Every failure (no connection,
     * rate limit, bad JSON) is reported as "no update" so the main screen
     * never shows an error for a silent check.
     */
    private fun checkForUpdate(result: MethodChannel.Result) {
        val current = updater
        if (current == null) {
            result.success(null)
            return
        }
        mainScope.launch {
            val info =
                withContext(Dispatchers.IO) {
                    runCatching { current.checkForUpdate() }.getOrNull()
                }
            result.success(info?.let(::updateToMap))
        }
    }

    /** Downloads the APK on an IO thread and posts progress to Dart. */
    private fun downloadUpdate(
        call: MethodCall,
        result: MethodChannel.Result,
    ) {
        val current = updater
        val url = call.argument<String>("url") ?: ""
        val version = call.argument<String>("version") ?: ""
        val sizeBytes = call.argument<Number>("sizeBytes")?.toLong() ?: 0L
        if (current == null || url.isEmpty() || version.isEmpty()) {
            result.error(ERROR_UPDATE, "No update information", null)
            return
        }
        val info = UpdateInfo(version = version, apkUrl = url, sizeBytes = sizeBytes)
        mainScope.launch {
            try {
                val file =
                    withContext(Dispatchers.IO) {
                        current.download(info)
                    }
                lastDownloadedApk = file
                result.success(null)
            } catch (error: Exception) {
                result.error(ERROR_UPDATE, error.message, null)
            }
        }
    }

    /**
     * Opens Android's installer for the last download. Returns false after
     * opening the "install unknown apps" settings when the permission is off.
     */
    private fun installUpdate(result: MethodChannel.Result) {
        val current = updater
        val file = lastDownloadedApk
        if (current == null || file == null) {
            result.error(ERROR_UPDATE, "No downloaded update", null)
            return
        }
        try {
            result.success(current.install(file))
        } catch (error: Exception) {
            result.error(ERROR_UPDATE, error.message, null)
        }
    }

    private fun updateToMap(info: UpdateInfo): Map<String, Any> =
        mapOf(
            "version" to info.version,
            "apkUrl" to info.apkUrl,
            "sizeBytes" to info.sizeBytes,
        )

    private fun dispatchUpdateProgress(
        received: Long,
        total: Long,
    ) {
        val map =
            mapOf<String, Any>(
                "event" to "updateProgress",
                "received" to received,
                "total" to total,
            )
        mainHandler.post { sink?.success(map) }
    }

    // ------------------------------------------------------------ event channel

    override fun onListen(
        arguments: Any?,
        events: EventChannel.EventSink?,
    ) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    private fun dispatch(
        nativeEvent: String,
        payload: Map<String, Any?>,
    ) {
        val map = payload.toMutableMap()
        map["event"] =
            when (nativeEvent) {
                ReelCountEvents.EVENT_REEL_COUNTED -> "reelCounted"
                ReelCountEvents.EVENT_LIMIT_REACHED -> "limitReached"
                ReelCountEvents.EVENT_BLOCK_STATE_CHANGED -> "blockStateChanged"
                else -> nativeEvent
            }
        mainHandler.post { sink?.success(map) }
    }

    // ------------------------------------------------------------------ helpers

    private fun io(
        result: MethodChannel.Result,
        block: suspend () -> Any?,
    ) {
        mainScope.launch {
            try {
                val value = withContext(Dispatchers.IO) { block() }
                result.success(value)
            } catch (error: Exception) {
                result.error(ERROR_DB, error.message, null)
            }
        }
    }

    /**
     * Setters return Kotlin `Unit`, which the channel codec cannot encode, so it
     * is turned into `null` here. Without this every save reports an error on the
     * Dart side even though the value was stored.
     */
    private inline fun MethodChannel.Result.handleSettings(block: () -> Any?) {
        try {
            val value = block()
            success(if (value is Unit) null else value)
        } catch (error: Exception) {
            error(ERROR_SETTINGS, error.message, null)
        }
    }

    private inline fun MethodChannel.Result.handlePermission(block: () -> Unit) {
        try {
            block()
            success(null)
        } catch (error: Exception) {
            error(ERROR_PERMISSION, error.message, null)
        }
    }

    /**
     * The supported apps that are installed on this device, in the order of
     * [TrackedApps.ALL]. The label comes from the launcher, so it follows the
     * phone language. The icon is a small PNG so Flutter can draw it without a
     * drawable bridge.
     */
    private fun installedTrackedApps(): List<Map<String, Any?>> {
        val pm = appContext.packageManager
        val apps = ArrayList<Map<String, Any?>>(TrackedApps.ALL.size)
        for (pkg in TrackedApps.ALL) {
            val info =
                try {
                    pm.getApplicationInfo(pkg, 0)
                } catch (_: PackageManager.NameNotFoundException) {
                    continue
                }
            val icon =
                try {
                    iconPng(pm.getApplicationIcon(info))
                } catch (_: Exception) {
                    null
                }
            apps +=
                mapOf(
                    "pkg" to pkg,
                    "name" to pm.getApplicationLabel(info).toString(),
                    "icon" to icon,
                )
        }
        return apps
    }

    private fun iconPng(drawable: Drawable): ByteArray? =
        try {
            val bitmap = drawable.toBitmap(ICON_PX, ICON_PX)
            ByteArrayOutputStream().use { out ->
                bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
                out.toByteArray()
            }
        } catch (error: Exception) {
            Log.w(TAG, "Could not read an app icon", error)
            null
        }

    /** Every tracked app gets a row, even at zero, so the UI order is stable. */
    private fun trackedCounts(counts: Map<String, Int>): Map<String, Int> {
        val map = LinkedHashMap<String, Int>()
        for (pkg in TrackedApps.ALL) {
            map[pkg] = counts[pkg] ?: 0
        }
        for ((pkg, value) in counts) {
            if (!TrackedApps.ALL.contains(pkg)) {
                map[pkg] = value
            }
        }
        return map
    }

    /** Daily totals for the last [days] days, oldest first, gaps filled with 0. */
    private suspend fun dailyTotals(days: Int): List<Map<String, Any>> {
        val rows = countRepo.lastDays(days)
        val byDay = rows.associateBy { it.dateEpochDay }
        val today = TimeUtils.todayEpochDay()

        return (days - 1 downTo 0).map { offset ->
            val epochDay = today - offset
            mapOf(
                "label" to LocalDate.ofEpochDay(epochDay).dayOfMonth.toString(),
                "total" to (byDay[epochDay]?.total ?: 0),
            )
        }
    }

    /** Totals for the last [days] days plus per-app totals across that range. */
    private suspend fun rangeSummary(days: Int): Map<String, Any> {
        val rows = countRepo.lastDays(days)
        val perAppTotals = mutableMapOf<String, Int>()
        var total = 0

        for (row in rows) {
            total += row.total
            for ((pkg, value) in PerAppCounts.parse(row.perAppJson)) {
                perAppTotals[pkg] = (perAppTotals[pkg] ?: 0) + value
            }
        }

        return mapOf(
            "total" to total,
            "averagePerDay" to if (days > 0) total / days else 0,
            "bestDay" to (rows.maxOfOrNull { it.total } ?: 0),
            "perApp" to trackedCounts(perAppTotals),
        )
    }

    private fun settingsToMap(settings: ReelCountSettings): Map<String, Any> {
        val toggles = LinkedHashMap<String, Boolean>()
        for (pkg in TrackedApps.ALL) {
            toggles[pkg] = settings.isAppEnabled(pkg)
        }
        return mapOf(
            "limit" to settings.limit,
            "blockEnabled" to settings.blockEnabled,
            "overlayEnabled" to settings.overlayEnabled,
            "allDayLockUntil" to settings.allDayLockUntil,
            "lockedNow" to settings.isLockedNow(),
            "perAppEnabled" to toggles,
        )
    }

    companion object {
        private const val TAG = "ReelCountBridge"
        private const val ICON_PX = 96
        private const val NOTIFICATION_REQUEST_CODE = 41
        private const val METHOD_CHANNEL = "com.reelcount/native"
        private const val EVENT_CHANNEL = "com.reelcount/events"
        private const val ERROR_DB = "E_DB"
        private const val ERROR_SETTINGS = "E_SETTINGS"
        private const val ERROR_PERMISSION = "E_PERMISSION"
        private const val ERROR_UPDATE = "E_UPDATE"
    }
}
