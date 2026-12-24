import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/theme.dart';
import '../data/library.dart';
import '../data/market_prices.dart';
import '../domain/card_attributes.dart';
import '../domain/money.dart';
import '../domain/owned_card.dart';
import '../domain/sale.dart';
import 'binders_page.dart';
import 'sale_terms_page.dart';
import 'widgets/card_tile.dart';
import 'widgets/common.dart';

/// Carte da vendere: tutte, quelle da sistemare o un raccoglitore.
const _everything = 'tutto';
const _unplaced = 'da sistemare';

/// Quanto si ricaverebbe vendendo in una volta sola. Non modifica nulla.
class SalePage extends StatefulWidget {
  const SalePage({super.key, this.binderId});

  final String? binderId;

  @override
  State<SalePage> createState() => _SalePageState();
}

class _SalePageState extends State<SalePage> {
  static const _termsKey = 'sale_terms';

  late String _scope = widget.binderId ?? _everything;
  SaleTerms _terms = const SaleTerms();

  @override
  void initState() {
    super.initState();
    _loadTerms();
  }

  Future<void> _loadTerms() async {
    final preferences = await SharedPreferences.getInstance();
    final saved = preferences.getString(_termsKey);
    if (saved == null || !mounted) return;
    setState(() => _terms = SaleTerms.fromJson(saved));
  }

  Future<void> _editTerms() async {
    final terms = await Navigator.push(
      context,
      MaterialPageRoute<SaleTerms>(builder: (_) => SaleTermsPage(_terms)),
    );
    if (terms == null || !mounted) return;
    setState(() => _terms = terms);
    await guard(context, () async {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_termsKey, terms.toJson());
    });
  }

  Iterable<OwnedCard> _cards(Library library) => switch (_scope) {
    _everything => library.cards,
    _unplaced => library.unplaced(),
    final binderId => library.cardsIn(binderId),
  };

  @override
  Widget build(BuildContext context) {
    final library = context.watch<Library>();
    final prices = context.watch<MarketPrices>();
    final sale = estimateSale(_cards(library), prices.ofCard, _terms);

    final source = switch (prices.guide) {
      null => 'Prezzi non ancora scaricati.',
      final guide => 'Tendenza Cardmarket, listino del ${formatDay(guide.day)}.',
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Simula una vendita')),
      body: ListView.builder(
        padding: EdgeInsets.fromLTRB(20, 8, 20, bottomSpace(context)),
        itemCount: sale.lines.length + 1,
        itemBuilder: (_, index) {
          if (index > 0) return _LineTile(sale.lines[index - 1]);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PickerField(
                title: 'Carte da vendere',
                options: {
                  _everything: 'Tutta la raccolta',
                  if (library.unplaced().isNotEmpty) _unplaced: 'Da sistemare',
                  for (final binder in library.binders) binder.id: binder.name,
                },
                selected: _scope,
                onSelected: (scope) => setState(() => _scope = scope),
              ),
              const SizedBox(height: 20),
              Text(formatCents(sale.netCents), style: AppText.display),
              Text(
                sale.copies == 0
                    ? sale.unpricedCopies > 0
                          ? 'Nessuna carta con un prezzo'
                          : 'Nessuna carta da vendere'
                    : 'Ricavo stimato per '
                          '${countLabel(sale.copies, 'carta', 'carte')}',
                style: AppText.small.copyWith(fontSize: 15),
              ),
              if (sale.unpricedCopies > 0)
                Text(
                  '${countLabel(sale.unpricedCopies, 'carta', 'carte')} '
                  'senza prezzo, fuori dalla stima',
                  style: AppText.small.copyWith(color: AppColors.accent),
                ),
              const SizedBox(height: 16),
              _Figure('Valore di mercato', formatCents(sale.marketCents)),
              _Figure('Prezzo di vendita', formatCents(sale.grossCents)),
              _Figure(
                'Commissioni ${_terms.feePercent}%',
                '- ${formatCents(sale.feeCents)}',
              ),
              if (sale.bulkCopies > 0)
                _Figure(
                  'Carte vendute in blocco',
                  countLabel(sale.bulkCopies, 'carta', 'carte'),
                ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: _editTerms,
                child: const Text('Cambia le condizioni'),
              ),
              const SizedBox(height: 12),
              Text(
                '$source È una stima: non considera spedizioni e tempi di vendita, e '
                'non modifica la raccolta.',
                style: AppText.small,
              ),
              const SizedBox(height: 18),
            ],
          );
        },
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        const SizedBox(width: 12),
        Text(value, style: AppText.strong),
      ],
    ),
  );
}

class _LineTile extends StatelessWidget {
  const _LineTile(this.line);

  final SaleLine line;

  @override
  Widget build(BuildContext context) => CardTile(
    printing: line.card.printing,
    smallImage: true,
    detail: [
      describeAttributes(
        condition: line.card.condition,
        isFoil: line.card.isFoil,
      ),
      if (line.isBulk) 'in blocco',
      if (line.copies > 1) '${line.copies} da ${formatCents(line.unitCents)}',
    ].where((text) => text.isNotEmpty).join(', '),
    trailing: Text(formatCents(line.cents), style: AppText.strong),
  );
}
