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
        assertEquals("0.0.1-beta.5", AppUpdater.parseRelease(json, "0.0.1-beta.4.5")?.version)
        assertEquals(null, AppUpdater.parseRelease(json, "0.0.1-beta.5"))
    }

    @Test
    fun isNewer_everyPublishedRelease_seesEveryLaterOne() {
        val tags = listOf(
            "v0.0.1-beta.4.1+401", "v0.0.1-beta.4.2+402", "v0.0.1-beta.4.3+403", "v0.0.1-beta.4.4+404", "v0.0.1-beta.4.5+405",
            "v0.0.1-beta.5+500", "v0.0.1-beta.5.5+505", "v0.0.1-beta.6+600", "v0.0.1-beta.6.1+601",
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
        assertEquals("0.0.1-beta.4.1", AppUpdater.parseRelease(json, "0.0.1-beta.4")?.version)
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

        val release = AppUpdater.parseRelease(json, "2.1.2")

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

        assertNull(AppUpdater.parseRelease(json, "2.1.2"))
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

        assertNull(AppUpdater.parseRelease(json, "2.1.2"))
    }

    @Test
    fun parseRelease_invalidJson_returnsNull() {
        assertNull(AppUpdater.parseRelease("not-json", "2.1.2"))
    }

    private val world = "ForeverGo-%s.apk"

    /** What release.yml attaches to a release of both, in the order GitHub lists it: by name. [chinaFile] is from "v0.0.1-beta.7-cn+140". */
    private fun release(tag: String, chinaFile: String?, flag: String = "", files: List<String> = listOf(world, "$world.sha256", "ForeverGo-addon-%s.zip", "WoW-Foreverywhere.apk")): String {
        val china = chinaFile?.let { "Mainland-China-ForeverGo-$it.apk" }
        val names = (files.map { it.format(tag) } + listOfNotNull(china, china?.plus(".sha256"))).sorted()
        val assets = names.joinToString(",") { """{"name":"$it","size":9,"browser_download_url":"https://example.com/$tag/$it"}""" }
        return """{"tag_name":"$tag","name":"ForeverGo $tag","draft":${flag == "draft"},"prerelease":${flag == "prerelease"},"assets":[$assets]}"""
    }

    private fun test(tag: String) = release(tag, tag, "prerelease", emptyList())

    private fun toWorld(json: String, current: String) = AppUpdater.parseRelease(json, current)?.downloadUrl?.substringAfterLast('/')

    private fun toChina(code: Int, vararg releases: String) = AppUpdater.parseChinaRelease(releases.joinToString(",", "[", "]"), code, "0.0.1-beta.6-cn")

    private val beta61 = release("v0.0.1-beta.6.1+601", "v0.0.1-beta.6.1-cn+135")

    @Test
    fun eachEditionGetsItsOwnFileAndChinasVersionSaysCn() {
        assertEquals("ForeverGo-v0.0.1-beta.6.1+601.apk", toWorld(beta61, "0.0.1-beta.6"))
        assertNull(toWorld(beta61, "0.0.1-beta.6.1"))

        val update = toChina(134, beta61)
        assertEquals("https://example.com/v0.0.1-beta.6.1+601/Mainland-China-ForeverGo-v0.0.1-beta.6.1-cn+135.apk", update?.downloadUrl)
        assertEquals("0.0.1-beta.6.1-cn", update?.version)
        assertEquals(9L, update?.sizeBytes)
        assertNull(toChina(135, beta61))
    }

    @Test
    fun aMissingFileIsNoUpdateAndNeverTheOtherEditions() {
        assertNull(toWorld(release("v0.0.2", "v0.0.2-cn+200", files = listOf("WoW-Foreverywhere.apk", "ForeverGo-Dev-9.apk", "ForeverGo-v0.0.2-cn.apk")), "0.0.1"))
        assertNull(toChina(1, release("v0.0.2+200", null)))
        // Without "cn" or a version code it is no file of China's.
        listOf("v0.0.2+200", "v0.0.2-cn", "Dev-299").forEach { assertNull(it, toChina(1, release("v0.0.2", it))) }
    }

    /** China's updater goes by the version code alone: no version number, tag or order in the list can mislead it. */
    @Test
    fun chinaTakesTheHighestVersionCode() {
        val next = release("v0.0.1-beta.7+700", "v0.0.1-beta.7-cn+140")
        val worldAlone = release("v0.0.1-beta.8+800", null)
        listOf(listOf(beta61, worldAlone, next), listOf(next, beta61, worldAlone)).forEach {
            assertEquals("0.0.1-beta.7-cn", toChina(135, *it.toTypedArray())?.version)
            assertNull(toChina(140, *it.toTypedArray()))
        }
        assertEquals("0.0.1-cn", toChina(140, next, release("v0.0.1", "v0.0.1-cn+141"))?.version)
    }

    @Test
    fun aChinaTesterGetsTheNextReleaseWhateverItIsCalled() {
        val tests = arrayOf(test("v0.0.1-beta.6.1-cn.1+136"), test("v0.0.1-beta.6.1-cn.2+137"))
        listOf(134, 135, 136, 137).forEach { code -> assertEquals(if (code < 135) "0.0.1-beta.6.1-cn" else null, toChina(code, beta61, *tests)?.version) }
        // Every one of these is a release after the tests, and release_checks.sh gives it a higher code.
        listOf("0.0.1-beta.6.1", "0.0.1-beta.6.1.1", "0.0.1-beta.6.2", "0.0.1-beta.7", "0.0.1-beta.10", "0.0.1").forEach {
            assertEquals("$it-cn", toChina(137, *tests, release("v$it+1", "v$it-cn+138"), beta61)?.version)
        }
    }

    @Test
    fun aChinaTestIsOfferedToNobody() {
        val name = "v0.0.1-beta.6.1-cn.1+136"
        assertNull(toChina(1, test(name)))
        // Also if it were published as a release, or marked latest.
        assertNull(toChina(1, release(name, name, files = emptyList())))
        assertNull(toWorld(release(name, name, files = emptyList()), "0.0.1-beta.1"))
    }

    @Test
    fun draftsAndTestReleasesAreNotOffered() {
        listOf("draft", "prerelease").forEach { flag ->
            val json = release("v0.0.9", "v0.0.9-cn+900", flag)
            assertNull(flag, toWorld(json, "0.0.1"))
            assertNull(flag, toChina(1, json))
        }
    }

    @Test
    fun aStableChinaOnlyReleaseUpdatesByItsOwnCode() {
        val file = release("cn-1.0.0", "v1.0.0-cn+26819", files = emptyList())
        assertEquals("1.0.0-cn", toChina(26818, file)?.version)
        assertNull(toChina(26819, file))
        assertNull(toChina(26820, file))
    }

    @Test
    fun devBuildsAreOfferedNothingInEitherEdition() {
        assertNull(toWorld(release("v0.0.9", null), "0.0.1-beta.6-test.24-dev"))
        assertNull(AppUpdater.parseChinaRelease("[${release("v0.0.9", "v0.0.9-cn+900")}]", 299, "0.0.1-beta.6-cn-test.26-dev"))
    }

    @Test
    fun onlyChinasVersionSaysCn() {
        assertEquals(app.gamenative.BuildConfig.VERSION_NAME, app.gamenative.BuildConfig.CHINA, "-cn" in app.gamenative.BuildConfig.VERSION_NAME)
    }

    /** What every app from before the two editions does with the latest release; that code can't be changed any more. */
    @Test
    fun anAppFromBeforeTheSplitTakesWorldsFile() {
        listOf("v0.0.1-beta.7+700", "v0.0.1", "v1.0.0").forEach { tag ->
            val assets = org.json.JSONObject(release(tag, "$tag-cn+140")).getJSONArray("assets")
            val first = (0 until assets.length()).map { assets.getJSONObject(it).getString("name") }.first { it.endsWith(".apk", ignoreCase = true) }
            assertEquals(AppUpdater.apkName(tag), first)
        }
    }

    private fun onSite(responses: Map<String, okhttp3.mockwebserver.MockResponse>, test: (String) -> Unit) = okhttp3.mockwebserver.MockWebServer().use { server ->
        server.dispatcher = object : okhttp3.mockwebserver.Dispatcher() {
            override fun dispatch(request: okhttp3.mockwebserver.RecordedRequest) = responses["${request.method} ${request.path}"] ?: okhttp3.mockwebserver.MockResponse().setResponseCode(404)
        }
        server.start()
        test(server.url("/").toString().trimEnd('/'))
    }

    private fun redirect(to: String) = okhttp3.mockwebserver.MockResponse().setResponseCode(302).setHeader("Location", to)

    @Test
    fun theReleasesPageOffersOnlyAFileThatIsThere() {
        val file = "/releases/download/v0.0.2/ForeverGo-v0.0.2.apk"
        val latest = "GET /releases/latest" to redirect("https://github.com/o/r/releases/tag/v0.0.2")
        onSite(mapOf(latest, "HEAD $file" to redirect("https://example.com/x"))) { site ->
            fun find(current: String) = AppUpdater.fetchFromReleasesPage(current, 1, false, site, site).getOrThrow()
            assertEquals(site + file, find("0.0.1")?.downloadUrl)
            assertNull(find("0.0.2"))
            assertNull("a dev build", find("0.0.1-dev"))
        }
        onSite(mapOf(latest)) { site -> assertNull(AppUpdater.fetchFromReleasesPage("0.0.1", 1, false, site, site).getOrThrow()) }
        onSite(emptyMap()) { site -> assertTrue(AppUpdater.fetchFromReleasesPage("0.0.1", 1, false, site, site).isFailure) }
    }

    /** The list of files as GitHub writes it. */
    @Test
    fun theReleasesPageGivesChinaItsFileByTheVersionCode() {
        val tag = "v0.0.1-beta.6.1+601"
        val name = "Mainland-China-ForeverGo-v0.0.1-beta.6.1-cn+135.apk"
        fun page(vararg files: String) = okhttp3.mockwebserver.MockResponse().setBody(files.joinToString("\n") { """<a href="/o/r/releases/download/v0.0.1-beta.6.1%2B601/$it"><span>$it</span></a>""" })
        val latest = "GET /releases/latest" to redirect("https://github.com/o/r/releases/tag/$tag")
        val assets = "GET /releases/expanded_assets/$tag"
        onSite(mapOf(latest, assets to page("ForeverGo-$tag.apk", name, "$name.sha256"))) { site ->
            fun find(code: Int) = AppUpdater.fetchFromReleasesPage("0.0.1-beta.6-cn", code, true, site, site).getOrThrow()
            assertEquals("$site/releases/download/$tag/$name", find(134)?.downloadUrl)
            assertEquals("0.0.1-beta.6.1-cn", find(134)?.version)
            assertNull(find(135))
        }
        onSite(mapOf(latest, assets to page("ForeverGo-$tag.apk"))) { site -> assertNull(AppUpdater.fetchFromReleasesPage("0.0.1-beta.6-cn", 1, true, site, site).getOrThrow()) }
        onSite(mapOf(latest)) { site -> assertTrue("no list is no answer", AppUpdater.fetchFromReleasesPage("0.0.1-beta.6-cn", 1, true, site, site).isFailure) }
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
