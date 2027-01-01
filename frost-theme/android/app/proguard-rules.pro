# Shizuku: ShellRunner memanggil Shizuku.newProcess lewat refleksi (private di API 13.x).
# Tanpa aturan ini R8 dapat menghapus/mengganti nama metodenya di build rilis.
-keep class rikka.shizuku.** { *; }
-keep interface rikka.shizuku.** { *; }
-dontwarn rikka.shizuku.**

# Klien ADB: Conscrypt dipanggil lewat refleksi, spake2 lewat JNI.
-keep class io.github.muntashirakon.** { *; }
-keep class org.conscrypt.** { *; }
-dontwarn org.conscrypt.**
-dontwarn com.android.org.conscrypt.**
-dontwarn org.apache.harmony.xnet.provider.jsse.**
-dontwarn org.bouncycastle.**
-dontwarn javax.naming.**
