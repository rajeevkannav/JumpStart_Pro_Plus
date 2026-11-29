package dev.jumpstartproplus.android

import android.view.View
import dev.hotwire.core.turbo.errors.VisitError
import dev.hotwire.navigation.destinations.HotwireDestinationDeepLink
import dev.hotwire.navigation.fragments.HotwireWebBottomSheetFragment
import dev.hotwire.navigation.fragments.HotwireWebFragment

/** Default web screen, with the native error screen for failed visits. */
@HotwireDestinationDeepLink(uri = "hotwire://fragment/web")
open class WebFragment : HotwireWebFragment() {

    override fun createErrorView(error: VisitError): View =
        ErrorScreen.create(layoutInflater) { refresh(true) }
}

/** Modal sheet (forms such as `/new`, `/edit`, sign-in), with the native error screen. */
@HotwireDestinationDeepLink(uri = "hotwire://fragment/web/modal/sheet")
open class WebBottomSheetFragment : HotwireWebBottomSheetFragment() {

    override fun createErrorView(error: VisitError): View =
        ErrorScreen.create(layoutInflater) { refresh(true) }
}
