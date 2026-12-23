import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'app/app.dart';
import 'app/theme.dart';
import 'data/app_database.dart';
import 'data/library.dart';
import 'data/scryfall_client.dart';
import 'legacy/legacy_importer.dart';
import 'legacy/legacy_matcher.dart';
import 'ui/settings_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  registerFontLicense();
  runApp(const Bootstrap());
}

/// Apre il database e importa i dati della v1 prima di mostrare l'app.
class Bootstrap extends StatefulWidget {
  const Bootstrap({super.key});

  @override
  State<Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<Bootstrap> {
  final _scryfall = ScryfallClient();
  late Future<Library> _library = _open();

  Future<Library> _open() async {
    final db = await AppDatabase.open();
    try {
      await LegacyImporter(db, await SharedPreferences.getInstance()).run();
      final library = Library(db);
      await library.refresh();
      unawaited(_afterStart(library));
      return library;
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
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Library>(
    future: _library,
    builder: (context, snapshot) {
      final library = snapshot.data;
      if (library != null) {
        return CardWatchApp(library: library, scryfall: _scryfall);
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
                          onPressed: () => setState(() => _library = _open()),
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
