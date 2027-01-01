import '../themepack/core/state.dart' show sudahLogin;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/tekan.dart';
import '../main.dart' show HomeShell;
import 'auth_service.dart';
import 'beranda.dart' show HomePage;

const kBg = Color(0xFFE9EDF1);
const kInk = Color(0xFF101D3D);
const kSub = Color(0xFF3A4663);
const kGrey = Color(0xFF6E7889);
const kCyan = Color(0xFF45B2DA);
const kBlue = Color(0xFF1783F5);
const w5 = FontWeight.w500, w8 = FontWeight.w800;

Route<void>? _shellRoute;

/// Selesai setelah layar terminal benar-benar ditutup.
/// Hanya ada satu layar terminal: yang lama diganti, sesi shell tetap sama.
Future<void> openShell(BuildContext c, [int tab = 0, String? command]) {
  final route = MaterialPageRoute<void>(builder: (_) => HomeShell(initialIndex: tab, initialCommand: command));
  final nav = Navigator.of(c);
  final old = _shellRoute;
  _shellRoute = route;
  nav.push(route);
  if (old != null && old.isActive) nav.removeRoute(old);
  return route.completed;
}

void go(BuildContext c, Widget page) => Navigator.pushReplacement(c, MaterialPageRoute(builder: (_) => page));

void toast(BuildContext c, String m) => ScaffoldMessenger.of(c)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(m)));

// ===== HELPER: semua posisi memakai koordinat piksel gambar desain (1184 x 2096) =====
Widget board(Rect view, List<Widget> items) => SingleChildScrollView(
      child: FittedBox(
        fit: BoxFit.fitWidth,
        child: SizedBox(
          width: view.width,
          height: view.height,
          child: Stack(children: [
            Positioned(left: -view.left, top: -view.top, width: 1184, height: 2096, child: Stack(clipBehavior: Clip.none, children: items)),
          ]),
        ),
      ),
    );

Widget at(double x, double y, double w, double h, Widget child) => Positioned(left: x, top: y, width: w, height: h, child: child);

Widget t(double x, double cy, double w, double size, String s,
        [Color c = kInk, FontWeight f = w5, Alignment a = Alignment.centerLeft]) =>
    at(x, cy - size, w, size * 2,
        FittedBox(fit: BoxFit.scaleDown, alignment: a, child: Text(s, style: TextStyle(fontSize: size, color: c, fontWeight: f))));

Widget ic(double cx, double cy, double s, IconData i, [Color c = kInk]) => at(cx - s / 2, cy - s / 2, s, s, Icon(i, size: s, color: c));
Widget img(double x, double y, double w, double h, String n) => at(x, y, w, h, Image.asset('assets/nordix/$n.png', fit: BoxFit.fill));
Widget box(double x, double y, double w, double h, Decoration d) => at(x, y, w, h, DecoratedBox(decoration: d));
Widget tap(double x, double y, double w, double h, VoidCallback f) =>
    at(x, y, w, h, Tekan(onTap: f, radius: h / 3, child: const SizedBox.expand()));

BoxDecoration neo(double r, [double d = 8, Color c = kBg]) => BoxDecoration(
      color: c,
      borderRadius: BorderRadius.circular(r),
      boxShadow: [
        BoxShadow(color: Colors.white, offset: Offset(-d, -d), blurRadius: d * 2),
        BoxShadow(color: const Color(0xFFC5CCD8), offset: Offset(d, d), blurRadius: d * 2),
      ],
    );

/// Kartu ukuran layar (dp), dipakai Beranda.
BoxDecoration kartu(double r, {List<Color> colors = const [Color(0xFFFDFDFF), Color(0xFFEDEFF9)], Color glow = const Color(0x30647AB0)}) => BoxDecoration(
      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
      borderRadius: BorderRadius.circular(r),
      border: Border.all(color: Colors.white, width: 1.5),
      boxShadow: [BoxShadow(color: glow, blurRadius: 14, offset: const Offset(0, 5))],
    );

// ===== LOGIN & DAFTAR =====
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginState();
}

class _LoginState extends State<LoginPage> {
  final _ctl = List.generate(3, (_) => TextEditingController());
  bool _hide = true, _signUp = false;

  @override
  void dispose() {
    for (final c in _ctl) {
      c.dispose();
    }
    super.dispose();
  }

  bool _busy = false;

  Future<void> _run(Future<AuthUser?> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final user = await action();
      if (user == null) return;
      final p = await SharedPreferences.getInstance();
      // Sesi selalu disimpan; hanya dihapus lewat tombol Keluar.
      await p.setString('email', user.email);
      await p.setString('user', user.name);
      sudahLogin.value = true;
      if (mounted) go(context, HomePage(name: user.name, email: user.email));
    } on AuthException catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _email => _ctl[1].text.trim().toLowerCase();
  bool get _emailOk => RegExp(r'^\S+@\S+\.\S+$').hasMatch(_email);

