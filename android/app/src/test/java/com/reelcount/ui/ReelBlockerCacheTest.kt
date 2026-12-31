package com.reelcount.ui

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ReelBlockerCacheTest {
    @Test
    fun `cache is valid on the same day while fresh`() {
        assertTrue(ReelBlocker.isTotalCacheValid(20_000L, 20_000L, 1_000L, 4_000L))
    }

    @Test
    fun `cache is stale after midnight`() {
        assertFalse(ReelBlocker.isTotalCacheValid(20_000L, 20_001L, 1_000L, 2_000L))
    }

    @Test
    fun `cache is stale after the ttl`() {
        assertFalse(ReelBlocker.isTotalCacheValid(20_000L, 20_000L, 1_000L, 6_000L))
    }
}
