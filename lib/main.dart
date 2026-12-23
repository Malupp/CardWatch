import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'app/app_updater.dart';
import 'app/auto_backup.dart';
import 'app/device.dart';
import 'app/price_check.dart';
import 'app/price_notifications.dart';
import 'app/theme.dart';
import 'data/app_database.dart';
import 'data/card_camera.dart';
import 'data/cardmarket_linker.dart';
import 'data/library.dart';
import 'data/market_prices.dart';
import 'data/scryfall_client.dart';
import 'legacy/legacy_importer.dart';
import 'legacy/legacy_matcher.dart';
import 'ui/settings_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  registerFontLicense();
  runApp(const Bootstrap());
}

typedef _Services = ({
  Library library,
  MarketPrices prices,
  AutoBackup backup,
  AppUpdater updater,
});

/// Apre il database e importa i dati della v1 prima di mostrare l'app.
class Bootstrap extends StatefulWidget {
  const Bootstrap({super.key});

  @override
  State<Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<Bootstrap> {
  final _scryfall = ScryfallClient();
  final _notifications = PriceNotifications();
  late Future<_Services> _services = _open();
  _Services? _running;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refreshPrices);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<_Services> _open() async {
    final db = await AppDatabase.open();
    try {
      final preferences = await SharedPreferences.getInstance();
      await LegacyImporter(db, preferences).run();
      final library = Library(db);
      await library.refresh();
      final prices = MarketPrices(preferences: preferences);
      await prices.load();
      final device = Device();
      final services = _running = (
        library: library,
        prices: prices,
        backup: AutoBackup(device, preferences: preferences),
        updater: AppUpdater(device, preferences: preferences),
      );
      unawaited(_afterStart(services));
      return services;
    } catch (_) {
      await db.close();
      rethrow;
    }
  }

  /// Lavori non essenziali: se falliscono, l'app resta utilizzabile.
  Future<void> _afterStart(_Services services) async {
    final library = services.library;
    await services.backup.saveIfDue(library);
    try {
      await schedulePriceCheck(await SharedPreferences.getInstance());
    } catch (error) {
      debugPrint('Controllo in background non registrato: $error');
    }
    try {
      await matchLegacyPrintings(library, _scryfall);
    } catch (error) {
      debugPrint('Abbinamento a Scryfall rimandato: $error');
    }
    try {
      await linkCardmarketIds(library, _scryfall);
    } catch (error) {
      debugPrint('Abbinamento a Cardmarket rimandato: $error');
    }
    await _refreshPrices();
  }

  Future<void> _refreshPrices() async {
    final services = _running;
    if (services == null) return;
    try {
      // Con l'app aperta gli obiettivi raggiunti si vedono in home: qui
      // serve solo a non notificarli di nuovo piu' tardi.
      await checkPrices(services.library, services.prices);
    } catch (error) {
      debugPrint('Prezzi non aggiornati: $error');
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_Services>(
    future: _services,
    builder: (context, snapshot) {
      if (snapshot.data case final services?) {
        return CardWatchApp(
          library: services.library,
          prices: services.prices,
          notifications: _notifications,
          scryfall: _scryfall,
          camera: CardCamera(),
          backup: services.backup,
          updater: services.updater,
        );
      }
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: Scaffold(
          body: Center(
            child: snapshot.hasError
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Non riesco ad aprire la raccolta. '
                          'I tuoi dati non sono stati cancellati.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text('${snapshot.error}', style: AppText.small),
                        const SizedBox(height: 24),
                        FilledButton(
                          onPressed: () => setState(() => _services = _open()),
                          child: const Text('Riprova'),
                        ),
                      ],
                    ),
                  )
                : const CircularProgressIndicator(),
          ),
        ),
      );
    },
  );
}
