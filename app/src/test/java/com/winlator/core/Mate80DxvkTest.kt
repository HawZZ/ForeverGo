package com.winlator.core

import app.gamenative.ui.screen.wow.GpuProfile
import app.gamenative.ui.screen.wow.dxwrapperConfig
import app.gamenative.wow.GraphicsOption
import app.gamenative.wow.GraphicsWrapper
import app.gamenative.wow.planGraphics
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class Mate80DxvkTest {
    @get:Rule val dir = TemporaryFolder()
    private fun dxvk(sync: String?): String {
        val gpu = GpuProfile.forRenderer("Maleoon 920", 35)
        val options = if (sync == null) emptyMap() else mapOf(GraphicsOption.M80_SYNC to sync)
        val plan = planGraphics(dir.root, gpu, null, GraphicsWrapper.AUTO, options, "HUAWEI")
        return DXVKHelper.buildConfig(KeyValueSet(dxwrapperConfig(plan)))
    }

    @Test fun syncSetsBothTheDriverAndDxvkAndDoesNotStick() {
        assertEquals("dxgi.maxFrameLatency = 1; dxgi.syncInterval = 1; dxvk.tearFree = True;", dxvk(null))
        assertEquals("dxgi.maxFrameLatency = 1;", dxvk("off"))
        assertEquals("dxgi.maxFrameLatency = 1; dxgi.syncInterval = 1; dxvk.tearFree = True;", dxvk("on"))
    }
}
