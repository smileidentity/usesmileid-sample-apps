package com.usesmileid.sampleapps.android

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.Scaffold
import androidx.compose.material3.ScaffoldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier

/** The shell's scaffold; [content] gets the modifier that places the step host. */
@Composable
internal fun UseSmileIDSampleHostScaffold(
    fullscreenFlow: Boolean,
    modifier: Modifier = Modifier,
    bottomBar: @Composable () -> Unit = {},
    content: @Composable (host: Modifier) -> Unit,
) {
    // The system bars are padded on the host, not by the scaffold: its padding lags its inset consumption by a frame.
    Scaffold(modifier = modifier, contentWindowInsets = WindowInsets(0), bottomBar = bottomBar) { contentPadding ->
        content(
            Modifier
                .padding(contentPadding)
                .consumeWindowInsets(contentPadding)
                .windowInsetsPadding(if (fullscreenFlow) WindowInsets(0) else ScaffoldDefaults.contentWindowInsets),
        )
    }
}

/** A step's own insets, so a screen still leaving keeps its layout when the full-screen run drops the host's; the run takes none. */
@Composable
internal fun UseSmileIDSampleStepInsets(fullScreen: Boolean, content: @Composable () -> Unit) {
    if (fullScreen) {
        content()
    } else {
        Box(Modifier.windowInsetsPadding(ScaffoldDefaults.contentWindowInsets)) { content() }
    }
}
