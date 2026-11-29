package dev.jumpstartproplus.android

import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class AppUrlsTest {

    private val railwayUrl = "https://jumpstartproplus-production.up.railway.app"

    @Test
    fun defaultAppUrlIsTheLiveRailwayApp() {
        assertEquals(railwayUrl, BuildConfig.DEFAULT_APP_URL)
    }

    @Test
    fun buildsStartLocationAndPathConfigurationFromDefaultUrl() {
        val urls = AppUrls(BuildConfig.DEFAULT_APP_URL)

        assertEquals(railwayUrl, urls.baseUrl)
        assertEquals("$railwayUrl/", urls.startLocation)
        assertEquals("$railwayUrl/configurations/android_v1.json", urls.pathConfigurationUrl)
    }

    @Test
    fun currentUsesTheBuildConfigAppUrl() {
        val current = AppUrls.current

        assertEquals(BuildConfig.APP_URL.trimEnd('/'), current.baseUrl)
        assertTrue(current.startLocation.startsWith("https://"))
        assertTrue(current.pathConfigurationUrl.endsWith("/configurations/android_v1.json"))
    }

    @Test
    fun buildsUrlsFromACustomAppUrl() {
        val urls = AppUrls("https://staging.example.test")

        assertEquals("https://staging.example.test/", urls.startLocation)
        assertEquals(
            "https://staging.example.test/configurations/android_v1.json",
            urls.pathConfigurationUrl
        )
    }

    @Test
    fun customAppUrlWithPortIsKept() {
        val urls = AppUrls("https://localhost.example.test:8443")

        assertEquals("https://localhost.example.test:8443/", urls.startLocation)
    }

    @Test
    fun trailingSlashesAndWhitespaceAreIgnored() {
        val urls = AppUrls("  https://staging.example.test//  ")

        assertEquals("https://staging.example.test", urls.baseUrl)
        assertEquals("https://staging.example.test/", urls.startLocation)
    }

    @Test
    fun buildsUrlsForAppPaths() {
        val urls = AppUrls("https://staging.example.test/")

        assertEquals("https://staging.example.test/account", urls.urlFor("/account"))
        assertEquals("https://staging.example.test/", urls.urlFor("/"))
        assertThrows(IllegalArgumentException::class.java) { urls.urlFor("account") }
    }

    @Test
    fun rejectsCleartextUrls() {
        assertThrows(IllegalArgumentException::class.java) {
            AppUrls("http://staging.example.test")
        }
    }

    @Test
    fun rejectsBlankOrRelativeUrls() {
        assertThrows(IllegalArgumentException::class.java) { AppUrls("") }
        assertThrows(IllegalArgumentException::class.java) { AppUrls("https://") }
        assertThrows(IllegalArgumentException::class.java) { AppUrls("/configurations") }
    }

    @Test
    fun rejectsUrlsWithAPath() {
        assertThrows(IllegalArgumentException::class.java) {
            AppUrls("https://staging.example.test/app")
        }
    }
}
