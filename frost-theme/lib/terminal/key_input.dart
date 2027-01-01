/// Menerjemahkan ketikan layar + Ctrl/Alt "lengket" menjadi byte untuk shell.
/// Ctrl+huruf -> kode kontrol (Ctrl+C = 0x03), Alt -> awalan ESC. Murni: aman dites.
String applyModifiers(String d, {required bool ctrl, required bool alt}) {
  var out = d;
  if (ctrl && d.length == 1) {
    final c = d.toUpperCase().codeUnitAt(0);
    if (c >= 0x40 && c <= 0x5F) out = String.fromCharCode(c - 0x40);
    if (d == ' ') out = '\x00'; // Ctrl+Spasi
  }
  if (alt) out = '\x1b$out';
  return out;
}
