import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/card_camera.dart';
import '../data/library.dart';
import '../data/market_prices.dart';
import '../data/scryfall_client.dart';
import '../ui/home_shell.dart';
import 'app_updater.dart';
import 'auto_backup.dart';
import 'price_notifications.dart';
import 'theme.dart';

class CardWatchApp extends StatelessWidget {
  const CardWatchApp({
    super.key,
    required this.library,
    required this.prices,
    required this.scryfall,
    required this.notifications,
    required this.camera,
    required this.backup,
    required this.updater,
  });

  final Library library;
  final MarketPrices prices;
  final ScryfallClient scryfall;
  final PriceNotifications notifications;
  final CardCamera camera;
  final AutoBackup backup;
  final AppUpdater updater;

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: library),
      ChangeNotifierProvider.value(value: prices),
      Provider.value(value: scryfall),
      Provider.value(value: notifications),
      Provider.value(value: camera),
      ChangeNotifierProvider.value(value: backup),
      Provider.value(value: updater),
    ],
    child: MaterialApp(
      title: 'CardWatch',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: const Locale('it'),
      supportedLocales: const [Locale('it')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (_, child) => AnnotatedRegion(
        value: SystemUiOverlayStyle.light.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.transparent,
          // Android metterebbe una fascia chiara: la disegna l'app.
          systemNavigationBarContrastEnforced: false,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
        child: _DarkButtonBar(child!),
      ),
      home: const HomeShell(),
    ),
  );
}

/// Fascia scura dietro i tasti di Android, sopra le liste che ci scorrono
/// sotto. Con i gesti lo spazio in basso e' minimo e non serve.
class _DarkButtonBar extends StatelessWidget {
  const _DarkButtonBar(this.child);

  static const _gestureHeight = 32;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.viewPaddingOf(context).bottom;
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        if (height > _gestureHeight)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: height,
            child: IgnorePointer(
              child: ColoredBox(color: AppColors.bar.withValues(alpha: 0.85)),
            ),
          ),
      ],
    );
  }
}
