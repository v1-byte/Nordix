import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/actions.dart';
import 'core/native.dart';
import 'core/skin.dart' show skin;
import 'core/state.dart';
import 'themes/jelly_theme.dart';
import 'themes/led_theme.dart';
import 'themes/neu_theme.dart';

class TemaHome extends StatefulWidget {
  const TemaHome({super.key});

  @override
  State<TemaHome> createState() => _TemaHomeState();
}

class _TemaHomeState extends State<TemaHome> with WidgetsBindingObserver {
  late final PageController _pages = PageController(initialPage: settings.theme.clamp(0, 2));
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    settings.addListener(_syncPage);
    _resume();
  }

  void _resume() {
    startClock();
    settings.rollWaterDay();
    refreshBattery();
    refreshWeather();
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 30), (_) {
      refreshBattery();
      refreshWeather();
      settings.rollWaterDay();
    });
  }

  void _syncPage() {
    if (_pages.hasClients && _pages.page?.round() != settings.theme) {
      _pages.jumpToPage(settings.theme);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _resume();
    } else if (state == AppLifecycleState.paused) {
      stopClock();
      _poll?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    settings.removeListener(_syncPage);
    _poll?.cancel();
    stopClock();
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: settings,
      builder: (context, _) {
        final dark = settings.theme == 1;
        final barColor = skin.bg;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: barColor,
            statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
            systemNavigationBarColor: barColor,
            systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
            systemNavigationBarDividerColor: barColor,
          ),
          child: PopScope<void>(
            canPop: false,
            onPopInvokedWithResult: (didPop, result) {
              // Di halaman utama, Back membuka drawer aplikasi, bukan tombol mati.
              if (!didPop && mounted) openDrawer(context);
            },
            child: Scaffold(
              body: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onLongPress: () => pickTheme(context),
                onVerticalDragEnd: (d) {
                  if ((d.primaryVelocity ?? 0) < -400) openDrawer(context);
                  if ((d.primaryVelocity ?? 0) > 400) openNotifications(context);
                },
                child: PageView(
                  controller: _pages,
                  onPageChanged: (i) {
                    if (settings.theme != i) settings.update(() => settings.theme = i);
                  },
                  children: [
                    for (final t in const <Widget>[NeuTheme(), LedTheme(), JellyTheme()])
                      ValueListenableBuilder(
                        valueListenable: sudahLogin,
                        builder: (_, ok, __) => KeyedSubtree(key: ValueKey(ok), child: t),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
