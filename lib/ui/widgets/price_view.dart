import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/theme.dart';
import '../../data/library.dart';
import '../../data/market_prices.dart';
import '../../domain/money.dart';
import '../../domain/printing.dart';
import '../../domain/valuation.dart';
import 'value_chart.dart';

/// Prezzo principale: tendenza Cardmarket o, se manca, prezzo di Scryfall.
class MainPrice extends StatelessWidget {
  const MainPrice({
    super.key,
    required this.printing,
    required this.isFoil,
    this.fallbackCents,
  });

  final Printing printing;
  final bool isFoil;
  final int? fallbackCents;

  @override
  Widget build(BuildContext context) {
    final price = context.watch<MarketPrices>().of(printing, isFoil: isFoil);
    final (cents, label) = switch (price) {
      final price? when price.trend != null => (
        price.trend,
        'Tendenza Cardmarket',
      ),
      final price? when price.main != null => (price.main, 'Media Cardmarket'),
      _ when !isFoil && fallbackCents != null => (
        fallbackCents,
        'Prezzo di oggi da Scryfall',
      ),
      _ => (null, isFoil ? 'Prezzo foil non disponibile' : 'Senza prezzo'),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (cents != null)
          Text(
            formatCents(cents),
            style: AppText.strong.copyWith(fontSize: 24, height: 1.2),
          ),
        Text(label, style: AppText.small),
      ],
    );
  }
}

/// Medie, minimo e provenienza dei dati Cardmarket.
class PriceDetails extends StatelessWidget {
  const PriceDetails({super.key, required this.printing, required this.isFoil});

  final Printing printing;
  final bool isFoil;

  @override
  Widget build(BuildContext context) {
    final prices = context.watch<MarketPrices>();
    final price = prices.of(printing, isFoil: isFoil);
    final guide = prices.guide;
    if (price == null || guide == null) return const SizedBox.shrink();

    Widget figure(String label, int? cents) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.small),
          Text(cents == null ? 'n.d.' : formatCents(cents), style: AppText.strong),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              figure('Media 30 gg', price.average30),
              figure('Media generale', price.average),
              figure('Offerta minima', price.lowest),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Fonte: Cardmarket, listino del ${formatDay(guide.day)}. '
            'Non distingue lingua e condizione. La media generale può essere '
            'falsata da poche vendite anomale.',
            style: AppText.small.copyWith(fontSize: 13),
          ),
        ],
      ),
    );
  }
}

/// Andamento del prezzo di una carta, da quando se ne hanno almeno due.
class PriceTrend extends StatefulWidget {
  const PriceTrend({super.key, required this.cardmarketId, required this.isFoil});

  final int cardmarketId;
  final bool isFoil;

  @override
  State<PriceTrend> createState() => _PriceTrendState();
}

class _PriceTrendState extends State<PriceTrend> {
  late final Future<List<MarketPoint>> _history = context
      .read<Library>()
      .marketHistory(widget.cardmarketId);

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _history,
    builder: (_, snapshot) {
      final points = [
        for (final point in snapshot.data ?? const <MarketPoint>[])
          if ((widget.isFoil ? point.foilCents : point.cents) case final cents?)
            (day: point.day, cents: cents),
      ];
      // Senza almeno due giorni non c'e' un andamento da mostrare.
      if (points.length < 2) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: ValueChart(points),
      );
    },
  );
}
