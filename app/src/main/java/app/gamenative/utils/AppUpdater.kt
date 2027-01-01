package app.gamenative.utils

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.core.content.FileProvider
import app.gamenative.BuildConfig
import app.gamenative.R
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.Request
import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener
import timber.log.Timber

object AppUpdater {
    private const val REPO = BuildConfig.GITHUB_REPO
    // World reads the release marked latest, as every app from before the two editions does. A release for China alone is never marked
    // latest, and the latest can lack China's file, so China looks through the list.
    private const val RELEASES = "https://api.github.com/repos/$REPO/releases"
    private val RELEASES_URL = if (BuildConfig.CHINA) "$RELEASES?per_page=100" else "$RELEASES/latest"
    private const val USER_AGENT = "ForeverGo"
    private const val HTTP_NOT_FOUND = 404

    // github.com redirects this to the latest tag without counting against the API's 60 requests an hour per
    // address, which phones sharing one mobile data address can run out of.
    private const val SITE = "https://github.com/$REPO"
    private const val RAW = "https://raw.githubusercontent.com/$REPO"

    /** True when the last [check] couldn't reach GitHub, as opposed to finding no newer version. */
    @Volatile
    var lastCheckFailed = false
        private set

    data class Release(
        val version: String,
        val name: String,
        val notes: String,
        val downloadUrl: String,
        val sizeBytes: Long,
    )

    /** A dev build is a separate package, so a release APK can't update it. */
    fun isTestBuild(version: String = BuildConfig.VERSION_NAME) = version.endsWith("-dev")

    fun isNewer(latest: String, current: String = BuildConfig.VERSION_NAME): Boolean {
        if (isTestBuild(current)) return false

        // Core numbers, whether it is a final release, and the pre-release numbers. "+401" style metadata is dropped:
        // it only exists so beta 1-3, which read the digits at the end of a tag, see 4.1 and later as newer.
        fun parse(v: String): Triple<List<Int>, Boolean, List<Long>> {
            val body = v.trimStart('v', 'V').replace(Regex("""\+\d+"""), "")
            val cut = body.indexOfAny(charArrayOf('-', '_', '+'))
            val core = (if (cut < 0) body else body.take(cut)).split('.').mapNotNull { it.toIntOrNull() }
            if (cut < 0) return Triple(core, true, emptyList())
            return Triple(core, false, Regex("""\d+""").findAll(body.substring(cut + 1)).map { it.value.toLongOrNull() ?: 0L }.toList())
        }

        val (lCore, lRelease, lPre) = parse(latest)
        val (cCore, cRelease, cPre) = parse(current)
        for (i in 0 until maxOf(lCore.size, cCore.size)) {
            val lv = lCore.getOrElse(i) { 0 }
            val cv = cCore.getOrElse(i) { 0 }
            if (lv != cv) return lv > cv
        }
        if (lRelease != cRelease) return lRelease
        for (i in 0 until maxOf(lPre.size, cPre.size)) {
            val lv = lPre.getOrElse(i) { 0L }
            val cv = cPre.getOrElse(i) { 0L }
            if (lv != cv) return lv > cv
        }
        return false
    }

    /**
     * The name of an edition's file in the release [tag], as release.yml attaches it. Only this exact name counts. Apps from before the
     * two editions take the first .apk of the latest release, and GitHub lists files by name, so China's must sort after World's.
     */
    fun apkName(tag: String, china: Boolean = BuildConfig.CHINA) = (if (china) "Mainland-China-ForeverGo-" else "ForeverGo-") + "$tag.apk"

    /** The newest release in [jsonString], one release or a list of them, that is newer than [currentVersion] and has the edition's file. */
    fun parseRelease(jsonString: String, currentVersion: String = BuildConfig.VERSION_NAME, china: Boolean = BuildConfig.CHINA): Release? = runCatching {
        val json = JSONTokener(jsonString).nextValue()
        val releases = (json as? JSONArray)?.objects() ?: listOf(json as JSONObject)
        releases.filterNot { it.optBoolean("draft") || it.optBoolean("prerelease") }.fold(null as Release?) { best, release ->
            val tag = release.optString("tag_name")
            val asset = release.optJSONArray("assets")?.objects().orEmpty().firstOrNull { it.optString("name") == apkName(tag, china) }
            val url = asset?.optString("browser_download_url").orEmpty()
            if (url.isBlank() || !isNewer(tag, best?.version ?: currentVersion)) return@fold best

            Release(tag.trimStart('v', 'V').substringBefore('+'), release.optString("name", tag), release.optString("body"), url, asset!!.optLong("size", 0L))
        }
    }.getOrNull()

    private fun JSONArray.objects() = (0 until length()).mapNotNull(::optJSONObject)

    suspend fun check(currentVersion: String = BuildConfig.VERSION_NAME): Release? = withContext(Dispatchers.IO) {
        val api = fetchFromApi(currentVersion)
        if (api.isSuccess) {
            lastCheckFailed = false
            return@withContext api.getOrNull()
        }
        Timber.w(api.exceptionOrNull(), "AppUpdater API check failed, trying the releases page")
        val page = fetchFromReleasesPage(currentVersion)
        lastCheckFailed = page.isFailure
        page.onFailure { Timber.w(it, "AppUpdater releases page check failed") }
        page.getOrNull()
    }

