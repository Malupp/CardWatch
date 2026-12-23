import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'app/app.dart';
import 'app/theme.dart';
import 'data/app_database.dart';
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

typedef _Services = ({Library library, MarketPrices prices});

/// Apre il database e importa i dati della v1 prima di mostrare l'app.
class Bootstrap extends StatefulWidget {
  const Bootstrap({super.key});

  @override
  State<Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<Bootstrap> {
  final _scryfall = ScryfallClient();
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
      final services = _running = (library: library, prices: prices);
      unawaited(_afterStart(library));
      return services;
    } catch (_) {
      await db.close();
      rethrow;
    }
  }

  /// Lavori non essenziali: se falliscono, l'app resta utilizzabile.
  Future<void> _afterStart(Library library) async {
    try {
      // La v1 aveva registrato un controllo periodico che ora non esiste piu'.
      await Workmanager().cancelAll();
    } catch (error) {
      debugPrint('Annullamento dei controlli v1 non riuscito: $error');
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

  /// Aggiorna il listino se serve e salva i prezzi del giorno.
  Future<void> _refreshPrices() async {
    final services = _running;
    if (services == null) return;
    try {
      await services.prices.updateIfNeeded();
      if (services.prices.guide case final guide?) {
        await services.library.recordMarketPrices(guide);
      }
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
          scryfall: _scryfall,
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
