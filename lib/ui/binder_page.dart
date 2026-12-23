import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/library.dart';
import '../data/market_prices.dart';
import '../domain/binder.dart';
import '../domain/money.dart';
import '../domain/owned_card.dart';
import '../domain/valuation.dart';
import 'binder_form_page.dart';
import 'binders_page.dart';
import 'card_sheet.dart';
import 'export_pdf.dart';
import 'sale_page.dart';
import 'search_page.dart';
import 'widgets/card_image.dart';
import 'widgets/common.dart';

enum _BinderAction { edit, sale, pdf, playtest }

/// Raccoglitore aperto. Le carte si spostano trascinandole (pressione lunga)
/// oppure toccando prima la carta e poi la tasca.
class BinderPage extends StatefulWidget {
  const BinderPage({super.key, required this.binderId});

  final String binderId;

  @override
  State<BinderPage> createState() => _BinderPageState();
}

class _BinderPageState extends State<BinderPage> {
  final _pages = PageController();
  int _page = 0;
  String? _selectedId;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _place(String cardId, int slot) {
    setState(() => _selectedId = null);
    final library = context.read<Library>();
    return guard(context, () => library.place(cardId, widget.binderId, slot));
  }

  Future<void> _unplace(String cardId) {
    setState(() => _selectedId = null);
    final library = context.read<Library>();
    return guard(context, () => library.unplace(cardId));
  }

  void _tapSlot(int slot, OwnedCard? card) {
    final selected = _selectedId;
    if (selected == null) {
      if (card == null) {
        _addCard(slot: slot);
      } else {
        setState(() => _selectedId = card.id);
      }
    } else if (card?.id == selected) {
      setState(() => _selectedId = null);
    } else {
      _place(selected, slot);
    }
  }

