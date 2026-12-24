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
      // Senza, con i tasti in basso Android mette una fascia chiara.
      builder: (_, child) => AnnotatedRegion(
        value: SystemUiOverlayStyle.light.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: AppColors.bar,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
        child: child!,
      ),
      home: const HomeShell(),
    ),
  );
}
