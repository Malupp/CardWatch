import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/card_camera.dart';
import '../data/card_identifier.dart';
import '../data/library.dart';
import '../data/scryfall_client.dart';
import '../domain/binder.dart';
import '../domain/card_attributes.dart';
import '../domain/card_reading.dart';
import '../domain/printing.dart';
import '../domain/thumbnail.dart';
import 'binders_page.dart';
import 'search_page.dart';
import 'widgets/card_image.dart';
import 'widgets/card_tile.dart';
import 'widgets/common.dart';

/// Aggiunge carte da una foto, una alla volta o una pagina intera.
class ScanPage extends StatefulWidget {
  const ScanPage({super.key, this.binderId});

  final String? binderId;

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  /// Disposizione delle carte nella foto, `null` per una carta sola.
  BinderFormat? _format;
  late String? _binderId = widget.binderId;
  String _condition = 'Near Mint';
  bool _busy = false;

  /// Carte dell'ultima foto, `null` prima di scattarla.
  List<IdentifiedCard>? _cards;
  final _excluded = <int>{};

  @override
  void initState() {
    super.initState();
    final binderId = widget.binderId;
    if (binderId != null) {
      _format = context.read<Library>().binder(binderId)?.format;
    }
  }

  Future<void> _capture({required bool fromGallery}) async {
    final camera = context.read<CardCamera>();
    final scryfall = context.read<ScryfallClient>();
    setState(() => _busy = true);
    String? problem;
    List<IdentifiedCard>? cards;
    CardPhoto? photo;
    try {
      photo = await camera.capture(fromGallery: fromGallery);
      if (photo != null) {
        cards = await identifyCards(
          readCards(
            photo.lines,
            columns: _format?.columns ?? 1,
            rows: _format?.rows ?? 1,
          ),
          photo: photo,
          scryfall: scryfall,
          thumbnailOf: _thumbnailOf,
        );
        if (cards.isEmpty) {
          cards = null;
          problem = 'Nella foto non ho letto nessuna carta. Riprova con più '
              'luce e senza riflessi.';
        }
      }
    } on ScryfallException catch (error) {
      problem = error.message;
    } catch (error) {
      debugPrint('Foto non letta: $error');
      problem = 'Non riesco a usare la foto. Controlla i permessi e riprova.';
    } finally {
      await photo?.close();
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (cards != null) {
        _cards = cards;
        _excluded.clear();
      }
    });
    if (problem != null) showMessage(context, problem);
  }

  static Future<Thumbnail?> _thumbnailOf(Printing printing) async {
    final url = printing.smallImageUrl;
    final bytes = url == null ? null : await loadCardImage(url);
    if (bytes == null) return null;
    try {
      return await decodeThumbnail(bytes);
    } catch (error) {
      debugPrint('Immagine non confrontabile: $error');
      return null;
    }
  }

  /// Per segnalare una carta letta male.
  Future<void> _copyText() async {
    await Clipboard.setData(
      ClipboardData(
        text: [
          for (final card in _cards!)
            'Tasca ${card.position + 1} (${card.matchedBy.name}): '
                '${card.printing?.id}\n${card.lines.join('\n')}',
        ].join('\n\n'),
      ),
    );
    if (mounted) showMessage(context, 'Testo copiato');
  }

  void _choose(int index) {
    final card = _cards![index];
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (pageContext) => SearchPage(
          title: 'Scegli la stampa',
          initialText: card.printing?.name ?? card.text,
          onPick: (Printing picked) {
            setState(() {
              _cards![index] = card.withPrinting(picked);
              _excluded.remove(index);
            });
            Navigator.pop(pageContext);
          },
        ),
      ),
    );
  }

  List<IdentifiedCard> get _chosen => [
    for (final (index, card) in _cards!.indexed)
      if (card.printing != null && !_excluded.contains(index)) card,
  ];

  Future<void> _save() async {
    final library = context.read<Library>();
    final chosen = _chosen;
    setState(() => _busy = true);
    var saved = 0;
    final done = await guard(context, () async {
      for (final card in chosen) {
        await library.addCard(
          printing: card.printing!,
          quantity: 1,
          isFoil: card.isFoil,
          language: card.language ?? 'it',
          condition: _condition,
          binderId: _binderId,
        );
        saved++;
      }
    });
    if (!mounted) return;
    setState(() {
      _busy = false;
      // Dopo un errore restano solo quelle da riprovare.
      _cards = done ? null : chosen.sublist(saved);
      _excluded.clear();
    });
    if (done) {
      showMessage(
        context,
        saved == 1 ? '1 carta aggiunta' : '$saved carte aggiunte',
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Scansiona')),
    body: _busy
        ? const Center(child: CircularProgressIndicator())
        : _cards == null
        ? _start(context)
        : _review(context, _cards!),
  );

  Widget _start(BuildContext context) => ListView(
    padding: EdgeInsets.fromLTRB(20, 12, 20, bottomSpace(context)),
    children: [
      LabeledField(
        label: 'Cosa fotografi',
        child: ChoiceRow<BinderFormat?>(
          options: {
            null: 'Una carta',
            for (final format in BinderFormat.values)
              format: 'Pagina ${format.label}',
          },
          selected: _format,
          onSelected: (format) => setState(() => _format = format),
        ),
      ),
      const SizedBox(height: 20),
      Text(
        _format == null
            ? 'Inquadra la carta intera, dritta e senza riflessi. In basso a '
                  'sinistra devono leggersi numero e set.'
            : 'Riempi la foto con la pagina, dritta e senza riflessi. Se le '
                  'buste riflettono, inclina la luce e non il telefono.',
        style: AppText.small.copyWith(fontSize: 15),
      ),
      const SizedBox(height: 8),
      const Text(
        'La foto viene letta sul telefono e non viene inviata. Le carte '
        'precedenti al 2014 non hanno il codice del set: la versione viene '
        'scelta confrontando le immagini.',
        style: AppText.small,
      ),
      const SizedBox(height: 24),
      FilledButton.icon(
        onPressed: () => _capture(fromGallery: false),
        icon: const Icon(Icons.photo_camera_outlined),
        label: const Text('Scatta una foto'),
      ),
      const SizedBox(height: 10),
      OutlinedButton(
        onPressed: () => _capture(fromGallery: true),
        child: const Text('Scegli dalla galleria'),
      ),
    ],
  );

  Widget _review(BuildContext context, List<IdentifiedCard> cards) {
    final binders = {
      for (final binder in context.watch<Library>().binders)
        if (binder.gameId == GameIds.magic) binder.id: binder.name,
    };
    final count = _chosen.length;
    return SafeArea(
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              children: [
                const Text(
                  'Controlla le carte. Toccane una per cambiare versione.',
                  style: AppText.small,
                ),
                const SizedBox(height: 10),
                for (final (index, card) in cards.indexed)
                  _tile(index, card),
                const SizedBox(height: 20),
                LabeledField(
                  label: 'Condizione',
                  child: ChoiceRow(
                    options: cardConditions,
                    selected: _condition,
                    onSelected: (value) => setState(() => _condition = value),
                  ),
                ),
                const SizedBox(height: 16),
                LabeledField(
                  label: 'Raccoglitore',
                  child: PickerField<String?>(
                    title: 'Raccoglitore',
                    options: {...binders, null: 'Scelgo dopo'},
                    selected: _binderId,
                    onSelected: (value) => setState(() => _binderId = value),
                  ),
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: _copyText,
                    child: const Text('Copia il testo letto'),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Column(
              children: [
                FilledButton(
                  onPressed: count == 0 ? null : _save,
                  child: Text(
                    'Aggiungi ${countLabel(count, 'carta', 'carte')}',
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _cards = null),
                  child: const Text("Scarta e rifai la foto"),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(int index, IdentifiedCard card) {
    final printing = card.printing;
    if (printing == null) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.help_outline, color: AppColors.accent),
        title: Text('Tasca ${card.position + 1}: non riconosciuta'),
        subtitle: Text(
          card.text.isEmpty ? 'Tocca per cercarla' : 'Ho letto "${card.text}"',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _choose(index),
      );
    }
    return CardTile(
      printing: printing,
      smallImage: true,
      detail: switch (card.matchedBy) {
        MatchedBy.code => cardLanguages[card.language],
        MatchedBy.image => "Versione scelta dall'immagine",
        MatchedBy.name => 'Controlla la versione',
      },
      highlightDetail: card.matchedBy == MatchedBy.name,
      trailing: Checkbox(
        value: !_excluded.contains(index),
        onChanged: (included) => setState(
          () => included! ? _excluded.remove(index) : _excluded.add(index),
        ),
      ),
      onTap: () => _choose(index),
    );
  }
}
