package dev.jumpstartproplus.android

import android.os.Bundle
import androidx.annotation.DrawableRes
import androidx.annotation.IdRes
import androidx.annotation.StringRes
import com.google.android.material.bottomnavigation.BottomNavigationView
import dev.hotwire.navigation.activities.HotwireActivity
import dev.hotwire.navigation.navigator.NavigatorConfiguration
import dev.hotwire.navigation.tabs.HotwireBottomNavigationController
import dev.hotwire.navigation.tabs.HotwireBottomTab

/**
 * Bottom tabs (Home, Notifications, Account), each with its own navigator so
 * switching tabs keeps every tab's back stack.
 */
class MainActivity : HotwireActivity() {

    private val tabs: List<HotwireBottomTab> by lazy {
        AppTab.entries.map { tab ->
            HotwireBottomTab(
                title = getString(tab.titleRes),
                iconResId = tab.iconRes,
                configuration = NavigatorConfiguration(
                    name = tab.navigatorName,
                    startLocation = tab.startLocation(AppUrls.current),
                    navigatorHostId = tab.navigatorHostId
                )
            )
        }
    }

    private lateinit var bottomNavigationController: HotwireBottomNavigationController

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)

        val bottomNavigationView = findViewById<BottomNavigationView>(R.id.bottom_nav)
        bottomNavigationController = HotwireBottomNavigationController(this, bottomNavigationView)
        bottomNavigationController.load(tabs)
    }

    override fun navigatorConfigurations(): List<NavigatorConfiguration> =
        tabs.map { it.configuration }

    private val AppTab.titleRes: Int
        @StringRes get() = when (this) {
            AppTab.HOME -> R.string.tab_home
            AppTab.NOTIFICATIONS -> R.string.tab_notifications
            AppTab.ACCOUNT -> R.string.tab_account
        }

    private val AppTab.iconRes: Int
        @DrawableRes get() = when (this) {
            AppTab.HOME -> R.drawable.ic_tab_home
            AppTab.NOTIFICATIONS -> R.drawable.ic_tab_notifications
            AppTab.ACCOUNT -> R.drawable.ic_tab_account
        }

    private val AppTab.navigatorHostId: Int
        @IdRes get() = when (this) {
            AppTab.HOME -> R.id.home_nav_host
            AppTab.NOTIFICATIONS -> R.id.notifications_nav_host
            AppTab.ACCOUNT -> R.id.account_nav_host
        }
}
