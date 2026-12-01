package com.usesmileid.sampleapps.android

import android.view.View
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.dp
import androidx.core.graphics.Insets
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import com.usesmileid.sampleapps.ui.theme.UseSmileIDSampleTheme
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowLooper

/** A form leaving for the full-screen SDK run keeps its layout while it is still on screen, and the run gets the whole window. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], qualifiers = "w400dp-h800dp-mdpi")
class UseSmileIDSampleHostInsetsTest {
    @get:Rule
    val activities = UseSmileIDSampleActivities()

    @Test
    fun `the leaving form does not move when the full-screen run starts`() {
        var fullscreen by mutableStateOf(false)
        val bars = mutableListOf<Rect>()
        val actions = mutableListOf<Rect>()
        show {
            UseSmileIDSampleHostScaffold(fullscreenFlow = fullscreen) { host ->
                Box(host.fillMaxSize()) {
                    UseSmileIDSampleStepInsets(fullScreen = false) {
                        Column(Modifier.fillMaxSize()) {
                            Box(Modifier.windowInsetsPadding(WindowInsets.statusBars).height(56.dp).fillMaxWidth().onGloballyPositioned { record(bars, it.boundsInRoot()) })
                            Spacer(Modifier.weight(1f))
                            Box(Modifier.height(48.dp).fillMaxWidth().onGloballyPositioned { record(actions, it.boundsInRoot()) })
                        }
                    }
                }
            }
        }
        listOf(bars, actions).forEach { it.retainAll(listOf(it.last())) }

        fullscreen = true
        ShadowLooper.idleMainLooper()

        assertEquals("the top bar moved", listOf(Rect(0f, STATUS_BAR.toFloat(), 400f, STATUS_BAR + 56f)), bars)
        assertEquals("the action moved", listOf(Rect(0f, 800f - NAV_BAR - 48f, 400f, 800f - NAV_BAR.toFloat())), actions)
    }

    @Test
    fun `the full-screen run takes the whole window`() {
        var run = Rect.Zero
        show {
            UseSmileIDSampleHostScaffold(fullscreenFlow = true) { host ->
                Box(host.fillMaxSize()) {
                    UseSmileIDSampleStepInsets(fullScreen = true) {
                        Box(Modifier.fillMaxSize().onGloballyPositioned { run = it.boundsInRoot() })
                    }
                }
            }
        }

        assertEquals(Rect(0f, 0f, 400f, 800f), run)
    }

    /** Keeps each distinct position [bounds] reaches, in order. */
    private fun record(into: MutableList<Rect>, bounds: Rect) {
        if (into.lastOrNull() != bounds) into += bounds
    }

    /** Shows [content] under a status bar and a navigation bar. */
    private fun show(content: @androidx.compose.runtime.Composable () -> Unit) {
        lateinit var view: View
        val activity = activities.build(ComponentActivity::class.java).setup().get()
        activity.setContent {
            view = LocalView.current
            UseSmileIDSampleTheme(darkTheme = false) { content() }
        }
        ShadowLooper.idleMainLooper()
        ViewCompat.dispatchApplyWindowInsets(
            view,
            WindowInsetsCompat.Builder()
                .setInsets(WindowInsetsCompat.Type.statusBars(), Insets.of(0, STATUS_BAR, 0, 0))
                .setInsets(WindowInsetsCompat.Type.navigationBars(), Insets.of(0, 0, 0, NAV_BAR))
                .build(),
        )
        ShadowLooper.idleMainLooper()
    }

    private companion object {
        const val STATUS_BAR = 24
        const val NAV_BAR = 48
    }
}
