import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/library.dart';
import '../domain/money.dart';
import '../domain/tracked_card.dart';
import 'widgets/card_tile.dart';
import 'widgets/common.dart';

/// Carte monitorate importate dalla v1. I controlli arrivano con la fase 3.
class TrackingPage extends StatelessWidget {
  const TrackingPage({super.key});

  Future<void> _untrack(BuildContext context, TrackedCard card) async {
    final library = context.read<Library>();
    final confirmed = await confirm(
      context,
      title: 'Smettere di monitorarla?',
      text: 'Verrà eliminato anche lo storico dei prezzi.',
      action: 'Smetti',
    );
    if (!confirmed || !context.mounted) return;
    await guard(context, () => library.untrack(card.id));
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<Library>();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        const Text('Tracking', style: AppText.display),
        Text(
          'I controlli dei prezzi non sono ancora attivi in questa versione.',
          style: AppText.small.copyWith(fontSize: 15),
        ),
        const SizedBox(height: 18),
        if (library.tracked.isEmpty)
          const EmptyMessage('Nessuna carta monitorata.'),
        for (final card in library.tracked)
          CardTile(
            printing: card.printing,
            detail: switch (card.targetCents) {
              final target? => 'Obiettivo ${formatCents(target)}',
              null => 'Nessun obiettivo',
            },
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (library.latestPrices[card.id] case final cents?)
                  Text(formatCents(cents), style: AppText.strong),
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Smetti di monitorare',
                  onPressed: () => _untrack(context, card),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
