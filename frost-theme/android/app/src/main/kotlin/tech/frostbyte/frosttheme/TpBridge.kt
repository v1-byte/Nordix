package tech.frostbyte.frosttheme

import android.app.ActivityManager
import android.app.DownloadManager
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.os.Environment
import android.os.StatFs
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.LauncherApps
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.BatteryManager
import android.os.UserHandle
import android.provider.AlarmClock
import android.provider.MediaStore
import android.provider.Settings
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

class TpBridge(private val act: android.app.Activity) : android.content.ContextWrapper(act) {
    private var channel: MethodChannel? = null
    private val profileUsers = java.util.concurrent.ConcurrentHashMap<String, UserHandle>()

    // Aplikasi bawaan tiap pintasan (bisa diganti dengan tekan lama di tema).
    private val candidates = mapOf(
        "terminal" to listOf("com.termux"),
        "files" to listOf(
            "com.coloros.filemanager",
            "com.oppo.filemanager",
            "com.google.android.apps.nbu.files",
            "com.google.android.documentsui",
            "com.android.documentsui"
        ),
        "youtube" to listOf("com.google.android.youtube"),
        "twitter" to listOf("com.twitter.android"),
        "facebook" to listOf("com.facebook.katana", "com.facebook.lite"),
        "line" to listOf("jp.naver.line.android"),
        "whatsapp" to listOf("com.whatsapp", "com.whatsapp.w4b")
    )

