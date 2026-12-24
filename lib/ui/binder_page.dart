import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/library.dart';
import '../data/market_prices.dart';
import '../domain/binder.dart';
import '../domain/card_filter.dart';
import '../domain/money.dart';
import '../domain/owned_card.dart';
import '../domain/valuation.dart';
import 'binder_form_page.dart';
import 'binders_page.dart';
import 'bulk_delete_page.dart';
import 'card_sheet.dart';
import 'export_pdf.dart';
import 'sale_page.dart';
import 'search_page.dart';
import 'widgets/card_image.dart';
import 'widgets/common.dart';

enum _BinderAction { edit, sale, pdf, playtest, delete }

/// Collega un risultato della ricerca alla sua tasca.
String foundHeroTag(String cardId) => 'trovata $cardId';

/// Raccoglitore aperto. Le carte si spostano trascinandole (pressione lunga)
/// oppure toccando prima la carta e poi la tasca.
class BinderPage extends StatefulWidget {
  const BinderPage({super.key, required this.binderId, this.foundId});

  final String binderId;

  /// Carta cercata: il raccoglitore si apre alla sua pagina e la evidenzia.
  final String? foundId;

  @override
  State<BinderPage> createState() => _BinderPageState();
}

class _BinderPageState extends State<BinderPage> {
  late final PageController _pages;
  late int _page;

  /// Pagina verso cui si sta girando.
  int? _turningTo;
  String? _selectedId;

  /// Carta trovata, evidenziata per qualche istante.
  late String? _highlightId = widget.foundId;
  Timer? _highlightTimer;

  final _searchText = TextEditingController();
  bool _searching = false;

  /// Risultato su cui si e' posizionati.
  int _match = 0;

