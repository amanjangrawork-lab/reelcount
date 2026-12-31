package com.reelcount.service

import android.accessibilityservice.AccessibilityService
import android.content.Intent
import android.graphics.Rect
import android.os.SystemClock
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import com.reelcount.ReelCountEvents
import com.reelcount.data.CountRepository
import com.reelcount.data.SettingsRepository
import com.reelcount.detect.ReelDetector
import com.reelcount.ui.OverlayManager
import com.reelcount.ui.ReelBlocker
import com.reelcount.util.PerAppCounts
import com.reelcount.util.TrackedApps
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import java.util.concurrent.atomic.AtomicLong

/**
 * Counts Reels and Shorts.
 *
 * The service only ever asks one question of the window tree: "is a known
 * reel container on screen?". It never reads text content, so passwords,
 * messages and posts are never captured. The decision rules themselves live in
 * [ReelDetector] so they can be unit tested without a device.
 *
 * Counting model: the service enters "reel mode" when a known player container
 * is seen in a tracked app that owns the window. Each swipe in reel mode counts
 * one reel, with the dwell and debounce rules applied. Reel mode ends when the
 * user leaves the app (or the player disappears for a while), and is never
 * re-entered by a background app.
 */
class ReelCountAccessibilityService : AccessibilityService() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    /**
     * Package that currently owns the focused window, or null when the
     * foreground app is not tracked. Rule 6 depends on this being cleared for
     * every app that comes forward, not only for the tracked ones.
     */
    @Volatile
    private var foregroundPackage: String? = null

    /** Uptime at which a reel container was first seen in this session, or 0. */
    private var reelModeSince: Long = 0L

    /** Last time a reel container was seen, so a short gap does not reset. */
    private var lastReelSeenAt: Long = 0L

    /** Last time each package produced a count, for the debounce rule. */
    private val lastCountAt = HashMap<String, Long>()

    /** Last time a block evaluation was launched, to avoid a coroutine per event. */
    private val lastBlockEvaluateAt = AtomicLong(0L)

    /** Uptime of the last full tree search, to keep traversal off most events. */
    private val lastTreeSearchAt = AtomicLong(0L)

    /** Uptime of the last pill reload, to avoid a database read per window change. */
    private val lastPillRefreshAt = AtomicLong(0L)

    override fun onServiceConnected() {
        super.onServiceConnected()
        Log.i(TAG, "Accessibility service connected")

        scope.launch {
            runCatching { SettingsRepository.get(applicationContext).refreshFromDatabase() }
                .onFailure { Log.w(TAG, "Could not refresh settings", it) }
            runCatching { OverlayManager.get(applicationContext).refreshFromSettings() }
                .onFailure { Log.w(TAG, "Could not refresh overlay", it) }
        }

        ReelCountForegroundService.start(this)
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        val target = event ?: return
        val pkg = target.packageName?.toString() ?: return

        // Rule 6: whoever comes to the front owns the counter — including apps
        // we do not track, which must clear the previous owner rather than
        // leaving a stale package "foreground" while the user is elsewhere.
        //
        // System windows (notifications, toasts, IME, the blocker overlay)
        // also emit TYPE_WINDOW_STATE_CHANGED while a tracked app is still on
        // screen. Check the active window before giving up ownership, or the
        // counter pill disappears mid-scroll.
        if (target.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
            val activePkg = rootInActiveWindow?.packageName?.toString() ?: pkg
            val tracked = TrackedApps.isTracked(activePkg)
            if (!tracked && TrackedApps.isTracked(pkg)) {
                return
            }
            if (foregroundPackage != activePkg) {
                resetReelMode()
            }
            foregroundPackage = if (tracked) activePkg else null
            if (tracked) {
                refreshPill()
            } else {
                // Delayed, so a burst of window changes (the limit blocker
                // stepping out of Reels) cannot make the pill flicker.
                OverlayManager.get(applicationContext).hidePillSoon()
            }
            logReelLikeIds(activePkg)
            return
        }

        if (!TrackedApps.isTracked(pkg)) {
            return
        }

        // The window-state event can be missed (in-app navigation, an overlay
        // stealing focus), so accept the event when the active window belongs to
        // the same app. Events from a background app still fail this test.
        val activePkg = rootInActiveWindow?.packageName?.toString()
        if (foregroundPackage != pkg && activePkg != pkg) {
            return
        }

        val ids = TrackedApps.viewIds(pkg)
        if (ids.isEmpty()) {
            return
        }
        val now = SystemClock.uptimeMillis()

        when (target.eventType) {
            AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED -> {
                observeReelContainer(ids, target.source ?: rootInActiveWindow, now)
            }

            AccessibilityEvent.TYPE_VIEW_SCROLLED -> {
                val source = target.source ?: rootInActiveWindow
                observeReelContainer(ids, source, now)
                maybeCount(pkg, now, ReelDetector.shortViewId(source?.viewIdResourceName))
            }
        }

        maybeBlock(pkg)
    }

    override fun onInterrupt() {
        resetReelMode()
    }

    override fun onUnbind(intent: Intent?): Boolean {
        teardown()
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        teardown()
        super.onDestroy()
    }

    private fun teardown() {
        resetReelMode()
        foregroundPackage = null
        lastCountAt.clear()
        // Both windows belong to a service that is going away: a pill left
        // behind is cosmetic, a full-screen blocker left behind traps the user.
        runCatching { OverlayManager.get(applicationContext).hidePill() }
        runCatching { OverlayManager.get(applicationContext).hideBlocker() }
        scope.cancel()
    }

    private fun resetReelMode() {
        reelModeSince = 0L
        lastReelSeenAt = 0L
    }

    /**
     * Marks reel mode while a player container is on screen. A container that is
     * briefly missing (a layout pass, the answer sheet opening) does not leave
     * reel mode; [REEL_MODE_GRACE_MS] decides when the user really left.
     */
    private fun observeReelContainer(
        ids: List<String>,
        root: AccessibilityNodeInfo?,
        now: Long,
    ) {
        val previousSearch = lastTreeSearchAt.get()
        if (now - previousSearch < TREE_SEARCH_INTERVAL_MS) {
            return
        }
        if (!lastTreeSearchAt.compareAndSet(previousSearch, now)) {
            return
        }

        if (!hasReelNode(root ?: rootInActiveWindow, ids)) {
            if (reelModeSince > 0L && now - lastReelSeenAt > REEL_MODE_GRACE_MS) {
                resetReelMode()
            }
            return
        }

        if (reelModeSince == 0L) {
            reelModeSince = now
        }
        lastReelSeenAt = now
    }

    /**
     * One swipe in reel mode is one reel. The dwell rule stops counting before
     * the player has settled, and the debounce rule folds a swipe that reports
     * several scroll events into one count.
     */
    private fun maybeCount(
        pkg: String,
        now: Long,
        viewId: String?,
    ) {
        if (reelModeSince == 0L) {
            return
        }
        if (!ReelDetector.isDwellSatisfied(reelModeSince, now)) {
            return
        }
        val key = if (viewId == null) pkg else "$pkg/$viewId"
        val previous = lastCountAt[key] ?: 0L
        if (!ReelDetector.isDebounceSatisfied(previous, now)) {
            return
        }
        lastCountAt[key] = now

        scope.launch {
            try {
                val row = CountRepository.get(applicationContext).increment(pkg)
                val perApp = PerAppCounts.parse(row.perAppJson)
                Log.i(TAG, "Counted in $pkg, today ${row.total}")

                ReelCountEvents.reelCounted(pkg, row.total, perApp)
                ReelCountForegroundService.updateCount(applicationContext, row.total)
                OverlayManager.get(applicationContext).onReelCounted(row.total, perApp)
                ReelBlocker.get(applicationContext).onReelCounted(pkg, row.total)
            } catch (error: Exception) {
                Log.e(TAG, "Could not record reel", error)
            }
        }
    }

    private fun maybeBlock(pkg: String) {
        val now = System.currentTimeMillis()
        val previous = lastBlockEvaluateAt.get()
        if (now - previous < 1_000L) {
            return
        }
        if (!lastBlockEvaluateAt.compareAndSet(previous, now)) {
            return
        }
        scope.launch {
            try {
                ReelBlocker.get(applicationContext).evaluateBlock(this@ReelCountAccessibilityService, pkg)
            } catch (error: Exception) {
                Log.w(TAG, "Block evaluation failed", error)
            }
        }
    }

    /** Loads today's total and shows the floating counter for this session. */
    private fun refreshPill() {
        val now = SystemClock.uptimeMillis()
        val previous = lastPillRefreshAt.get()
        if (now - previous < PILL_REFRESH_INTERVAL_MS) {
            return
        }
        if (!lastPillRefreshAt.compareAndSet(previous, now)) {
            return
        }
        scope.launch {
            runCatching { OverlayManager.get(applicationContext).refreshFromSettings() }
                .onFailure { Log.w(TAG, "Could not show counter", it) }
        }
    }

    /**
     * Debug aid for the known failure mode: an app renames its player
     * container and counting stops. Shows the reel-like ids of the window that
     * just came to the front, so `TrackedApps.VIEW_IDS` can be corrected.
     * Silent unless debug logging is on.
     */
    private fun logReelLikeIds(pkg: String) {
        if (!TrackedApps.isTracked(pkg) || !Log.isLoggable(TAG, Log.DEBUG)) {
            return
        }
        val ids = LinkedHashSet<String>()
        collectReelLikeIds(rootInActiveWindow, ids, 0)
        if (ids.isNotEmpty()) {
            Log.d(TAG, "Reel-like ids in $pkg: $ids")
        }
    }

    @Suppress("DEPRECATION")
    private fun collectReelLikeIds(
        node: AccessibilityNodeInfo?,
        out: MutableSet<String>,
        depth: Int,
    ) {
        if (node == null || depth > MAX_TREE_DEPTH || out.size >= MAX_LOGGED_IDS) {
            return
        }
        val short = ReelDetector.shortViewId(node.viewIdResourceName)
        if (short != null && (
                short.contains("reel") || short.contains("clips") || short.contains("short")
            )
        ) {
            out.add(short)
        }
        for (index in 0 until node.childCount) {
            val child = node.getChild(index) ?: continue
            try {
                collectReelLikeIds(child, out, depth + 1)
            } finally {
                child.recycle()
            }
        }
    }

    // ---------------------------------------------------------------- tree

    private fun hasReelNode(
        root: AccessibilityNodeInfo?,
        ids: List<String>,
    ): Boolean {
        if (root == null) {
            return false
        }
        return search(root, ids, 0)
    }

    @Suppress("DEPRECATION")
    private fun search(
        node: AccessibilityNodeInfo?,
        ids: List<String>,
        depth: Int,
    ): Boolean {
        if (node == null || depth > MAX_TREE_DEPTH) {
            return false
        }
        if (isTrackedReelNode(node, ids)) {
            return true
        }
        for (index in 0 until node.childCount) {
            val child = node.getChild(index) ?: continue
            val found =
                try {
                    search(child, ids, depth + 1)
                } finally {
                    child.recycle()
                }
            if (found) {
                return true
            }
        }
        return false
    }

    private fun isTrackedReelNode(
        node: AccessibilityNodeInfo,
        ids: List<String>,
    ): Boolean {
        val shortId = ReelDetector.shortViewId(node.viewIdResourceName) ?: return false
        if (!ReelDetector.isReelContainerId(shortId, ids)) {
            return false
        }

        val bounds = Rect()
        node.getBoundsInScreen(bounds)
        return ReelDetector.isRealNode(
            width = bounds.width(),
            height = bounds.height(),
            visibleToUser = node.isVisibleToUser,
        )
    }

    private companion object {
        const val TAG = "ReelCountA11y"
        const val MAX_TREE_DEPTH = 40
        const val MAX_LOGGED_IDS = 40

        /** How long the player may be absent before reel mode ends. */
        const val REEL_MODE_GRACE_MS = 15_000L

        /** Minimum gap between full tree searches. */
        const val TREE_SEARCH_INTERVAL_MS = 250L

        /** Minimum gap between pill reloads on window changes. */
        const val PILL_REFRESH_INTERVAL_MS = 1_000L
    }
}