  void _addCard({int? slot}) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => SearchPage(binderId: widget.binderId, slot: slot),
    ),
  );

  Future<void> _run(Binder binder, _BinderAction action) => switch (action) {
    _BinderAction.edit => _edit(binder),
    _BinderAction.sale => Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => SalePage(binderId: binder.id)),
    ),
    _BinderAction.pdf => exportWith(
      context,
      (library, prices) => binderReport(binder, library, prices),
    ),
    _BinderAction.playtest => _exportPlaytest(binder),
  };

  /// Una copia di ogni carta, nell'ordine delle tasche.
  Future<void> _exportPlaytest(Binder binder) {
    final cards = context.read<Library>().cardsIn(binder.id).toList()
      ..sort((a, b) => a.slot!.compareTo(b.slot!));
    return exportPlaytest(
      context,
      name: binder.name,
      cards: [for (final card in cards) (card.printing, 1)],
    );
  }

  Future<void> _edit(Binder binder) async {
    final firstSlot = _page * binder.format.slotsPerPage;
    final library = context.read<Library>();
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => BinderFormPage(binder: binder)),
    );
    final updated = library.binder(binder.id);
    if (!mounted || updated == null || !_pages.hasClients) return;
    // Con un formato diverso resta visibile la stessa zona.
    _pages.jumpToPage(updated.format.pageOf(firstSlot));
  }

  void _turn(int delta, int pageCount) {
    final target = (_page + delta).clamp(0, pageCount - 1);
    if (target == _page) return;
    _pages.animateToPage(
      target,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<Library>();
    final binder = library.binder(widget.binderId);
    // Il raccoglitore e' appena stato eliminato e la pagina sta per chiudersi.
    if (binder == null) return const Scaffold();

    final prices = context.watch<MarketPrices>();
    final value = valuate(library.cardsIn(binder.id), prices.ofCard);
    final slots = library.slotsOf(binder.id);
    final tray = library.unplaced(gameId: binder.gameId);
    final lastSlot = slots.keys.fold(-1, max);
    // C'e' sempre una pagina vuota in fondo per continuare a riempire.
    final pageCount = lastSlot < 0 ? 1 : binder.format.pageOf(lastSlot) + 2;
    final selected = _selectedId == null ? null : library.card(_selectedId!);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(binder.name, overflow: TextOverflow.ellipsis),
            Text(
              'Magic, '
              '${countLabel(library.copiesIn(binder.id), 'carta', 'carte')}'
              '${value.cents == 0 ? '' : ', ${formatCents(value.cents)}'}',
              overflow: TextOverflow.ellipsis,
              style: AppText.small.copyWith(fontFamily: 'Barlow'),
            ),
          ],
        ),
        toolbarHeight: 12 + MediaQuery.textScalerOf(context).scale(56),
        actions: [
          RoundButton(
            icon: Icons.add,
            tooltip: 'Aggiungi carta',
            primary: true,
            onPressed: _addCard,
          ),
          PopupMenuButton<_BinderAction>(
            tooltip: 'Altre azioni',
            onSelected: (action) => _run(binder, action),
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: _BinderAction.edit,
                child: Text('Modifica raccoglitore'),
              ),
              if (slots.isNotEmpty) ...const [
                PopupMenuItem(
                  value: _BinderAction.sale,
                  child: Text('Simula una vendita'),
                ),
                PopupMenuItem(
                  value: _BinderAction.pdf,
                  child: Text('Esporta PDF'),
                ),
                PopupMenuItem(
                  value: _BinderAction.playtest,
                  child: Text('Carte di prova'),
                ),
              ],
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ColoredBox(
                color: AppColors.page,
                child: PageView.builder(
                  controller: _pages,
                  itemCount: pageCount,
                  onPageChanged: (page) => setState(() => _page = page),
                  itemBuilder: (_, page) => _PocketGrid(
                    format: binder.format,
                    firstSlot: page * binder.format.slotsPerPage,
                    slots: slots,
                    selectedId: _selectedId,
                    onTap: _tapSlot,
                    onDrop: _place,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _TurnButton(
                    icon: Icons.chevron_left,
                    tooltip: 'Pagina precedente',
                    enabled: _page > 0,
                    onTurn: () => _turn(-1, pageCount),
                  ),
                  Text(
                    'Pagina ${min(_page, pageCount - 1) + 1} di $pageCount',
                    style: AppText.strong.copyWith(fontSize: 16),
                  ),
                  _TurnButton(
                    icon: Icons.chevron_right,
                    tooltip: 'Pagina successiva',
                    enabled: _page < pageCount - 1,
                    onTurn: () => _turn(1, pageCount),
                  ),
                ],
              ),
            ),
            DragTarget<String>(
              onWillAcceptWithDetails: (details) =>
                  library.card(details.data)?.isPlaced ?? false,
              onAcceptWithDetails: (details) => _unplace(details.data),
              builder: (_, hovering, _) => Container(
                width: double.infinity,
                color: hovering.isEmpty ? AppColors.bar : AppColors.surface,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    selected == null
                        ? _TrayHeader(
                            count: library.unplacedCopies(
                              gameId: binder.gameId,
                            ),
                            empty: tray.isEmpty && slots.isEmpty,
                          )
                        : _SelectionHeader(
                            card: selected,
                            onUnplace: selected.isPlaced
                                ? () => _unplace(selected.id)
                                : null,
                            onDetails: () {
                              setState(() => _selectedId = null);
                              showCardSheet(context, selected.id);
                            },
                          ),
                    if (tray.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 100,
                        child: ListView.separated(
                          // Spazio per il contorno della carta scelta.
                          padding: const EdgeInsets.all(4),
                          scrollDirection: Axis.horizontal,
                          itemCount: tray.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 10),
                          itemBuilder: (_, index) {
                            final card = tray[index];
                            return _DraggableCard(
                              card: card,
                              selected: card.id == _selectedId,
                              onTap: () => setState(
                                () => _selectedId = card.id == _selectedId
                                    ? null
                                    : card.id,
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrayHeader extends StatelessWidget {
  const _TrayHeader({required this.count, required this.empty});

  final int count;
  final bool empty;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          empty
              ? 'Raccoglitore vuoto'
              : count == 0
              ? 'Tutto in ordine'
              : 'Da sistemare ($count)',
          style: AppText.strong.copyWith(fontSize: 16),
        ),
        Text(
          empty
              ? 'Tocca una tasca per aggiungere una carta'
              : 'Tieni premuta una carta per trascinarla',
          style: AppText.small,
        ),
      ],
    ),
  );
}

class _SelectionHeader extends StatelessWidget {
  const _SelectionHeader({
    required this.card,
    required this.onUnplace,
    required this.onDetails,
  });

  final OwnedCard card;
  final VoidCallback? onUnplace;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                card.printing.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.strong.copyWith(fontSize: 16),
              ),
              const Text('Tocca la tasca dove metterla', style: AppText.small),
            ],
          ),
        ),
        TextButton(onPressed: onDetails, child: const Text('Dettagli')),
        if (onUnplace != null)
          TextButton(onPressed: onUnplace, child: const Text('Togli')),
      ],
    ),
  );
}

class _PocketGrid extends StatelessWidget {
  const _PocketGrid({
    required this.format,
    required this.firstSlot,
    required this.slots,
    required this.selectedId,
    required this.onTap,
    required this.onDrop,
  });

