package dev.jumpstartproplus.android

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class LinkPolicyTest {

    private val base = "https://app.example.test"

    private val policy = LinkPolicy(base) { location ->
        BundledPathConfiguration.opensExternally(location)
    }

    // Same host

    @Test
    fun sameHostPagesOpenInTheApp() {
        listOf(
            "$base/",
            "$base/notifications",
            "$base/account",
            "$base/projects/42?tab=activity#top",
            "$base/projects/new",
            "$base/session/new"
        ).forEach { assertEquals(it, LinkDecision.IN_APP, policy.decide(it)) }
    }

    @Test
    fun hostComparisonIgnoresCaseAndExplicitDefaultPort() {
        assertEquals(LinkDecision.IN_APP, policy.decide("https://APP.Example.TEST/account"))
        assertEquals(LinkDecision.IN_APP, policy.decide("https://app.example.test:443/account"))
    }

    // Other hosts

    @Test
    fun otherHostsOpenInTheBrowser() {
        listOf(
            "https://checkout.stripe.com/c/pay/cs_test",
            "https://example.org/",
            "https://www.app.example.test/",
            "https://app.example.test.evil.example/",
            "https://app.example.test:8443/account",
            "http://app.example.test/account"
        ).forEach { assertEquals(it, LinkDecision.BROWSER, policy.decide(it)) }
    }

    @Test
    fun userInfoTricksDoNotCountAsTheAppHost() {
        assertEquals(
            LinkDecision.BROWSER,
            policy.decide("https://app.example.test@evil.example/account")
        )
    }

    // open_externally paths

    @Test
    fun openExternallyPathsOnTheAppHostOpenInTheBrowser() {
        listOf(
            "$base/accounts/7/checkout/new",
            "$base/accounts/7/support_pack/new",
            "$base/accounts/7/billing_portal",
            "$base/auth/github"
        ).forEach { assertEquals(it, LinkDecision.BROWSER, policy.decide(it)) }
    }

    @Test
    fun similarPathsThatAreNotOpenExternallyStayInTheApp() {
        listOf(
            "$base/accounts/new",
            "$base/accounts/7",
            "$base/accounts/7/billing_portal/history",
            "$base/oauth/github"
        ).forEach { assertEquals(it, LinkDecision.IN_APP, policy.decide(it)) }
    }

    @Test
    fun openExternallyRulesAreOnlyCheckedForTheAppHost() {
        var checked = false
        val tracking = LinkPolicy(base) { checked = true; true }

        assertEquals(LinkDecision.BROWSER, tracking.decide("https://example.org/account"))
        assertFalse(checked)

        assertEquals(LinkDecision.BROWSER, tracking.decide("$base/account"))
        assertTrue(checked)
    }

    // Other schemes

    @Test
    fun mailTelSmsAndGeoLinksGoToTheSystem() {
        listOf(
            "mailto:support@example.test",
            "tel:+15555550100",
            "sms:+15555550100",
            "geo:0,0?q=London"
        ).forEach { assertEquals(it, LinkDecision.SYSTEM, policy.decide(it)) }
    }

    @Test
    fun unsafeOrUnknownLinksAreBlocked() {
        listOf(
            "javascript:alert(1)",
            "file:///etc/hosts",
            "intent://scan/#Intent;scheme=zxing;end",
            "data:text/html,hello",
            "/relative/path",
            "https://",
            "https://bad host/",
            ""
        ).forEach { assertEquals(it, LinkDecision.BLOCKED, policy.decide(it)) }
    }

    // Path configuration

    @Test
    fun bundledConfigurationHasTheOpenExternallyRules() {
        val patterns = BundledPathConfiguration.openExternallyPatterns.map { it.pattern }

        assertTrue(patterns.toString(), patterns.contains("^/accounts/[^/]+/checkout/new$"))
        assertTrue(patterns.toString(), patterns.contains("^/accounts/[^/]+/billing_portal$"))
        assertTrue(patterns.toString(), patterns.contains("^/accounts/[^/]+/support_pack/new$"))
    }

    @Test
    fun pathConfigurationValuesAreReadAsBooleans() {
        assertTrue(LinkPolicy.isTruthy(true))
        assertTrue(LinkPolicy.isTruthy("true"))
        assertFalse(LinkPolicy.isTruthy(false))
        assertFalse(LinkPolicy.isTruthy("false"))
        assertFalse(LinkPolicy.isTruthy(null))
        assertFalse(LinkPolicy.isTruthy(1))
    }

    @Test
    fun rejectsAnInvalidAppUrl() {
        assertThrows(IllegalArgumentException::class.java) { LinkPolicy("not a url") { false } }
        assertThrows(IllegalArgumentException::class.java) { LinkPolicy("/relative") { false } }
    }
}
