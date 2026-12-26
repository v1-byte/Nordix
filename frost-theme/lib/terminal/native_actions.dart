import '../core/native_bridge.dart';

/// Aksi native engine yang bisa dipicu dari konsol SEC-OPS dan `forge` di shell.
/// Satu tempat supaya kedua jalur berperilaku sama. Kegagalan dilempar sebagai
/// exception (lihat [NativeBridge.errText] untuk teksnya).
const nativeActions = <String>{
  'ensureVnc',
  'startDesktop',
  'ensureSsh',
  'installRootfs',
  'wipeRootfs',
};

Future<String> runNativeAction(String action) {
  switch (action) {
    case 'ensureVnc':
      return NativeBridge.ensureVnc();
    case 'startDesktop':
      return NativeBridge.startDesktop();
    case 'ensureSsh':
      return NativeBridge.ensureSsh();
    case 'installRootfs':
      return NativeBridge.installRootfs();
    case 'wipeRootfs':
      return NativeBridge.wipeRootfs();
    default:
      return Future.error(ArgumentError('aksi tidak dikenal: $action'));
  }
}

/// Baris pertama pesan (untuk ringkasan satu baris di log/konsol).
String firstLine(String msg) {
  final t = msg.trim();
  final i = t.indexOf('\n');
  return i < 0 ? t : t.substring(0, i);
}
