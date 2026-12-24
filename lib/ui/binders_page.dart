import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/library.dart';
import '../data/market_prices.dart';
import '../domain/binder.dart';
import '../domain/money.dart';
import '../domain/valuation.dart';
import 'binder_form_page.dart';
import 'binder_page.dart';
import 'bulk_delete_page.dart';
import 'collection_search_page.dart';
import 'review_page.dart';
import 'settings_page.dart';
import 'unplaced_page.dart';
import 'value_page.dart';
import 'widgets/binder_cover.dart';
import 'widgets/common.dart';
import 'wishlists_page.dart';

String countLabel(int count, String one, String many) =>
    '${formatCount(count)} ${count == 1 ? one : many}';

/// Home: tutti i raccoglitori.
class BindersPage extends StatelessWidget {
  const BindersPage({super.key});

  @override
  Widget build(BuildContext context) {
    final library = context.watch<Library>();
    final prices = context.watch<MarketPrices>();
    final unplaced = library.unplacedCopies();
    final review = library.toReview.length;
    final reached = reachedTargets(library, prices).length;
    // Spazio per nome e conteggio, che crescono con il testo del telefono.
    final captionHeight = 8 + MediaQuery.textScalerOf(context).scale(44);

    void open(Widget page) => Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => page),
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Una parola sola: meglio piu' piccola che spezzata.
                  const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Raccoglitori', style: AppText.display),
                  ),
                  Text(
                    '${countLabel(library.totalCopies, 'carta', 'carte')} '
                    'in tutto',
                    style: AppText.small.copyWith(fontSize: 15),
                  ),
                ],
              ),
            ),
            if (library.cards.isNotEmpty) ...[
              RoundButton(
                icon: Icons.search,
                tooltip: 'Cerca nella raccolta',
                onPressed: () => open(const CollectionSearchPage()),
              ),
              const SizedBox(width: 6),
            ],
            RoundButton(
              icon: Icons.tune,
              tooltip: 'Impostazioni',
              onPressed: () => open(const SettingsPage()),
            ),
          ],
        ),
        const SizedBox(height: 18),
        if (library.cards.isNotEmpty) ...[
          _ValueBar(
            prices: prices,
            cents: valuate(library.cards, prices.ofCard).cents,
            onOpen: () => open(const ValuePage()),
          ),
          const SizedBox(height: 12),
        ],
        if (reached > 0) ...[
          NoticeBar(
            icon: Icons.bookmark_border,
            text:
                '${countLabel(reached, 'carta', 'carte')} '
                'al prezzo obiettivo',
            onTap: () => open(
              const Scaffold(body: SafeArea(child: WishlistsPage())),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (unplaced > 0) ...[
          NoticeBar(
            icon: Icons.style_outlined,
            text: '${countLabel(unplaced, 'carta', 'carte')} da sistemare',
            onTap: () => open(const UnplacedPage()),
          ),
          const SizedBox(height: 12),
        ],
        if (review > 0) ...[
          NoticeBar(
            icon: Icons.help_outline,
            text:
                '${countLabel(review, 'stampa importata', 'stampe importate')} '
                'da confermare',
            onTap: () => open(const ReviewPage()),
          ),
          const SizedBox(height: 12),
        ],
        const SizedBox(height: 6),
        GridView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 220,
            mainAxisSpacing: 18,
            crossAxisSpacing: 16,
            mainAxisExtent: 196 + captionHeight,
          ),
          children: [
            for (final binder in library.binders)
              _BinderTile(
                binder: binder,
                copies: library.copiesIn(binder.id),
                cents: valuate(
                  library.cardsIn(binder.id),
                  prices.ofCard,
                ).cents,
                onTap: () => open(BinderPage(binderId: binder.id)),
                onLongPress: () => open(
                  BulkDeletePage(
                    kind: BulkKind.binders,
                    selected: {binder.id},
                  ),
                ),
              ),
            _NewBinderTile(
              bottomSpace: captionHeight,
              onTap: () => open(const BinderFormPage()),
            ),
          ],
        ),
        if (library.binders.isEmpty && library.cards.isEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              const Text(
                'La tua raccolta resta su questo telefono. Per non perderla '
                'salva ogni tanto un backup dalle impostazioni.',
                style: AppText.small,
              ),
              TextButton(
                onPressed: () => open(const SettingsPage()),
                child: const Text('Ho già un backup'),
              ),
            ],
          ),
      ],
    );
  }
}

/// Valore della raccolta, o lo stato del download dei prezzi.
class _ValueBar extends StatelessWidget {
  const _ValueBar({
    required this.prices,
    required this.cents,
    required this.onOpen,
  });

  final MarketPrices prices;
  final int cents;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final ready = prices.guide != null;
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        title: Text(ready ? 'Valore della raccolta' : 'Prezzi Cardmarket'),
        subtitle: ready
            ? null
            : Text(
                prices.updating
                    ? 'Download in corso'
                    : prices.waitingForWifi
                    ? 'Aspetto il Wi-Fi. Tocca per scaricarli ora'
                    : prices.error ?? 'Tocca per scaricarli',
              ),
        trailing: ready
            ? Text(
                formatCents(cents),
                style: AppText.strong.copyWith(fontSize: 20),
              )
            : prices.updating
            ? const SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              )
            : const Icon(Icons.refresh),
        onTap: ready
            ? onOpen
            : prices.updating
            ? null
            : prices.update,
      ),
    );
  }
}

class _BinderTile extends StatelessWidget {
  const _BinderTile({
    required this.binder,
    required this.copies,
    required this.cents,
    required this.onTap,
    required this.onLongPress,
  });

  final Binder binder;
  final int copies;
  final int cents;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    onLongPress: onLongPress,
    borderRadius: BorderRadius.circular(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: SizedBox(
            width: double.infinity,
            child: BinderCoverView(cover: binder.cover, name: binder.name),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          binder.name,
          style: AppText.strong,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        Text(
          cents == 0
              ? 'Magic, ${countLabel(copies, 'carta', 'carte')}'
              : '${countLabel(copies, 'carta', 'carte')}, '
                    '${formatCents(cents)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.small,
        ),
      ],
    ),
  );
}

class _NewBinderTile extends StatelessWidget {
  const _NewBinderTile({required this.bottomSpace, required this.onTap});

  final double bottomSpace;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: bottomSpace),
    child: OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.text,
        side: const BorderSide(color: AppColors.outline, width: 2),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.horizontal(
            left: Radius.circular(5),
            right: Radius.circular(14),
          ),
        ),
      ),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.add, color: AppColors.accent, size: 30),
          SizedBox(height: 8),
          Text(
            'Nuovo raccoglitore',
            textAlign: TextAlign.center,
            style: AppText.strong,
          ),
        ],
      ),
    ),
  );
}
