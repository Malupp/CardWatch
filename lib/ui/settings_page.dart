import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/library.dart';
import 'widgets/common.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  Future<void> _export(BuildContext context) async {
    final library = context.read<Library>();
    Uri? saved;
    final done = await guard(context, () async {
      final day = DateTime.now().toIso8601String().substring(0, 10);
      saved = await FilePicker.saveFile(
        fileName: 'cardwatch-$day.json',
        bytes: utf8.encode(await library.exportBackup()),
        mimeType: 'application/json',
      );
    });
    if (done && saved != null && context.mounted) {
      showMessage(context, 'Backup salvato');
    }
  }

  Future<void> _restore(BuildContext context) async {
    final library = context.read<Library>();
    PlatformFile? file;
    final picked = await guard(
      context,
      () async => file = await FilePicker.pickFile(),
    );
    if (!picked || file == null || !context.mounted) return;
    final confirmed = await confirm(
      context,
      title: 'Ripristinare il backup?',
      text: 'La raccolta attuale verrà sostituita da quella del file.',
      action: 'Ripristina',
    );
    if (!confirmed || !context.mounted) return;

    String message;
    try {
      await library.restoreBackup(utf8.decode(await file!.readAsBytes()));
      message = 'Backup ripristinato';
    } on FormatException {
      message = 'Il file non è un backup valido. Nulla è cambiato.';
    } catch (_) {
      message = 'Ripristino non riuscito. Nulla è cambiato.';
    }
    if (context.mounted) showMessage(context, message);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Impostazioni')),
    body: ListView(
      padding: EdgeInsets.only(bottom: bottomSpace(context)),
      children: [
        ListTile(
          leading: const Icon(Icons.save_alt),
          title: const Text('Salva un backup'),
          subtitle: const Text('Raccoglitori, carte e tracking in un file'),
          onTap: () => _export(context),
        ),
        ListTile(
          leading: const Icon(Icons.restore),
          title: const Text('Ripristina un backup'),
          subtitle: const Text('Sostituisce la raccolta attuale'),
          onTap: () => _restore(context),
        ),
        ListTile(
          leading: const Icon(Icons.description_outlined),
          title: const Text('Licenze'),
          onTap: () => showLicensePage(
            context: context,
            applicationName: 'CardWatch',
          ),
        ),
        const Padding(
          padding: EdgeInsets.all(20),
          child: Text(
            'Dati, prezzi e immagini Magic sono forniti da Scryfall. '
            'CardWatch non è prodotta né approvata da Scryfall o da '
            'Wizards of the Coast.',
            style: AppText.small,
          ),
        ),
      ],
    ),
  );
}

/// Aggiunge la licenza dei font a quelle mostrate dall'app.
void registerFontLicense() => LicenseRegistry.addLicense(() async* {
  yield LicenseEntryWithLineBreaks(
    ['Barlow'],
    await rootBundle.loadString('assets/fonts/OFL.txt'),
  );
});
