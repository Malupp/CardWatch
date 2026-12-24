import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/library.dart';
import '../domain/card_attributes.dart';
import '../domain/card_filter.dart';
import '../domain/owned_card.dart';
import 'binders_page.dart';
import 'widgets/card_image.dart';
import 'widgets/common.dart';

enum BulkKind {
  binders('Raccoglitori'),
  cards('Carte'),
  wishlists('Wishlist');

  const BulkKind(this.label);

  final String label;
}

/// Scelta di piu' elementi da eliminare insieme.
class BulkDeletePage extends StatefulWidget {
  const BulkDeletePage({
    super.key,
    this.kind,
    this.selected = const {},
    this.cardsOf,
  });

  /// Con `null` lo sceglie l'utente.
  final BulkKind? kind;

  /// Elementi gia' scelti.
  final Set<String> selected;

  /// Limita le carte, per esempio a quelle di un raccoglitore.
  final Iterable<OwnedCard> Function(Library library)? cardsOf;

  @override
  State<BulkDeletePage> createState() => _BulkDeletePageState();
}

typedef _Item = ({String id, String title, String detail, OwnedCard? card});

class _BulkDeletePageState extends State<BulkDeletePage> {
  late var _kind = widget.kind ?? BulkKind.binders;
  late final _selected = {...widget.selected};
  final _filter = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  List<_Item> _items(Library library) => switch (_kind) {
    BulkKind.binders => [
      for (final binder in library.binders)
        (
          id: binder.id,
          title: binder.name,
          detail: countLabel(library.copiesIn(binder.id), 'carta', 'carte'),
          card: null,
        ),
    ],
    BulkKind.wishlists => [
      for (final wishlist in library.wishlists)
        (
          id: wishlist.id,
          title: wishlist.name,
          detail: countLabel(
            library.wishesIn(wishlist.id).length,
            'carta',
            'carte',
          ),
          card: null,
        ),
    ],
    BulkKind.cards => [
      for (final card in _cards(library))
        (
          id: card.id,
          title: card.printing.name,
          detail: [
            card.printing.setName,
            describeAttributes(
              language: card.language,
              condition: card.condition,
              isFoil: card.isFoil,
            ),
            countLabel(card.quantity, 'copia', 'copie'),
          ].join(', '),
          card: card,
        ),
    ],
  };

  Iterable<OwnedCard> _cards(Library library) {
    final cards = widget.cardsOf?.call(library) ?? library.cards;
    final filter = CardFilter(_filter.text);
    return filter.isEmpty ? cards : cards.where(filter.matches);
  }

  void _toggle(String id) => setState(() {
    if (!_selected.remove(id)) _selected.add(id);
  });

  /// Restituisce `null` se l'utente annulla, altrimenti dice se eliminare
  /// anche le carte dei raccoglitori.
  Future<bool?> _ask(Library library) async {
    final count = _selected.length;
    switch (_kind) {
      case BulkKind.binders:
        final copies = _selected.fold(
          0,
          (sum, id) => sum + library.copiesIn(id),
        );
        final title =
            'Eliminare ${countLabel(count, 'raccoglitore', 'raccoglitori')}?';
        if (copies > 0) return _askCards(title, copies);
        final confirmed = await confirm(
          context,
          title: title,
          text: count == 1 ? 'È vuoto.' : 'Sono vuoti.',
          action: 'Elimina',
        );
        return confirmed ? false : null;
      case BulkKind.cards:
        final copies = _selected.fold(
          0,
          (sum, id) => sum + (library.card(id)?.quantity ?? 0),
        );
        final confirmed = await confirm(
          context,
          title: 'Eliminare ${countLabel(count, 'carta', 'carte')}?',
          text:
              'Dalla raccolta '
              '${copies == 1 ? 'sparisce 1 copia' : 'spariscono ${countLabel(copies, 'copia', 'copie')}'}.',
          action: 'Elimina',
        );
        return confirmed ? true : null;
      case BulkKind.wishlists:
        final confirmed = await confirm(
          context,
          title: 'Eliminare $count wishlist?',
          text: 'Le carte che possiedi restano nella raccolta.',
          action: 'Elimina',
        );
        return confirmed ? false : null;
    }
  }

