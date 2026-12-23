import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/library.dart';
import '../data/scryfall_client.dart';
import '../domain/card_attributes.dart';
import '../domain/money.dart';
import 'widgets/card_image.dart';
import 'widgets/common.dart';

class AddCardPage extends StatefulWidget {
  const AddCardPage({super.key, required this.result, this.binderId, this.slot});

  final SearchResult result;
  final String? binderId;
  final int? slot;

  @override
  State<AddCardPage> createState() => _AddCardPageState();
}

class _AddCardPageState extends State<AddCardPage> {
  String _language = 'it';
  String _condition = 'Near Mint';
  int _quantity = 1;
  bool _foil = false;
  late String? _binderId = widget.binderId;
  bool _saving = false;

  Future<void> _save() async {
    final library = context.read<Library>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    var message = '';
    final saved = await guard(context, () async {
      final card = await library.addCard(
        printing: widget.result.printing,
        quantity: _quantity,
        isFoil: _foil,
        language: _language,
        condition: _condition,
        binderId: _binderId,
        slot: _binderId == widget.binderId ? widget.slot : null,
      );
      final binder = card.binderId == null
          ? null
          : library.binder(card.binderId!);
      message = binder == null
          ? '${card.printing.name}: aggiunta, da sistemare'
          : '${card.printing.name}: in ${binder.name}, '
                'pagina ${binder.format.pageOf(card.slot!) + 1}';
    });
    if (!mounted) return;
    setState(() => _saving = false);
    if (!saved) return;
    navigator.pop();
    // Con una tasca precisa il lavoro e' finito: si torna al raccoglitore.
    if (widget.slot != null) navigator.pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<Library>();
    final printing = widget.result.printing;
    final price = widget.result.priceCents;
    final binders = {
      for (final binder in library.binders)
        if (binder.gameId == printing.gameId) binder.id: binder.name,
    };

    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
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
                            Text(
                              widget.result.localizedName ?? printing.name,
                              style: AppText.title,
                            ),
                            if (widget.result.localizedName != null)
                              Text(printing.name, style: AppText.small),
                            const SizedBox(height: 4),
                            Text(
                              '${printing.setName}, '
                              '${printing.collectorNumber}',
                              style: AppText.small,
                            ),
                            if (price != null) ...[
                              const SizedBox(height: 14),
                              Text(
                                formatCents(price),
                                style: AppText.strong.copyWith(fontSize: 22),
                              ),
                              const Text(
                                'Prezzo di mercato, non foil',
                                style: AppText.small,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  LabeledField(
                    label: 'Lingua',
                    child: ChoiceRow(
                      options: cardLanguages,
                      selected: _language,
                      onSelected: (value) => setState(() => _language = value),
                    ),
                  ),
                  const SizedBox(height: 16),
                  LabeledField(
                    label: 'Condizione',
                    child: ChoiceRow(
                      options: cardConditions,
                      selected: _condition,
                      onSelected: (value) => setState(() => _condition = value),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      LabeledField(
                        label: 'Copie',
                        child: QuantityStepper(
                          quantity: _quantity,
                          onChanged: (value) =>
                              setState(() => _quantity = value),
                        ),
                      ),
                      LabeledField(
                        label: 'Finitura',
                        child: AppChip(
                          label: 'Foil',
                          selected: _foil,
                          onTap: () => setState(() => _foil = !_foil),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  LabeledField(
                    label: 'Raccoglitore',
                    child: ChoiceRow<String?>(
                      options: {...binders, null: 'Scelgo dopo'},
                      selected: _binderId,
                      onSelected: (value) => setState(() => _binderId = value),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: const Text('Aggiungi alla raccolta'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
