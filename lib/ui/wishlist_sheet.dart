import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/price_notifications.dart';
import '../app/theme.dart';
import '../data/library.dart';
import '../data/scryfall_client.dart';
import '../domain/money.dart';
import 'add_card_page.dart';
import 'widgets/card_image.dart';
import 'widgets/common.dart';
import 'widgets/price_view.dart';

/// Dettaglio di una carta desiderata: copie, obiettivo, acquisto.
Future<void> showWishSheet(BuildContext context, String cardId) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _WishSheet(cardId),
    );

/// Chiede il permesso per gli avvisi e, se manca, spiega cosa comporta.
Future<void> askNotifications(BuildContext context) async {
  final notifications = context.read<PriceNotifications>();
  final messenger = ScaffoldMessenger.of(context);
  if (await notifications.requestPermission()) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      const SnackBar(
        content: Text(
          "Notifiche non attive: vedrai gli obiettivi raggiunti nell'app.",
        ),
      ),
    );
}

class _WishSheet extends StatelessWidget {
  const _WishSheet(this.cardId);

  final String cardId;

  Future<void> _editTarget(BuildContext context, int? current) async {
    final library = context.read<Library>();
    final result = await showDialog<({int? cents})>(
      context: context,
      builder: (_) => _TargetDialog(current),
    );
    if (result == null || !context.mounted) return;
    final saved = await guard(
      context,
      () => library.setWishTarget(cardId, result.cents),
    );
    if (saved && result.cents != null && context.mounted) {
      await askNotifications(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<Library>();
    final card = library.wishlistCard(cardId);
    if (card == null) return const SizedBox.shrink();
    final printing = card.printing;
    final owned = library.ownedOf(card);

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, bottomSpace(context)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 132, child: CardImage(printing)),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(printing.name, style: AppText.title),
                    const SizedBox(height: 4),
                    Text(
                      card.isFoil
                          ? '${printing.setName}, foil'
                          : printing.setName,
                      style: AppText.small,
                    ),
                    if (owned > 0) Text('Ne hai $owned', style: AppText.small),
                    const SizedBox(height: 14),
                    MainPrice(printing: printing, isFoil: card.isFoil),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'Chiudi',
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 16),
          PriceDetails(printing: printing, isFoil: card.isFoil),
          if (printing.cardmarketId case final id?)
            PriceTrend(cardmarketId: id, isFoil: card.isFoil),
          const SizedBox(height: 20),
          Wrap(
            spacing: 32,
            runSpacing: 16,
            children: [
              LabeledField(
                label: 'Copie desiderate',
                child: QuantityStepper(
                  quantity: card.quantity,
                  onChanged: (quantity) => guard(
                    context,
                    () => library.setWishQuantity(cardId, quantity),
                  ),
                ),
              ),
              LabeledField(
                label: 'Prezzo obiettivo',
                child: AppChip(
                  label: card.targetCents == null
                      ? 'Imposta un avviso'
                      : formatCents(card.targetCents!),
                  selected: card.targetCents != null,
                  onTap: () => _editTarget(context, card.targetCents),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          FilledButton(
            onPressed: () => Navigator.pushReplacement(
              context,
              MaterialPageRoute<void>(
                builder: (_) => AddCardPage(
                  result: SearchResult(
                    printing: printing,
                    isFoilOnly: card.isFoil,
                  ),
                ),
              ),
            ),
            child: const Text("L'ho comprata"),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () async {
              final navigator = Navigator.of(context);
              if (await guard(context, () => library.removeWish(cardId))) {
                navigator.pop();
              }
            },
            icon: const Icon(Icons.delete_outline),
            label: const Text('Togli dalla wishlist'),
          ),
        ],
      ),
    );
  }
}

class _TargetDialog extends StatefulWidget {
  const _TargetDialog(this.current);

  final int? current;

  @override
  State<_TargetDialog> createState() => _TargetDialogState();
}

class _TargetDialogState extends State<_TargetDialog> {
  late final _text = TextEditingController(
    text: widget.current == null
        ? ''
        : formatCents(widget.current!).replaceFirst('€ ', ''),
  );
  bool _invalid = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final cents = parseCents(_text.text);
    if (cents == null || cents == 0) {
      setState(() => _invalid = true);
      return;
    }
    Navigator.pop(context, (cents: cents));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Prezzo obiettivo'),
    content: TextField(
      controller: _text,
      autofocus: true,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        prefixText: '€ ',
        hintText: '5,00',
        errorText: _invalid ? 'Scrivi un prezzo, ad esempio 5,00' : null,
      ),
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      if (widget.current != null)
        TextButton(
          onPressed: () => Navigator.pop(context, (cents: null)),
          child: const Text('Togli avviso'),
        ),
      TextButton(onPressed: _submit, child: const Text('Salva')),
    ],
  );
}
