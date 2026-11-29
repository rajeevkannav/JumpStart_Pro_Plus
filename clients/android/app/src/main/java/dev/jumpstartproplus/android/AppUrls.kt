package dev.jumpstartproplus.android

/**
 * URLs the app shell needs, built from one base URL (`BuildConfig.APP_URL`).
 *
 * Pure Kotlin so it can be unit tested on the JVM.
 */
class AppUrls(baseUrl: String) {

    /** The base URL without trailing slashes, e.g. `https://example.test`. */
    val baseUrl: String = normalize(baseUrl)

    /** Where the navigator starts: the web app's root page. */
    val startLocation: String = "${this.baseUrl}/"

    /** The server-side Hotwire Native path configuration for Android. */
    val pathConfigurationUrl: String = "${this.baseUrl}$PATH_CONFIGURATION_PATH"

    /** An absolute URL on the web app for an absolute [path] such as `/account`. */
    fun urlFor(path: String): String {
        require(path.startsWith("/")) { "Path must start with '/': '$path'" }
        return "$baseUrl$path"
    }

    companion object {
        const val PATH_CONFIGURATION_PATH = "/configurations/android_v1.json"

        /** Bundled copy of the path configuration, relative to `assets/`. */
        const val BUNDLED_PATH_CONFIGURATION = "json/configuration.json"

        /** URLs for the web app this build points at. */
        val current: AppUrls by lazy { AppUrls(BuildConfig.APP_URL) }

        private fun normalize(url: String): String {
            val trimmed = url.trim().trimEnd('/')
            require(trimmed.startsWith("https://") && trimmed.length > "https://".length) {
                "App URL must be an absolute https:// URL (cleartext traffic is disabled): '$url'"
            }
            require(!trimmed.substringAfter("https://").contains('/')) {
                "App URL must not contain a path: '$url'"
            }
            return trimmed
        }
    }
}
