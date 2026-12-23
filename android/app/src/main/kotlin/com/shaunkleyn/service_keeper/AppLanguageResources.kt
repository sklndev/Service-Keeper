package com.shaunkleyn.service_keeper

import android.content.Context
import android.content.res.Configuration
import android.content.res.Resources
import androidx.annotation.StringRes
import java.util.Locale

internal const val APP_LANGUAGE_KEY = "flutter.app_language"

/** Resolve notifications from the same persisted setting as the Flutter UI. */
internal fun Context.appLanguageResources(): Resources {
    val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
    val locale = when (prefs.getString(APP_LANGUAGE_KEY, null)) {
        "en" -> Locale.ENGLISH
        "zh" -> Locale.SIMPLIFIED_CHINESE
        else -> return resources
    }
    val configuration = Configuration(resources.configuration)
    configuration.setLocale(locale)
    return createConfigurationContext(configuration).resources
}

internal fun Context.appString(@StringRes id: Int, vararg arguments: Any): String {
    val localizedResources = appLanguageResources()
    return if (arguments.isEmpty()) {
        localizedResources.getString(id)
    } else {
        localizedResources.getString(id, *arguments)
    }
}
