package com.reelcount.update

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class UpdateParserTest {
    private val releaseJson =
        """
        {
          "tag_name": "v0.2.4",
          "draft": false,
          "prerelease": false,
          "assets": [
            {
              "name": "app-arm64-v8a-release.apk",
              "size": 16558134,
              "browser_download_url": "https://github.com/amanjangrawork-lab/reelcount/releases/download/v0.2.4/app-arm64-v8a-release.apk"
            },
            {
              "name": "app-armeabi-v7a-release.apk",
              "size": 13916038,
              "browser_download_url": "https://github.com/amanjangrawork-lab/reelcount/releases/download/v0.2.4/app-armeabi-v7a-release.apk"
            }
          ]
        }
        """.trimIndent()

    @Test
    fun `version strings parse and compare by number`() {
        assertEquals(listOf(0, 2, 4), UpdateParser.parseVersion("v0.2.4"))
        assertEquals(listOf(0, 2, 4), UpdateParser.parseVersion("0.2.4"))
        assertNull(UpdateParser.parseVersion("latest"))
        assertTrue(UpdateParser.isNewer("v0.2.4", "0.2.3"))
        assertTrue(UpdateParser.isNewer("v0.10.0", "0.9.9"))
        assertFalse(UpdateParser.isNewer("v0.2.3", "0.2.3"))
        assertFalse(UpdateParser.isNewer("v0.2.2", "0.2.3"))
        assertFalse(UpdateParser.isNewer("nightly", "0.2.3"))
    }

    @Test
    fun `asset choice follows the phone CPU type and falls back to universal`() {
        val names = listOf("app-arm64-v8a-release.apk", "app-armeabi-v7a-release.apk")
        assertEquals("app-arm64-v8a-release.apk", UpdateParser.assetFor(listOf("arm64-v8a", "armeabi-v7a"), names))
        assertEquals("app-armeabi-v7a-release.apk", UpdateParser.assetFor(listOf("armeabi-v7a"), names))
        assertNull(UpdateParser.assetFor(listOf("x86_64"), names))
        assertEquals(
            "app-release.apk",
            UpdateParser.assetFor(listOf("arm64-v8a"), listOf("app-release.apk")),
        )
    }

    @Test
    fun `a newer release with a matching APK is returned`() {
        val update =
            UpdateParser.parseLatestRelease(
                json = releaseJson,
                supportedAbis = listOf("arm64-v8a"),
                currentVersion = "0.2.3",
            )

        assertEquals("0.2.4", update?.version)
        assertEquals(
            "https://github.com/amanjangrawork-lab/reelcount/releases/download/v0.2.4/app-arm64-v8a-release.apk",
            update?.apkUrl,
        )
        assertEquals(16558134L, update?.sizeBytes)
    }

    @Test
    fun `the same or older release yields no update`() {
        assertNull(UpdateParser.parseLatestRelease(releaseJson, listOf("arm64-v8a"), "0.2.4"))
        assertNull(UpdateParser.parseLatestRelease(releaseJson, listOf("arm64-v8a"), "0.2.5"))
    }

    @Test
    fun `draft prerelease unknown ABI and bad input yield no update`() {
        assertNull(
            UpdateParser.parseLatestRelease(releaseJson.replace("\"draft\": false", "\"draft\": true"), listOf("arm64-v8a"), "0.2.3"),
        )
        assertNull(
            UpdateParser.parseLatestRelease(
                releaseJson.replace("\"prerelease\": false", "\"prerelease\": true"),
                listOf("arm64-v8a"),
                "0.2.3",
            ),
        )
        assertNull(UpdateParser.parseLatestRelease(releaseJson, listOf("x86_64"), "0.2.3"))
        assertNull(UpdateParser.parseLatestRelease("not json", listOf("arm64-v8a"), "0.2.3"))
    }

    @Test
    fun `a download URL outside the repository releases is rejected`() {
        val hostile =
            releaseJson.replace(
                "https://github.com/amanjangrawork-lab/reelcount/releases/download/v0.2.4/app-arm64-v8a-release.apk",
                "https://evil.example/app-arm64-v8a-release.apk",
            )
        assertNull(UpdateParser.parseLatestRelease(hostile, listOf("arm64-v8a"), "0.2.3"))
    }
}
