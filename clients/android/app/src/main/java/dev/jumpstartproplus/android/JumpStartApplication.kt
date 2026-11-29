package dev.jumpstartproplus.android

import android.app.Application
import dev.hotwire.core.config.Hotwire
import dev.hotwire.core.turbo.config.PathConfiguration
import dev.hotwire.navigation.config.defaultFragmentDestination
import dev.hotwire.navigation.config.registerFragmentDestinations
import dev.hotwire.navigation.config.registerRouteDecisionHandlers

class JumpStartApplication : Application() {

    override fun onCreate() {
        super.onCreate()
        configureHotwire()
    }

    private fun configureHotwire() {
        // Bundled rules apply immediately; the server's copy replaces them once loaded.
        Hotwire.loadPathConfiguration(
            context = this,
            location = PathConfiguration.Location(
                assetFilePath = AppUrls.BUNDLED_PATH_CONFIGURATION,
                remoteFileUrl = AppUrls.current.pathConfigurationUrl
            )
        )

        // Our web screens show a native error screen with "Try again".
        Hotwire.registerFragmentDestinations(
            WebFragment::class,
            WebBottomSheetFragment::class
        )
        Hotwire.defaultFragmentDestination = WebFragment::class

        // App pages stay in the WebView; other hosts and `open_externally`
        // paths open in Custom Tabs; mailto:/tel: links go to the system.
        Hotwire.registerRouteDecisionHandlers(LinkRouteDecisionHandler())

        Hotwire.config.debugLoggingEnabled = BuildConfig.DEBUG
        Hotwire.config.webViewDebuggingEnabled = BuildConfig.DEBUG

        // Hotwire appends "Hotwire Native Android; Turbo Native Android;" so the
        // Rails app's `hotwire_native_app?` recognises the app.
        Hotwire.config.applicationUserAgentPrefix = "JumpStart Android;"
    }
}