  @override
  void initState() {
    super.initState();
    final library = context.read<Library>();
    final slot = library.card(widget.foundId ?? '')?.slot ?? 0;
    _page = library.binder(widget.binderId)?.format.pageOf(slot) ?? 0;
    _pages = PageController(initialPage: _page);
    if (_highlightId != null) {
      _highlightTimer = Timer(
        const Duration(milliseconds: 2500),
        () => setState(() => _highlightId = null),
      );
    }
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    _searchText.dispose();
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
    _BinderAction.delete => Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => BulkDeletePage(
          kind: BulkKind.cards,
          cardsOf: (library) => library.cardsIn(binder.id),
        ),
      ),
    ),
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

  /// Carte del raccoglitore che corrispondono, nell'ordine delle tasche.
  /// `null` se non si sta cercando nulla.
  List<OwnedCard>? _matches(Library library) {
    final filter = CardFilter(_searchText.text);
    if (!_searching || filter.isEmpty) return null;
    return library.cardsIn(widget.binderId).where(filter.matches).toList()
      ..sort((a, b) => a.slot!.compareTo(b.slot!));
  }

  void _closeSearch() => setState(() {
    _searching = false;
    _searchText.clear();
  });

  /// Va al risultato [index], ricominciando da capo dopo l'ultimo.
  void _showMatch(int index) {
    final library = context.read<Library>();
    final matches = _matches(library);
    setState(() {
      _selectedId = null;
      _match = matches == null || matches.isEmpty ? 0 : index % matches.length;
    });
    if (matches == null || matches.isEmpty) return;
    _goTo(
      library.binder(widget.binderId)!.format.pageOf(matches[_match].slot!),
    );
  }

  void _goTo(int page) {
    if (!_pages.hasClients) return;
    final current = _pages.page!.round();
    if (page == current) return;
    // Da lontano si sfoglia solo l'ultima pagina.
    if ((page - current).abs() > 1) {
      _pages.jumpToPage(page > current ? page - 1 : page + 1);
    }
    final duration = motion(context, 300);
    if (duration == Duration.zero) {
      _pages.jumpToPage(page);
    } else {
      _pages.animateToPage(page, duration: duration, curve: Curves.easeOut);
    }
  }

  Future<void> _choosePage(int pageCount) async {
    final page = await showDialog<int>(
      context: context,
      builder: (_) => _PageDialog(pageCount),
    );
    if (page != null && mounted) _goTo(page);
  }

  Future<void> _turn(int delta, int pageCount) async {
    // Tocchi ravvicinati si sommano, anche se la pagina sta ancora girando.
    final from = _turningTo ?? _page;
    final target = (from + delta).clamp(0, pageCount - 1);
    if (target == from) return;
    _turningTo = target;
    await _pages.animateToPage(
      target,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
    if (_turningTo == target) _turningTo = null;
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
    final matches = _matches(library);
    final match = matches == null || matches.isEmpty
        ? null
        : matches[min(_match, matches.length - 1)];

    final title = Column(
      key: const ValueKey('titolo'),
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
    );

    return PopScope(
      canPop: !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeSearch();
      },
      child: Scaffold(
        appBar: AppBar(
          title: AnimatedSwitcher(
            duration: motion(context, 220),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SizeTransition(
                sizeFactor: animation,
                axis: Axis.horizontal,
                alignment: Alignment.centerRight,
                child: child,
              ),
            ),
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.centerLeft,
              children: [...previous, ?current],
            ),
            child: _searching
                ? FilterField(
                    key: const ValueKey('ricerca'),
                    controller: _searchText,
                    hint: 'Cerca in ${binder.name}',
                    onChanged: (_) => _showMatch(0),
                  )
                : title,
          ),
          toolbarHeight: 12 + MediaQuery.textScalerOf(context).scale(56),
          actions: [
            if (_searching)
              IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'Chiudi ricerca',
                onPressed: _closeSearch,
              )
            else ...[
              if (slots.isNotEmpty)
                IconButton(
                  icon: const Icon(Icons.search),
                  tooltip: 'Cerca nel raccoglitore',
                  onPressed: () => setState(() {
                    _searching = true;
                    _match = 0;
                  }),
                ),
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
                    PopupMenuItem(
                      value: _BinderAction.delete,
                      child: Text('Elimina più carte'),
                    ),
                  ],
                ],
              ),
            ],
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
                    // Prepara le pagine vicine: girando sono gia' pronte.
                    allowImplicitScrolling: true,
                    itemCount: pageCount,
                    onPageChanged: (page) => setState(() => _page = page),
                    itemBuilder: (_, page) => _PocketGrid(
                      format: binder.format,
                      firstSlot: page * binder.format.slotsPerPage,
                      slots: slots,
                      selectedId: _selectedId,
                      foundIds: matches == null
                          ? null
                          : {for (final card in matches) card.id},
                      focusedId: match?.id ?? _highlightId,
                      heroId: widget.foundId,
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
                    Flexible(
                      child: TextButton(
                        onPressed: () => _choosePage(pageCount),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.text,
                          textStyle: AppText.strong.copyWith(
                            fontFamily: 'Barlow',
                            fontSize: 16,
                          ),
                        ),
                        child: Text(
                          'Pagina ${min(_page, pageCount - 1) + 1} '
                          'di $pageCount',
                        ),
                      ),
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
                      selected == null && _searching
                          ? _MatchHeader(
                              query: _searchText.text,
                              card: match,
                              index: match == null ? 0 : matches!.indexOf(match),
                              count: matches?.length ?? 0,
                              page: match == null
                                  ? 0
                                  : binder.format.pageOf(match.slot!) + 1,
                              onShow: _showMatch,
                            )
                          : selected == null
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
                      // Con la tastiera aperta lo spazio serve alla pagina.
                      if (tray.isNotEmpty && !_searching) ...[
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
      ),
    );
  }
}

/// Risultato corrente, con i pulsanti per passare agli altri.
class _MatchHeader extends StatelessWidget {
  const _MatchHeader({
    required this.query,
    required this.card,
    required this.index,
    required this.count,
    required this.page,
    required this.onShow,
  });

