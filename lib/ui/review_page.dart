import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/library.dart';
import '../data/scryfall_client.dart';
import '../domain/printing.dart';
import '../legacy/legacy_matcher.dart';
import 'search_page.dart';
import 'widgets/card_tile.dart';
import 'widgets/common.dart';

/// Carte importate dalla v1 di cui va scelta la stampa esatta.
class ReviewPage extends StatefulWidget {
  const ReviewPage({super.key});

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  bool _matching = false;

  Future<void> _match() async {
    final library = context.read<Library>();
    final scryfall = context.read<ScryfallClient>();
    setState(() => _matching = true);
    String message;
    try {
      final matched = await matchLegacyPrintings(library, scryfall);
      message = matched == 0
          ? 'Nessun abbinamento sicuro: scegli tu la stampa.'
          : 'Stampe abbinate: $matched';
    } on ScryfallException catch (error) {
      message = error.message;
    } catch (_) {
      message = 'Abbinamento non riuscito. Riprova.';
    }
    if (!mounted) return;
    setState(() => _matching = false);
    showMessage(context, message);
  }

  void _choose(Printing printing) {
    final library = context.read<Library>();
    final navigator = Navigator.of(context);
    navigator.push(
      MaterialPageRoute<void>(
        builder: (pageContext) => SearchPage(
          title: 'Scegli la stampa',
          initialText: printing.name,
          onPick: (picked) async {
            final replaced = await guard(
              pageContext,
              () => library.replacePrinting(printing.id, picked),
            );
            if (replaced) navigator.pop();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final printings = context.watch<Library>().toReview;
    return Scaffold(
      appBar: AppBar(title: const Text('Stampe da confermare')),
      body: printings.isEmpty
          ? const EmptyMessage('Tutte le stampe sono confermate.')
          : ListView(
              padding: EdgeInsets.fromLTRB(20, 8, 20, bottomSpace(context)),
              children: [
                Text(
                  'Per queste carte della vecchia app non so con certezza '
                  'quale stampa possiedi. Tocca una carta per sceglierla.',
                  style: AppText.small.copyWith(fontSize: 15),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: _matching ? null : _match,
                  child: Text(
                    _matching ? 'Abbinamento in corso' : 'Prova ad abbinarle',
                  ),
                ),
                const SizedBox(height: 16),
                for (final printing in printings)
                  CardTile(
                    printing: printing,
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _choose(printing),
                  ),
              ],
            ),
    );
  }
}
