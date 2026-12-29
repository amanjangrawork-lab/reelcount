package com.reelcount.util

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The view id table is the one thing a silent counting failure depends on, so
 * the wiring between [TrackedApps.ALL], [TrackedApps.VIEW_IDS] and the helpers
 * is checked directly.
 */
class TrackedAppsTest {
    @Test
    fun `every supported app has at least one view id`() {
        for (pkg in TrackedApps.ALL) {
            assertTrue("$pkg has no view id", TrackedApps.viewIds(pkg).isNotEmpty())
        }
    }

    @Test
    fun `the view id table has no extra or missing packages`() {
        assertEquals(TrackedApps.ALL.toSet(), TrackedApps.VIEW_IDS.keys)
    }

    @Test
    fun `every view id is a short id, without a package prefix`() {
        for ((pkg, ids) in TrackedApps.VIEW_IDS) {
            for (id in ids) {
                assertFalse("$pkg id '$id' still has a prefix", id.contains(":id/"))
                assertTrue("$pkg id '$id' is blank", id.isNotBlank())
            }
        }
    }

    @Test
    fun `known packages are tracked`() {
        for (pkg in TrackedApps.ALL) {
            assertTrue(pkg, TrackedApps.isTracked(pkg))
        }
    }

    @Test
    fun `unknown and null packages are not tracked`() {
        assertFalse(TrackedApps.isTracked(null))
        assertFalse(TrackedApps.isTracked(""))
        assertFalse(TrackedApps.isTracked("com.example.app"))
    }

    @Test
    fun `an unknown package has no view ids`() {
        assertTrue(TrackedApps.viewIds("com.example.app").isEmpty())
    }

    @Test
    fun `display names are the labels the UI shows`() {
        assertEquals("Instagram", TrackedApps.displayName(TrackedApps.INSTAGRAM))
        assertEquals("YouTube", TrackedApps.displayName(TrackedApps.YOUTUBE))
        assertEquals("Facebook", TrackedApps.displayName(TrackedApps.FACEBOOK))
        assertEquals("Snapchat", TrackedApps.displayName(TrackedApps.SNAPCHAT))
    }

    @Test
    fun `an unknown package falls back to its package name`() {
        assertEquals("com.example.app", TrackedApps.displayName("com.example.app"))
    }
}