  Future<bool?> _askCards(String title, int copies) => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(
        'Dentro ${copies == 1 ? "c'è 1 carta" : 'ci sono ${countLabel(copies, 'carta', 'carte')}'}. '
        'Se le tieni, tornano da sistemare.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annulla'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Tieni le carte'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Elimina anche le carte'),
        ),
      ],
    ),
  );

  Future<void> _delete() async {
    final library = context.read<Library>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final withCards = await _ask(library);
    if (withCards == null || !mounted) return;

    final ids = {..._selected};
    final done = switch (_kind) {
      BulkKind.binders => countLabel(
        ids.length,
        'raccoglitore eliminato',
        'raccoglitori eliminati',
      ),
      BulkKind.cards => countLabel(
        ids.length,
        'carta eliminata',
        'carte eliminate',
      ),
      BulkKind.wishlists => countLabel(
        ids.length,
        'wishlist eliminata',
        'wishlist eliminate',
      ),
    };
    setState(() => _busy = true);
    late final String before;
    final deleted = await guard(context, () async {
      before = await library.exportBackup();
      switch (_kind) {
        case BulkKind.binders:
          await library.deleteBinders(ids, withCards: withCards);
        case BulkKind.cards:
          await library.removeCards(ids);
        case BulkKind.wishlists:
          await library.deleteWishlists(ids);
      }
    });
    if (!deleted) {
      if (mounted) setState(() => _busy = false);
      return;
    }
    navigator.pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(done),
          duration: const Duration(seconds: 8),
          persist: false,
          action: SnackBarAction(
            label: 'Ripristina',
            textColor: AppColors.ground,
            onPressed: () async {
              try {
                await library.restoreBackup(before);
              } catch (error) {
                debugPrint('Ripristino non riuscito: $error');
                messenger.showSnackBar(
                  const SnackBar(content: Text('Ripristino non riuscito')),
                );
              }
            },
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final items = _items(context.watch<Library>());
    final allSelected =
        items.isNotEmpty && items.every((item) => _selected.contains(item.id));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Elimina'),
        actions: [
          if (items.isNotEmpty && !_busy)
            TextButton(
              onPressed: () => setState(() {
                final ids = [for (final item in items) item.id];
                allSelected ? _selected.removeAll(ids) : _selected.addAll(ids);
              }),
              child: Text(allSelected ? 'Nessuno' : 'Seleziona tutto'),
            ),
        ],
      ),
      body: _busy
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: Column(
                children: [
                  if (widget.kind == null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: ChoiceRow(
                          options: {
                            for (final kind in BulkKind.values)
                              kind: kind.label,
                          },
                          selected: _kind,
                          onSelected: (kind) => setState(() {
                            _kind = kind;
                            _selected.clear();
                          }),
                        ),
                      ),
                    ),
                  if (_kind == BulkKind.cards)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                      child: FilterField(
                        controller: _filter,
                        hint: 'Filtra per nome, set, lingua o foil',
                        autofocus: false,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  Expanded(
                    child: items.isEmpty
                        ? const EmptyMessage('Qui non c\'è nulla.')
                        : ListView.builder(
                            itemCount: items.length,
                            itemBuilder: (_, index) => _tile(items[index]),
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _selected.isEmpty ? null : _delete,
                        child: Text(
                          _selected.isEmpty
                              ? 'Scegli cosa eliminare'
                              : 'Elimina '
                                    '${countLabel(_selected.length, 'elemento', 'elementi')}',
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _tile(_Item item) => CheckboxListTile(
    key: ValueKey(item.id),
    value: _selected.contains(item.id),
    onChanged: (_) => _toggle(item.id),
    controlAffinity: ListTileControlAffinity.leading,
    title: Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis),
    subtitle: Text(item.detail),
    secondary: switch (item.card) {
      null => null,
      final card => SizedBox(
        width: 40,
        child: CardImage(card.printing, small: true),
      ),
    },
  );
}
