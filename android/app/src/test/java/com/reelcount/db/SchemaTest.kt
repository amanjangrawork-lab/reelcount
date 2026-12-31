package com.reelcount.db

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * Guards the exported Room schema. A version change must export a matching
 * schema file and add a migration before the database version is bumped.
 */
class SchemaTest {
    private fun schemaFile(version: Int): File {
        val relative = "schemas/com.reelcount.db.ReelCountDatabase/$version.json"
        val candidates = listOf(File(relative), File("android/app/$relative"), File("app/$relative"))
        return candidates.firstOrNull { it.exists() }
            ?: error("Missing exported Room schema: $relative")
    }

    @Test
    fun `exported schema version 1 has both tables`() {
        val file = schemaFile(1)
        val database = JSONObject(file.readText()).getJSONObject("database")
        assertEquals(1, database.getInt("version"))

        val entities = database.getJSONArray("entities")
        val tableNames =
            (0 until entities.length()).map {
                entities.getJSONObject(it).getString("tableName")
            }
        assertTrue("daily_counts table missing", tableNames.contains("daily_counts"))
        assertTrue("settings table missing", tableNames.contains("settings"))
    }
}