  void _submit() {
    final name = _ctl[0].text.trim(), pass = _ctl[2].text;
    final err = name.isEmpty
        ? 'Username wajib diisi'
        : !_emailOk
            ? 'Email tidak valid'
            : pass.length < 6
                ? 'Password minimal 6 karakter'
                : null;
    if (err != null) {
      toast(context, err);
      return;
    }
    _run(() => _signUp ? AuthService.signUp(name, _email, pass) : AuthService.signIn(name, _email, pass));
  }

  Future<void> _reset() async {
    if (!_emailOk) {
      toast(context, 'Isi email dulu');
      return;
    }
    try {
      await AuthService.resetPassword(_email);
      if (mounted) toast(context, 'Jika email terdaftar, tautan reset sudah dikirim');
    } on AuthException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget field(int i, double y, IconData icon, String hint) => at(
          316, y, 594, 104,
          CustomPaint(
            painter: Inset(),
            child: Padding(
              padding: EdgeInsets.only(left: 40, right: i == 2 ? 90 : 30),
              child: Row(children: [
                Icon(icon, size: 42, color: const Color(0xFF3B4759)),
                const SizedBox(width: 30),
                Expanded(
                  child: TextField(
                    controller: _ctl[i],
                    obscureText: i == 2 && _hide,
                    keyboardType: i == 1 ? TextInputType.emailAddress : null,
                    cursorWidth: 4,
                    style: const TextStyle(fontSize: 31, color: kInk),
                    decoration: InputDecoration.collapsed(hintText: hint, hintStyle: const TextStyle(fontSize: 31, color: Color(0xFF7E8797))),
                  ),
                ),
              ]),
            ),
          ),
        );
    const title = Color(0xFF46556A), line = BoxDecoration(color: Color(0xFFC8CFDA));

    return Scaffold(
      backgroundColor: const Color(0xFFEBEEF3),
      body: SafeArea(
        child: Center(
          child: board(const Rect.fromLTWH(192, 275, 800, 1605), [
            box(251, 334, 725, 1488, neo(70, 16)),
            img(515, 420, 195, 192, 'logo'),
            t(300, 676, 624, 50, _signUp ? 'Buat Akun' : 'Selamat Datang', title, w8, Alignment.center),
            t(300, 736, 624, 28, _signUp ? 'Daftar akun Nordix baru' : 'Silakan login ke akun Anda', kGrey, FontWeight.w400, Alignment.center),
            field(0, 820, Icons.person_outline, 'Username'),
            field(1, 975, Icons.mail_outline, 'Email'),
            field(2, 1131, Icons.lock_outline, 'Password'),
            ic(858, 1183, 44, _hide ? Icons.visibility_outlined : Icons.visibility_off_outlined, const Color(0xFF3B4759)),
            tap(828, 1153, 60, 60, () => setState(() => _hide = !_hide)),
            t(640, 1289, 270, 26, 'Lupa password?', kCyan, w8, Alignment.centerRight),
            tap(700, 1262, 215, 54, _reset),
            box(308, 1360, 608, 102, neo(51, 8, const Color(0xFF55B8DC))),
            t(308, 1411, 608, 36, _busy ? 'Memproses...' : _signUp ? 'Daftar' : 'Login', Colors.white, w8, Alignment.center),
            tap(308, 1360, 608, 102, _submit),
            box(314, 1513, 241, 2, line),
            t(565, 1514, 96, 26, 'atau', kGrey, w5, Alignment.center),
            box(672, 1513, 240, 2, line),
            box(316, 1568, 593, 96, neo(36, 9)),
            img(425, 1592, 52, 51, 'google'),
            t(490, 1618, 310, 33, 'Login dengan Google', title, w8),
            tap(316, 1568, 593, 96, () => _run(AuthService.google)),
            t(330, 1734, 350, 26, _signUp ? 'Sudah punya akun?' : 'Belum punya akun?', kGrey, w5, Alignment.centerRight),
            t(688, 1734, 100, 26, _signUp ? 'Login' : 'Daftar', kCyan, w8),
            tap(665, 1705, 135, 60, () => setState(() => _signUp = !_signUp)),
          ]),
        ),
      ),
    );
  }
}

class Inset extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = RRect.fromRectAndRadius(rect, const Radius.circular(36));
    canvas.clipRRect(r);
    canvas.drawRRect(r, Paint()..color = kBg);
    for (final (color, o) in const [(Color(0xFFC3CAD6), Offset(8, 8)), (Colors.white, Offset(-8, -8))]) {
      canvas.drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(rect.inflate(40))
          ..addRRect(r.shift(o)),
        Paint()
          ..color = color
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
    }
  }

  @override
  bool shouldRepaint(Inset old) => false;
}
