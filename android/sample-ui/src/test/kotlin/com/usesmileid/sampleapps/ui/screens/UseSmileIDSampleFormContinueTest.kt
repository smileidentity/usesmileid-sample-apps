package com.usesmileid.sampleapps.ui.screens

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.isFocused
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.requestFocus
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import com.usesmileid.sampleapps.ui.CatalogueFixtures
import com.usesmileid.sampleapps.ui.UseSmileIDSampleTestIds
import com.usesmileid.sampleapps.ui.components.avatarColorForProfile
import com.usesmileid.sampleapps.ui.state.UseSmileIDSampleCatalogue
import com.usesmileid.sampleapps.ui.state.UseSmileIDSampleCatalogueFamily
import com.usesmileid.sampleapps.ui.state.UseSmileIDSampleIdDetails
import com.usesmileid.sampleapps.ui.state.UseSmileIDSampleProfile
import com.usesmileid.sampleapps.ui.state.UseSmileIDSampleUserDetails
import com.usesmileid.sampleapps.ui.theme.UseSmileIDSampleTheme
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** A form's Continue hands over cleanly: no field keeps the keyboard, and the form doesn't redraw on its way out. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], qualifiers = "w411dp-h891dp-xhdpi")
class UseSmileIDSampleFormContinueTest {
    @get:Rule val compose = createComposeRule()

    @Test
    fun the_form_keeps_its_profile_while_it_is_not_on_top() {
        var profile by mutableStateOf(PROFILE)
        var onTop by mutableStateOf(true)
        show { UserDetails(profile = profile, onTop = onTop) }
        compose.onAllNodesWithTag(UseSmileIDSampleTestIds.REMEMBER_DETAILS_SWITCH, useUnmergedTree = true).assertCountEquals(1)

        onTop = false
        profile = PROFILE.copy(defaults = EDITED)
        compose.waitForIdle()
        compose.onAllNodesWithTag(UseSmileIDSampleTestIds.REMEMBER_DETAILS_SWITCH, useUnmergedTree = true).assertCountEquals(1)

        onTop = true
        compose.waitForIdle()
        compose.onAllNodesWithTag(UseSmileIDSampleTestIds.REMEMBER_DETAILS_SWITCH, useUnmergedTree = true).assertCountEquals(0)
    }

    @Test
    fun the_save_row_follows_the_profile_on_top() {
        var profile by mutableStateOf(PROFILE)
        show { UserDetails(profile = profile) }

        profile = PROFILE.copy(defaults = EDITED)
        compose.waitForIdle()

        compose.onAllNodesWithTag(UseSmileIDSampleTestIds.REMEMBER_DETAILS_SWITCH, useUnmergedTree = true).assertCountEquals(0)
    }

    @Test
    fun the_details_form_lets_go_of_the_keyboard_on_continue() = assertContinueClearsFocus(
        field = UseSmileIDSampleTestIds.userDetailsField("email"),
        action = UseSmileIDSampleTestIds.USER_DETAILS_CONTINUE,
    ) { UserDetails(profile = PROFILE) }

    @Test
    fun the_id_form_lets_go_of_the_keyboard_on_continue() = assertContinueClearsFocus(
        field = UseSmileIDSampleTestIds.ID_NUMBER_INPUT,
        action = UseSmileIDSampleTestIds.KYC_CONTINUE,
    ) {
        KycIdFormScreen(
            productLabel = "Enhanced KYC",
            family = UseSmileIDSampleCatalogueFamily.Kyc,
            details = SELECTED,
            countryList = UseSmileIDSampleCatalogue.Ready(CatalogueFixtures.idTypes("KE")),
            onCountryClick = {},
            onIdTypeClick = {},
            onDocumentClick = {},
            onCaptureAsClick = {},
            onIdNumberChange = {},
            onBack = {},
            onContinue = {},
            onTokenClick = {},
        )
    }

    @Test
    fun the_user_id_form_lets_go_of_the_keyboard_on_continue() = assertContinueClearsFocus(
        field = UseSmileIDSampleTestIds.AUTH_USER_ID_INPUT,
        action = UseSmileIDSampleTestIds.AUTH_USER_ID_CONTINUE,
    ) {
        AuthUserIdScreen(userId = "user-1", previousUsers = emptyList(), onUserIdChange = {}, onRegister = {}, onBack = {}, onContinue = {})
    }

    /** Focuses the text field inside [field], taps [action], and checks no field keeps focus. */
    private fun assertContinueClearsFocus(field: String, action: String, content: @Composable () -> Unit) {
        show(content)
        compose.onNode(hasSetTextAction() and (hasTestTag(field) or hasAnyAncestor(hasTestTag(field))), useUnmergedTree = true).requestFocus()
        compose.onAllNodes(isFocused(), useUnmergedTree = true).assertCountEquals(1)

        compose.onNodeWithTag(action, useUnmergedTree = true).performClick()

        compose.onAllNodes(isFocused() and hasSetTextAction(), useUnmergedTree = true).assertCountEquals(0)
    }

    private fun show(content: @Composable () -> Unit) {
        compose.setContent { UseSmileIDSampleTheme { content() } }
    }

    @Composable
    private fun UserDetails(profile: UseSmileIDSampleProfile, onTop: Boolean = true) = UserDetailsScreen(
        productLabel = "SmartSelfie Enrollment",
        details = EDITED,
        profile = profile,
        profileColor = avatarColorForProfile(0),
        saveToProfile = true,
        onFieldChange = { _, _ -> },
        onSaveToProfileChange = {},
        onProfileClick = {},
        onBack = {},
        onContinue = {},
        onTop = onTop,
    )

    private companion object {
        val SAVED = UseSmileIDSampleUserDetails(firstName = "Kwame", lastName = "Asante")
        val EDITED = SAVED.copy(email = "kwame@example.com")
        val PROFILE = UseSmileIDSampleProfile(id = "uptech", organisation = "UpTech Finance", defaults = SAVED)
        val SELECTED = UseSmileIDSampleIdDetails(
            country = CatalogueFixtures.kenya,
            idType = CatalogueFixtures.idTypes("KE").first { it.type == "NATIONAL_ID" },
            idNumber = "12345678",
        )
    }
}
