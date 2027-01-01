package tech.frostbyte.frosttheme

fun interface CommandRunner {
    fun run(cmd: String): ShellRunner.Result
}

/**
 * Pembangun perintah `cmd overlay` tanpa dependensi Android, jadi mudah diuji.
 *
 * Sintaks (AOSP OverlayManagerShellCommand, Android 12+):
 *   cmd overlay fabricate [--user ID] [--target-name OVERLAYABLE] --target PACKAGE --name NAME
 *       [PACKAGE:]TYPE/NAME ENCODED-TYPE-ID ENCODED-VALUE
 * Satu pemanggilan hanya menulis SATU resource. Memanggil ulang dengan --name yang sama
 * MENGGANTI overlay itu, bukan menambah resource. Karena itu setiap resource
 * memakai nama overlay sendiri.
 *
 * Perintah dijalankan lewat `sh -c`, jadi semua masukan divalidasi ketat (anti injeksi).
 */
object OverlayCommands {
    const val OWNER = "com.android.shell"
    const val PREFIX = "frost_"
    const val TARGET = "android"

    private val RESOURCE = Regex("^android:(color|bool|integer|dimen)/[A-Za-z][A-Za-z0-9_]*$")
    private val TYPE = Regex("^0x[0-9a-fA-F]{1,2}$")
    private val VALUE = Regex("^0x[0-9a-fA-F]{1,8}$")
    private val LIST_LINE = Regex("^\\[(.)\\]\\s+" + Regex.escape(OWNER) + ":(" + PREFIX + "\\S*)$")

    data class Spec(val name: String, val resource: String, val type: String, val value: String)
    data class Owned(val name: String, val enabled: Boolean)

    fun spec(e: Map<String, String>): Spec {
        val resource = e["resource"].orEmpty()
        val type = e["type"].orEmpty()
        val value = e["value"].orEmpty()
        require(RESOURCE.matches(resource)) { "resource tidak valid: '$resource'" }
        require(TYPE.matches(type)) { "type tidak valid: '$type'" }
        require(VALUE.matches(value)) { "value tidak valid: '$value'" }
        return Spec(PREFIX + resource.substringAfter('/'), resource, type, value)
    }

    fun fabricate(s: Spec) =
        "cmd overlay fabricate --target $TARGET --name ${s.name} ${s.resource} ${s.type} ${s.value}"

    fun enable(name: String) = "cmd overlay enable --user current $OWNER:$name"
    fun disable(name: String) = "cmd overlay disable --user current $OWNER:$name"
    fun list() = "cmd overlay list --user current"
    fun lookup(resource: String) = "cmd overlay lookup --user current $TARGET $resource"

    /** Mengambil overlay milik kita (com.android.shell:frost_*) dari keluaran `cmd overlay list`. */
    fun parseOwned(listOutput: String): List<Owned> =
        listOutput.lineSequence()
            .mapNotNull { LIST_LINE.matchEntire(it.trim()) }
            .map { Owned(it.groupValues[2], it.groupValues[1] == "x") }
            .toList()

    /** Enam digit RGB terakhir dari nilai ARGB, huruf kecil, untuk dicocokkan dengan keluaran lookup. */
    fun rgbHex(value: String): String = value.removePrefix("0x").padStart(8, '0').takeLast(6).lowercase()
}

/**
 * Fabricated overlay via `cmd overlay` (Android 12+).
 * Diverifikasi lewat tool/verify-overlay.sh dan tombol "Tes overlay" di app; lihat docs/OVERLAY-TEST.md.
 */
