package com.reelcount.ui

import android.content.Context
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.TextView
import androidx.core.content.ContextCompat
import com.reelcount.R
import com.reelcount.data.CountRepository
import com.reelcount.data.SettingsRepository
import com.reelcount.util.AccessibilityUtils
import com.reelcount.util.TrackedApps
import kotlin.math.abs

/**
 * Draws the floating counter pill and the limit overlay with WindowManager.
 *
 * Colours come from `res/values/colors.xml`; the pill window is only as large as
 * the pill, so it never intercepts touches outside its own bounds.
 */
class OverlayManager private constructor(context: Context) {
    private val appContext = context.applicationContext
    private val windowManager = appContext.getSystemService(Context.WINDOW_SERVICE) as WindowManager
    private val handler = Handler(Looper.getMainLooper())

    private var pill: LinearLayout? = null
    private var pillParams: WindowManager.LayoutParams? = null
    private var titleView: TextView? = null
    private var detailView: TextView? = null
    private var blocker: View? = null

    private var expanded = false
    private var lastTotal = 0
    private var lastPerApp: Map<String, Int> = emptyMap()

    /** Remembers where the user dragged the pill, across app sessions. */
    private val prefs = appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    /**
     * Delayed hide: the system can report several window changes in a row when
     * the blocker steps out of Reels. Hiding at once makes the pill flicker, so
     * the hide waits and a redraw cancels it.
     */
    private val hideSoon: Runnable = Runnable { runHide() }

    /**
     * The blocker covers the screen, so a hidden counter cannot be seen while
     * the reminder is up. Wait until the blocker is gone, then hide.
     */
    private fun runHide() {
        if (blocker != null) {
            handler.postDelayed(hideSoon, HIDE_DELAY_MS)
        } else {
            hidePillInternal()
        }
    }

    /** True while the daily limit is reached; the pill then says so. */
    private var limitReached = false
    private var statusView: TextView? = null

    /**
     * Reloads settings and today's numbers, then shows or hides the pill. The
     * pill stays up for the whole session in a tracked app, so the count is
     * visible while the user scrolls; the accessibility service hides it when
     * the user leaves the app.
     */
    suspend fun refreshFromSettings() {
        val settings = SettingsRepository.get(appContext).current()
        val counts = CountRepository.get(appContext)
        val total = counts.todayTotal()
        val perApp = counts.perAppCounts()

        onMain {
            lastTotal = total
            lastPerApp = perApp
            if (settings.overlayEnabled) {
                ensurePillShown()
                renderPill()
            } else {
                hidePillInternal()
            }
        }
    }

    /** Called for every counted reel. */
    fun onReelCounted(
        total: Int,
        perApp: Map<String, Int>,
    ) {
        onMain {
            lastTotal = total
            lastPerApp = perApp

            val settings = SettingsRepository.get(appContext).current()
            if (!settings.overlayEnabled) {
                hidePillInternal()
                return@onMain
            }
            ensurePillShown()
            renderPill()
        }
    }

    fun hidePill() {
        onMain { hidePillInternal() }
    }

    /** Hides the pill unless a redraw happens first. */
    fun hidePillSoon() {
        onMain {
            handler.removeCallbacks(hideSoon)
            handler.postDelayed(hideSoon, HIDE_DELAY_MS)
        }
    }

    /**
     * Shows or clears the "Limit reached" line on the pill. The number stays
     * visible while the blocker is up, so the user can still read the total.
     */
    fun setLimitReached(
        total: Int,
        reached: Boolean,
    ) {
        onMain {
            lastTotal = total
            if (limitReached == reached) {
                if (reached) renderPill()
                return@onMain
            }
            limitReached = reached
            if (reached && SettingsRepository.get(appContext).current().overlayEnabled) {
                handler.removeCallbacks(hideSoon)
                ensurePillShown()
            }
            renderPill()
            if (reached) bringPillToFront()
        }
    }

    /**
     * Shows the full-screen reminder. [onDismiss] is null when the current block
     * must not be skipped (an all-day lock), in which case no button is added.
     */
    fun showBlocker(
        message: String,
        dismissLabel: String,
        onDismiss: (() -> Unit)?,
    ) {
        onMain {
            if (blocker != null) {
                return@onMain
            }
            if (!AccessibilityUtils.canDrawOverlays(appContext)) {
                return@onMain
            }

            val root =
                LinearLayout(appContext).apply {
                    orientation = LinearLayout.VERTICAL
                    gravity = Gravity.CENTER
                    setBackgroundColor(color(R.color.reelcount_blocker_background))
                    setPadding(dp(28), dp(28), dp(28), dp(28))
                    // Swallow taps, so the reel behind the reminder cannot be used.
                    isClickable = true
                }

            val title =
                TextView(appContext).apply {
                    text = message
                    setTextColor(color(R.color.reelcount_pill_text))
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 22f)
                    gravity = Gravity.CENTER
                }

            root.addView(
                title,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                ).apply { bottomMargin = dp(28) },
            )

