package com.reelcount.db

import android.content.Context
import androidx.room.Database
import androidx.room.Room
import androidx.room.RoomDatabase
import androidx.room.migration.Migration

@Database(
    entities = [DailyCount::class, Settings::class],
    version = 1,
    exportSchema = true,
)
abstract class ReelCountDatabase : RoomDatabase() {
    abstract fun dailyCountDao(): DailyCountDao

    abstract fun settingsDao(): SettingsDao

    companion object {
        private const val DATABASE_NAME = "reelcount.db"

        /**
         * Schema history is exported to android/app/schemas. When the schema
         * changes, bump the database version and add the Migration here; Room
         * then throws on a missing migration instead of wiping the user's
         * counts and settings.
         */
        private val MIGRATIONS = emptyArray<Migration>()

        @Volatile
        private var instance: ReelCountDatabase? = null

        fun get(context: Context): ReelCountDatabase {
            return instance ?: synchronized(this) {
                instance ?: Room
                    .databaseBuilder(
                        context.applicationContext,
                        ReelCountDatabase::class.java,
                        DATABASE_NAME,
                    )
                    .addMigrations(*MIGRATIONS)
                    .build()
                    .also { instance = it }
            }
        }
    }
}