    private fun fetchFromApi(currentVersion: String): Result<Release?> = runCatching {
        val request = Request.Builder()
            .url(RELEASES_URL)
            .header("User-Agent", USER_AGENT)
            .header("Accept", "application/vnd.github+json")
            .build()
        Net.http.newCall(request).execute().use { response ->
            if (!response.isSuccessful) error("HTTP ${response.code}, rate limit left ${response.header("X-RateLimit-Remaining")}")
            parseRelease(response.body?.string() ?: error("Empty response"), currentVersion)
        }
    }

    private val noRedirectHttp by lazy { Net.http.newBuilder().followRedirects(false).followSslRedirects(false).build() }

    /** Only the latest release, which is all this page leads to. Null when it has no file for the edition. */
    internal fun fetchFromReleasesPage(
        currentVersion: String,
        china: Boolean = BuildConfig.CHINA,
        site: String = SITE,
        raw: String = RAW,
    ): Result<Release?> = runCatching {
        val request = Request.Builder().url("$site/releases/latest").header("User-Agent", USER_AGENT).build()
        val location = noRedirectHttp.newCall(request).execute().use { response ->
            if (!response.isRedirect) error("HTTP ${response.code}")
            response.header("Location")
        }
        val tag = tagFromLatestRedirect(location) ?: error("No tag in redirect: $location")
        if (!isNewer(tag, currentVersion)) return@runCatching null

        val url = "$site/releases/download/$tag/${apkName(tag, china)}"
        // A file that is there answers with a redirect to the download.
        val head = Request.Builder().url(url).header("User-Agent", USER_AGENT).head().build()
        if (noRedirectHttp.newCall(head).execute().use { it.code } == HTTP_NOT_FOUND) return@runCatching null

        Release(
            version = tag.trimStart('v', 'V').substringBefore('+'),
            name = tag,
            notes = fetchReleaseNotes(tag, raw),
            downloadUrl = url,
            sizeBytes = 0L,
        )
    }

    fun tagFromLatestRedirect(location: String?): String? =
        location?.substringAfter("/releases/tag/", "")?.substringBefore('?')?.trimEnd('/')?.takeIf { it.isNotBlank() && '/' !in it }

    private fun fetchReleaseNotes(tag: String, raw: String): String = runCatching {
        val request = Request.Builder()
            .url("$raw/$tag/.github/release-notes.md")
            .header("User-Agent", USER_AGENT)
            .build()
        Net.http.newCall(request).execute().use { if (it.isSuccessful) it.body?.string().orEmpty() else "" }
    }.getOrDefault("")

    suspend fun download(
        context: Context,
        release: Release,
        onProgress: (Float) -> Unit,
    ): File = withContext(Dispatchers.IO) {
        val dir = File(context.cacheDir, "updates").apply { mkdirs() }
        val dest = File(dir, "ForeverGo-${release.version}.apk")
        if (dest.exists() && dest.length() == release.sizeBytes && release.sizeBytes > 0) {
            onProgress(1f)
            return@withContext dest
        }
        Net.fetchFile(release.downloadUrl, dest, onProgress)
        dest
    }

    fun canInstall(context: Context): Boolean = runCatching {
        context.packageManager.canRequestPackageInstalls()
    }.getOrElse {
        Timber.w(it, "canRequestPackageInstalls check failed")
        false
    }

    fun openInstallPermissionSettings(context: Context) {
        runCatching {
            context.startActivity(
                Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES).apply {
                    data = Uri.parse("package:${context.packageName}")
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                },
            )
        }.onFailure {
            runCatching {
                context.startActivity(
                    Intent(Settings.ACTION_SECURITY_SETTINGS).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    },
                )
            }
        }
    }

    suspend fun install(context: Context, apkFile: File) {
        if (!canInstall(context)) {
            openInstallPermissionSettings(context)
            return
        }
        check(!SelfInstaller.gameOpen) { context.getString(R.string.fw_storage_blocked_game) }
        val installing = withContext(Dispatchers.IO) {
            refuseOtherApp(context, apkFile)
            GameBooster.isOn(context) && SelfInstaller.install(context, apkFile)
        }
        if (!installing) openInstaller(context, apkFile)
    }

    /**
     * Android refuses an update of this app signed with another key, but its installer would offer an APK of another app as a new one.
     * An unreadable file is left to the installer, which says what is wrong with it.
     */
    private fun refuseOtherApp(context: Context, apkFile: File) {
        val name = context.packageManager.getPackageArchiveInfo(apkFile.path, 0)?.packageName ?: return
        if (name == context.packageName) return

        apkFile.delete()
        error("The downloaded file is another app: $name")
    }

    internal fun openInstaller(context: Context, apkFile: File) {
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", apkFile)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
    }
}
