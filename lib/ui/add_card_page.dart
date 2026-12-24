import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/library.dart';
import '../data/scryfall_client.dart';
import '../domain/card_attributes.dart';
import '../domain/money.dart';
import 'widgets/card_image.dart';
import 'widgets/common.dart';
import 'widgets/price_view.dart';
import 'wishlist_sheet.dart';

class AddCardPage extends StatefulWidget {
  const AddCardPage({
    super.key,
    required this.result,
    this.binderId,
    this.slot,
    this.wishlistId,
  });

  final SearchResult result;
  final String? binderId;
  final int? slot;

  /// Se presente, la carta viene proposta per questa wishlist.
  final String? wishlistId;

  @override
  State<AddCardPage> createState() => _AddCardPageState();
}

class _AddCardPageState extends State<AddCardPage> {
  String _language = 'it';
  String _condition = 'Near Mint';
  int _quantity = 1;
  late bool _foil = widget.result.isFoilOnly;
  late bool _wanted = widget.wishlistId != null;
  late String? _wishlistId = widget.wishlistId;
  final _target = TextEditingController();
  String? _targetError;
  late String? _binderId = widget.binderId;
  bool _saving = false;

  @override
  void dispose() {
    _target.dispose();
    super.dispose();
  }

  /// Aggiunge la carta a una wishlist, creandone una se non ce ne sono.
  Future<void> _saveWish() async {
    final library = context.read<Library>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final text = _target.text.trim();
    final target = text.isEmpty ? null : parseCents(text);
    if (text.isNotEmpty && (target == null || target == 0)) {
      setState(() => _targetError = 'Scrivi un prezzo, ad esempio 5,00');
      return;
    }
    setState(() {
      _saving = true;
      _targetError = null;
    });
    final printing = widget.result.printing;
    var listName = _firstWishlistName;
    final saved = await guard(context, () async {
      final id =
          _wishlistId ??
          library.wishlists.firstOrNull?.id ??
          await library.createWishlist(gameId: printing.gameId, name: listName);
      listName = library.wishlist(id)!.name;
      await library.addWish(
        id,
        printing: printing,
        isFoil: _foil,
        quantity: _quantity,
        targetCents: target,
      );
    });
    if (!mounted) return;
    if (saved && target != null) await askNotifications(context);
    if (!mounted) return;
    setState(() => _saving = false);
    if (!saved) return;
    navigator.pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('${printing.name}: aggiunta a $listName')),
      );
  }

  static const _firstWishlistName = 'Da comprare';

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
                            const SizedBox(height: 14),
                            MainPrice(
                              printing: printing,
                              isFoil: _foil,
                              fallbackCents: widget.result.priceCents,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  PriceDetails(printing: printing, isFoil: _foil),
                  const SizedBox(height: 16),
                  ChoiceRow(
                    options: const {false: "Ce l'ho", true: 'La cerco'},
                    selected: _wanted,
                    onSelected: (value) => setState(() => _wanted = value),
                  ),
                  const SizedBox(height: 16),
                  if (!_wanted) ...[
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
                  ],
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
                  if (_wanted) ...[
                    LabeledField(
                      label: 'Wishlist',
                      child: PickerField<String?>(
                        title: 'Wishlist',
                        options: {
                          for (final wishlist in library.wishlists)
                            if (wishlist.gameId == printing.gameId)
                              wishlist.id: wishlist.name,
                          if (library.wishlists.isEmpty)
                            null: '$_firstWishlistName (nuova)',
                        },
                        selected:
                            _wishlistId ?? library.wishlists.firstOrNull?.id,
                        onSelected: (value) =>
                            setState(() => _wishlistId = value),
                      ),
                    ),
                    const SizedBox(height: 16),
                    LabeledField(
                      label: 'Avvisami a questo prezzo (facoltativo)',
                      child: TextField(
                        controller: _target,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          prefixText: '€ ',
                          hintText: '5,00',
                          errorText: _targetError,
                        ),
                      ),
                    ),
                  ] else
                  LabeledField(
                    label: 'Raccoglitore',
                    child: PickerField<String?>(
                      title: 'Raccoglitore',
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
                onPressed: _saving
                    ? null
                    : _wanted
                    ? _saveWish
                    : _save,
                child: Text(
                  _wanted ? 'Aggiungi alla wishlist' : 'Aggiungi alla raccolta',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
