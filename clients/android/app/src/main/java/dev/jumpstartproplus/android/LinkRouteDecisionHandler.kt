package dev.jumpstartproplus.android

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.util.Log
import androidx.browser.customtabs.CustomTabsIntent
import dev.hotwire.core.config.Hotwire
import dev.hotwire.navigation.activities.HotwireActivity
import dev.hotwire.navigation.navigator.NavigatorConfiguration
import dev.hotwire.navigation.routing.Router

/**
 * Routes every link through [LinkPolicy]: app pages stay in the WebView, other
 * hosts and `open_externally` paths open in Custom Tabs, and `mailto:`/`tel:`
 * links go to the system.
 */
class LinkRouteDecisionHandler(
    private val policy: LinkPolicy = LinkPolicy(
        appBaseUrl = AppUrls.current.baseUrl,
        isOpenExternally = { location -> pathConfigurationOpensExternally(location) }
    )
) : Router.RouteDecisionHandler {

    override val name = "jumpstart-links"

    override fun matches(location: String, configuration: NavigatorConfiguration): Boolean = true

    override fun handle(
        location: String,
        configuration: NavigatorConfiguration,
        activity: HotwireActivity
    ): Router.Decision = when (policy.decide(location)) {
        LinkDecision.IN_APP -> Router.Decision.NAVIGATE
        LinkDecision.BROWSER -> {
            openInBrowser(activity, location)
            Router.Decision.CANCEL
        }
        LinkDecision.SYSTEM -> {
            openWithSystem(activity, location)
            Router.Decision.CANCEL
        }
        LinkDecision.BLOCKED -> Router.Decision.CANCEL
    }

    private fun openInBrowser(context: Context, location: String) {
        val uri = Uri.parse(location)
        try {
            CustomTabsIntent.Builder()
                .setShowTitle(true)
                .build()
                .launchUrl(context, uri)
        } catch (e: ActivityNotFoundException) {
            openWithSystem(context, location)
        }
    }

    private fun openWithSystem(context: Context, location: String) {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(location))
            .addCategory(Intent.CATEGORY_BROWSABLE)
        try {
            context.startActivity(intent)
        } catch (e: ActivityNotFoundException) {
            Log.w(TAG, "No app can open $location", e)
        }
    }

    companion object {
        private const val TAG = "JumpStartLinks"

        /** Uses the live path configuration (bundled copy until the server's loads). */
        fun pathConfigurationOpensExternally(location: String): Boolean =
            LinkPolicy.isTruthy(
                Hotwire.config.pathConfiguration.properties(location)[LinkPolicy.OPEN_EXTERNALLY]
            )
    }
}
