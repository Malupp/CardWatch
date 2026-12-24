import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/library.dart';
import '../data/market_prices.dart';
import '../domain/card_attributes.dart';
import '../domain/card_filter.dart';
import '../domain/money.dart';
import '../domain/owned_card.dart';
import '../domain/valuation.dart';
import 'binder_page.dart';
import 'binders_page.dart';
import 'card_sheet.dart';
import 'widgets/card_tile.dart';
import 'widgets/common.dart';

/// Cerca fra le carte possedute e mostra in che raccoglitore sono.
class CollectionSearchPage extends StatefulWidget {
  const CollectionSearchPage({super.key});

  @override
  State<CollectionSearchPage> createState() => _CollectionSearchPageState();
}

class _CollectionSearchPageState extends State<CollectionSearchPage> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _open(OwnedCard card) {
    FocusScope.of(context).unfocus();
    final binderId = card.binderId;
    if (binderId == null) {
      showCardSheet(context, card.id);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => BinderPage(binderId: binderId, foundId: card.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<Library>();
    final prices = context.watch<MarketPrices>();
    final filter = CardFilter(_text.text);
    final found = filter.isEmpty
        ? const <OwnedCard>[]
        : (library.cards.where(filter.matches).toList()
            ..sort((a, b) => a.printing.name.compareTo(b.printing.name)));
    final copies = found.fold(0, (sum, card) => sum + card.quantity);
    final value = valuate(found, prices.ofCard).cents;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        toolbarHeight: 12 + MediaQuery.textScalerOf(context).scale(56),
        title: Padding(
          padding: const EdgeInsets.only(right: 16),
          child: FilterField(
            controller: _text,
            hint: 'Cerca nella tua raccolta',
            onChanged: (_) => setState(() {}),
          ),
        ),
      ),
      body: ListView.builder(
        padding: EdgeInsets.fromLTRB(20, 8, 20, bottomSpace(context)),
        itemCount: found.length + 1,
        findChildIndexCallback: (key) {
          final index = found.indexWhere((card) => ValueKey(card.id) == key);
          return index < 0 ? null : index + 1;
        },
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                filter.isEmpty
                    ? 'Scrivi nome, set, numero, lingua, condizione o foil. '
                          'Puoi anche combinarli.'
                    : found.isEmpty
                    ? 'Nessuna carta trovata. I nomi sono in inglese.'
                    : '${countLabel(copies, 'carta', 'carte')}'
                          '${value == 0 ? '' : ', ${formatCents(value)}'}',
                style: AppText.small.copyWith(fontSize: 15),
              ),
            );
          }
          final card = found[index - 1];
          final binder = library.binder(card.binderId ?? '');
          final attributes = describeAttributes(
            language: card.language,
            condition: card.condition,
            isFoil: card.isFoil,
          );
          return _Appear(
            key: ValueKey(card.id),
            child: CardTile(
              printing: card.printing,
              smallImage: true,
              heroTag: card.isPlaced ? foundHeroTag(card.id) : null,
              detail: [
                if (attributes.isNotEmpty) attributes,
                binder == null
                    ? 'Da sistemare'
                    : '${binder.name}, pagina '
                          '${binder.format.pageOf(card.slot!) + 1}',
              ].join('\n'),
              trailing: card.quantity > 1
                  ? Text('x${card.quantity}', style: AppText.strong)
                  : null,
              onTap: () => _open(card),
            ),
          );
        },
      ),
    );
  }
}

/// Fa comparire un risultato. Quelli gia' presenti restano fermi mentre si
/// scrive, perche' ogni riga ha la sua chiave.
class _Appear extends StatelessWidget {
  const _Appear({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween(begin: 0.0, end: 1.0),
    duration: motion(context, 220),
    curve: Curves.easeOut,
    builder: (_, value, child) => Opacity(
      opacity: value,
      child: Transform.translate(
        offset: Offset(0, 12 * (1 - value)),
        child: child,
      ),
    ),
    child: child,
  );
}
