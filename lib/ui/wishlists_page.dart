import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/library.dart';
import '../data/market_prices.dart';
import '../domain/money.dart';
import '../domain/printing.dart';
import '../domain/wishlist.dart';
import 'binders_page.dart';
import 'bulk_delete_page.dart';
import 'widgets/card_tile.dart';
import 'widgets/common.dart';
import 'wishlist_page.dart';
import 'wishlist_sheet.dart';

/// Costo di una wishlist con i prezzi e la raccolta attuali.
WishlistCost costOf(
  Iterable<WishlistCard> cards,
  Library library,
  MarketPrices prices,
) => wishlistCost(
  cards,
  priceOf: (card) => prices.of(card.printing, isFoil: card.isFoil),
  ownedOf: library.ownedOf,
);

/// Carte ancora da comprare scese al prezzo obiettivo.
List<WishlistCard> reachedTargets(Library library, MarketPrices prices) => [
  for (final card in library.wishlistCards)
    if (card.isTargetReached(prices.of(card.printing, isFoil: card.isFoil)) &&
        missingCopies(card, library.ownedOf(card)) > 0)
      card,
];

/// Chiede un nome. Restituisce `null` se l'utente annulla.
Future<String?> askName(
  BuildContext context, {
  required String title,
  String initial = '',
}) => showDialog<String>(
  context: context,
  builder: (_) => _NameDialog(title: title, initial: initial),
);

class WishlistsPage extends StatelessWidget {
  const WishlistsPage({super.key});

  Future<void> _create(BuildContext context) async {
    final library = context.read<Library>();
    final navigator = Navigator.of(context);
    final name = await askName(context, title: 'Nuova wishlist');
    if (name == null || !context.mounted) return;
    String? id;
    final created = await guard(
      context,
      () async => id = await library.createWishlist(
        gameId: GameIds.magic,
        name: name,
      ),
    );
    if (!created) return;
    await navigator.push(
      MaterialPageRoute<void>(builder: (_) => WishlistPage(wishlistId: id!)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<Library>();
    final prices = context.watch<MarketPrices>();
    final reached = reachedTargets(library, prices);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        Row(
          children: [
            const Expanded(child: Text('Wishlist', style: AppText.display)),
            RoundButton(
              icon: Icons.add,
              tooltip: 'Nuova wishlist',
              primary: true,
              onPressed: () => _create(context),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (library.wishlists.isEmpty)
          const EmptyMessage(
            'Crea una wishlist per sapere quanto costa completare una '
            'collezione e ricevere un avviso quando i prezzi scendono.',
          ),
        if (reached.isNotEmpty) ...[
          const Text('Al prezzo obiettivo', style: AppText.strong),
          const SizedBox(height: 8),
          for (final card in reached)
            WishTile(card: card, onTap: () => showWishSheet(context, card.id)),
          const SizedBox(height: 22),
        ],
        for (final wishlist in library.wishlists)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _WishlistRow(
              wishlist: wishlist,
              cost: costOf(library.wishesIn(wishlist.id), library, prices),
            ),
          ),
      ],
    );
  }
}

class _WishlistRow extends StatelessWidget {
  const _WishlistRow({required this.wishlist, required this.cost});

  final Wishlist wishlist;
  final WishlistCost cost;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    borderRadius: BorderRadius.circular(12),
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      title: Text(wishlist.name, style: AppText.strong),
      subtitle: Text(switch (cost) {
        WishlistCost(copies: 0) => 'Vuota',
        WishlistCost(missingCopies: 0) => 'Completa',
        _ =>
          'Ne mancano ${formatCount(cost.missingCopies)} su '
              '${countLabel(cost.copies, 'carta', 'carte')}',
      }),
      trailing: cost.missingCopies == 0
          ? null
          : Text(
              cost.isUnknown ? 'n.d.' : formatCents(cost.missingCents),
              style: AppText.strong,
            ),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => WishlistPage(wishlistId: wishlist.id),
        ),
      ),
      onLongPress: () => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => BulkDeletePage(
            kind: BulkKind.wishlists,
            selected: {wishlist.id},
          ),
        ),
      ),
    ),
  );
}

/// Carta desiderata, con prezzo, obiettivo e copie mancanti.
class WishTile extends StatelessWidget {
  const WishTile({super.key, required this.card, required this.onTap});

  final WishlistCard card;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final owned = context.watch<Library>().ownedOf(card);
    final price = context.watch<MarketPrices>().of(
      card.printing,
      isFoil: card.isFoil,
    );
    final missing = missingCopies(card, owned);
    final reached = missing > 0 && card.isTargetReached(price);
    final status = missing == 0
        ? "Ce l'hai"
        : card.quantity == 1
        ? null
        : 'Ne mancano $missing su ${card.quantity}';
    final target = card.targetCents == null
        ? null
        : 'Obiettivo ${formatCents(card.targetCents!)}';
    final detail = [if (card.isFoil) 'Foil', ?status, ?target].join(', ');
    final main = price?.main;
    return Opacity(
      opacity: missing == 0 ? 0.55 : 1,
      child: CardTile(
        printing: card.printing,
        detail: detail.isEmpty ? null : detail,
        highlightDetail: reached,
        trailing: Text(
          main == null ? 'n.d.' : formatCents(main),
          style: AppText.strong,
        ),
        onTap: onTap,
      ),
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.initial});

  final String title;
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _text.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _text,
      autofocus: true,
      maxLength: 40,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(hintText: 'Nome'),
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annulla'),
      ),
      TextButton(onPressed: _submit, child: const Text('Salva')),
    ],
  );
}
