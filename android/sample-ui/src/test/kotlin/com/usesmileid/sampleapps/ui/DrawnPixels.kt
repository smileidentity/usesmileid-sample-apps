package com.usesmileid.sampleapps.ui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.compose.ui.graphics.PixelMap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.roundToIntRect
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.runner.lifecycle.ActivityLifecycleMonitorRegistry
import androidx.test.runner.lifecycle.Stage

/** The pixels of a node in the resumed activity's window, drawn as they stand, without waiting for a frame a paused test clock never sends. */
internal fun SemanticsNodeInteraction.drawnPixels(): PixelMap {
    val bounds = fetchSemanticsNode().boundsInWindow.roundToIntRect()
    lateinit var node: Bitmap
    InstrumentationRegistry.getInstrumentation().runOnMainSync {
        val resumed = ActivityLifecycleMonitorRegistry.getInstance().getActivitiesInStage(Stage.RESUMED)
        val decor = checkNotNull(resumed.singleOrNull()) { "drawnPixels needs exactly one resumed activity, found ${resumed.size}" }.window.decorView
        val crop = bounds.intersect(IntRect(0, 0, decor.width, decor.height))
        check(crop.width > 0 && crop.height > 0) { "the node at $bounds lies outside the activity's window" }
        val window = Bitmap.createBitmap(decor.width, decor.height, Bitmap.Config.ARGB_8888)
        decor.draw(Canvas(window))
        node = Bitmap.createBitmap(window, crop.left, crop.top, crop.width, crop.height)
    }
    return node.asImageBitmap().toPixelMap()
}
