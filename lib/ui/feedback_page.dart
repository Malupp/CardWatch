import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/app_updater.dart';
import '../app/theme.dart';
import 'widgets/common.dart';

enum FeedbackKind {
  problem('Problema'),
  idea('Idea');

  const FeedbackKind(this.label);

  final String label;
}

/// Segnalazione pronta da pubblicare su GitHub.
///
/// L'app non la crea da sola: servirebbe un token dentro l'APK, che chiunque
/// potrebbe estrarre e usare.
class FeedbackIssue {
  FeedbackIssue({
    required this.kind,
    required String text,
    required this.version,
    required this.system,
  }) : text = text.trim();

  static const maxLength = 1500;
  static const _titleLength = 70;

  final FeedbackKind kind;
  final String text;
  final String version;
  final String system;

  String get title {
    final line = text.split('\n').first.trim();
    final short = line.characters.length > _titleLength
        ? '${line.characters.take(_titleLength)}…'
        : line;
    return '[${kind.label}] $short';
  }

  String get body => '$text\n\n---\nCardWatch $version\n$system';

  Uri get uri => Uri.https('github.com', '/Malupp/CardWatch/issues/new', {
    'title': title,
    'body': body,
  });
}

class FeedbackPage extends StatefulWidget {
  const FeedbackPage({super.key});

  @override
  State<FeedbackPage> createState() => _FeedbackPageState();
}

class _FeedbackPageState extends State<FeedbackPage> {
  final _text = TextEditingController();
  var _kind = FeedbackKind.problem;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  FeedbackIssue _issue() {
    final version = context.read<AppUpdater>().version;
    return FeedbackIssue(
      kind: _kind,
      text: _text.text,
      version: version.isEmpty ? 'di prova' : version,
      system:
          '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
    );
  }

  Future<void> _copy() async {
    final issue = _issue();
    await Clipboard.setData(
      ClipboardData(text: '${issue.title}\n\n${issue.body}'),
    );
    if (mounted) showMessage(context, 'Testo copiato');
  }

  @override
  Widget build(BuildContext context) {
    final empty = _text.text.trim().isEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Segnalazioni e idee')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 12, 20, bottomSpace(context)),
        children: [
          ChoiceRow(
            options: {
              for (final kind in FeedbackKind.values) kind: kind.label,
            },
            selected: _kind,
            onSelected: (kind) => setState(() => _kind = kind),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _text,
            minLines: 5,
            maxLines: 12,
            maxLength: FeedbackIssue.maxLength,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: switch (_kind) {
                FeedbackKind.problem =>
                  'Cosa stavi facendo e cosa è successo?',
                FeedbackKind.idea => 'Cosa ti piacerebbe trovare nell\'app?',
              },
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: empty
                ? null
                : () => openLink(context, _issue().uri.toString()),
            icon: const Icon(Icons.open_in_new),
            label: const Text('Continua su GitHub'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: empty ? null : _copy,
            icon: const Icon(Icons.copy),
            label: const Text('Copia il testo'),
          ),
          const SizedBox(height: 16),
          const Text(
            'Su GitHub trovi la segnalazione già scritta: serve un account '
            'gratuito e sarà pubblica, quindi non metterci dati personali. '
            'Se non hai un account copia il testo e mandamelo. Si aggiungono '
            'solo la versione dell\'app e quella del sistema.',
            style: AppText.small,
          ),
        ],
      ),
    );
  }
}
