import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/app_updater.dart';
import '../app/auto_backup.dart';
import '../app/theme.dart';
import '../data/library.dart';
import 'widgets/common.dart';

Future<void> showUpdateDialog(BuildContext context, AppRelease release) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _UpdateDialog(release),
    );

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog(this.release);

  final AppRelease release;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  bool _working = false;
  double _progress = 0;
  String? _error;

  /// Gia' scaricato: se l'installazione viene annullata non si ripete.
  File? _apk;

  Future<void> _update() async {
    final updater = context.read<AppUpdater>();
    final backup = context.read<AutoBackup>();
    final library = context.read<Library>();
    setState(() {
      _working = true;
      _error = null;
    });
    if (!await backup.save(library)) {
      if (!mounted) return;
      final proceed = await confirm(
        context,
        title: 'Backup non riuscito',
        text:
            "L'aggiornamento conserva i dati, ma non sono riuscito a farne "
            'una copia. Puoi salvarla tu dalle impostazioni.',
        action: 'Aggiorna lo stesso',
      );
      if (!mounted) return;
      if (!proceed) {
        setState(() => _working = false);
        return;
      }
    }
    try {
      final apk = _apk ??= await updater.download(widget.release, (value) {
        if (!mounted) return false;
        setState(() => _progress = value);
        return true;
      });
      if (apk == null) return;
      await updater.install(apk);
    } catch (error) {
      debugPrint('Aggiornamento non riuscito: $error');
      _error = 'Aggiornamento non riuscito. Controlla la rete e riprova.';
    }
    if (mounted) setState(() => _working = false);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('CardWatch ${widget.release.version}'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.release.notes),
          const SizedBox(height: 14),
          const Text(
            'La raccolta resta al suo posto. Prima di aggiornare ne salvo '
            'comunque una copia in Download/CardWatch.',
            style: AppText.small,
          ),
          if (_working) ...[
            const SizedBox(height: 14),
            LinearProgressIndicator(value: _progress == 0 ? null : _progress),
          ],
          if (_error case final error?) ...[
            const SizedBox(height: 14),
            Text(error, style: const TextStyle(color: AppColors.accent)),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(_working ? 'Annulla' : 'Più tardi'),
      ),
      TextButton(
        onPressed: _working ? null : _update,
        child: const Text('Aggiorna'),
      ),
    ],
  );
}
