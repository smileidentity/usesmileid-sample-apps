package com.usesmileid.sampleapps.ui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.compose.ui.graphics.PixelMap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.runner.lifecycle.ActivityLifecycleMonitorRegistry
import androidx.test.runner.lifecycle.Stage
import kotlin.math.roundToInt

/** The node's pixels drawn from its window as they stand, without waiting for a frame a paused test clock never sends. */
internal fun SemanticsNodeInteraction.drawnPixels(): PixelMap {
    val bounds = fetchSemanticsNode().boundsInWindow
    lateinit var node: Bitmap
    InstrumentationRegistry.getInstrumentation().runOnMainSync {
        val activity = ActivityLifecycleMonitorRegistry.getInstance().getActivitiesInStage(Stage.RESUMED).single()
        val decor = activity.window.decorView
        val window = Bitmap.createBitmap(decor.width, decor.height, Bitmap.Config.ARGB_8888)
        decor.draw(Canvas(window))
        node = Bitmap.createBitmap(
            window,
            bounds.left.roundToInt(),
            bounds.top.roundToInt(),
            bounds.width.roundToInt(),
            bounds.height.roundToInt(),
        )
    }
    return node.asImageBitmap().toPixelMap()
}
