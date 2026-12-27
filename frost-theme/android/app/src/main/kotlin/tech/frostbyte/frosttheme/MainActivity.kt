package tech.frostbyte.frosttheme

import android.Manifest
import android.app.NotificationManager
import android.app.StatusBarManager
import android.content.pm.PackageManager
import android.content.ComponentName
import android.content.Intent
import android.content.IntentFilter
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val io = Executors.newSingleThreadExecutor()

    // Panggilan Linux/engine bisa lama (unduh rootfs, tunggu VNC). Jangan memblokir io (overlay, statistik).
    private val heavy = Executors.newCachedThreadPool()
    private val heavyMethods = setOf(
        "installRootfs", "wipeRootfs", "ensureVnc", "startDesktop", "ensureSsh", "engineStatus", "setupDesktop",
        "installTermux", "wipeTermux",
        "sinyalScan", "sinyalSample",
    )

    /** True setelah tombol panel ditekan, sampai dibaca Flutter. */
    @Volatile
    private var menuRequested = false

    @Volatile
    private var homeRequested = false

    /** Lingkungan yang diminta widget ("termux"/"alpine"), sampai dibaca Flutter. */
    @Volatile
    private var widgetEnvRequested: String? = null

    /** True setelah tombol "Berhenti" di notifikasi FGS ditekan, sampai dibaca Flutter. */
    @Volatile
    private var sessionsStopRequested = false

    private val sessionsStoppedReceiver = object : android.content.BroadcastReceiver() {
        override fun onReceive(context: android.content.Context?, intent: Intent?) {
            sessionsStopRequested = true
        }
    }

    private var torch: Torch? = null

    private var signal: SignalScanner? = null

    override fun onDestroy() {
        try {
            unregisterReceiver(sessionsStoppedReceiver)
        } catch (_: Exception) {
        }
        torch?.close()
        torch = null
        signal?.stopCompass()
        signal = null
        super.onDestroy()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Dengarkan tombol "Berhenti" pada notifikasi sesi terminal.
        try {
            val filter = IntentFilter(TerminalService.ACTION_SESSIONS_STOPPED)
            if (Build.VERSION.SDK_INT >= 33) {
                registerReceiver(sessionsStoppedReceiver, filter, RECEIVER_EXPORTED)
            } else {
                @Suppress("UnspecifiedRegisterReceiverFlag")
                registerReceiver(sessionsStoppedReceiver, filter)
            }
        } catch (_: Exception) {
        }
        // Juga setelah activity dibuat ulang (warna sistem berganti), agar beranda tema muncul lagi.
        if (intent.hasCategory(Intent.CATEGORY_HOME)) homeRequested = true
        val fromHistory = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState == null && !fromHistory && intent.action == ACTION_MENU) menuRequested = true
        intent.getStringExtra(FrostWidgetProvider.EXTRA_ENV)?.let { widgetEnvRequested = it }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.hasCategory(Intent.CATEGORY_HOME)) homeRequested = true
        if (intent.action == ACTION_MENU) menuRequested = true
        intent.getStringExtra(FrostWidgetProvider.EXTRA_ENV)?.let { widgetEnvRequested = it }
    }

    /** Android 13+: minta sistem menambahkan tombol. false bila harus ditambahkan manual. */
    private fun addTile(): Boolean {
        if (Build.VERSION.SDK_INT < 33) return false
        runOnUiThread {
            getSystemService(StatusBarManager::class.java).requestAddTileService(
                ComponentName(this, FrostTileService::class.java),
                "Frost Menu",
                Icon.createWithResource(this, R.drawable.ic_frost_tile),
                mainExecutor,
            ) {}
        }
        return true
    }

    /** Mulai aktivasi warna sistem lewat Debugging nirkabel. */
    private fun mulaiAktivasi(warna: Int): String {
        if (Build.VERSION.SDK_INT < 31) return "tidak_didukung"
        // Kode penyambungan diketik di notifikasi, jadi notifikasi wajib aktif.
        if (!getSystemService(NotificationManager::class.java).areNotificationsEnabled()) {
            // Layar pengaturan notifikasi selalu bisa dipakai, juga bila izin pernah ditolak.
            startActivity(
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName),
            )
            return "izin_notifikasi"
        }
        if (Settings.Global.getInt(contentResolver, Settings.Global.DEVELOPMENT_SETTINGS_ENABLED, 0) == 0) {
            startActivity(Intent(Settings.ACTION_DEVICE_INFO_SETTINGS))
            return "pengembang_mati"
        }
        startForegroundService(
            Intent(this, AktivasiService::class.java)
                .setAction(AktivasiService.MULAI)
                .putExtra(AktivasiService.WARNA, warna),
        )
        startActivity(Intent(Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS))
        return "ok"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        TpBridge(this).attach(flutterEngine)
        val shizuku = ShizukuBridge(this)
        val overlay = OverlayController()
        val linux = LinuxEnv(this)
        val termux = TermuxEnv(this)
        val stats = SystemStats(this)
        val apps = AppsController(this)
        val engine = EngineController(this, linux)
        val api = TermuxApiBridge(this)
        // Watcher jembatan Termux:API untuk shim shell (clipboard/notifikasi/baterai).
        TermuxApiBridge.ensureWatcher(this)
        torch?.close()
        torch = Torch(this)
        signal?.stopCompass()
        signal = SignalScanner(this)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            // MediaPlayer dan izin ditangani di thread utama; hanya pembacaan daftar lagu di latar.
            if (call.method.startsWith("music") && call.method != "musicScan") {
                try {
                    result.success(music(call))
                } catch (e: Throwable) {
                    result.error("NATIVE_ERROR", e.message, null)
                }
                return@setMethodCallHandler
            }
            // Semua panggilan berat dijalankan di thread terpisah.
            (if (call.method in heavyMethods) heavy else io).execute {
                try {
                    val out = dispatch(call, shizuku, overlay, linux, termux, stats, apps, engine, api)
                    runOnUiThread { result.success(out) }
                } catch (e: Throwable) {
                    runOnUiThread { result.error("NATIVE_ERROR", e.message, null) }
                }
            }
        }
    }

    /** Tulis berkas teks ke folder Unduhan; Android lama memakai folder milik aplikasi. */
    private fun simpanUnduhan(nama: String, mime: String, isi: String): String {
        if (Build.VERSION.SDK_INT < 29) {
            val file = java.io.File(getExternalFilesDir(null), nama)
            file.writeText(isi)
            return file.absolutePath
        }
        val values = android.content.ContentValues().apply {
            put(android.provider.MediaStore.Downloads.DISPLAY_NAME, nama)
            put(android.provider.MediaStore.Downloads.MIME_TYPE, mime)
        }
        val uri = contentResolver.insert(android.provider.MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: throw java.io.IOException("Gagal membuat berkas di Unduhan")
        contentResolver.openOutputStream(uri)!!.use { it.write(isi.toByteArray()) }
        return "Unduhan/$nama"
    }

    private fun liveComponent() = ComponentName(this, ThemeWallpaperService::class.java)

    private fun liveActive() =
        android.app.WallpaperManager.getInstance(this).wallpaperInfo?.component == liveComponent()

    private fun audioPermission() =
        if (Build.VERSION.SDK_INT >= 33) Manifest.permission.READ_MEDIA_AUDIO
        else Manifest.permission.READ_EXTERNAL_STORAGE

    private fun canReadAudio() =
        Build.VERSION.SDK_INT < 23 || checkSelfPermission(audioPermission()) == PackageManager.PERMISSION_GRANTED

    private fun music(c: MethodCall): Any? {
        when (c.method) {
            "musicRequest" -> if (Build.VERSION.SDK_INT >= 23) requestPermissions(arrayOf(audioPermission()), 42)
            "musicPlay" -> MusicPlayer.play(this, c.argument<Number>("id")!!.toLong())
            "musicToggle" -> MusicPlayer.toggle()
            "musicNext" -> MusicPlayer.next()
            "musicPrevious" -> MusicPlayer.previous()
            "musicSeek" -> MusicPlayer.seek(c.argument<Int>("ms")!!)
            "musicShuffle" -> MusicPlayer.shuffle = !MusicPlayer.shuffle
            "musicRepeat" -> MusicPlayer.repeatOne = !MusicPlayer.repeatOne
            "musicStop" -> MusicPlayer.stop()
            "musicStatus" -> return MusicPlayer.status()
            else -> throw NotImplementedError(c.method)
        }
        return null
    }

    private fun dispatch(
        c: MethodCall,
        z: ShizukuBridge,
        o: OverlayController,
        l: LinuxEnv,
        t: TermuxEnv,
        st: SystemStats,
        ap: AppsController,
        eng: EngineController,
        api: TermuxApiBridge,
    ): Any? = when (c.method) {
        "shizukuStatus" -> z.status()
        "shizukuRequest" -> { z.request(); null }
        "applyOverlay" -> {
            @Suppress("UNCHECKED_CAST")
            o.apply(c.argument<String>("name")!!, c.argument<List<Map<String, String>>>("entries")!!)
        }
        "clearOverlays" -> o.clearAll()
        "temaSistem" -> TemaSistem.terapkan(this, c.argument<Number>("warna")!!.toInt())
        "kembalikanSistem" -> TemaSistem.kembalikan(this)
        "statusSistem" -> TemaSistem.status(this)
        "mulaiAktivasi" -> mulaiAktivasi(c.argument<Number>("warna")!!.toInt())
        "overlayProbe" -> o.probe()
        "linuxPaths" -> { l.prepareShell(); l.paths() }
        "isRootfsInstalled" -> l.isInstalled(c.argument<String>("distro") ?: "alpine")
        "installRootfs" -> l.install(c.argument<String>("distro") ?: "alpine")
        "wipeRootfs" -> l.wipe(c.argument<String>("distro") ?: "alpine")
        "termuxPaths" -> { t.prepareShell(); t.paths() }
        "isTermuxInstalled" -> t.isInstalled()
        "installTermux" -> t.install()
        "wipeTermux" -> t.wipe()
        // --- Distro Linux aktif (Alpine/Ubuntu/Debian) ---
        "linuxDistro" -> l.getDistro()
        "setLinuxDistro" -> l.setDistro(c.argument<String>("distro") ?: "alpine")
        "linuxDistros" -> l.distroNames()
        // --- Sesi latar: foreground service + wakelock + mulai otomatis ---
        "terminalServiceStart" -> { TerminalService.start(this); null }
        "terminalServiceStop" -> { TerminalService.stop(this); null }
        "terminalWakeLock" -> { TerminalService.setWakeLock(this, c.argument<Boolean>("on") == true); null }
        "bootAutostart" -> BootReceiver.isAutostart(this)
        "setBootAutostart" -> { BootReceiver.setAutostart(this, c.argument<Boolean>("on") == true); null }
        // --- Akses penyimpanan HP (/sdcard) ---
        "storageStatus" -> mapOf(
            "enabled" to StorageAccess.isEnabled(this),
            "fullAccess" to StorageAccess.hasFullAccess(this),
        )
        "setStorageEnabled" -> {
            val on = c.argument<Boolean>("on") == true
            StorageAccess.setEnabled(this, on)
            if (on && !StorageAccess.hasFullAccess(this)) {
                // Izin penuh butuh layar Pengaturan; buka sekali, hasil dicek
                // lagi lewat storageStatus saat pengguna kembali.
                runOnUiThread { StorageAccess.requestFullAccess(this) }
            }
            mapOf(
                "enabled" to StorageAccess.isEnabled(this),
                "fullAccess" to StorageAccess.hasFullAccess(this),
            )
        }
        "requestStorageFullAccess" -> { StorageAccess.requestFullAccess(this); null }
        // --- Termux:API (clipboard/notifikasi/baterai dari UI) ---
        "apiClipboardGet" -> api.clipboardGet()
        "apiClipboardSet" -> api.clipboardSet(c.argument<String>("text") ?: "")
        "apiNotify" -> api.notify(
            c.argument<String>("title") ?: "",
            c.argument<String>("content") ?: "",
        )
        "apiBatteryStatus" -> api.batteryStatus()
        "apiToast" -> api.toast(c.argument<String>("text") ?: "")
        "apiVibrate" -> api.vibrate((c.argument<Number>("ms")?.toLong()) ?: 200L)
        "apiDeviceInfo" -> api.deviceInfo()
        // --- Intent dari widget & tombol Berhenti notifikasi ---
        "consumeWidgetEnv" -> widgetEnvRequested.also { widgetEnvRequested = null }
        "consumeSessionsStop" -> sessionsStopRequested.also { sessionsStopRequested = false }
        // Engine Nordix integration
        "engineStatus" -> eng.status()
        "ensureVnc" -> eng.ensureVnc(c.argument<String>("password"))
        "startDesktop" -> eng.startDesktop(c.argument<String>("password"))
        "ensureSsh" -> eng.ensureSsh()
        "setupDesktop" -> eng.setupDesktop()
        "setWallpaper" -> {
            val png = c.argument<ByteArray>("png")!!
            val wm = android.app.WallpaperManager.getInstance(this)
            wm.setBitmap(
                android.graphics.BitmapFactory.decodeByteArray(png, 0, png.size), null, true,
                android.app.WallpaperManager.FLAG_SYSTEM or android.app.WallpaperManager.FLAG_LOCK,
            )
            null
        }
        // Simpan gaya tema untuk wallpaper hidup; true bila wallpaper itu sedang terpasang.
        "liveWallpaper" -> {
            getSharedPreferences(ThemeWallpaperService.PREFS, MODE_PRIVATE).edit().apply {
                for (key in listOf("style", "bg", "accent", "ink")) putInt(key, c.argument<Number>(key)!!.toInt())
            }.apply()
            liveActive()
        }
        "vncAuth" -> {
            // Kunci DES versi VNC: tiap byte sandi dibalik urutan bitnya.
            val pass = c.argument<String>("password")!!.toByteArray(Charsets.ISO_8859_1)
            val key = ByteArray(8) { i ->
                if (i < pass.size) (Integer.reverse(pass[i].toInt() and 0xFF) ushr 24).toByte() else 0
            }
            javax.crypto.Cipher.getInstance("DES/ECB/NoPadding").run {
                init(javax.crypto.Cipher.ENCRYPT_MODE, javax.crypto.spec.SecretKeySpec(key, "DES"))
                doFinal(c.argument<ByteArray>("challenge")!!)
            }
        }
        "pickLiveWallpaper" -> {
            try {
                startActivity(
                    Intent(android.app.WallpaperManager.ACTION_CHANGE_LIVE_WALLPAPER).putExtra(
                        android.app.WallpaperManager.EXTRA_LIVE_WALLPAPER_COMPONENT, liveComponent(),
                    ),
                )
            } catch (_: android.content.ActivityNotFoundException) {
                startActivity(Intent(android.app.WallpaperManager.ACTION_LIVE_WALLPAPER_CHOOSER))
            }
            null
        }
        "stopLiveWallpaper" -> { if (liveActive()) android.app.WallpaperManager.getInstance(this).clear(); null }
        "setNightMode" -> ShellRunner.run("cmd uimode night " + if (c.argument<Boolean>("dark") == true) "yes" else "no").ok
        "systemStats" -> st.read()
        "sinyalScan" -> signal!!.scan()
        "simpanUnduhan" -> simpanUnduhan(
            c.argument<String>("nama")!!,
            c.argument<String>("mime")!!,
            c.argument<String>("isi")!!,
        )
        "sinyalKompas" -> if (c.argument<Boolean>("on") == true) signal!!.startCompass() else { signal!!.stopCompass(); true }
        "sinyalSample" -> signal!!.sample(
            c.argument<Boolean>("wifi") == true,
            c.argument<Double>("lat"),
            c.argument<Double>("lon"),
        )
        "deviceInfo" -> {
            val cm = getSystemService(CONNECTIVITY_SERVICE) as android.net.ConnectivityManager
            mapOf(
                "model" to "${Build.MANUFACTURER} ${Build.MODEL}",
                "android" to Build.VERSION.RELEASE,
                "kernel" to System.getProperty("os.version"),
                "version" to packageManager.getPackageInfo(packageName, 0).versionName,
                "online" to (cm.getNetworkCapabilities(cm.activeNetwork)
                    ?.hasCapability(android.net.NetworkCapabilities.NET_CAPABILITY_VALIDATED) == true),
            )
        }
        "listApps" -> ap.list()
        "launchApp" -> ap.launch(c.argument<String>("package")!!)
        "defaultApps" -> ap.defaults()
        "openHomeSettings" -> { ap.openHomeSettings(); null }
        // false = Frost masih beranda bawaan, jadi Android akan langsung membukanya lagi.
        "exitLauncher" -> if (ap.isDefaultHome()) false else { runOnUiThread { MusicPlayer.stop(); finishAndRemoveTask() }; true }
        // null = izin membaca musik belum diberikan.
        "musicScan" -> if (canReadAudio()) MusicPlayer.scan(this) else null
        "consumeMenuRequest" -> menuRequested.also { menuRequested = false }
        "isDefaultHome" -> ap.isDefaultHome()
        "consumeHomeRequest" -> homeRequested.also { homeRequested = false }
        "addTile" -> addTile()
        "torchStatus" -> torch?.on == true
        "setTorch" -> torch?.set(c.argument<Boolean>("on") == true) == true
        "openMusicApp" -> ap.openMusic()
        "openSystemSettings" -> ap.openSystemSettings()
        "openAppSettings" -> { ap.openAppSettings(c.argument<String>("package")!!); null }
        else -> throw NotImplementedError(c.method)
    }

    companion object {
        const val CHANNEL = "tech.frostbyte.frosttheme/system"
        const val ACTION_MENU = "tech.frostbyte.frosttheme.MENU"
    }
}
