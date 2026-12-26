import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
const _webClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

class AuthException implements Exception {
  AuthException(this.message);
  final String message;
}

class AuthUser {
  AuthUser(this.name, this.email);
  final String name, email;
}

/// Firebase Auth lewat REST. Tanpa FIREBASE_API_KEY, akun hanya disimpan di HP.
class AuthService {
  static bool get online => _apiKey.isNotEmpty;
  static final _google = GoogleSignIn(serverClientId: _webClientId);

  static Future<Map<String, dynamic>> _post(String method, Map<String, Object> body) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.postUrl(Uri.parse('https://identitytoolkit.googleapis.com/v1/accounts:$method?key=$_apiKey'));
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
      final res = await req.close().timeout(const Duration(seconds: 20));
      final data = jsonDecode(await res.transform(utf8.decoder).join()) as Map<String, dynamic>;
      if (res.statusCode != 200) throw AuthException(_text('${data['error']?['message']}'));
      return data;
    } on AuthException {
      rethrow;
    } catch (_) {
      throw AuthException('Tidak bisa menghubungi server. Periksa internet.');
    } finally {
      client.close(force: true);
    }
  }

  static String _text(String code) {
    if (code.startsWith('EMAIL_EXISTS')) return 'Email sudah terdaftar';
    if (code.startsWith('INVALID_LOGIN_CREDENTIALS') || code.startsWith('INVALID_PASSWORD') || code.startsWith('EMAIL_NOT_FOUND')) {
      return 'Email atau password salah';
    }
    if (code.startsWith('TOO_MANY_ATTEMPTS')) return 'Terlalu banyak percobaan, coba lagi nanti';
    return 'Ditolak server: $code';
  }

  static Future<AuthUser> signUp(String name, String email, String password) async {
    if (online) {
      final r = await _post('signUp', {'email': email, 'password': password, 'returnSecureToken': true});
      await _post('update', {'idToken': r['idToken'] as String, 'displayName': name});
    } else {
      final p = await SharedPreferences.getInstance();
      if (p.containsKey('acc')) throw AuthException('Sudah ada akun di HP ini, silakan Login');
      await p.setString('acc', _local(name, email, password));
    }
    return AuthUser(name, email);
  }

  static Future<AuthUser> signIn(String name, String email, String password) async {
    if (online) {
      final r = await _post('signInWithPassword', {'email': email, 'password': password, 'returnSecureToken': true});
      final shown = r['displayName'] as String?;
      return AuthUser(shown == null || shown.isEmpty ? name : shown, email);
    }
    final p = await SharedPreferences.getInstance();
    if (p.getString('acc') != _local(name, email, password)) {
      throw AuthException(p.containsKey('acc') ? 'Data login salah' : 'Belum ada akun, tekan Daftar dulu');
    }
    return AuthUser(name, email);
  }

  static String _local(String name, String email, String password) =>
      '$name|$email|${sha256.convert(utf8.encode('$email:$password'))}';

  static Future<void> resetPassword(String email) async {
    if (!online) throw AuthException('Reset password perlu FIREBASE_API_KEY (lihat docs/AUTH.md)');
    await _post('sendOobCode', {'requestType': 'PASSWORD_RESET', 'email': email});
  }

  /// null bila pengguna membatalkan.
  static Future<AuthUser?> google() async {
    if (!online || _webClientId.isEmpty) throw AuthException('Google belum dikonfigurasi (lihat docs/AUTH.md)');
    try {
      final account = await _google.signIn();
      if (account == null) return null;
      final token = (await account.authentication).idToken;
      if (token == null) throw AuthException('Google tidak mengirim token');
      await _post('signInWithIdp', {
        'postBody': 'id_token=$token&providerId=google.com',
        'requestUri': 'http://localhost',
        'returnSecureToken': true,
      });
      return AuthUser(account.displayName ?? account.email, account.email);
    } on AuthException {
      rethrow;
    } catch (e) {
      throw AuthException('Login Google gagal: $e');
    }
  }

  static Future<void> signOut() async {
    if (_webClientId.isEmpty) return;
    try {
      await _google.signOut();
    } catch (_) {}
  }
}
