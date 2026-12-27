import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

/// Posisi asli perangkat (lat, lng). Null bila lokasi dimatikan, izin ditolak,
/// GPS belum mendapat posisi, atau posisinya palsu (mock/fake GPS).
/// Hanya untuk digambar di peta.
final myLocationProvider =
    NotifierProvider.autoDispose<MyLocation, (double, double)?>(MyLocation.new);

class MyLocation extends AutoDisposeNotifier<(double, double)?> {
  StreamSubscription<Position>? _position;
  StreamSubscription<ServiceStatus>? _service;
  DateTime? _goodAt;
  double _goodAccuracy = 0;
  bool _asked = false, _busy = false, _again = false, _dead = false;

  @override
  (double, double)? build() {
    // Kembali dari Pengaturan: cek ulang. Aplikasi tersembunyi: matikan GPS.
    final life = AppLifecycleListener(onResume: _sync, onHide: _stop);
    ref.onDispose(() {
      _dead = true;
      life.dispose();
      _service?.cancel();
      _position?.cancel();
    });
    Future.microtask(_sync);
    return null;
  }

  void _stop() {
    _position?.cancel();
    _position = null;
  }

  void _clear() {
    _stop();
    state = null;
  }

  Future<void> _sync() async {
    if (_dead) return;
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    try {
      final on = await Geolocator.isLocationServiceEnabled();
      if (_dead) return;
      // Dipantau agar penanda langsung muncul/hilang saat tombol lokasi diubah.
      _service ??= Geolocator.getServiceStatusStream()
          .listen((_) => _sync(), onError: (_) {});
      if (!on) {
        _clear();
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied && !_asked) {
        _asked = true;
        permission = await Geolocator.requestPermission();
      }
      if (_dead) return;
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        _clear();
        return;
      }
      // Posisi terakhir dipakai dulu agar penanda tidak menunggu GPS mengunci.
      if (state == null) {
        try {
          final last = await Geolocator.getLastKnownPosition();
          if (_dead) return;
          if (last != null && !last.isMocked) state = (last.latitude, last.longitude);
        } catch (_) {}
      }
      _position ??= Geolocator.getPositionStream(
        locationSettings: defaultTargetPlatform == TargetPlatform.android
            ? AndroidSettings(
                accuracy: LocationAccuracy.best,
                distanceFilter: 0,
                intervalDuration: const Duration(seconds: 2))
            : const LocationSettings(
                accuracy: LocationAccuracy.best, distanceFilter: 0),
      ).listen(
        (p) {
          // Fake GPS: jangan digambar sama sekali.
          if (p.isMocked) {
            _goodAt = null;
            state = null;
            return;
          }
          // Buang titik yang jauh lebih kasar daripada titik bagus yang masih baru.
          final now = DateTime.now();
          final fresh = _goodAt != null && now.difference(_goodAt!).inSeconds < 15;
          if (fresh && p.accuracy > _goodAccuracy * 2) return;
          _goodAt = now;
          _goodAccuracy = p.accuracy;
          state = (p.latitude, p.longitude);
        },
        onError: (_) => _clear(),
      );
    } catch (_) {
      // Plugin tidak tersedia (mis. saat tes): tanpa penanda.
      if (!_dead) _clear();
    } finally {
      _busy = false;
      if (_again && !_dead) {
        _again = false;
        unawaited(_sync());
      }
    }
  }
}
