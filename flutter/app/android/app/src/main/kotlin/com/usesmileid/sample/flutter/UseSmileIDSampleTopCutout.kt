package com.usesmileid.sample.flutter

import android.os.Build
import android.view.WindowInsets

/** Whether the status bar shows over a camera cutout along the top edge; null before the window's first layout gives it insets. */
internal fun hasTopCutout(insets: WindowInsets?): Boolean? {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) return false
    if (insets == null) return null
    return (insets.displayCutout?.safeInsetTop ?: 0) > 0 && statusBarShown(insets)
}

private fun statusBarShown(insets: WindowInsets): Boolean =
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
        insets.isVisible(WindowInsets.Type.statusBars())
    } else {
        @Suppress("DEPRECATION")
        insets.systemWindowInsetTop > 0
    }