  final String query;
  final OwnedCard? card;
  final int index;
  final int count;
  final int page;
  final ValueChanged<int> onShow;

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
                card?.printing.name ??
                    (query.trim().isEmpty
                        ? 'Cerca una carta'
                        : 'Nessuna carta trovata'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.strong.copyWith(fontSize: 16),
              ),
              Text(
                card == null
                    ? 'Nome in inglese, set, numero, lingua o foil'
                    : '${index + 1} di $count, pagina $page',
                style: AppText.small,
              ),
            ],
          ),
        ),
        if (count > 1) ...[
          RoundButton(
            icon: Icons.keyboard_arrow_up,
            tooltip: 'Risultato precedente',
            onPressed: () => onShow(index - 1),
          ),
          RoundButton(
            icon: Icons.keyboard_arrow_down,
            tooltip: 'Risultato successivo',
            onPressed: () => onShow(index + 1),
          ),
        ],
      ],
    ),
  );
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
    required this.foundIds,
    required this.focusedId,
    required this.heroId,
    required this.onTap,
    required this.onDrop,
  });

  final BinderFormat format;
  final int firstSlot;
  final Map<int, OwnedCard> slots;
  final String? selectedId;

  /// Carte che corrispondono alla ricerca: le altre si spengono.
  final Set<String>? foundIds;

  /// Carta in risalto fra quelle trovate.
  final String? focusedId;
  final String? heroId;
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
      builder: (context, hovering, _) {
        if (card != null) {
          final focused = card.id == focusedId;
          return AnimatedScale(
            scale: focused ? 1.06 : 1,
            duration: motion(context, 300),
            curve: Curves.easeOutBack,
            child: AnimatedOpacity(
              opacity: foundIds?.contains(card.id) ?? true ? 1 : 0.18,
              duration: motion(context, 200),
              child: _DraggableCard(
                key: ValueKey('tasca $slot'),
                card: card,
                selected:
                    card.id == selectedId || focused || hovering.isNotEmpty,
                heroTag: card.id == heroId ? foundHeroTag(card.id) : null,
                onTap: () => onTap(slot, card),
              ),
            ),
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
    this.heroTag,
  });

  final OwnedCard card;
  final bool selected;
  final VoidCallback onTap;
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final image = _CardWithCount(
      card: card,
      selected: selected,
      heroTag: heroTag,
    );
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
  const _CardWithCount({
    required this.card,
    required this.selected,
    this.heroTag,
  });

  final OwnedCard card;
  final bool selected;
  final String? heroTag;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: cardAspectRatio,
    child: CardOutline(
      visible: selected,
      child: Stack(
        fit: StackFit.expand,
        children: [
          switch (heroTag) {
            null => CardImage(card.printing),
            final tag => Hero(tag: tag, child: CardImage(card.printing)),
          },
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

/// Chiede a quale pagina andare. Restituisce l'indice, che parte da zero.
class _PageDialog extends StatefulWidget {
  const _PageDialog(this.pageCount);

  final int pageCount;

  @override
  State<_PageDialog> createState() => _PageDialogState();
}

class _PageDialogState extends State<_PageDialog> {
  final _text = TextEditingController();
  bool _invalid = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final page = int.tryParse(_text.text.trim());
    if (page == null || page < 1 || page > widget.pageCount) {
      setState(() => _invalid = true);
      return;
    }
    Navigator.pop(context, page - 1);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Vai alla pagina'),
    content: TextField(
      controller: _text,
      autofocus: true,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        hintText: 'Da 1 a ${widget.pageCount}',
        errorText: _invalid ? 'Scrivi un numero da 1 a ${widget.pageCount}' : null,
      ),
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annulla'),
      ),
      TextButton(onPressed: _submit, child: const Text('Vai')),
    ],
  );
}
