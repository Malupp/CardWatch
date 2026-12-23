import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/library.dart';
import '../domain/binder.dart';
import '../domain/printing.dart';
import 'binder_page.dart';
import 'widgets/binder_cover.dart';
import 'widgets/common.dart';

/// Crea un raccoglitore o, se [binder] e' presente, lo modifica.
class BinderFormPage extends StatefulWidget {
  const BinderFormPage({super.key, this.binder});

  final Binder? binder;

  @override
  State<BinderFormPage> createState() => _BinderFormPageState();
}

class _BinderFormPageState extends State<BinderFormPage> {
  late final _name = TextEditingController(text: widget.binder?.name);
  late BinderFormat _format = widget.binder?.format ?? BinderFormat.grid3x3;
  late BinderCover _cover = widget.binder?.cover ?? BinderCover.black;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final library = context.read<Library>();
    final navigator = Navigator.of(context);
    final name = _name.text.trim();
    final binder = widget.binder;
    setState(() => _saving = true);

    String? createdId;
    final saved = await guard(context, () async {
      if (binder == null) {
        createdId = await library.createBinder(
          gameId: GameIds.magic,
          name: name,
          format: _format,
          cover: _cover,
        );
      } else {
        await library.updateBinder(
          binder.id,
          name: name,
          format: _format,
          cover: _cover,
        );
      }
    });
    if (!mounted) return;
    setState(() => _saving = false);
    if (!saved) return;
    if (createdId case final id?) {
      await navigator.pushReplacement(
        MaterialPageRoute<void>(builder: (_) => BinderPage(binderId: id)),
      );
    } else {
      navigator.pop();
    }
  }

  Future<void> _delete() async {
    final library = context.read<Library>();
    final navigator = Navigator.of(context);
    final confirmed = await confirm(
      context,
      title: 'Eliminare il raccoglitore?',
      text: 'Le carte restano nella raccolta e tornano da sistemare.',
      action: 'Elimina',
    );
    if (!confirmed || !mounted) return;
    final deleted = await guard(
      context,
      () => library.deleteBinder(widget.binder!.id),
    );
    if (deleted) navigator.popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.binder != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? 'Modifica raccoglitore' : 'Nuovo raccoglitore'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                children: [
                  LabeledField(
                    label: 'Nome',
                    child: TextField(
                      controller: _name,
                      maxLength: 40,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        hintText: 'Rare e mitiche',
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  LabeledField(
                    label: 'Tasche per pagina',
                    child: Row(
                      spacing: 10,
                      children: [
                        for (final format in BinderFormat.values)
                          Expanded(
                            child: _FormatOption(
                              format: format,
                              selected: format == _format,
                              onTap: () => setState(() => _format = format),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    "Puoi cambiarlo dopo: le carte mantengono l'ordine.",
                    style: AppText.small,
                  ),
                  const SizedBox(height: 22),
                  LabeledField(
                    label: 'Copertina',
                    child: Row(
                      spacing: 14,
                      children: [
                        for (final cover in BinderCover.values)
                          _CoverOption(
                            cover: cover,
                            selected: cover == _cover,
                            onTap: () => setState(() => _cover = cover),
                          ),
                      ],
                    ),
                  ),
                  if (editing) ...[
                    const SizedBox(height: 28),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _delete,
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Elimina raccoglitore'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: FilledButton(
                onPressed: _name.text.trim().isEmpty || _saving ? null : _save,
                child: Text(editing ? 'Salva' : 'Crea raccoglitore'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FormatOption extends StatelessWidget {
  const _FormatOption({
    required this.format,
    required this.selected,
    required this.onTap,
  });

  final BinderFormat format;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Option(
    label: '${format.columns} per ${format.rows}',
    selected: selected,
    onTap: onTap,
    child: SizedBox(
      width: double.infinity,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          children: [
            SizedBox(
              height: 90,
              child: Column(
                spacing: 3,
                children: [
                  for (var row = 0; row < format.rows; row++)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: 3,
                      children: [
                        for (var column = 0; column < format.columns; column++)
                          Container(
                            width: 13,
                            height: 18,
                            decoration: BoxDecoration(
                              color: selected
                                  ? AppColors.accent
                                  : AppColors.outline,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
            Text(format.label, style: AppText.strong),
          ],
        ),
      ),
    ),
  );
}

class _CoverOption extends StatelessWidget {
  const _CoverOption({
    required this.cover,
    required this.selected,
    required this.onTap,
  });

  final BinderCover cover;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Option(
    label: switch (cover) {
      BinderCover.black => 'Nera',
      BinderCover.yellow => 'Gialla',
      BinderCover.white => 'Bianca',
    },
    selected: selected,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.all(6),
      child: SizedBox(
        width: 62,
        height: 82,
        child: BinderCoverView(cover: cover),
      ),
    ),
  );
}

class _Option extends StatelessWidget {
  const _Option({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    excludeSemantics: true,
    onTap: onTap,
    child: Material(
      color: AppColors.bar,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? AppColors.accent : AppColors.outline,
          width: 2,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: child),
    ),
  );
}
