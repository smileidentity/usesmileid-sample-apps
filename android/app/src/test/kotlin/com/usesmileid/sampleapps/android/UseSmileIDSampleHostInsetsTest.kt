package com.usesmileid.sampleapps.android

import android.view.View
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.statusBars
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalView
import androidx.core.graphics.Insets
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import com.usesmileid.sampleapps.android.navigation.LocalUseSmileIDSampleChrome
import com.usesmileid.sampleapps.android.navigation.UseSmileIDSampleChromeState
import com.usesmileid.sampleapps.ui.theme.UseSmileIDSampleTheme
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowLooper
import java.util.concurrent.TimeUnit

/** A screen keeps its frame whether or not the app's frame steps aside, and the full-screen run counts itself and gets the whole window. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], qualifiers = "w400dp-h800dp-mdpi")
class UseSmileIDSampleHostInsetsTest {
    @get:Rule
    val activities = UseSmileIDSampleActivities()

    @Test
    @Config(qualifiers = "w800dp-h1280dp-mdpi")
    fun `on a large screen a screen keeps its frame when the app's frame steps aside`() {
        val framed = screenIn(fullscreenFlow = false)
        val asideFrame = screenIn(fullscreenFlow = true)

        assertEquals(framed, asideFrame)
        assertEquals(UseSmileIDSampleLargeScreen.frame.width.value, framed.width)
    }

    @Test
    fun `a full-screen step counts itself while it is drawn`() {
        val chrome = UseSmileIDSampleChromeState()
        var drawn by mutableStateOf(true)
        show {
            CompositionLocalProvider(LocalUseSmileIDSampleChrome provides chrome) {
                if (drawn) UseSmileIDSampleStepInsets(fullScreen = true) { Box(Modifier.fillMaxSize()) }
            }
        }
        assertEquals(1, chrome.fullScreenStepsDrawn)

        drawn = false
        ShadowLooper.idleMainLooper(FRAMES_MS, TimeUnit.MILLISECONDS)

        assertEquals(0, chrome.fullScreenStepsDrawn)
    }

    @Test
    fun `the full-screen run takes the whole window`() {
        var run = Rect.Zero
        show {
            CompositionLocalProvider(LocalUseSmileIDSampleChrome provides UseSmileIDSampleChromeState()) {
                UseSmileIDSampleHostBars { host ->
                    Box(host.fillMaxSize()) {
                        UseSmileIDSampleStepInsets(fullScreen = true) {
                            Box(Modifier.fillMaxSize().onGloballyPositioned { run = it.boundsInRoot() })
                        }
                    }
                }
            }
        }

        assertEquals(Rect(0f, 0f, 400f, 800f), run)
    }

    /** Where a screen step draws in a host whose app frame is aside or not. */
    private fun screenIn(fullscreenFlow: Boolean): Rect {
        var screen = Rect.Zero
        show {
            UseSmileIDSampleHostScaffold(fullscreenFlow = fullscreenFlow) { host ->
                Box(host.fillMaxSize()) {
                    UseSmileIDSampleStepInsets(fullScreen = false) {
                        Box(Modifier.fillMaxSize().onGloballyPositioned { screen = it.boundsInRoot() })
                    }
                }
            }
        }
        return screen
    }

    /** Shows [content] under a status bar and a navigation bar. */
    private fun show(content: @androidx.compose.runtime.Composable () -> Unit) {
        lateinit var view: View
        val activity = activities.build(ComponentActivity::class.java).setup().get()
        activity.setContent {
            view = LocalView.current
            UseSmileIDSampleTheme(darkTheme = false) { content() }
        }
        ShadowLooper.idleMainLooper(FRAMES_MS, TimeUnit.MILLISECONDS)
        ViewCompat.dispatchApplyWindowInsets(
            view,
            WindowInsetsCompat.Builder()
                .setInsets(WindowInsetsCompat.Type.statusBars(), Insets.of(0, STATUS_BAR, 0, 0))
                .setInsets(WindowInsetsCompat.Type.navigationBars(), Insets.of(0, 0, 0, NAV_BAR))
                .build(),
        )
        ShadowLooper.idleMainLooper(FRAMES_MS, TimeUnit.MILLISECONDS)
    }

    private companion object {
        const val STATUS_BAR = 24
        const val NAV_BAR = 48

        /** Long enough for Compose's frame callbacks to run on the paused looper. */
        const val FRAMES_MS = 100L
    }
}
