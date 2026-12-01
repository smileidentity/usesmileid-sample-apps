package com.usesmileid.sampleapps.android

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.Scaffold
import androidx.compose.material3.ScaffoldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import com.usesmileid.sampleapps.android.navigation.LocalUseSmileIDSampleChrome
import androidx.compose.ui.Modifier

/** The shell's frame and scaffold; [content] gets the modifier that places the step host. */
@Composable
internal fun UseSmileIDSampleHostScaffold(
    fullscreenFlow: Boolean,
    modifier: Modifier = Modifier,
    bottomBar: @Composable () -> Unit = {},
    content: @Composable (host: Modifier) -> Unit,
) {
    // The full-screen SDK run draws in the SDK's own large-screen frame, so the app's frame steps aside for it.
    UseSmileIDSampleLargeScreenFrame(framed = !fullscreenFlow, modifier = Modifier.fillMaxSize()) {
        UseSmileIDSampleHostBars(modifier, bottomBar, content)
    }
}

/** The shell's scaffold, which leaves the system bars to each step so nothing a leaving step draws changes with the step on top. */
@Composable
internal fun UseSmileIDSampleHostBars(
    modifier: Modifier = Modifier,
    bottomBar: @Composable () -> Unit = {},
    content: @Composable (host: Modifier) -> Unit,
) {
    Scaffold(modifier = modifier, contentWindowInsets = WindowInsets(0), bottomBar = bottomBar) { contentPadding ->
        content(Modifier.padding(contentPadding).consumeWindowInsets(contentPadding))
    }
}

/** A step's own frame and system bars, so they hold while it leaves; the full-screen run, counted while drawn, and a sheet's panel take none. */
@Composable
internal fun UseSmileIDSampleStepInsets(fullScreen: Boolean, sheet: Boolean = false, content: @Composable () -> Unit) {
    when {
        fullScreen -> {
            val chrome = LocalUseSmileIDSampleChrome.current
            DisposableEffect(chrome) {
                chrome.fullScreenStepsDrawn++
                onDispose { chrome.fullScreenStepsDrawn-- }
            }
            content()
        }
        sheet -> content()
        else -> UseSmileIDSampleLargeScreenFrame(framed = true) { UseSmileIDSampleStepBars(content) }
    }
}

/** A step's system bars. */
@Composable
internal fun UseSmileIDSampleStepBars(content: @Composable () -> Unit) {
    Box(Modifier.windowInsetsPadding(ScaffoldDefaults.contentWindowInsets)) { content() }
}
