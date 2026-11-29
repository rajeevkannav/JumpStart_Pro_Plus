package dev.jumpstartproplus.android

import org.junit.Assert.assertEquals
import org.junit.Test

class AppTabTest {

    private val urls = AppUrls("https://app.example.test")

    @Test
    fun hasHomeNotificationsAndAccountTabsInOrder() {
        assertEquals(
            listOf(AppTab.HOME, AppTab.NOTIFICATIONS, AppTab.ACCOUNT),
            AppTab.entries.toList()
        )
    }

    @Test
    fun eachTabStartsAtItsOwnPage() {
        assertEquals("https://app.example.test/", AppTab.HOME.startLocation(urls))
        assertEquals(
            "https://app.example.test/notifications",
            AppTab.NOTIFICATIONS.startLocation(urls)
        )
        assertEquals("https://app.example.test/account", AppTab.ACCOUNT.startLocation(urls))
    }

    @Test
    fun eachTabHasItsOwnNavigator() {
        val names = AppTab.entries.map { it.navigatorName }

        assertEquals(listOf("home", "notifications", "account"), names)
        assertEquals("navigator names must be unique", names.size, names.toSet().size)
    }

    @Test
    fun tabsStartOnTheConfiguredWebApp() {
        val current = AppUrls.current

        AppTab.entries.forEach { tab ->
            assertEquals(current.baseUrl + tab.path, tab.startLocation(current))
        }
    }

    @Test
    fun tabStartLocationsStayInTheApp() {
        val policy = LinkPolicy(urls.baseUrl) { location ->
            BundledPathConfiguration.opensExternally(location)
        }

        AppTab.entries.forEach { tab ->
            assertEquals(tab.name, LinkDecision.IN_APP, policy.decide(tab.startLocation(urls)))
        }
    }

    @Test
    fun errorKindFollowsConnectivity() {
        assertEquals(ErrorKind.OFFLINE, ErrorKind.from(isOnline = false))
        assertEquals(ErrorKind.UNAVAILABLE, ErrorKind.from(isOnline = true))
    }

    @Test
    fun eachErrorKindHasItsOwnCopyAndIcon() {
        val kinds = ErrorKind.entries

        assertEquals(kinds.size, kinds.map { ErrorScreen.titleRes(it) }.toSet().size)
        assertEquals(kinds.size, kinds.map { ErrorScreen.messageRes(it) }.toSet().size)
        assertEquals(kinds.size, kinds.map { ErrorScreen.iconRes(it) }.toSet().size)
    }
}
