package dev.jumpstartproplus.android

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.view.LayoutInflater
import android.view.View
import android.widget.ImageView
import android.widget.TextView
import androidx.annotation.DrawableRes
import androidx.annotation.StringRes

/** Why a visit failed, as far as the user needs to know. */
enum class ErrorKind {
    /** The device has no working internet connection. */
    OFFLINE,

    /** Online, but the server timed out, returned a 5xx or could not be reached. */
    UNAVAILABLE;

    companion object {
        fun from(isOnline: Boolean): ErrorKind = if (isOnline) UNAVAILABLE else OFFLINE
    }
}

/**
 * The native error screen shown instead of the WebView's error page, with a
 * "Try again" button that re-runs the failed visit.
 */
object ErrorScreen {

    @StringRes
    fun titleRes(kind: ErrorKind): Int = when (kind) {
        ErrorKind.OFFLINE -> R.string.error_offline_title
        ErrorKind.UNAVAILABLE -> R.string.error_unavailable_title
    }

    @StringRes
    fun messageRes(kind: ErrorKind): Int = when (kind) {
        ErrorKind.OFFLINE -> R.string.error_offline_message
        ErrorKind.UNAVAILABLE -> R.string.error_unavailable_message
    }

    @DrawableRes
    fun iconRes(kind: ErrorKind): Int = when (kind) {
        ErrorKind.OFFLINE -> R.drawable.ic_error_offline
        ErrorKind.UNAVAILABLE -> R.drawable.ic_error_unavailable
    }

    fun create(inflater: LayoutInflater, onRetry: () -> Unit): View {
        val view = inflater.inflate(R.layout.view_error, null, false)
        val kind = ErrorKind.from(isOnline(view.context))

        view.findViewById<ImageView>(R.id.error_icon).setImageResource(iconRes(kind))
        view.findViewById<TextView>(R.id.error_title).setText(titleRes(kind))
        view.findViewById<TextView>(R.id.error_message).setText(messageRes(kind))
        view.findViewById<View>(R.id.error_retry).setOnClickListener { onRetry() }
        return view
    }

    private fun isOnline(context: Context): Boolean {
        val connectivity = context.getSystemService(ConnectivityManager::class.java) ?: return true
        val capabilities = connectivity.getNetworkCapabilities(connectivity.activeNetwork)
            ?: return false
        return capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
    }
}
