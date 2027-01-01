package com.reelcount.update

import org.json.JSONObject

/** One available update from the GitHub releases feed. */
data class UpdateInfo(
    val version: String,
    val apkUrl: String,
    val sizeBytes: Long,
)

/**
 * Pure release-feed logic. Unit tested on the JVM without a device.
 *
 * The feed is `releases/latest` from the public repository; only releases with
 * a real version tag and a matching APK asset produce an update.
 */
object UpdateParser {
    const val RELEASE_DOWNLOAD_PREFIX =
        "https://github.com/amanjangrawork-lab/reelcount/releases/download/"

    private val VERSION = Regex("""^v?(\d+)\.(\d+)\.(\d+)$""")

    /** `v0.2.4` -> [0, 2, 4]; null for any other shape. */
    fun parseVersion(text: String): List<Int>? {
        val match = VERSION.matchEntire(text.trim()) ?: return null
        return match.groupValues.drop(1).map { it.toInt() }
    }

    /** True when [remote] is a newer major.minor.patch version than [current]. */
    fun isNewer(
        remote: String,
        current: String,
    ): Boolean {
        val newer = parseVersion(remote) ?: return false
        val older = parseVersion(current) ?: return false
        for (index in 0..2) {
            if (newer[index] != older[index]) return newer[index] > older[index]
        }
        return false
    }

    /**
     * Picks the APK for this phone's CPU type. Older releases ship one
     * universal `app-release.apk`; newer ones ship one APK per ABI.
     */
    fun assetFor(
        supportedAbis: List<String>,
        assetNames: List<String>,
    ): String? {
        for (abi in supportedAbis) {
            val name = "app-$abi-release.apk"
            if (assetNames.contains(name)) return name
        }
        return if (assetNames.contains("app-release.apk")) "app-release.apk" else null
    }

    /**
     * Reads the GitHub latest-release JSON. Returns null when the release is
     * not newer, is a draft or prerelease, has no matching APK, or points at a
     * URL outside the repository's releases.
     */
    fun parseLatestRelease(
        json: String,
        supportedAbis: List<String>,
        currentVersion: String,
    ): UpdateInfo? {
        return try {
            val root = JSONObject(json)
            if (root.optBoolean("draft") || root.optBoolean("prerelease")) return null
            val tag = root.optString("tag_name")
            if (!isNewer(tag, currentVersion)) return null

            val assets = root.optJSONArray("assets") ?: return null
            val byName = LinkedHashMap<String, JSONObject>()
            for (index in 0 until assets.length()) {
                val asset = assets.optJSONObject(index) ?: continue
                val name = asset.optString("name")
                if (name.isNotEmpty()) byName[name] = asset
            }
            val assetName = assetFor(supportedAbis, byName.keys.toList()) ?: return null
            val asset = byName[assetName] ?: return null

            val url = asset.optString("browser_download_url")
            if (!url.startsWith(RELEASE_DOWNLOAD_PREFIX)) return null

            UpdateInfo(
                version = tag.removePrefix("v"),
                apkUrl = url,
                sizeBytes = asset.optLong("size"),
            )
        } catch (_: Exception) {
            null
        }
    }
}
