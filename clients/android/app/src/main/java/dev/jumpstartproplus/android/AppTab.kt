package dev.jumpstartproplus.android

/**
 * The bottom navigation tabs. Each tab has its own Hotwire navigator (and so
 * its own back stack) that starts at [path] on the web app.
 *
 * Pure Kotlin so the destinations can be unit tested; the activity maps each
 * tab to its title, icon and navigator host view.
 */
enum class AppTab(val navigatorName: String, val path: String) {
    HOME(navigatorName = "home", path = "/"),
    NOTIFICATIONS(navigatorName = "notifications", path = "/notifications"),
    ACCOUNT(navigatorName = "account", path = "/account");

    /** The absolute URL the tab's navigator opens first. */
    fun startLocation(urls: AppUrls): String = urls.urlFor(path)
}
