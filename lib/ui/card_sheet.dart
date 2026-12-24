import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/library.dart';
import '../data/market_prices.dart';
import '../domain/binder.dart';
import '../domain/card_attributes.dart';
import '../domain/money.dart';
import 'export_pdf.dart';
import 'widgets/card_image.dart';
import 'widgets/common.dart';
import 'widgets/price_view.dart';

/// Dettaglio di una carta posseduta: copie, posizione, rimozione.
Future<void> showCardSheet(BuildContext context, String cardId) =>
    showPanel(context, _CardSheet(cardId));

class _CardSheet extends StatelessWidget {
  const _CardSheet(this.cardId);

  final String cardId;

  Future<void> _remove(BuildContext context, Library library) async {
    final navigator = Navigator.of(context);
    final confirmed = await confirm(
      context,
      title: 'Rimuovere la carta?',
      text: 'Tutte le copie verranno tolte dalla raccolta.',
      action: 'Rimuovi',
    );
    if (!confirmed || !context.mounted) return;
    if (await guard(context, () => library.setQuantity(cardId, 0))) {
      navigator.pop();
    }
  }

  Future<void> _move(
    BuildContext context,
    Library library,
    Iterable<Binder> binders,
  ) async {
    final picked = await pickOption(
      context,
      title: 'Sposta nella prima tasca libera di',
      options: {for (final binder in binders) binder.id: binder.name},
    );
    if (picked == null || !context.mounted) return;
    await guard(
      context,
      () => library.place(
        cardId,
        picked.value,
        library.firstFreeSlot(picked.value),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<Library>();
    final card = library.card(cardId);
    if (card == null) return const SizedBox.shrink();

    final unitPrice = context.watch<MarketPrices>().ofCard(card)?.main;
    final current = card.binderId == null
        ? null
        : library.binder(card.binderId!);
    final attributes = describeAttributes(
      language: card.language,
      condition: card.condition,
      isFoil: card.isFoil,
    );
    final others = library.binders.where(
      (b) => b.gameId == card.printing.gameId && b.id != card.binderId,
    );

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, bottomSpace(context)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 132, child: CardImage(card.printing)),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(card.printing.name, style: AppText.title),
                    const SizedBox(height: 4),
                    Text(card.printing.setName, style: AppText.small),
                    if (attributes.isNotEmpty)
                      Text(attributes, style: AppText.small),
                    const SizedBox(height: 14),
                    Text(
                      current == null
                          ? 'Da sistemare'
                          : '${current.name}, pagina '
                                '${current.format.pageOf(card.slot!) + 1}',
                    ),
                    const SizedBox(height: 14),
                    MainPrice(printing: card.printing, isFoil: card.isFoil),
                    if (unitPrice != null && card.quantity > 1)
                      Text(
                        '${card.quantity} copie: '
                        '${formatCents(unitPrice * card.quantity)}',
                        style: AppText.small.copyWith(color: AppColors.text),
                      ),
                  ],
                ),
              ),
              // Con testo grande il pannello riempie lo schermo e non resta
              // spazio fuori da toccare per chiuderlo.
              IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'Chiudi',
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 16),
          PriceDetails(printing: card.printing, isFoil: card.isFoil),
          if (card.printing.cardmarketId case final id?)
            PriceTrend(cardmarketId: id, isFoil: card.isFoil),
          const SizedBox(height: 20),
          LabeledField(
            label: 'Copie',
            child: QuantityStepper(
              quantity: card.quantity,
              onChanged: (quantity) => guard(
                context,
                () => library.changeQuantity(cardId, quantity - card.quantity),
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (others.isNotEmpty)
            TextButton.icon(
              onPressed: () => _move(context, library, others),
              icon: const Icon(Icons.drive_file_move_outlined),
              label: Text(
                current == null
                    ? 'Metti in un raccoglitore'
                    : 'Sposta in un altro raccoglitore',
              ),
            ),
          TextButton.icon(
            onPressed: () => exportWith(
              context,
              (library, prices) => singleCardReport(card, library, prices),
            ),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('Esporta PDF'),
          ),
          TextButton.icon(
            onPressed: () => exportPlaytest(
              context,
              name: card.printing.name,
              cards: [(card.printing, 1)],
            ),
            icon: const Icon(Icons.content_cut),
            label: const Text('Carta di prova da stampare'),
          ),
          TextButton.icon(
            onPressed: () => _remove(context, library),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Rimuovi dalla raccolta'),
          ),
        ],
      ),
    );
  }
}
