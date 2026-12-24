import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/library.dart';
import '../data/market_prices.dart';
import '../domain/money.dart';
import '../domain/owned_card.dart';
import '../domain/valuation.dart';
import 'binder_page.dart';
import 'binders_page.dart';
import 'card_sheet.dart';
import 'export_pdf.dart';
import 'sale_page.dart';
import 'widgets/card_tile.dart';
import 'widgets/common.dart';
import 'widgets/value_chart.dart';

/// Quanto vale la raccolta, in totale, per raccoglitore e per carta.
class ValuePage extends StatefulWidget {
  const ValuePage({super.key});

  @override
  State<ValuePage> createState() => _ValuePageState();
}

class _ValuePageState extends State<ValuePage> {
  static const _topCount = 20;

  late final Future<List<MarketPoint>> _history = context
      .read<Library>()
      .marketHistory();

  @override
  Widget build(BuildContext context) {
    final library = context.watch<Library>();
    final prices = context.watch<MarketPrices>();
    final guide = prices.guide;
    final total = valuate(library.cards, prices.ofCard);

    int valueOf(OwnedCard card) =>
        (prices.ofCard(card)?.main ?? 0) * card.quantity;
    final top = library.cards.where((card) => valueOf(card) > 0).toList()
      ..sort((a, b) => valueOf(b).compareTo(valueOf(a)));

    return Scaffold(
      appBar: AppBar(title: const Text('Valore')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 8, 20, bottomSpace(context)),
        children: [
          Text(formatCents(total.cents), style: AppText.display),
          Text(
            guide == null
                ? 'Prezzi non ancora scaricati'
                : 'Tendenza Cardmarket, listino del ${formatDay(guide.day)}. '
                      'Non considera lingua e condizione.',
            style: AppText.small,
          ),
          if (total.missingCopies > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                total.missingCopies == 1
                    ? '1 carta senza prezzo, esclusa dal totale'
                    : '${formatCount(total.missingCopies)} carte senza prezzo, '
                          'escluse dal totale',
                style: AppText.small.copyWith(color: AppColors.accent),
              ),
            ),
          if (library.cards.isNotEmpty) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(builder: (_) => const SalePage()),
                  ),
                  child: const Text('Simula una vendita'),
                ),
                OutlinedButton(
                  onPressed: () => exportWith(context, collectionReport),
                  child: const Text('Esporta PDF'),
                ),
              ],
            ),
          ],
          const SizedBox(height: 22),
          const Text('Andamento delle carte che hai oggi', style: AppText.strong),
          const SizedBox(height: 8),
          FutureBuilder(
            future: _history,
            builder: (_, snapshot) => snapshot.hasData
                ? ValueChart(valueHistory(library.cards, snapshot.data!))
                : const SizedBox(height: 40),
          ),
          if (library.binders.isNotEmpty) ...[
            const SizedBox(height: 26),
            const Text('Per raccoglitore', style: AppText.strong),
            for (final binder in library.binders)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(binder.name),
                subtitle: Text(
                  countLabel(library.copiesIn(binder.id), 'carta', 'carte'),
                ),
                trailing: Text(
                  formatCents(
                    valuate(library.cardsIn(binder.id), prices.ofCard).cents,
                  ),
                  style: AppText.strong,
                ),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => BinderPage(binderId: binder.id),
                  ),
                ),
              ),
          ],
          if (top.isNotEmpty) ...[
            const SizedBox(height: 20),
            const Text('Carte di maggior valore', style: AppText.strong),
            const SizedBox(height: 8),
            for (final card in top.take(_topCount))
              CardTile(
                printing: card.printing,
                detail: card.quantity > 1
                    ? '${card.quantity} da '
                          '${formatCents(prices.ofCard(card)!.main!)}'
                    : null,
                trailing: Text(
                  formatCents(valueOf(card)),
                  style: AppText.strong,
                ),
                onTap: () => showCardSheet(context, card.id),
              ),
          ],
        ],
      ),
    );
  }
}
