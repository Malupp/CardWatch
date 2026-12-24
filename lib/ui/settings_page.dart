import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/app_updater.dart';
import '../app/auto_backup.dart';
import '../app/theme.dart';
import '../data/library.dart';
import '../data/market_prices.dart';
import '../domain/money.dart';
import 'bulk_delete_page.dart';
import 'credits_page.dart';
import 'feedback_page.dart';
import 'update_dialog.dart';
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

  Future<void> _updatePrices(BuildContext context) async {
    final prices = context.read<MarketPrices>();
    final library = context.read<Library>();
    final updated = await prices.update();
    if (updated) await library.recordMarketPrices(prices.guide!);
    if (context.mounted) {
      showMessage(
        context,
        updated ? 'Prezzi aggiornati' : prices.error ?? 'Download in corso',
      );
    }
  }

  Future<void> _checkUpdate(BuildContext context) async {
    AppRelease? release;
    String? problem;
    try {
      release = await context.read<AppUpdater>().check();
    } catch (error) {
      debugPrint('Aggiornamenti non controllati: $error');
      problem = 'Non riesco a controllare. Riprova più tardi.';
    }
    if (!context.mounted) return;
    if (release != null) {
      await showUpdateDialog(context, release);
    } else {
      showMessage(context, problem ?? "Hai già l'ultima versione");
    }
  }

  static String _pricesStatus(MarketPrices prices) {
    if (prices.updating) return 'Download in corso';
    final guide = prices.guide;
    if (guide == null) {
      return prices.waitingForWifi
          ? 'Aspetto il Wi-Fi. Tocca per scaricarli ora'
          : prices.error ?? 'Non ancora scaricati';
    }
    final megabytes = (guide.sourceSize / 1e6).toStringAsFixed(1);
    return 'Listino del ${formatDay(guide.day)}, '
        '${guide.productCount} prodotti, '
        '${megabytes.replaceAll('.', ',')} MB'
        '${prices.waitingForWifi ? '\nAspetto il Wi-Fi per aggiornarlo' : ''}'
        '${prices.error == null ? '' : '\n${prices.error}'}';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Impostazioni')),
    body: ListView(
      padding: EdgeInsets.only(bottom: bottomSpace(context)),
      children: [
        Consumer<MarketPrices>(
          builder: (context, prices, _) => Column(
            children: [
              ListTile(
                leading: const Icon(Icons.euro),
                title: const Text('Aggiorna i prezzi Cardmarket'),
                subtitle: Text(_pricesStatus(prices)),
                onTap: prices.updating ? null : () => _updatePrices(context),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.sync),
                title: const Text('Aggiorna ogni giorno'),
                subtitle: const Text(
                  'Anche in background. Serve per gli avvisi',
                ),
                value: prices.automatic,
                onChanged: prices.setAutomatic,
              ),
              SwitchListTile(
                secondary: const Icon(Icons.signal_cellular_alt),
                title: const Text('Usa anche la rete mobile'),
                subtitle: const Text(
                  'Quasi 30 MB al giorno. Se è spento aspetta il Wi-Fi',
                ),
                value: prices.automatic && prices.mobileData,
                onChanged: prices.automatic ? prices.setMobileData : null,
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 18, 16, 4),
          child: Text(
            'Raccoglitori, carte e wishlist sono salvati su questo telefono: '
            'CardWatch non li invia a nessun server. Se cancelli i dati '
            "dell'app o la disinstalli li ritrovi solo con un backup. "
            'Conservane uno anche fuori dal telefono.',
            style: AppText.small,
          ),
        ),
        Consumer<AutoBackup>(
          builder: (_, backup, _) => backup.isAvailable
              ? SwitchListTile(
                  secondary: const Icon(Icons.history),
                  title: const Text('Backup automatico'),
                  subtitle: Text(
                    'Ogni settimana in Download/CardWatch, da Android 10. '
                    '${switch (backup.lastDay) {
                      null => 'Nessuna copia finora',
                      final day => 'Ultima copia: ${formatDay(day)}',
                    }}',
                  ),
                  value: backup.isEnabled,
                  onChanged: backup.setEnabled,
                )
              : const SizedBox.shrink(),
        ),
        ListTile(
          leading: const Icon(Icons.save_alt),
          title: const Text('Salva un backup'),
          subtitle: const Text('Raccoglitori, carte e wishlist in un file'),
          onTap: () => _export(context),
        ),
        ListTile(
          leading: const Icon(Icons.restore),
          title: const Text('Ripristina un backup'),
          subtitle: const Text('Sostituisce la raccolta attuale'),
          onTap: () => _restore(context),
        ),
        ListTile(
          leading: const Icon(Icons.delete_sweep_outlined),
          title: const Text('Elimina più elementi'),
          subtitle: const Text('Raccoglitori, carte o wishlist insieme'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const BulkDeletePage()),
          ),
        ),
        if (context.read<AppUpdater>().isAvailable)
          ListTile(
            leading: const Icon(Icons.system_update_alt),
            title: const Text('Cerca aggiornamenti'),
            subtitle: Text('Versione ${context.read<AppUpdater>().version}'),
            onTap: () => _checkUpdate(context),
          ),
        ListTile(
          leading: const Icon(Icons.chat_bubble_outline),
          title: const Text('Segnalazioni e idee'),
          subtitle: const Text('Un problema o qualcosa da aggiungere'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const FeedbackPage()),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.favorite_border),
          title: const Text('Crediti'),
          subtitle: const Text('Chi ha fatto l\'app, fonti e licenze'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const CreditsPage()),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
            switch (context.read<AppUpdater>().version) {
              '' => 'CardWatch, versione di prova',
              final version => 'CardWatch $version',
            },
            textAlign: TextAlign.center,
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
