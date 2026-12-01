package com.danialsaad.meridian

import android.content.ComponentName
import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // true  -> pink cat-clock launcher icon
                    // false -> normal launcher icon
                    "setPinkIcon" -> {
                        val pink = call.argument<Boolean>("pink") == true
                        try {
                            setLauncherIcon(pink)
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("ICON_FAILED", e.message, null)
                        }
                    }
                    "isPinkIcon" -> result.success(isEnabled(ALIAS_PINK))
                    else -> result.notImplemented()
                }
            }
    }

    private fun alias(name: String) = ComponentName(packageName, name)

    private fun isEnabled(name: String): Boolean {
        val state = packageManager.getComponentEnabledSetting(alias(name))
        // STATE_DEFAULT means "whatever the manifest says": IconDefault is
        // enabled there, IconPink is not.
        return when (state) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
            PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> name == ALIAS_DEFAULT
            else -> false
        }
    }

    private fun setLauncherIcon(pink: Boolean) {
        // Already in the wanted state: do nothing, so the launcher isn't
        // asked to redraw (and never hides the icon) for no reason.
        if (isEnabled(ALIAS_PINK) == pink && isEnabled(ALIAS_DEFAULT) != pink) return
        val toEnable = if (pink) ALIAS_PINK else ALIAS_DEFAULT
        val toDisable = if (pink) ALIAS_DEFAULT else ALIAS_PINK
        // Enable the new one first so there is never a moment with no icon.
        packageManager.setComponentEnabledSetting(
            alias(toEnable),
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
            PackageManager.DONT_KILL_APP
        )
        packageManager.setComponentEnabledSetting(
            alias(toDisable),
            PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
            PackageManager.DONT_KILL_APP
        )
    }

    companion object {
        private const val CHANNEL = "com.danialsaad.meridian/app_icon"
        private const val ALIAS_DEFAULT = "com.danialsaad.meridian.IconDefault"
        private const val ALIAS_PINK = "com.danialsaad.meridian.IconPink"
    }
}
