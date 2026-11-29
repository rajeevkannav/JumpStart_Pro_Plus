package dev.jumpstartproplus.android

import java.net.URI
import java.net.URISyntaxException
import java.util.Locale

/** Where a link should open. */
enum class LinkDecision {
    /** A page of the web app: visit it in the app's WebView. */
    IN_APP,

    /** Another site, or an app page marked `open_externally`: open it in the browser (Custom Tabs). */
    BROWSER,

    /** A `mailto:`, `tel:`, `sms:` or `geo:` link: hand it to the system. */
    SYSTEM,

    /** Anything else (`javascript:`, `file:`, `intent:`, malformed URLs): ignore it. */
    BLOCKED
}

/**
 * Decides where a link opens.
 *
 * @param appBaseUrl the web app's base URL, e.g. `https://example.test`.
 * @param isOpenExternally whether the path configuration marks an app URL
 *   `open_externally` (Stripe checkout, billing portal, OAuth...).
 */
class LinkPolicy(
    appBaseUrl: String,
    private val isOpenExternally: (location: String) -> Boolean
) {
    private val appOrigin: Origin = requireNotNull(Origin.of(appBaseUrl)) {
        "App URL must be an absolute URL: '$appBaseUrl'"
    }

    fun decide(location: String): LinkDecision {
        val uri = try {
            URI(location.trim())
        } catch (e: URISyntaxException) {
            return LinkDecision.BLOCKED
        }

        val scheme = uri.scheme?.lowercase(Locale.ROOT) ?: return LinkDecision.BLOCKED
        return when (scheme) {
            "http", "https" -> decideWeb(uri, location)
            in SYSTEM_SCHEMES -> LinkDecision.SYSTEM
            else -> LinkDecision.BLOCKED
        }
    }

    private fun decideWeb(uri: URI, location: String): LinkDecision {
        val origin = Origin.of(uri) ?: return LinkDecision.BLOCKED
        return when {
            origin != appOrigin -> LinkDecision.BROWSER
            isOpenExternally(location) -> LinkDecision.BROWSER
            else -> LinkDecision.IN_APP
        }
    }

    private data class Origin(val scheme: String, val host: String, val port: Int) {
        companion object {
            fun of(url: String): Origin? = try {
                of(URI(url.trim()))
            } catch (e: URISyntaxException) {
                null
            }

            fun of(uri: URI): Origin? {
                val scheme = uri.scheme?.lowercase(Locale.ROOT) ?: return null
                val host = uri.host?.lowercase(Locale.ROOT)?.trimEnd('.') ?: return null
                if (host.isEmpty()) return null
                val port = when {
                    uri.port != -1 -> uri.port
                    scheme == "https" -> 443
                    scheme == "http" -> 80
                    else -> -1
                }
                return Origin(scheme, host, port)
            }
        }
    }

    companion object {
        /** Path configuration property that sends an app URL to the browser. */
        const val OPEN_EXTERNALLY = "open_externally"

        val SYSTEM_SCHEMES: Set<String> = setOf("mailto", "tel", "sms", "geo")

        /** Path configuration values are parsed JSON: accept `true` or `"true"`. */
        fun isTruthy(value: Any?): Boolean = when (value) {
            is Boolean -> value
            is String -> value.equals("true", ignoreCase = true)
            else -> false
        }
    }
}
