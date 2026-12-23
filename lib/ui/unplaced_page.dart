import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/library.dart';
import '../domain/card_attributes.dart';
import 'card_sheet.dart';
import 'widgets/card_tile.dart';
import 'widgets/common.dart';

/// Carte possedute che non sono ancora in un raccoglitore.
class UnplacedPage extends StatelessWidget {
  const UnplacedPage({super.key});

  @override
  Widget build(BuildContext context) {
    final cards = context.watch<Library>().unplaced();
    return Scaffold(
      appBar: AppBar(title: const Text('Da sistemare')),
      body: cards.isEmpty
          ? const EmptyMessage('Tutte le carte sono in un raccoglitore.')
          : ListView.builder(
              padding: EdgeInsets.fromLTRB(20, 8, 20, bottomSpace(context)),
              itemCount: cards.length,
              itemBuilder: (context, index) {
                final card = cards[index];
                return CardTile(
                  printing: card.printing,
                  detail: describeAttributes(
                    language: card.language,
                    condition: card.condition,
                    isFoil: card.isFoil,
                  ),
                  trailing: Text('x${card.quantity}', style: AppText.strong),
                  onTap: () => showCardSheet(context, card.id),
                );
              },
            ),
    );
  }
}
