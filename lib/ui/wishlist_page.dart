import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/library.dart';
import '../data/market_prices.dart';
import '../domain/money.dart';
import '../domain/wishlist.dart';
import 'export_pdf.dart';
import 'search_page.dart';
import 'set_picker_page.dart';
import 'widgets/common.dart';
import 'wishlist_sheet.dart';
import 'wishlists_page.dart';

enum _WishlistAction { pdf, playtest, rename, delete }

class WishlistPage extends StatelessWidget {
  const WishlistPage({super.key, required this.wishlistId});

  final String wishlistId;

  Future<void> _run(
    BuildContext context,
    Wishlist wishlist,
    _WishlistAction action,
  ) async {
    final library = context.read<Library>();
    final navigator = Navigator.of(context);
    switch (action) {
      case _WishlistAction.pdf:
        await exportWith(
          context,
          (library, prices) => wishlistReport(wishlist, library, prices),
        );
      case _WishlistAction.playtest:
        await exportPlaytest(
          context,
          name: wishlist.name,
          cards: [
            for (final card in library.wishesIn(wishlist.id))
              if (missingCopies(card, library.ownedOf(card)) case final missing
                  when missing > 0)
                (card.printing, missing),
          ],
        );
      case _WishlistAction.rename:
        final name = await askName(
          context,
          title: 'Rinomina wishlist',
          initial: wishlist.name,
        );
        if (name == null || !context.mounted) return;
        await guard(context, () => library.renameWishlist(wishlist.id, name));
      case _WishlistAction.delete:
        final confirmed = await confirm(
          context,
          title: 'Eliminare la wishlist?',
          text: 'Le carte che possiedi restano nella raccolta.',
          action: 'Elimina',
        );
        if (!confirmed || !context.mounted) return;
        final deleted = await guard(
          context,
          () => library.deleteWishlist(wishlist.id),
        );
        if (deleted) navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<Library>();
    final prices = context.watch<MarketPrices>();
    final wishlist = library.wishlist(wishlistId);
    // E' appena stata eliminata e la pagina sta per chiudersi.
    if (wishlist == null) return const Scaffold();

    int missing(WishlistCard card) =>
        missingCopies(card, library.ownedOf(card)) > 0 ? 0 : 1;
    final all = library.wishesIn(wishlistId).toList();
    // Prima quelle da comprare, nell'ordine in cui sono state aggiunte.
    final cards = [
      ...all.where((card) => missing(card) == 0),
      ...all.where((card) => missing(card) == 1),
    ];
    final cost = costOf(cards, library, prices);

    void open(Widget page) => Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => page),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(wishlist.name, overflow: TextOverflow.ellipsis),
        actions: [
          PopupMenuButton<_WishlistAction>(
            tooltip: 'Altre azioni',
            onSelected: (action) => _run(context, wishlist, action),
            itemBuilder: (_) => [
              if (cards.isNotEmpty)
                const PopupMenuItem(
                  value: _WishlistAction.pdf,
                  child: Text('Esporta PDF'),
                ),
              if (cost.missingCopies > 0)
                const PopupMenuItem(
                  value: _WishlistAction.playtest,
                  child: Text('Carte di prova delle mancanti'),
                ),
              const PopupMenuItem(
                value: _WishlistAction.rename,
                child: Text('Rinomina'),
              ),
              const PopupMenuItem(
                value: _WishlistAction.delete,
                child: Text('Elimina'),
              ),
            ],
          ),
        ],
      ),
      body: ListView.builder(
        padding: EdgeInsets.fromLTRB(20, 8, 20, bottomSpace(context)),
        itemCount: cards.length + 1,
        itemBuilder: (context, index) {
          if (index > 0) {
            final card = cards[index - 1];
            return WishTile(
              card: card,
              onTap: () => showWishSheet(context, card.id),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (cards.isNotEmpty) _CostPanel(cost),
              const SizedBox(height: 14),
              Row(
                spacing: 10,
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => open(
                        SearchPage(
                          title: 'Aggiungi alla wishlist',
                          wishlistId: wishlistId,
                        ),
                      ),
                      child: const Text('Aggiungi carta'),
                    ),
                  ),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () =>
                          open(SetPickerPage(wishlistId: wishlistId)),
                      child: const Text('Aggiungi un set'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (cards.isEmpty)
                const EmptyMessage('Questa wishlist è ancora vuota.'),
            ],
          );
        },
      ),
    );
  }
}

class _CostPanel extends StatelessWidget {
  const _CostPanel(this.cost);

  final WishlistCost cost;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        cost.isUnknown ? 'n.d.' : formatCents(cost.missingCents),
        style: AppText.display,
      ),
      Text(
        cost.missingCopies == 0
            ? 'Hai tutte le carte'
            : 'Per le ${formatCount(cost.missingCopies)} copie che ti mancano',
        style: AppText.small.copyWith(fontSize: 15),
      ),
      const SizedBox(height: 4),
      Text(
        cost.isUnknown
            ? '${formatCount(cost.copies)} copie in tutto.'
            : 'Costo totale ${formatCents(cost.totalCents)} per '
                  '${formatCount(cost.copies)} copie. Tendenza Cardmarket, '
                  'spedizione esclusa.',
        style: AppText.small,
      ),
      if (cost.unpricedCopies > 0)
        Text(
          cost.unpricedCopies == 1
              ? '1 copia senza prezzo, esclusa dai costi'
              : '${formatCount(cost.unpricedCopies)} copie senza prezzo, '
                    'escluse dai costi',
          style: AppText.small.copyWith(color: AppColors.accent),
        ),
    ],
  );
}
