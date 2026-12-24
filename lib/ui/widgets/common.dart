import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

/// Margine in fondo alle liste, che scorrono sotto la barra di sistema.
double bottomSpace(BuildContext context) =>
    24 + MediaQuery.viewPaddingOf(context).bottom;

Future<void> showNotice(BuildContext context, String text) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    content: Text(text),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Ho capito'),
      ),
    ],
  ),
);

/// Avvisa in fondo alla pagina o, da un pannello che la coprirebbe, con un
/// dialogo.
void showMessage(BuildContext context, String text) {
  if (ModalRoute.of(context) is PopupRoute) {
    showNotice(context, text);
    return;
  }
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Esegue una modifica e, se fallisce, lo dice all'utente.
///
/// Restituisce `true` se l'operazione e' riuscita.
Future<bool> guard(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
    return true;
  } catch (error) {
    debugPrint('Operazione non riuscita: $error');
    if (context.mounted) {
      showMessage(context, 'Operazione non riuscita. Riprova.');
    }
    return false;
  }
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String text,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annulla'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

class LabeledField extends StatelessWidget {
  const LabeledField({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: AppText.small.copyWith(fontSize: 15)),
      const SizedBox(height: 7),
      child,
    ],
  );
}

/// Scelta singola fra poche opzioni: valore ed etichetta.
class ChoiceRow<T> extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final MapEntry(:key, :value) in options.entries)
        AppChip(
          label: value,
          selected: key == selected,
          onTap: () => onSelected(key),
        ),
    ],
  );
}

class AppChip extends StatelessWidget {
  const AppChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ChoiceChip(
    label: Text(label),
    labelStyle: TextStyle(
      fontFamily: 'Barlow',
      fontSize: 15,
      fontWeight: FontWeight.w500,
      color: selected ? AppColors.ground : AppColors.text,
    ),
    selected: selected,
    onSelected: (_) => onTap(),
  );
}

class QuantityStepper extends StatelessWidget {
  const QuantityStepper({
    super.key,
    required this.quantity,
    required this.onChanged,
  });

  final int quantity;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      RoundButton(
        icon: Icons.remove,
        tooltip: 'Togli una copia',
        onPressed: quantity > 1 ? () => onChanged(quantity - 1) : null,
      ),
      SizedBox(
        width: 56,
        child: Text(
          '$quantity',
          textAlign: TextAlign.center,
          style: AppText.strong.copyWith(fontSize: 20),
        ),
      ),
      RoundButton(
        icon: Icons.add,
        tooltip: 'Aggiungi una copia',
        onPressed: () => onChanged(quantity + 1),
      ),
    ],
  );
}

class RoundButton extends StatelessWidget {
  const RoundButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.primary = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) => IconButton(
    icon: Icon(icon),
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      fixedSize: const Size.square(44),
      backgroundColor: primary ? AppColors.accent : AppColors.surface,
      foregroundColor: primary ? AppColors.ground : AppColors.text,
      disabledBackgroundColor: AppColors.bar,
      disabledForegroundColor: AppColors.outline,
    ),
  );
}

/// Durata di un'animazione, nulla se il telefono chiede di ridurle.
Duration motion(BuildContext context, int milliseconds) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : Duration(milliseconds: milliseconds);

/// Campo per filtrare le carte possedute, da mettere nella barra in alto.
class FilterField extends StatelessWidget {
  const FilterField({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    autofocus: true,
    autocorrect: false,
    textInputAction: TextInputAction.search,
    style: const TextStyle(fontFamily: 'Barlow', fontSize: 17),
    decoration: InputDecoration(
      hintText: hint,
      prefixIcon: const Icon(Icons.search),
      isDense: true,
    ),
    onChanged: onChanged,
    onSubmitted: onSubmitted,
  );
}

/// Riga gialla per qualcosa che aspetta l'utente.
class NoticeBar extends StatelessWidget {
  const NoticeBar({
    super.key,
    required this.icon,
    required this.text,
    required this.onTap,
  });

  final IconData icon;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.accent,
    borderRadius: BorderRadius.circular(12),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(icon, color: AppColors.ground),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: AppText.strong.copyWith(color: AppColors.ground),
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.ground),
          ],
        ),
      ),
    ),
  );
}

class EmptyMessage extends StatelessWidget {
  const EmptyMessage(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(32),
    child: Center(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: AppText.small.copyWith(fontSize: 16),
      ),
    ),
  );
}
