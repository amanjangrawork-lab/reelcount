package com.reelcount.db

import android.content.Context
import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Room DAO tests on the JVM with an in-memory database (no device needed). */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class DailyCountDaoTest {
    private lateinit var db: ReelCountDatabase
    private lateinit var dailyDao: DailyCountDao
    private lateinit var settingsDao: SettingsDao

    @Before
    fun setUp() {
        val context = ApplicationProvider.getApplicationContext<Context>()
        db =
            Room.inMemoryDatabaseBuilder(context, ReelCountDatabase::class.java)
                .allowMainThreadQueries()
                .build()
        dailyDao = db.dailyCountDao()
        settingsDao = db.settingsDao()
    }

    @After
    fun tearDown() {
        db.close()
    }

    @Test
    fun `incrementTotal creates a row and adds one`() =
        runBlocking {
            val first = dailyDao.incrementTotal(20_000L, "com.instagram.android")
            assertEquals(1, first.total)
            assertNotNull(first.id)

            val second = dailyDao.incrementTotal(20_000L, "com.google.android.youtube")
            assertEquals(2, second.total)
            assertEquals(first.id, second.id)
        }

    @Test
    fun `incrementTotal keeps each app count separate`() =
        runBlocking {
            dailyDao.incrementTotal(20_000L, "com.instagram.android")
            dailyDao.incrementTotal(20_000L, "com.instagram.android")
            val row = dailyDao.incrementTotal(20_000L, "com.google.android.youtube")

            val counts = com.reelcount.util.PerAppCounts.parse(row.perAppJson)
            assertEquals(2, counts["com.instagram.android"])
            assertEquals(1, counts["com.google.android.youtube"])
        }

    @Test
    fun `getRange returns days in order`() =
        runBlocking {
            dailyDao.incrementTotal(20_002L, "com.instagram.android")
            dailyDao.incrementTotal(20_000L, "com.instagram.android")
            dailyDao.incrementTotal(20_001L, "com.instagram.android")

            val range = dailyDao.getRange(20_000L, 20_002L)
            assertEquals(listOf(20_000L, 20_001L, 20_002L), range.map { it.dateEpochDay })
            assertNull(dailyDao.getByDay(19_999L))
        }

    @Test
    fun `settings upsert stores and replaces the single row`() =
        runBlocking {
            assertNull(settingsDao.get())

            settingsDao.upsert(Settings(limit = 120, blockEnabled = true))
            val stored = settingsDao.get()
            assertNotNull(stored)
            assertEquals(120, stored?.limit)
            assertEquals(true, stored?.blockEnabled)

            settingsDao.upsert(Settings(limit = 80, overlayEnabled = false))
            val replaced = settingsDao.get()
            assertEquals(80, replaced?.limit)
            assertEquals(false, replaced?.overlayEnabled)
        }
}
