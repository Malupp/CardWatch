import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../domain/card_attributes.dart';
import '../domain/money.dart';
import '../domain/sale.dart';
import 'widgets/common.dart';

/// Modifica le ipotesi della simulazione. Restituisce quelle nuove.
class SaleTermsPage extends StatefulWidget {
  const SaleTermsPage(this.terms, {super.key});

  final SaleTerms terms;

  @override
  State<SaleTermsPage> createState() => _SaleTermsPageState();
}

class _SaleTermsPageState extends State<SaleTermsPage> {
  late SaleTerms _terms = widget.terms;

  void _set(SaleTerms terms) => setState(() => _terms = terms);

  Widget _percent(
    String title,
    int value,
    ValueChanged<int> onChanged, {
    String? subtitle,
    int max = 100,
  }) => _ValueTile(
    title: title,
    subtitle: subtitle,
    value: '$value%',
    onTap: () async {
      final result = await showDialog<int>(
        context: context,
        builder: (_) => _NumberDialog(
          title: title,
          initial: '$value',
          suffix: '%',
          error: 'Scrivi un numero da 0 a $max',
          parse: (text) => switch (int.tryParse(text.trim())) {
            final number? when number >= 0 && number <= max => number,
            _ => null,
          },
        ),
      );
      if (result != null && mounted) onChanged(result);
    },
  );

  Widget _money(
    String title,
    int value,
    ValueChanged<int> onChanged, {
    String? subtitle,
  }) => _ValueTile(
    title: title,
    subtitle: subtitle,
    value: formatCents(value),
    onTap: () async {
      final result = await showDialog<int>(
        context: context,
        builder: (_) => _NumberDialog(
          title: title,
          initial: formatCents(value).replaceFirst('€ ', ''),
          prefix: '€ ',
          error: 'Scrivi un prezzo, ad esempio 0,25',
          parse: parseCents,
        ),
      );
      if (result != null && mounted) onChanged(result);
    },
  );

  @override
  Widget build(BuildContext context) => PopScope<SaleTerms>(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) Navigator.pop(context, _terms);
    },
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Condizioni'),
        actions: [
          TextButton(
            onPressed: () => _set(const SaleTerms()),
            child: const Text('Ripristina'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.only(bottom: bottomSpace(context)),
        children: [
          _percent(
            'Prezzo chiesto',
            _terms.marketPercent,
            (value) => _set(_terms.copyWith(marketPercent: value)),
            subtitle: 'Rispetto alla tendenza. Un negozio paga molto meno',
            max: SaleTerms.maxMarketPercent,
          ),
          _percent(
            'Commissioni',
            _terms.feePercent,
            (value) => _set(_terms.copyWith(feePercent: value)),
            subtitle: 'Trattenute da chi gestisce la vendita',
          ),
          ListTile(
            title: const Text('Copie da tenere'),
            subtitle: const Text('Con 1 vendi solo i doppioni'),
            trailing: ChoiceRow(
              options: const {0: '0', 1: '1', 4: '4'},
              selected: _terms.keepCopies,
              onSelected: (value) => _set(_terms.copyWith(keepCopies: value)),
            ),
          ),
          const _Heading('Valore per condizione, rispetto a Near Mint'),
          for (final MapEntry(:key, :value) in _terms.conditionPercents.entries)
            _percent(
              '$key (${cardConditions[key]})',
              value,
              (percent) => _set(
                _terms.copyWith(
                  conditionPercents: {..._terms.conditionPercents, key: percent},
                ),
              ),
            ),
          const _Heading('Carte di poco valore, vendute in blocco'),
          _money(
            'Prezzo di mercato sotto',
            _terms.bulkBelowCents,
            (value) => _set(_terms.copyWith(bulkBelowCents: value)),
            subtitle: 'Con 0 nessuna carta va in blocco',
          ),
          _money(
            'Ricavo per carta',
            _terms.bulkCents,
            (value) => _set(_terms.copyWith(bulkCents: value)),
          ),
          const Padding(
            padding: EdgeInsets.all(20),
            child: Text(
              'I valori iniziali sono ipotesi di partenza, non dati di '
              'mercato. Adattali a come vendi tu.',
              style: AppText.small,
            ),
          ),
        ],
      ),
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 22, 16, 4),
    child: Text(text, style: AppText.small.copyWith(fontSize: 15)),
  );
}

class _ValueTile extends StatelessWidget {
  const _ValueTile({
    required this.title,
    required this.value,
    required this.onTap,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle!),
    trailing: Text(
      value,
      style: AppText.strong.copyWith(color: AppColors.accent),
    ),
    onTap: onTap,
  );
}

class _NumberDialog extends StatefulWidget {
  const _NumberDialog({
    required this.title,
    required this.initial,
    required this.error,
    required this.parse,
    this.prefix,
    this.suffix,
  });

  final String title;
  final String initial;
  final String error;
  final int? Function(String text) parse;
  final String? prefix;
  final String? suffix;

  @override
  State<_NumberDialog> createState() => _NumberDialogState();
}

class _NumberDialogState extends State<_NumberDialog> {
  // Il valore attuale e' selezionato: scrivendo lo si sostituisce.
  late final _text = TextEditingController(text: widget.initial)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initial.length,
    );
  bool _invalid = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final value = widget.parse(_text.text);
    if (value == null) {
      setState(() => _invalid = true);
    } else {
      Navigator.pop(context, value);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _text,
      autofocus: true,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        prefixText: widget.prefix,
        suffixText: widget.suffix,
        errorText: _invalid ? widget.error : null,
      ),
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annulla'),
      ),
      TextButton(onPressed: _submit, child: const Text('Salva')),
    ],
  );
}
