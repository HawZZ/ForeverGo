package app.gamenative.utils

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AppUpdaterTest {

    @Test
    fun isNewer_higherPatch_returnsTrue() {
        assertTrue(AppUpdater.isNewer("v2.1.3", "2.1.2"))
    }

    @Test
    fun isNewer_higherMinor_returnsTrue() {
        assertTrue(AppUpdater.isNewer("2.2.0", "2.1.2"))
    }

    @Test
    fun isNewer_higherMajor_returnsTrue() {
        assertTrue(AppUpdater.isNewer("v3.0.0", "2.1.2"))
    }

    @Test
    fun isNewer_betaBuilds() {
        assertTrue(AppUpdater.isNewer("v0.0.1-beta.2", "0.0.1-beta.1"))
        assertFalse(AppUpdater.isNewer("v0.0.1-beta.1", "0.0.1-beta.1"))
        assertTrue(AppUpdater.isNewer("v0.0.1", "0.0.1-beta.3"))
        assertTrue(AppUpdater.isNewer("v0.0.2-beta.1", "0.0.1"))
    }

    @Test
    fun isNewer_betaSubversions_compareEveryNumber() {
        val ordered = listOf("3", "4", "4.1", "4.2", "4.10", "5").map { "0.0.1-beta.$it" }
        ordered.zipWithNext().forEach { (older, newer) ->
            assertTrue("$newer > $older", AppUpdater.isNewer("v$newer", older))
            assertFalse("$older > $newer", AppUpdater.isNewer("v$older", newer))
        }
        assertFalse(AppUpdater.isNewer("v0.0.1-beta.4.0", "0.0.1-beta.4"))
        assertTrue(AppUpdater.isNewer("v0.0.1", "0.0.1-beta.4.1+401"))
    }

    @Test
    fun isNewer_beta5_afterEveryBeta4() {
        assertTrue(AppUpdater.isNewer("v0.0.1-beta.5+500", "0.0.1-beta.4.5"))
        assertFalse(AppUpdater.isNewer("v0.0.1-beta.5+500", "0.0.1-beta.5"))
        assertFalse(AppUpdater.isNewer("v0.0.1-beta.4.5+405", "0.0.1-beta.5"))
        assertTrue(beta3IsNewer("v0.0.1-beta.5+500", "0.0.1-beta.3"))

        val json = """{"tag_name":"v0.0.1-beta.5+500","assets":[{"name":"ForeverGo-v0.0.1-beta.5+500.apk","browser_download_url":"https://example.com/a.apk"}]}"""
        assertEquals("0.0.1-beta.5", AppUpdater.parseRelease(json, "0.0.1-beta.4.5", china = false)?.version)
        assertEquals(null, AppUpdater.parseRelease(json, "0.0.1-beta.5", china = false))
    }

    @Test
    fun isNewer_everyPublishedRelease_seesEveryLaterOne() {
        val tags = listOf(
            "v0.0.1-beta.4.1+401", "v0.0.1-beta.4.2+402", "v0.0.1-beta.4.3+403", "v0.0.1-beta.4.4+404", "v0.0.1-beta.4.5+405",
            "v0.0.1-beta.5+500", "v0.0.1-beta.5.5+505", "v0.0.1-beta.6+600",
        )
        // release.yml: versionName is the tag without the v and the +digits.
        val versions = tags.map { it.removePrefix("v").substringBefore('+') }
        tags.forEachIndexed { t, tag ->
            versions.forEachIndexed { v, version -> assertEquals("$tag offered to $version", t > v, AppUpdater.isNewer(tag, version)) }
            (1..3).forEach { assertTrue("$tag offered to beta $it", beta3IsNewer(tag, "0.0.1-beta.$it")) }
        }
    }

    @Test
    fun isTestBuild_onlyDevVersions() {
        assertTrue(AppUpdater.isTestBuild("0.0.1-beta.4-test.3-dev"))
        assertFalse(AppUpdater.isTestBuild("0.0.1-beta.5"))
    }

    @Test
    fun isNewer_buildMetadataIsIgnored() {
        assertFalse(AppUpdater.isNewer("v0.0.1-beta.4.1+401", "0.0.1-beta.4.1"))
        assertFalse(AppUpdater.isNewer("v0.0.1-beta.4.1", "0.0.1-beta.4.1+401"))
        assertTrue(AppUpdater.isNewer("v0.0.1-beta.4.2+402", "0.0.1-beta.4.1+401"))
        assertTrue(AppUpdater.isNewer("v0.0.1-beta.5", "0.0.1-beta.4.1+401"))
        assertFalse(AppUpdater.isNewer("v0.0.1+401", "0.0.1"))
    }

    @Test
    fun parseRelease_hidesBuildMetadataFromTheVersion() {
        val json = """{"tag_name":"v0.0.1-beta.4.1+401","assets":[{"name":"ForeverGo-v0.0.1-beta.4.1+401.apk","browser_download_url":"https://example.com/a.apk"}]}"""
        assertEquals("0.0.1-beta.4.1", AppUpdater.parseRelease(json, "0.0.1-beta.4", china = false)?.version)
    }

    @Test
    fun isNewer_devBuild_isNeverOffered() {
        listOf("0.0.1-beta.4-dev", "0.0.1-beta.3-alpha.3-dev", "0.0.1-beta.4.1+401-dev").forEach {
            assertFalse(AppUpdater.isNewer("v0.0.1-beta.4.2+402", it))
            assertFalse(AppUpdater.isNewer("v0.0.1-beta.5", it))
            assertFalse(AppUpdater.isNewer("v0.0.1", it))
        }
    }

    // The comparison beta 1-3 shipped with and keep forever.
    private fun beta3IsNewer(latest: String, current: String): Boolean {
        fun parse(v: String): Triple<List<Int>, Boolean, Long?> {
            val body = v.trimStart('v', 'V')
            val cut = body.indexOfAny(charArrayOf('-', '_', '+'))
            val core = (if (cut < 0) body else body.take(cut)).split('.').mapNotNull { it.toIntOrNull() }
            if (cut < 0) return Triple(core, true, null)
            return Triple(core, false, body.substring(cut + 1).takeLastWhile { it.isDigit() }.toLongOrNull())
        }

        val (lCore, lRelease, lBuild) = parse(latest)
        val (cCore, cRelease, cBuild) = parse(current)
        for (i in 0 until maxOf(lCore.size, cCore.size)) {
            val lv = lCore.getOrElse(i) { 0 }
            val cv = cCore.getOrElse(i) { 0 }
            if (lv != cv) return lv > cv
        }
        if (lRelease != cRelease) return lRelease
        val latestBuild = lBuild ?: return false
        val currentBuild = cBuild ?: return false
        return latestBuild > currentBuild
    }

    @Test
    fun beta1To3_acceptBeta4AndItsSubversions() {
        (1..3).forEach {
            assertTrue(beta3IsNewer("v0.0.1-beta.4", "0.0.1-beta.$it"))
            assertTrue(beta3IsNewer("v0.0.1-beta.4.1+401", "0.0.1-beta.$it"))
        }
    }

    @Test
    fun isNewer_sameVersion_returnsFalse() {
        assertFalse(AppUpdater.isNewer("v2.1.2", "2.1.2"))
        assertFalse(AppUpdater.isNewer("2.1.2", "2.1.2"))
    }

    @Test
    fun isNewer_olderVersion_returnsFalse() {
        assertFalse(AppUpdater.isNewer("v2.1.1", "2.1.2"))
        assertFalse(AppUpdater.isNewer("1.9.9", "2.1.2"))
    }

    @Test
    fun isNewer_extraSegments_comparesCorrectly() {
        assertTrue(AppUpdater.isNewer("v2.1.2.1", "2.1.2"))
        assertFalse(AppUpdater.isNewer("2.1", "2.1.2"))
    }

    @Test
    fun isNewer_handlesPrereleaseSuffix() {
        assertFalse(AppUpdater.isNewer("v2.1.2-beta1", "2.1.2"))
        assertTrue(AppUpdater.isNewer("v2.1.3-rc1", "2.1.2"))
    }

    @Test
    fun isNewer_forevergoBuild_higherSuffixIsNewer() {
        assertTrue(AppUpdater.isNewer("1.5.0-forevergo.55", "1.5.0-forevergo.54"))
        assertFalse(AppUpdater.isNewer("1.5.0-forevergo.54", "1.5.0-forevergo.55"))
    }

    @Test
    fun isNewer_plainRelease_beatsSuffixedBuild() {
        assertTrue(AppUpdater.isNewer("1.5.0", "1.5.0-forevergo.55"))
        assertFalse(AppUpdater.isNewer("1.5.0-forevergo.55", "1.5.0"))
    }

    @Test
    fun isNewer_higherCore_beatsLowerCoreWithSuffix() {
        assertTrue(AppUpdater.isNewer("1.5.1-forevergo.1", "1.5.0"))
        assertFalse(AppUpdater.isNewer("1.5.0", "1.5.1-forevergo.1"))
    }

    @Test
    fun isNewer_equalForevergoBuild_returnsFalse() {
        assertFalse(AppUpdater.isNewer("1.5.0-forevergo.55", "1.5.0-forevergo.55"))
        assertFalse(AppUpdater.isNewer("v1.5.0-forevergo.55", "1.5.0-forevergo.55"))
    }

    @Test
    fun isNewer_vPrefixedTags_followSameRules() {
        assertTrue(AppUpdater.isNewer("v1.5.0-forevergo.55", "v1.5.0-forevergo.54"))
        assertTrue(AppUpdater.isNewer("v1.5.0", "v1.5.0-forevergo.55"))
        assertTrue(AppUpdater.isNewer("v1.5.1-forevergo.1", "v1.5.0"))
        assertFalse(AppUpdater.isNewer("v1.5.0-forevergo.54", "V1.5.0-forevergo.55"))
    }

    @Test
    fun parseRelease_validNewReleaseWithApk_parsesSuccessfully() {
        val json = """
            {
                "tag_name": "v2.1.3",
                "name": "WoW Forever v2.1.3",
                "body": "Bug fixes and improvements",
                "assets": [
                    {
                        "name": "ForeverGo-v2.1.3.apk",
                        "browser_download_url": "https://github.com/owner/app/releases/download/v2.1.3/ForeverGo-v2.1.3.apk",
                        "size": 160000000
                    }
                ]
            }
        """.trimIndent()

        val release = AppUpdater.parseRelease(json, "2.1.2", china = false)

        assertNotNull(release)
        assertEquals("2.1.3", release?.version)
        assertEquals("WoW Forever v2.1.3", release?.name)
        assertEquals("Bug fixes and improvements", release?.notes)
        assertEquals("https://github.com/owner/app/releases/download/v2.1.3/ForeverGo-v2.1.3.apk", release?.downloadUrl)
        assertEquals(160000000L, release?.sizeBytes)
    }

    @Test
    fun parseRelease_sameOrOlderVersion_returnsNull() {
        val json = """
            {
                "tag_name": "v2.1.2",
                "name": "WoW Forever v2.1.2",
                "body": "Existing release",
                "assets": [
                    {
                        "name": "ForeverGo-v2.1.2.apk",
                        "browser_download_url": "https://github.com/owner/app/releases/download/v2.1.2/ForeverGo-v2.1.2.apk",
                        "size": 160000000
                    }
                ]
            }
        """.trimIndent()

        assertNull(AppUpdater.parseRelease(json, "2.1.2", china = false))
    }

    @Test
    fun parseRelease_noApkAsset_returnsNull() {
        val json = """
            {
                "tag_name": "v2.1.3",
                "name": "WoW Forever v2.1.3",
                "body": "Source only release",
                "assets": [
                    {
                        "name": "source.tar.gz",
                        "browser_download_url": "https://example.com/source.tar.gz",
                        "size": 5000
                    }
                ]
            }
        """.trimIndent()

        assertNull(AppUpdater.parseRelease(json, "2.1.2", china = false))
    }

    @Test
    fun parseRelease_invalidJson_returnsNull() {
        assertNull(AppUpdater.parseRelease("not-json", "2.1.2"))
    }

    private val world = "ForeverGo-%s.apk"
    private val china = "Mainland-China-ForeverGo-%s.apk"

    /** What release.yml attaches, in the order GitHub lists it: by name. */
    private val everyFile = listOf(world, china, "$world.sha256", "$china.sha256", "ForeverGo-addon-%s.zip", "WoW-Foreverywhere.apk")

    private fun release(tag: String, files: List<String> = everyFile, flag: String = "draft\":false,\"prerelease"): String {
        val assets = files.map { it.format(tag) }.sorted().joinToString(",") { """{"name":"$it","size":9,"browser_download_url":"https://example.com/$tag/$it"}""" }
        return """{"tag_name":"$tag","name":"ForeverGo $tag","$flag":${flag == "draft" || flag == "prerelease"},"assets":[$assets]}"""
    }

    private fun offered(json: String, current: String, china: Boolean) = AppUpdater.parseRelease(json, current, china)?.downloadUrl?.substringAfterLast('/')

    @Test
    fun eachEditionGetsItsOwnFile() {
        val json = release("v0.0.1-beta.7+700")
        assertEquals("ForeverGo-v0.0.1-beta.7+700.apk", offered(json, "0.0.1-beta.6", china = false))
        assertEquals("Mainland-China-ForeverGo-v0.0.1-beta.7+700.apk", offered(json, "0.0.1-beta.6", china = true))
        listOf(false, true).forEach { assertNull(offered(json, "0.0.1-beta.7", it)) }
    }

    @Test
    fun aMissingFileIsNoUpdateAndNeverTheOtherEditions() {
        val other = listOf("ForeverGo-addon-%s.zip", "WoW-Foreverywhere.apk", "ForeverGo-Dev-9.apk", "app-release.apk")
        assertNull(offered(release("v0.0.2", other + china), "0.0.1", china = false))
        assertNull(offered(release("v0.0.2", other + world), "0.0.1", china = true))
        assertNull(offered(release("v0.0.2", emptyList()), "0.0.1", china = true))
        // A file left over from another version isn't this release's.
        assertNull(offered(release("v0.0.2", listOf("Mainland-China-ForeverGo-v0.0.1.apk")), "0.0.1", china = true))
    }

    @Test
    fun aNewerVersionInOnlyOneEditionIsOfferedThereOnly() {
        // The newest is for World alone: China still gets the one before it, and from there nothing.
        val worldAlone = "[${release("v0.0.3", listOf(world))},${release("v0.0.2")},${release("v0.0.1")}]"
        assertEquals("Mainland-China-ForeverGo-v0.0.2.apk", offered(worldAlone, "0.0.1", china = true))
        assertNull(offered(worldAlone, "0.0.2", china = true))
        assertEquals("ForeverGo-v0.0.3.apk", offered(release("v0.0.3", listOf(world)), "0.0.2", china = false))

        val chinaAlone = "[${release("v0.0.4", listOf(china))},${release("v0.0.3")}]"
        assertEquals("Mainland-China-ForeverGo-v0.0.4.apk", offered(chinaAlone, "0.0.3", china = true))
        assertNull(offered(chinaAlone, "0.0.3", china = false))
    }

    @Test
    fun theNewestOfTheListWinsInAnyOrderAndNeverAnOlderOne() {
        val tags = listOf("v0.0.1-beta.7+700", "v0.0.1-beta.10+1000", "v0.0.1-beta.9+900")
        assertEquals("Mainland-China-ForeverGo-v0.0.1-beta.10+1000.apk", offered(tags.joinToString(",", "[", "]") { release(it) }, "0.0.1-beta.6", china = true))
        assertNull(offered(tags.joinToString(",", "[", "]") { release(it) }, "0.0.1", china = true))
    }

    @Test
    fun draftsAndTestReleasesAreNotOffered() {
        listOf("draft", "prerelease").forEach { flag ->
            listOf(false, true).forEach { assertNull(flag, offered("[${release("v0.0.9", flag = flag)}]", "0.0.1", it)) }
        }
    }

    /** The names release_checks.sh allows: a test after a release is newer than it and older than whatever comes next. */
    @Test
    fun aChinaTestIsBetweenItsReleaseAndEveryLaterOne() {
        val releases = listOf("0.0.1-beta.5.5", "0.0.1-beta.6", "0.0.1-beta.6.1", "0.0.1-beta.7", "0.0.1-beta.10", "0.0.1", "0.0.1.1", "0.0.2-beta.1", "0.0.2", "0.1.0")
        releases.forEachIndexed { at, last ->
            val tests = listOf(1, 2, 10).map { "$last.0.$it" }
            (listOf(last) + tests).zipWithNext().forEach { (older, newer) -> assertTrue("$newer > $older", AppUpdater.isNewer("v$newer", older)) }
            tests.forEach { test ->
                releases.forEachIndexed { i, release -> assertEquals("$release offered to $test", i > at, AppUpdater.isNewer("v$release+9", test)) }
            }
        }
    }

    @Test
    fun aChinaTestIsOfferedToNobodyAndGoesOnToTheNextRelease() {
        val test = release("v0.0.1-beta.6.0.2-cn-test+136", listOf(china), flag = "prerelease")
        listOf(false, true).forEach { assertNull(offered("[$test,${release("v0.0.1-beta.6+600")}]", "0.0.1-beta.6.0.1", it)) }
        val next = "[${release("v0.0.1-beta.7+700")},$test]"
        assertEquals("Mainland-China-ForeverGo-v0.0.1-beta.7+700.apk", offered(next, "0.0.1-beta.6.0.2", china = true))
    }

    @Test
    fun devBuildsAreOfferedNothingInEitherEdition() {
        listOf(false, true).forEach { assertNull(offered(release("v0.0.9"), "0.0.1-beta.6-test.24-dev", it)) }
    }

    /** What every app from before the two editions does with the latest release; that code can't be changed any more. */
    @Test
    fun anAppFromBeforeTheSplitTakesWorldsFile() {
        listOf("v0.0.1-beta.7+700", "v0.0.1", "v1.0.0").forEach { tag ->
            val assets = org.json.JSONObject(release(tag)).getJSONArray("assets")
            val first = (0 until assets.length()).map { assets.getJSONObject(it).getString("name") }.first { it.endsWith(".apk", ignoreCase = true) }
            assertEquals(AppUpdater.apkName(tag, china = false), first)
        }
    }

    private fun onSite(responses: Map<String, okhttp3.mockwebserver.MockResponse>, test: (String) -> Unit) = okhttp3.mockwebserver.MockWebServer().use { server ->
        server.dispatcher = object : okhttp3.mockwebserver.Dispatcher() {
            override fun dispatch(request: okhttp3.mockwebserver.RecordedRequest) = responses["${request.method} ${request.path}"] ?: okhttp3.mockwebserver.MockResponse().setResponseCode(404)
        }
        server.start()
        test(server.url("/").toString().trimEnd('/'))
    }

    @Test
    fun theReleasesPageOffersOnlyAFileThatIsThere() {
        fun redirect(to: String) = okhttp3.mockwebserver.MockResponse().setResponseCode(302).setHeader("Location", to)
        val file = "/releases/download/v0.0.2/ForeverGo-v0.0.2.apk"
        onSite(mapOf("GET /releases/latest" to redirect("https://github.com/o/r/releases/tag/v0.0.2"), "HEAD $file" to redirect("https://example.com/x"))) { site ->
            fun find(current: String, china: Boolean) = AppUpdater.fetchFromReleasesPage(current, china, site, site).getOrThrow()
            assertEquals(site + file, find("0.0.1", china = false)?.downloadUrl)
            assertNull("no China file in this release", find("0.0.1", china = true))
            assertNull(find("0.0.2", china = false))
        }
        onSite(emptyMap()) { site -> assertTrue(AppUpdater.fetchFromReleasesPage("0.0.1", false, site, site).isFailure) }
    }

    @Test
    fun tagFromLatestRedirect_readsTag() {
        assertEquals("v1.0.8", AppUpdater.tagFromLatestRedirect("https://github.com/YoruDev-Ryland/WoWForeverywhere/releases/tag/v1.0.8"))
    }

    @Test
    fun tagFromLatestRedirect_noTag_returnsNull() {
        assertNull(AppUpdater.tagFromLatestRedirect("https://github.com/YoruDev-Ryland/WoWForeverywhere/releases"))
        assertNull(AppUpdater.tagFromLatestRedirect(null))
    }
}
