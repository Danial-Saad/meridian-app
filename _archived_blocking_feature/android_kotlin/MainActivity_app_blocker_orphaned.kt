package com.meridian.app
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.provider.Settings
import androidx.annotation.NonNull
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

class MainActivity: FlutterActivity() {
    private val CHANNEL = "meridian/app_blocker"

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "checkPermission" -> {
                    val enabled = isAccessibilityServiceEnabled(context, MeridianAccessibilityService::class.java)
                    result.success(enabled)
                }
                "openSettings" -> {
                    openAccessibilitySettings()
                    result.success(true)
                }
                "syncSession" -> {
                    // استقبال التطبيقات المحظورة والوقت من Flutter وحفظها في نظام الأندرويد مباشرة
                    val packages = call.argument<List<String>>("packages") ?: emptyList()
                    val endTime = call.argument<Long>("endTime") ?: 0L
                    
                    val prefs = context.getSharedPreferences("meridian_blocking", Context.MODE_PRIVATE)
                    prefs.edit()
                        .putStringSet("blocked_packages", packages.toSet())
                        .putLong("end_time", endTime)
                        .apply()
                    result.success(true)
                }
                "cancelSession" -> {
                    // إنهاء الحظر
                    val prefs = context.getSharedPreferences("meridian_blocking", Context.MODE_PRIVATE)
                    prefs.edit().remove("end_time").apply()
                    result.success(true)
                }
                "getInstalledApps" -> {
                    // جلب قائمة التطبيقات المثبتة مع أيقوناتها بالخلفية عشان ما يعلق التطبيق
                    Thread {
                        val apps = getLaunchableApps()
                        runOnUiThread { result.success(apps) }
                    }.start()
                }
                else -> result.notImplemented()
            }
        }
    }

    // UX FIX: ACTION_ACCESSIBILITY_SETTINGS opens Android's full
    // accessibility list — every screen reader, magnifier, and third-party
    // service on the device, often dozens of entries, with Meridian buried
    // somewhere in the middle. The person then has to recognize the app
    // name, tap it, and confirm a second warning dialog — three extra
    // steps of friction just to find the toggle.
    //
    // ACTION_ACCESSIBILITY_DETAILS_SETTINGS (API 30 / Android 11+) opens
    // Meridian's own accessibility detail page directly, skipping the
    // list entirely. It needs the target package name as an extra and
    // isn't guaranteed to exist on every OEM skin, so this tries the
    // direct route first and silently falls back to the general list
    // (the previous, still-functional behavior) if it's unavailable for
    // any reason — never leaves the person with no settings screen at all.
    private fun openAccessibilitySettings() {
        // Using the literal API level (30) instead of
        // android.os.Build.VERSION_CODES.R on purpose: VERSION_CODES.R was
        // added in the same API 30 SDK release as the two constants below,
        // so if the local Android SDK platform installed on this machine
        // doesn't expose those, it likely doesn't expose this one either —
        // same "Unresolved reference" failure, just on the version check
        // itself. SDK_INT is always an Int at runtime regardless of which
        // SDK platform is installed locally, so comparing it to the literal
        // 30 sidesteps that dependency entirely.
        if (android.os.Build.VERSION.SDK_INT >= 30) {
            try {
                // Using string literals instead of Settings.ACTION_ACCESSIBILITY_DETAILS_SETTINGS
                // / Settings.EXTRA_ACCESSIBILITY_SERVICE_ID here on purpose: those constants
                // were only added to the Android SDK in API 30, and this project's configured
                // compileSdk/local SDK doesn't expose them to the Kotlin compiler, which fails
                // the build with "Unresolved reference" even though the OS-level intent action
                // and extra key have been stable strings since Android 11. The literal values
                // below are Android's own documented, unchanging string constants for this
                // intent, so this works identically to using the named constants once compileSdk
                // is eventually raised — no behavior difference, just avoids depending on a
                // symbol the current toolchain can't see.
                val intent = Intent("android.settings.ACCESSIBILITY_DETAILS_SETTINGS").apply {
                    putExtra("android.settings.extra.ACCESSIBILITY_SERVICE_ID", componentName())
                }
                startActivity(intent)
                return
            } catch (e: Exception) {
                // Some OEM settings apps declare the action but don't
                // actually resolve it (or resolve it to something that
                // immediately throws). Fall through to the general list
                // below rather than leave the person with a crash.
            }
        }
        startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
    }

    // Fully-qualified "package/ClassName" form the ACCESSIBILITY_SERVICE_ID extra
    // expects — matches the format Android itself uses in
    // ENABLED_ACCESSIBILITY_SERVICES (see isAccessibilityServiceEnabled below).
    private fun componentName(): String {
        return "${packageName}/${MeridianAccessibilityService::class.java.name}"
    }

    private fun isAccessibilityServiceEnabled(context: Context, service: Class<out android.accessibilityservice.AccessibilityService>): Boolean {
        val am = context.getSystemService(Context.ACCESSIBILITY_SERVICE) as android.view.accessibility.AccessibilityManager
        val enabledServices = Settings.Secure.getString(context.contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES) ?: return false
        return enabledServices.contains(service.simpleName)
    }

    private fun getLaunchableApps(): List<Map<String, Any>> {
        val pm = packageManager
        val intent = Intent(Intent.ACTION_MAIN, null).apply { addCategory(Intent.CATEGORY_LAUNCHER) }
        val resolveInfos = pm.queryIntentActivities(intent, PackageManager.MATCH_ALL)
        
        val apps = mutableListOf<Map<String, Any>>()
        for (info in resolveInfos) {
            val pkg = info.activityInfo.packageName
            // استثناء تطبيقنا وتطبيقات النظام الأساسية لمنع قفل الجهاز بالخطأ
            if (pkg == context.packageName || pkg.contains("com.android.settings") || pkg.contains("launcher")) continue
            
            val name = info.loadLabel(pm).toString()
            val drawable = info.loadIcon(pm)
            
            val bitmap = if (drawable is BitmapDrawable) {
                drawable.bitmap
            } else {
                val bmp = Bitmap.createBitmap(drawable.intrinsicWidth.coerceAtLeast(1), drawable.intrinsicHeight.coerceAtLeast(1), Bitmap.Config.ARGB_8888)
                val canvas = Canvas(bmp)
                drawable.setBounds(0, 0, canvas.width, canvas.height)
                drawable.draw(canvas)
                bmp
            }
            
            val stream = ByteArrayOutputStream()
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, stream)
            val iconBytes = stream.toByteArray()
            
            apps.add(mapOf("package" to pkg, "name" to name, "icon" to iconBytes))
        }
        return apps.sortedBy { it["name"].toString().lowercase() }
    }
}