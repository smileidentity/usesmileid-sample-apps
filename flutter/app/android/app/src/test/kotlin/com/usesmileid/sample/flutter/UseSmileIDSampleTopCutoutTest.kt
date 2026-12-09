package com.usesmileid.sample.flutter

import android.graphics.Insets
import android.graphics.Rect
import android.view.DisplayCutout
import android.view.WindowInsets
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** The top-cutout reader across the Android versions whose insets differ. */
@RunWith(RobolectricTestRunner::class)
class UseSmileIDSampleTopCutoutTest {
    private val top = 80

    private fun cutout(height: Int) = DisplayCutout(Insets.of(0, height, 0, 0), null, Rect(400, 0, 680, height), null, null)

    @Test
    @Config(sdk = [27])
    fun beforeCutoutsExistItIsNever() {
        assertEquals(false, hasTopCutout(null))
    }

    @Test
    @Config(sdk = [34])
    fun beforeTheFirstLayoutItIsUnknown() {
        assertNull(hasTopCutout(null))
    }

    @Test
    @Config(sdk = [34])
    fun aCutoutUnderAShownStatusBarCounts() {
        val insets = WindowInsets.Builder()
            .setDisplayCutout(cutout(top))
            .setInsets(WindowInsets.Type.statusBars(), Insets.of(0, top, 0, 0))
            .setVisible(WindowInsets.Type.statusBars(), true)
            .build()
        assertEquals(true, hasTopCutout(insets))
    }

    @Test
    @Config(sdk = [34])
    fun aHiddenStatusBarDoesNotCount() {
        val insets = WindowInsets.Builder()
            .setDisplayCutout(cutout(top))
            .setInsetsIgnoringVisibility(WindowInsets.Type.statusBars(), Insets.of(0, top, 0, 0))
            .setVisible(WindowInsets.Type.statusBars(), false)
            .build()
        assertEquals(false, hasTopCutout(insets))
    }

    @Test
    @Config(sdk = [34])
    fun noCutoutDoesNotCount() {
        val insets = WindowInsets.Builder()
            .setInsets(WindowInsets.Type.statusBars(), Insets.of(0, top, 0, 0))
            .setVisible(WindowInsets.Type.statusBars(), true)
            .build()
        assertEquals(false, hasTopCutout(insets))
    }

    @Test
    @Config(sdk = [29])
    @Suppress("DEPRECATION")
    fun beforeRTheStatusBarIsItsInset() {
        val shown = WindowInsets.Builder().setDisplayCutout(cutout(top)).setSystemWindowInsets(Insets.of(0, top, 0, 0)).build()
        val hidden = WindowInsets.Builder().setDisplayCutout(cutout(top)).setSystemWindowInsets(Insets.NONE).build()
        assertEquals(true, hasTopCutout(shown))
        assertEquals(false, hasTopCutout(hidden))
    }
}
