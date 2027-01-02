package com.reelcount.update

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.BufferedReader
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL

/**
 * Checks the repository's latest GitHub release, downloads the APK for this
 * phone's CPU type and opens Android's package installer.
 *
 * The network is used only for this. The release feed URL is fixed, the APK URL
 * must start with [UpdateParser.RELEASE_DOWNLOAD_PREFIX] on github.com, and
 * every request (including redirects) must be HTTPS.
 */
class AppUpdater(
    activity: Activity,
    private val onProgress: (received: Long, total: Long) -> Unit = { _, _ -> },
) {
    private val appContext: Context = activity.applicationContext

    /** The installed version name, e.g. `0.2.4`. */
    fun currentVersion(): String =
        try {
            appContext.packageManager.getPackageInfo(appContext.packageName, 0).versionName ?: ""
        } catch (_: PackageManager.NameNotFoundException) {
            ""
        }

    /** Returns the newer release for this phone, or null when none exists. */
    fun checkForUpdate(): UpdateInfo? {
        val json = readText(LATEST_RELEASE_URL) ?: return null
        return UpdateParser.parseLatestRelease(
            json = json,
            supportedAbis = android.os.Build.SUPPORTED_ABIS.toList(),
            currentVersion = currentVersion(),
        )
    }

    /**
     * Downloads the APK to the app cache and returns the file. The download
     * goes to a `.part` file first and is only moved into place after its size
     * matches the release asset, so a broken download never reaches the
     * installer.
     */
    @Throws(IOException::class)
    fun download(info: UpdateInfo): File {
        if (!info.apkUrl.startsWith(UpdateParser.RELEASE_DOWNLOAD_PREFIX)) {
            throw IOException("Unexpected update URL")
        }
        val dir = File(appContext.cacheDir, UPDATE_DIR)
        if (!dir.exists() && !dir.mkdirs()) {
            throw IOException("Could not create the update folder")
        }
        // The version reaches the filename, and it can also arrive from the
        // Dart side (ReelCountBridge), bypassing UpdateParser. Validate it
        // again so a crafted value cannot escape the updates folder.
        val safeVersion =
            UpdateParser.parseVersion(info.version)?.joinToString(".")
                ?: throw IOException("Unexpected update version")
        val target = File(dir, "reelcount-$safeVersion.apk")
        val part = File(dir, "reelcount-$safeVersion.apk.part")
        val connection = openConnection(info.apkUrl)
        try {
            val response = connection.responseCode
            if (response != HttpURLConnection.HTTP_OK) {
                throw IOException("Download failed with HTTP $response")
            }
            val total = if (connection.contentLengthLong > 0) connection.contentLengthLong else info.sizeBytes
            var received = 0L
            var reported = 0L
            connection.inputStream.use { input ->
                part.outputStream().use { output ->
                    val buffer = ByteArray(BUFFER_BYTES)
                    while (true) {
                        val read = input.read(buffer)
                        if (read < 0) break
                        output.write(buffer, 0, read)
                        received += read
                        if (received - reported >= PROGRESS_BYTES) {
                            reported = received
                            onProgress(received, total)
                        }
                    }
                }
            }
            if (received == 0L) throw IOException("The downloaded update is empty")
            if (info.sizeBytes > 0 && received != info.sizeBytes) {
                throw IOException("The downloaded update has the wrong size")
            }
            onProgress(received, total)
            if (target.exists()) target.delete()
            if (!part.renameTo(target)) throw IOException("Could not save the update")
            return target
        } catch (error: Exception) {
            // Any failure (IO, runtime, cancellation) leaves no partial file
            // behind for the next attempt to trip over.
            part.delete()
            throw error
        } finally {
            connection.disconnect()
        }
    }

    /**
     * Opens Android's installer for [apk]. Returns false after opening the
     * "install unknown apps" screen when the user has not allowed ReelCount to
     * install packages yet.
     */
    @Throws(IOException::class)
    fun install(apk: File): Boolean {
        if (!apk.exists()) throw IOException("The update file is missing")
        if (!appContext.packageManager.canRequestPackageInstalls()) {
            val intent =
                Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:${appContext.packageName}"),
                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            appContext.startActivity(intent)
            return false
        }
        val uri = FileProvider.getUriForFile(appContext, AUTHORITY, apk)
        val intent =
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, APK_MIME_TYPE)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        appContext.startActivity(intent)
        return true
    }

    /** Reads a small HTTPS text body; null on any error. */
    private fun readText(url: String): String? {
        return try {
            val connection = openConnection(url)
            try {
                if (connection.responseCode != HttpURLConnection.HTTP_OK) return null
                connection.inputStream.bufferedReader().use { reader -> readLimited(reader) }
            } finally {
                connection.disconnect()
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun readLimited(reader: BufferedReader): String? {
        val builder = StringBuilder()
        val chunk = CharArray(READ_CHUNK_CHARS)
        while (true) {
            val read = reader.read(chunk)
            if (read < 0) break
            builder.append(chunk, 0, read)
            if (builder.length > MAX_JSON_CHARS) return null
        }
        return builder.toString()
    }

    /** Opens an HTTPS connection and follows at most five HTTPS redirects. */
    private fun openConnection(url: String): HttpURLConnection {
        var current = url
        var hops = 0
        while (true) {
            if (!current.startsWith("https://")) throw IOException("HTTPS is required")
            val connection = URL(current).openConnection() as HttpURLConnection
            connection.connectTimeout = TIMEOUT_MS
            connection.readTimeout = TIMEOUT_MS
            connection.instanceFollowRedirects = false
            connection.setRequestProperty("User-Agent", USER_AGENT)
            connection.setRequestProperty("Accept", "application/vnd.github+json, application/octet-stream")
            val code = connection.responseCode
            if (code in 300..399) {
                val location = connection.getHeaderField("Location")
                connection.disconnect()
                if (location.isNullOrBlank() || hops >= MAX_REDIRECTS) {
                    throw IOException("Too many redirects")
                }
                current = URL(URL(current), location).toString()
                hops += 1
                continue
            }
            return connection
        }
    }

    companion object {
        const val AUTHORITY = "com.reelcount.updates"
        const val LATEST_RELEASE_URL = "https://api.github.com/repos/amanjangrawork-lab/reelcount/releases/latest"
        private const val UPDATE_DIR = "updates"
        private const val APK_MIME_TYPE = "application/vnd.android.package-archive"
        private const val USER_AGENT = "ReelCount"
        private const val TIMEOUT_MS = 8000
        private const val MAX_REDIRECTS = 5
        private const val BUFFER_BYTES = 16 * 1024
        private const val PROGRESS_BYTES = 256 * 1024
        private const val READ_CHUNK_CHARS = 1024
        private const val MAX_JSON_CHARS = 256 * 1024
    }
}