class OverlayController(
    private val sh: CommandRunner = CommandRunner { ShellRunner.run(it) },
) {
    // Hanya cadangan jika keluaran `cmd overlay list` tidak bisa diurai.
    private val registry = linkedSetOf<String>()

    fun apply(label: String, entries: List<Map<String, String>>): String {
        val specs = entries.map { OverlayCommands.spec(it) }
        require(specs.isNotEmpty()) { "Tidak ada entri overlay" }

        val made = mutableListOf<OverlayCommands.Spec>()
        var firstError: String? = null
        for (s in specs) {
            val r = sh.run(OverlayCommands.fabricate(s))
            if (r.ok) {
                made += s
                registry += s.name
            } else {
                if (firstError == null) firstError = "${s.name}: ${r.brief()}"
                // Gagal sebelum ada yang berhasil = sintaks/izin salah. Jangan ulang 39 kali.
                if (made.isEmpty()) break
            }
        }
        if (made.isEmpty()) {
            return "Gagal menulis overlay '$label'. $firstError\nJalankan 'Tes overlay' untuk diagnosis."
        }

        var enabled = 0
        var firstEnableError: String? = null
        for (s in made) {
            val r = sh.run(OverlayCommands.enable(s.name))
            if (r.ok) enabled++ else if (firstEnableError == null) firstEnableError = "${s.name}: ${r.brief()}"
        }

        // Tema sebelumnya bisa punya resource yang tidak ada di tema ini; matikan sisa-sisanya.
        val keep = made.map { it.name }.toSet()
        var disabledStale = 0
        val listing = sh.run(OverlayCommands.list())
        if (listing.ok) {
            for (o in OverlayCommands.parseOwned(listing.out)) {
                if (o.enabled && o.name !in keep && sh.run(OverlayCommands.disable(o.name)).ok) disabledStale++
            }
        }

        val sb = StringBuilder("Tema '$label': ditulis ${made.size}/${specs.size}, aktif $enabled/${made.size}")
        if (disabledStale > 0) sb.append(", sisa tema lama dimatikan $disabledStale")
        sb.append('.')
        firstError?.let { sb.append("\nGalat tulis: ").append(it) }
        firstEnableError?.let { sb.append("\nGalat aktif: ").append(it) }

        val sample = made.first()
        val look = sh.run(OverlayCommands.lookup(sample.resource))
        sb.append("\nCek ${sample.resource}: ")
        sb.append(
            when {
                !look.ok -> "lookup gagal (${look.brief()})"
                look.out.lowercase().contains(OverlayCommands.rgbHex(sample.value)) -> "nilai cocok"
                else -> "nilai belum terkonfirmasi: ${look.out.trim().take(80)}"
            }
        )
        return sb.toString()
    }

    fun clearAll(): String {
        val names = linkedSetOf<String>()
        val listing = sh.run(OverlayCommands.list())
        if (listing.ok) OverlayCommands.parseOwned(listing.out).filter { it.enabled }.forEach { names += it.name }
        names += registry
        var off = 0
        for (n in names) if (sh.run(OverlayCommands.disable(n)).ok) off++
        registry.clear()
        return "Overlay dimatikan: $off/${names.size}"
    }

    /**
     * Diagnosis penuh untuk perangkat nyata (mis. Realme UI 6.0). Menulis overlay uji
     * (system_accent1_500 jadi magenta), mengaktifkan, membaca balik, lalu mematikannya lagi.
     * Laporan ini yang perlu dikirim balik jika ada langkah yang gagal.
     */
    fun probe(): String {
        val sb = StringBuilder()
        var pass = 0
        var fail = 0
        fun ok(msg: String) { pass++; sb.append("[OK] ").append(msg).append('\n') }
        fun bad(msg: String) { fail++; sb.append("[GAGAL] ").append(msg).append('\n') }
        fun note(msg: String) { sb.append("     ").append(msg).append('\n') }
        fun prop(k: String) = sh.run("getprop $k").out.trim()

        val id = sh.run("id")
        if (id.ok) ok("Shizuku menjalankan perintah: ${id.out.trim().take(60)}") else {
            bad("Perintah dasar gagal: ${id.brief()}")
            return sb.toString() + "Berhenti: Shizuku belum siap."
        }
        note("Android ${prop("ro.build.version.release")} (SDK ${prop("ro.build.version.sdk")}), model ${prop("ro.product.model")}")
        note("Build: ${prop("ro.build.display.id")}")
        note("realmeui=${prop("ro.build.version.realmeui")} oplusrom=${prop("ro.build.version.oplusrom")}")

        val help = sh.run("cmd overlay help")
        val helpText = help.out + help.err
        if (helpText.contains("fabricate")) {
            ok("'cmd overlay' mengenal subperintah fabricate")
            helpText.lineSequence().filter { it.contains("fabricate") }.take(3).forEach { note(it.trim().take(110)) }
        } else {
            bad("'cmd overlay help' tidak menyebut fabricate: ${help.brief()}")
            return sb.toString() + "Berhenti: ROM ini tidak mendukung fabricated overlay lewat shell."
        }

        val spec = OverlayCommands.spec(
            mapOf("resource" to "android:color/system_accent1_500", "type" to "0x1c", "value" to "0xffff00ff")
        )
        val fab = sh.run(OverlayCommands.fabricate(spec))
        if (fab.ok) ok("fabricate ${spec.name}") else {
            bad("fabricate: ${fab.brief()}")
            note("Perintah: ${OverlayCommands.fabricate(spec)}")
            return sb.toString() + "Berhenti: sintaks fabricate ditolak."
        }

        val en = sh.run(OverlayCommands.enable(spec.name))
        if (en.ok) ok("enable ${OverlayCommands.OWNER}:${spec.name}") else bad("enable: ${en.brief()}")

        val ls = sh.run(OverlayCommands.list())
        val owned = if (ls.ok) OverlayCommands.parseOwned(ls.out).firstOrNull { it.name == spec.name } else null
        when {
            !ls.ok -> bad("list: ${ls.brief()}")
            owned == null -> bad("overlay tidak muncul di 'cmd overlay list' (format keluaran berbeda?)")
            owned.enabled -> ok("list menampilkan overlay aktif [x]")
            else -> bad("overlay terdaftar tetapi belum aktif [ ]")
        }

        val look = sh.run(OverlayCommands.lookup(spec.resource))
        when {
            !look.ok -> bad("lookup: ${look.brief()}")
            look.out.lowercase().contains(OverlayCommands.rgbHex(spec.value)) -> ok("lookup membaca warna uji ff00ff")
            else -> {
                bad("lookup tidak mengembalikan warna uji")
                note("Keluaran: ${look.out.trim().take(100)}")
            }
        }

        val off = sh.run(OverlayCommands.disable(spec.name))
        if (off.ok) ok("disable (uji dibersihkan)") else bad("disable: ${off.brief()}")

        sb.append("Hasil: $pass OK, $fail gagal.\n")
        sb.append(
            if (fail == 0) "Sintaks terverifikasi. Cek visual: tekan 'Terapkan' pada satu tema, lalu lihat Pengaturan dan panel notifikasi."
            else "Kirim laporan ini apa adanya untuk diagnosis."
        )
        return sb.toString()
    }
}