            if (onDismiss != null) {
                val button =
                    TextView(appContext).apply {
                        text = dismissLabel
                        setTextColor(color(R.color.reelcount_blocker_button_text))
                        setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
                        gravity = Gravity.CENTER
                        isClickable = true
                        setPadding(dp(22), dp(14), dp(22), dp(14))
                        background =
                            GradientDrawable().apply {
                                cornerRadius = dp(28).toFloat()
                                setColor(color(R.color.reelcount_accent))
                            }
                        setOnClickListener {
                            onDismiss()
                            hideBlocker()
                        }
                    }

                root.addView(
                    button,
                    LinearLayout.LayoutParams(
                        LinearLayout.LayoutParams.WRAP_CONTENT,
                        LinearLayout.LayoutParams.WRAP_CONTENT,
                    ),
                )
            }

            val params =
                WindowManager.LayoutParams(
                    WindowManager.LayoutParams.MATCH_PARENT,
                    WindowManager.LayoutParams.MATCH_PARENT,
                    WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
                    WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
                    PixelFormat.TRANSLUCENT,
                ).apply {
                    gravity = Gravity.CENTER
                }

            runCatching { windowManager.addView(root, params) }
                .onSuccess {
                    blocker = root
                    // The blocker was added last, so it covers the pill. Add the
                    // pill again to put it back on top, with the count and the
                    // "Limit reached" line.
                    bringPillToFront()
                }
                .onFailure { Log.w(TAG, "Could not add blocker overlay", it) }
        }
    }

    fun hideBlocker() {
        onMain {
            val view = blocker ?: return@onMain
            runCatching { windowManager.removeView(view) }
            blocker = null
        }
    }

    // ------------------------------------------------------------- internals

    /** Re-adds the pill window so it draws above a newer overlay. */
    private fun bringPillToFront() {
        val view = pill ?: return
        val params = pillParams ?: return
        runCatching {
            windowManager.removeView(view)
            windowManager.addView(view, params)
        }.onFailure { error ->
            Log.w(TAG, "Could not raise the counter", error)
            // The view was removed but not re-added. Clear the shown state so
            // the next refresh recreates the pill instead of believing a
            // detached view is still on screen forever.
            pill = null
            pillParams = null
            titleView = null
            detailView = null
            statusView = null
            expanded = false
        }
    }

    /**
     * Keeps the pill reachable after rotation, display-size changes, or a
     * drag off-screen: the stored position is clamped to the current display.
     */
    private fun clampedPosition(
        x: Int,
        y: Int,
    ): Pair<Int, Int> {
        val metrics = appContext.resources.displayMetrics
        val maxX = (metrics.widthPixels - dp(48)).coerceAtLeast(0)
        val maxY = (metrics.heightPixels - dp(48)).coerceAtLeast(0)
        return x.coerceIn(0, maxX) to y.coerceIn(0, maxY)
    }

    private fun ensurePillShown() {
        if (!AccessibilityUtils.canDrawOverlays(appContext)) {
            return
        }
        // A scheduled hide must not remove the view just added below.
        handler.removeCallbacks(hideSoon)
        if (pill != null) {
            return
        }

        val view = createPill()
        val params =
            WindowManager.LayoutParams(
                WindowManager.LayoutParams.WRAP_CONTENT,
                WindowManager.LayoutParams.WRAP_CONTENT,
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,
                PixelFormat.TRANSLUCENT,
            ).apply {
                gravity = Gravity.TOP or Gravity.START
                val (clampedX, clampedY) =
                    clampedPosition(
                        prefs.getInt(KEY_X, dp(16)),
                        prefs.getInt(KEY_Y, dp(120)),
                    )
                x = clampedX
                y = clampedY
            }

        runCatching { windowManager.addView(view, params) }
            .onSuccess {
                pill = view
                pillParams = params
                renderPill()
            }
            .onFailure { Log.w(TAG, "Could not add counter pill", it) }
    }

    private fun hidePillInternal() {
        handler.removeCallbacks(hideSoon)
        val view = pill ?: return
        runCatching { windowManager.removeView(view) }
        pill = null
        pillParams = null
        titleView = null
        detailView = null
        statusView = null
        expanded = false
    }

    private fun createPill(): LinearLayout {
        val container =
            LinearLayout(appContext).apply {
                orientation = LinearLayout.VERTICAL
                gravity = Gravity.CENTER
                setPadding(dp(16), dp(9), dp(16), dp(9))
                minimumHeight = dp(48)
                isClickable = true
                isFocusable = true
                importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_YES
                contentDescription = "0 reels"
                setOnClickListener { toggleExpanded() }
                background =
                    GradientDrawable().apply {
                        cornerRadius = dp(24).toFloat()
                        setColor(color(R.color.reelcount_pill))
                        setStroke(dp(1), color(R.color.reelcount_pill_border))
                    }
                elevation = dp(6).toFloat()
            }

        titleView =
            TextView(appContext).apply {
                setTextColor(color(R.color.reelcount_pill_text))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
                gravity = Gravity.CENTER
            }

        statusView =
            TextView(appContext).apply {
                text = appContext.getString(R.string.overlay_pill_limit)
                setTextColor(color(R.color.reelcount_accent))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
                gravity = Gravity.CENTER
                setPadding(0, dp(2), 0, 0)
                visibility = View.GONE
            }

        detailView =
            TextView(appContext).apply {
                setTextColor(color(R.color.reelcount_pill_detail))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
                gravity = Gravity.CENTER
                setPadding(0, dp(6), 0, 0)
                visibility = View.GONE
            }

        container.addView(titleView)
        container.addView(statusView)
        container.addView(detailView)
        container.setOnTouchListener(DragTouchListener())
        return container
    }

    private fun renderPill() {
        titleView?.text = "$lastTotal reels"
        statusView?.visibility = if (limitReached) View.VISIBLE else View.GONE
        val detail = detailView ?: return
        if (!expanded) {
            detail.visibility = View.GONE
            detail.text = ""
            updatePillDescription()
            return
        }
        detail.visibility = View.VISIBLE
        detail.text = breakdownText()
        updatePillDescription()
    }

    /** Spoken label for the pill, so TalkBack can read and toggle it. */
    private fun updatePillDescription() {
        val description =
            buildString {
                append("$lastTotal reels")
                if (limitReached) append(", daily limit reached")
                if (expanded) append(". ${breakdownText().replace("\n", ", ")}")
                append(". Double tap to ")
                append(if (expanded) "hide" else "show")
                append(" per-app details.")
            }
        pill?.contentDescription = description
    }

    private fun breakdownText(): String {
        if (lastPerApp.isEmpty()) {
            return "No reels yet today"
        }
        return lastPerApp.entries
            .sortedByDescending { it.value }
            .joinToString("\n") { "${TrackedApps.displayName(it.key)}: ${it.value}" }
    }

    private fun toggleExpanded() {
        expanded = !expanded
        renderPill()
    }

    private fun onMain(block: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            block()
        } else {
            handler.post(block)
        }
    }

    private fun color(resId: Int): Int = ContextCompat.getColor(appContext, resId)

    private fun dp(value: Int): Int =
        TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            appContext.resources.displayMetrics,
        ).toInt()

    /** Drag to move, tap to expand the per-app breakdown. */
    private inner class DragTouchListener : View.OnTouchListener {
        private var initialX = 0
        private var initialY = 0
        private var touchX = 0f
        private var touchY = 0f
        private var dragging = false

        override fun onTouch(
            view: View,
            event: MotionEvent,
        ): Boolean {
            val params = pillParams ?: return false

            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    initialX = params.x
                    initialY = params.y
                    touchX = event.rawX
                    touchY = event.rawY
                    dragging = false
                    return true
                }

                MotionEvent.ACTION_MOVE -> {
                    val deltaX = (event.rawX - touchX).toInt()
                    val deltaY = (event.rawY - touchY).toInt()

                    if (abs(deltaX) > dp(6) || abs(deltaY) > dp(6)) {
                        dragging = true
                    }

                    if (dragging) {
                        val (clampedX, clampedY) =
                            clampedPosition(initialX + deltaX, initialY + deltaY)
                        params.x = clampedX
                        params.y = clampedY
                        runCatching { windowManager.updateViewLayout(view, params) }
                    }
                    return true
                }

                MotionEvent.ACTION_UP -> {
                    if (dragging) {
                        prefs.edit()
                            .putInt(KEY_X, params.x)
                            .putInt(KEY_Y, params.y)
                            .apply()
                    } else if (event.eventTime - event.downTime < TAP_TIMEOUT_MS) {
                        view.performClick()
                    }
                    return true
                }

                MotionEvent.ACTION_CANCEL -> return true
            }
            return false
        }
    }

    companion object {
        private const val TAG = "OverlayManager"
        private const val TAP_TIMEOUT_MS = 300L
        private const val HIDE_DELAY_MS = 2_500L
        private const val PREFS_NAME = "reelcount_overlay"
        private const val KEY_X = "pill_x"
        private const val KEY_Y = "pill_y"

        @Volatile
        private var instance: OverlayManager? = null

        fun get(context: Context): OverlayManager {
            return instance ?: synchronized(this) {
                instance ?: OverlayManager(context).also { instance = it }
            }
        }
    }
}
