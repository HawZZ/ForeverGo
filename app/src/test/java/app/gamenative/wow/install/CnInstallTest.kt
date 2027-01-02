package app.gamenative.wow.install

import app.gamenative.ui.screen.wow.WowClientDownloader
import app.gamenative.wow.product.WowProduct
import app.gamenative.wow.tact.TactFixtures
import app.gamenative.wow.tact.TactFixtures.FileSpec
import java.io.File
import java.io.IOException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class CnInstallTest {
    private val request = InstallRequest(File("."), WowProduct.FOREVER, "zhCN", region = "cn")
    private val global = FileSpec(request.product.armExe, byteArrayOf(1), setOf("Windows", "arm64", "US"))
    private val china = global.copy(content = byteArrayOf(2), tags = setOf("Windows", "arm64", "CN"))

    @Test
    fun sameNameDoesNotMeanSameClient() {
        val x64 = china.copy(name = "Wow.exe", tags = setOf("Windows", "x86_64", "CN"))
        val manifest = TactFixtures.installManifest(listOf(global, china, x64))
        val expected = request.selectFiles(TactFixtures.installManifest(listOf(china))).single()
        assertEquals(expected.ckey, request.selectFiles(manifest).single().ckey)
        assertEquals(global.name, request.copy(region = "us").selectFiles(manifest).single().name)
    }

    @Test(expected = IOException::class)
    fun missingCnTagCannotFallBackToUs() {
        request.selectFiles(TactFixtures.installManifest(listOf(global)))
    }

    @Test
    fun missingCnRowCannotFallBackToUs() {
        assertNull(WowClientDownloader.regionRow(listOf(mapOf("Region" to "us")), "Region", "cn"))
    }

    @Test
    fun regionSwitchPreservesPlatformAndLanguage() {
        val us = "Windows arm64 US? acct-USA? geoip-US? zhCN"
        val cn = "Windows arm64 CN? acct-CHN? geoip-CN? zhCN"
        assertEquals(cn, GameInstaller.regionTags(us, "cn"))
        assertEquals(us, GameInstaller.regionTags(cn, "us"))
    }
}
