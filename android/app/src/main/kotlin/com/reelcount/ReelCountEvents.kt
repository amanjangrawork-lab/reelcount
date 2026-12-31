package com.reelcount

/**
 * Fan-out point for counted reels.
 *
 * Every event is delivered through the [emitter] lambda, which
 * [ReelCountBridge] installs while the Flutter engine is alive. Native
 * components are called directly by the accessibility service, so there is no
 * broadcast channel here: one delivery path, not two.
 */
object ReelCountEvents {
    const val EVENT_REEL_COUNTED = "com.reelcount.event.REEL_COUNTED"
    const val EVENT_LIMIT_REACHED = "com.reelcount.event.LIMIT_REACHED"
    const val EVENT_BLOCK_STATE_CHANGED = "com.reelcount.event.BLOCK_STATE_CHANGED"

    const val EXTRA_PKG = "pkg"
    const val EXTRA_TOTAL = "total"
    const val EXTRA_PER_APP = "perApp"
    const val EXTRA_BLOCKED = "blocked"

    /** Registered by ReelCountBridge while the Flutter engine is alive. */
    @Volatile
    private var emitter: ((String, Map<String, Any?>) -> Unit)? = null

    fun setEmitter(listener: ((String, Map<String, Any?>) -> Unit)?) {
        emitter = listener
    }

    fun reelCounted(
        pkg: String,
        total: Int,
        perApp: Map<String, Int>,
    ) {
        val payload =
            mapOf(
                EXTRA_PKG to pkg,
                EXTRA_TOTAL to total,
                EXTRA_PER_APP to perApp.toMap(),
            )
        emit(EVENT_REEL_COUNTED, payload)
    }

    fun limitReached(
        pkg: String,
        total: Int,
    ) {
        val payload =
            mapOf(
                EXTRA_PKG to pkg,
                EXTRA_TOTAL to total,
            )
        emit(EVENT_LIMIT_REACHED, payload)
    }

    fun blockStateChanged(blocked: Boolean) {
        val payload = mapOf(EXTRA_BLOCKED to blocked)
        emit(EVENT_BLOCK_STATE_CHANGED, payload)
    }

    private fun emit(
        name: String,
        payload: Map<String, Any?>,
    ) {
        val listener = emitter ?: return
        try {
            listener(name, payload)
        } catch (ignored: Exception) {
            // A dead React instance must never break counting.
        }
    }
}