  final BinderFormat format;
  final int firstSlot;
  final Map<int, OwnedCard> slots;
  final String? selectedId;
  final void Function(int slot, OwnedCard? card) onTap;
  final void Function(String cardId, int slot) onDrop;

  static const _gap = 8.0;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(12),
    child: LayoutBuilder(
      builder: (context, box) {
        // La tasca piu' grande che fa entrare tutta la pagina nello schermo.
        final byWidth =
            (box.maxWidth - _gap * (format.columns - 1)) / format.columns;
        final byHeight =
            (box.maxHeight - _gap * (format.rows - 1)) /
            format.rows *
            cardAspectRatio;
        final width = max(0.0, min(byWidth, byHeight));
        final height = width / cardAspectRatio;
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: _gap,
          children: [
            for (var row = 0; row < format.rows; row++)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: _gap,
                children: [
                  for (var column = 0; column < format.columns; column++)
                    SizedBox(
                      width: width,
                      height: height,
                      child: _pocket(
                        firstSlot + row * format.columns + column,
                        width,
                      ),
                    ),
                ],
              ),
          ],
        );
      },
    ),
  );

  Widget _pocket(int slot, double width) {
    final card = slots[slot];
    final position = slot - firstSlot + 1;
    return DragTarget<String>(
      onWillAcceptWithDetails: (details) => details.data != card?.id,
      onAcceptWithDetails: (details) => onDrop(details.data, slot),
      builder: (_, hovering, _) {
        if (card != null) {
          return _DraggableCard(
            key: ValueKey('tasca $slot'),
            card: card,
            selected: card.id == selectedId || hovering.isNotEmpty,
            onTap: () => onTap(slot, card),
          );
        }
        final active = selectedId != null || hovering.isNotEmpty;
        return Semantics(
          button: true,
          label: 'Tasca $position, vuota',
          excludeSemantics: true,
          onTap: () => onTap(slot, null),
          child: Material(
            key: ValueKey('tasca $slot'),
            color: AppColors.bar,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(cardCornerRadius(width)),
              side: BorderSide(
                color: hovering.isNotEmpty
                    ? AppColors.accent
                    : active
                    ? AppColors.outline
                    : AppColors.bar,
                width: hovering.isNotEmpty ? 3 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onTap(slot, null),
              child: Center(
                child: Icon(
                  active ? Icons.arrow_downward : Icons.add,
                  color: active ? AppColors.accent : AppColors.outline,
                  size: 22,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DraggableCard extends StatelessWidget {
  const _DraggableCard({
    super.key,
    required this.card,
    required this.selected,
    required this.onTap,
  });

  final OwnedCard card;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final image = _CardWithCount(card: card, selected: selected);
    return LongPressDraggable<String>(
      data: card.id,
      delay: const Duration(milliseconds: 250),
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: FractionalTranslation(
        translation: const Offset(-0.5, -0.7),
        child: SizedBox(width: 100, child: CardImage(card.printing)),
      ),
      childWhenDragging: Opacity(opacity: 0.3, child: image),
      child: Semantics(
        button: true,
        selected: selected,
        label:
            '${card.printing.name}, '
            '${countLabel(card.quantity, 'copia', 'copie')}',
        excludeSemantics: true,
        onTap: onTap,
        child: GestureDetector(onTap: onTap, child: image),
      ),
    );
  }
}

class _CardWithCount extends StatelessWidget {
  const _CardWithCount({required this.card, required this.selected});

  final OwnedCard card;
  final bool selected;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: cardAspectRatio,
    child: CardOutline(
      visible: selected,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CardImage(card.printing),
          if (card.quantity > 1)
            Positioned(
              right: 3,
              // Sopra il bordo inferiore, dove sono artista e copyright.
              bottom: 14,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(
                  color: AppColors.ground,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  'x${card.quantity}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Freccia che gira pagina al tocco o quando ci si ferma sopra trascinando.
class _TurnButton extends StatefulWidget {
  const _TurnButton({
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTurn,
  });

  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTurn;

  @override
  State<_TurnButton> createState() => _TurnButtonState();
}

class _TurnButtonState extends State<_TurnButton> {
  Timer? _timer;

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DragTarget<String>(
    onWillAcceptWithDetails: (_) {
      _stop();
      _timer = Timer.periodic(
        const Duration(milliseconds: 700),
        (_) => widget.onTurn(),
      );
      // Rilasciare qui non sposta la carta.
      return false;
    },
    onLeave: (_) => _stop(),
    builder: (_, _, rejected) {
      if (rejected.isEmpty) _stop();
      return RoundButton(
        icon: widget.icon,
        tooltip: widget.tooltip,
        onPressed: widget.enabled ? widget.onTurn : null,
      );
    },
  );
}
