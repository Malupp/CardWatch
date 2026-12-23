import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/library.dart';
import '../data/market_prices.dart';
import '../data/scryfall_client.dart';
import '../domain/money.dart';
import 'widgets/common.dart';

/// Scelta di un set da aggiungere per intero a una wishlist.
class SetPickerPage extends StatefulWidget {
  const SetPickerPage({super.key, required this.wishlistId});

  final String wishlistId;

  @override
  State<SetPickerPage> createState() => _SetPickerPageState();
}

class _SetPickerPageState extends State<SetPickerPage> {
  late Future<List<CardSet>> _sets = _load();
  String _filter = '';

  Future<List<CardSet>> _load() => context.read<ScryfallClient>().sets();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Aggiungi un set')),
    body: FutureBuilder(
      future: _sets,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _LoadError(
            error: snapshot.error!,
            onRetry: () => setState(() => _sets = _load()),
          );
        }
        final sets = snapshot.data;
        if (sets == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final filter = _filter.trim().toLowerCase();
        final found = [
          for (final set in sets)
            if (set.name.toLowerCase().contains(filter) || set.code == filter)
              set,
        ];
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: TextField(
                autocorrect: false,
                onChanged: (text) => setState(() => _filter = text),
                decoration: const InputDecoration(
                  hintText: 'Nome inglese o codice del set',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            Expanded(
              child: found.isEmpty
                  ? const EmptyMessage('Nessun set trovato.')
                  : ListView.builder(
                      padding: EdgeInsets.only(bottom: bottomSpace(context)),
                      itemCount: found.length,
                      itemBuilder: (context, index) {
                        final set = found[index];
                        final year = set.releasedAt?.split('-').first;
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20,
                          ),
                          title: Text(set.name),
                          subtitle: Text(
                            [
                              set.code.toUpperCase(),
                              ?year,
                              '${set.cardCount} stampe',
                            ].join(', '),
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => _SetPreviewPage(
                                set: set,
                                wishlistId: widget.wishlistId,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    ),
  );
}

/// Prima stampa di ogni carta: di norma quella senza trattamenti speciali,
/// che ha il numero piu' basso.
List<SearchResult> onePerCard(List<SearchResult> printings) {
  final names = <String>{};
  return [
    for (final result in printings)
      if (names.add(result.printing.name)) result,
  ];
}

/// Numero di carte e costo del set, prima di aggiungerlo.
class _SetPreviewPage extends StatefulWidget {
  const _SetPreviewPage({required this.set, required this.wishlistId});

  final CardSet set;
  final String wishlistId;

  @override
  State<_SetPreviewPage> createState() => _SetPreviewPageState();
}

class _SetPreviewPageState extends State<_SetPreviewPage> {
  late Future<List<SearchResult>> _printings = _load();
  bool _everyVersion = false;
  bool _saving = false;

  Future<List<SearchResult>> _load() =>
      context.read<ScryfallClient>().printingsInSet(widget.set.code);

  Future<void> _add(List<SearchResult> cards) async {
    final library = context.read<Library>();
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    final saved = await guard(
      context,
      () => library.addWishes(widget.wishlistId, [
        for (final card in cards)
          (printing: card.printing, isFoil: card.isFoilOnly),
      ]),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (!saved) return;
    // Chiude anteprima ed elenco dei set.
    navigator
      ..pop()
      ..pop();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.set.name)),
    body: FutureBuilder(
      future: _printings,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _LoadError(
            error: snapshot.error!,
            onRetry: () => setState(() => _printings = _load()),
          );
        }
        final all = snapshot.data;
        if (all == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (all.isEmpty) {
          return const EmptyMessage('Questo set non ha carte stampate.');
        }
        final cards = _everyVersion ? all : onePerCard(all);
        final prices = context.watch<MarketPrices>();
        var cents = 0;
        var unpriced = 0;
        for (final card in cards) {
          final price =
              prices.of(card.printing, isFoil: card.isFoilOnly)?.main ??
              card.priceCents;
          price == null ? unpriced++ : cents += price;
        }
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ChoiceRow(
                  options: const {
                    false: 'Una per carta',
                    true: 'Tutte le versioni',
                  },
                  selected: _everyVersion,
                  onSelected: (value) => setState(() => _everyVersion = value),
                ),
                const SizedBox(height: 22),
                Text(formatCents(cents), style: AppText.display),
                Text(
                  'Per ${cards.length} carte, a prezzo di mercato',
                  style: AppText.small.copyWith(fontSize: 15),
                ),
                if (unpriced > 0)
                  Text(
                    '$unpriced senza prezzo, escluse dal costo',
                    style: AppText.small.copyWith(color: AppColors.accent),
                  ),
                const Spacer(),
                FilledButton(
                  onPressed: _saving ? null : () => _add(cards),
                  child: Text('Aggiungi ${cards.length} carte'),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      EmptyMessage(
        error is ScryfallException
            ? '$error'
            : 'Risposta non valida. Riprova.',
      ),
      TextButton(onPressed: onRetry, child: const Text('Riprova')),
    ],
  );
}