    fun attach(flutterEngine: FlutterEngine) {
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "theme_pack/native")
        ch.setMethodCallHandler { call, result ->
            val arg = call.arguments as? String ?: ""
            when (call.method) {
                "battery" -> result.success(battery())
                "stats" -> result.success(stats())
                "notifs" -> result.success(NotifService.instance?.list())
                "notifOpen" -> result.success(NotifService.instance?.open(arg) ?: false)
                "notifDismiss" -> {
                    NotifService.instance?.cancelNotification(arg)
                    result.success(null)
                }
                "notifClear" -> {
                    NotifService.instance?.cancelAllNotifications()
                    result.success(null)
                }
                "load" -> result.success(prefs().getString("settings", null))
                "save" -> {
                    prefs().edit().putString("settings", arg).apply()
                    result.success(null)
                }
                "apps" -> Thread {
                    val list = apps()
                    act.runOnUiThread { result.success(list) }
                }.start()
                "icon" -> result.success(icon(arg))
                "openApp" -> result.success(openApp(call.arguments))
                "open" -> result.success(open(arg))
                "appInfo" -> result.success(openAppInfo(call.arguments))
                "isDefaultHome" -> result.success(isDefaultHome())
                else -> result.notImplemented()
            }
        }
        channel = ch
    }

    private fun prefs() = getSharedPreferences("theme_pack", Context.MODE_PRIVATE)

    private fun battery(): Map<String, Any> {
        val i = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        val level = i?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
        val scale = i?.getIntExtra(BatteryManager.EXTRA_SCALE, 100) ?: 100
        val status = i?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
        val percent = if (level >= 0 && scale > 0) level * 100 / scale else 100
        val charging = status == BatteryManager.BATTERY_STATUS_CHARGING ||
            status == BatteryManager.BATTERY_STATUS_FULL
        return mapOf("level" to percent, "charging" to charging)
    }

    private fun stats(): Map<String, Any> {
        val mem = ActivityManager.MemoryInfo()
        (getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager).getMemoryInfo(mem)
        val disk = StatFs(Environment.getDataDirectory().path)
        return mapOf("ramFree" to mem.availMem, "ramTotal" to mem.totalMem,
            "diskFree" to disk.availableBytes, "diskTotal" to disk.totalBytes)
    }

    private var torchOn = false

    private fun torch(): Boolean = try {
        val cm = getSystemService(Context.CAMERA_SERVICE) as CameraManager
        val id = cm.cameraIdList.first {
            cm.getCameraCharacteristics(it).get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
        }
        cm.setTorchMode(id, !torchOn)
        torchOn = !torchOn
        true
    } catch (e: Exception) {
        false
    }

    private fun png(d: Drawable): ByteArray {
        val size = 128
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        d.setBounds(0, 0, size, size)
        d.draw(Canvas(bitmap))
        val out = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
        bitmap.recycle()
        return out.toByteArray()
    }

    private fun apps(): List<Map<String, Any>> {
        val launcher = getSystemService(Context.LAUNCHER_APPS_SERVICE) as LauncherApps
        val currentUser = android.os.Process.myUserHandle()
        val result = mutableListOf<Map<String, Any>>()
        profileUsers.clear()
        for (user in launcher.profiles) {
            val profile = user.toString()
            profileUsers[profile] = user
            val activities = try {
                launcher.getActivityList(null, user)
            } catch (_: SecurityException) {
                emptyList()
            }
            activities
                .filter { it.applicationInfo.packageName != packageName }
                .distinctBy { it.applicationInfo.packageName }
                .forEach { activity ->
                    result += mapOf(
                        "package" to activity.applicationInfo.packageName,
                        "label" to activity.label.toString(),
                        "icon" to png(activity.getBadgedIcon(resources.displayMetrics.densityDpi)),
                        "profile" to profile,
                        "isCurrentProfile" to (user == currentUser),
                    )
                }
        }
        return result.sortedBy { (it["label"] as String).lowercase() }
    }

    private fun resolveProfile(profile: String?): UserHandle? {
        if (profile == null) return null
        return profileUsers[profile]
            ?: (getSystemService(Context.LAUNCHER_APPS_SERVICE) as LauncherApps)
                .profiles.firstOrNull { it.toString() == profile }
    }

    private fun resolve(kind: String): String? =
        candidates[kind]?.firstOrNull { packageManager.getLaunchIntentForPackage(it) != null }

    private fun icon(key: String): ByteArray? {
        val pkg = if (candidates.containsKey(key)) resolve(key) else key
        if (pkg == null) return null
        return try {
            png(packageManager.getApplicationIcon(pkg))
        } catch (e: Exception) {
            null
        }
    }

    private fun start(intent: Intent): Boolean = try {
        startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (e: Exception) {
        false
    }

    private fun openApp(raw: Any?): Boolean {
        val args = raw as? Map<*, *>
        val pkg = if (raw is String) raw else args?.get("package") as? String ?: return false
        val profile = args?.get("profile") as? String
        if (profile == null) {
            val intent = packageManager.getLaunchIntentForPackage(pkg) ?: return false
            return start(intent)
        }
        val user = resolveProfile(profile) ?: return false
        val launcher = getSystemService(Context.LAUNCHER_APPS_SERVICE) as LauncherApps
        val activity = launcher.getActivityList(pkg, user).firstOrNull() ?: return false
        return try {
            launcher.startMainActivity(activity.componentName, user, null, null)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun openAppInfo(raw: Any?): Boolean {
        val args = raw as? Map<*, *>
        val pkg = if (raw is String) raw else args?.get("package") as? String ?: return false
        val profile = args?.get("profile") as? String
        if (profile == null) {
            return start(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$pkg")))
        }
        val user = resolveProfile(profile) ?: return false
        val launcher = getSystemService(Context.LAUNCHER_APPS_SERVICE) as LauncherApps
        val activity = launcher.getActivityList(pkg, user).firstOrNull() ?: return false
        return try {
            launcher.startAppDetailsActivity(activity.componentName, user, null, null)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun openResolved(kind: String): Boolean {
        val pkg = resolve(kind) ?: return false
        return openApp(pkg)
    }

    private fun open(kind: String): Boolean = when (kind) {
        "torch" -> torch()
        "notifAccess" -> start(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
        "battery" -> start(Intent(Intent.ACTION_POWER_USAGE_SUMMARY))
        "wifi" -> start(Intent(Settings.ACTION_WIFI_SETTINGS))
        "bluetooth" -> start(Intent(Settings.ACTION_BLUETOOTH_SETTINGS))
        "timer" -> start(Intent("android.intent.action.SHOW_TIMERS")) || start(Intent(AlarmClock.ACTION_SHOW_ALARMS))
        "dream" -> start(Intent(Settings.ACTION_DREAM_SETTINGS)) || start(Intent(Settings.ACTION_DISPLAY_SETTINGS))
        "phone" -> start(Intent(Intent.ACTION_DIAL))
        "camera" -> start(Intent(MediaStore.INTENT_ACTION_STILL_IMAGE_CAMERA))
        "clock" -> start(Intent(AlarmClock.ACTION_SHOW_ALARMS))
        "calendar" -> start(Intent.makeMainSelectorActivity(Intent.ACTION_MAIN, Intent.CATEGORY_APP_CALENDAR))
        "homeSettings" -> start(Intent(Settings.ACTION_HOME_SETTINGS)) || start(Intent(Settings.ACTION_SETTINGS))
        "files" -> openResolved(kind) || start(Intent(DownloadManager.ACTION_VIEW_DOWNLOADS))
        else -> openResolved(kind)
    }

    private fun isDefaultHome(): Boolean {
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
        return packageManager.resolveActivity(intent, 0)?.activityInfo?.packageName == packageName
    }
}
