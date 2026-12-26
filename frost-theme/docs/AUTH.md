# Menghubungkan login ke server

1. Buat proyek di https://console.firebase.google.com
2. Authentication > Sign-in method: aktifkan **Email/Password** dan **Google**.
3. Project settings > Your apps: tambah aplikasi Android `tech.frostbyte.frosttheme`, lalu isi SHA-1
   (`cd android && ./gradlew signingReport`). Tanpa SHA-1, login Google gagal.
4. Salin `env.example.json` menjadi `env.json`, isi:
   - `FIREBASE_API_KEY`: Project settings > General > Web API Key
   - `GOOGLE_WEB_CLIENT_ID`: Authentication > Google > Web SDK configuration > Web client ID
5. Build: `flutter build apk --release --dart-define-from-file=env.json`

Tanpa `env.json`, login memakai akun lokal di HP; Google dan reset password nonaktif.
