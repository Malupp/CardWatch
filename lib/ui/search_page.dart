import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/library.dart';
import '../data/scryfall_client.dart';
import '../domain/money.dart';
import '../domain/printing.dart';
import 'add_card_page.dart';
import 'widgets/card_tile.dart';
import 'widgets/common.dart';

/// Ricerca aperta da un'altra pagina, con una destinazione gia' scelta.
class SearchPage extends StatelessWidget {
  const SearchPage({
    super.key,
    this.binderId,
    this.slot,
    this.initialText = '',
    this.title = 'Aggiungi carta',
    this.onPick,
  });

  final String? binderId;
  final int? slot;
  final String initialText;
  final String title;
  final ValueChanged<Printing>? onPick;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SearchView(
      showTitle: false,
      binderId: binderId,
      slot: slot,
      initialText: initialText,
      onPick: onPick,
    ),
  );
}

class SearchView extends StatefulWidget {
  const SearchView({
    super.key,
    this.showTitle = true,
    this.binderId,
    this.slot,
    this.initialText = '',
    this.onPick,
  });

  final bool showTitle;
  final String? binderId;
  final int? slot;
  final String initialText;

  /// Se presente, il tocco restituisce la stampa invece di aggiungerla.
  final ValueChanged<Printing>? onPick;

  @override
  State<SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends State<SearchView> {
  late final _text = TextEditingController(text: widget.initialText);
  Timer? _debounce;

  /// Cambia a ogni ricerca: le risposte di quelle superate vengono ignorate.
  int _request = 0;
  List<SearchResult> _results = const [];
  Uri? _next;
  String? _error;
  bool _loading = false;
  String _searched = '';
  bool _italianOnly = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialText.isNotEmpty) _search();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _onChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), _search);
  }

  Future<void> _search() async {
    _debounce?.cancel();
    final text = _text.text.trim();
    final request = ++_request;
    if (text.length < 2) {
      setState(() {
        _results = const [];
        _next = null;
        _error = null;
        _loading = false;
        _searched = '';
      });
      return;
    }
    final scryfall = context.read<ScryfallClient>();
    final italianOnly = _italianOnly;
    await _run(
      request,
      () => italianOnly ? scryfall.searchItalian(text) : scryfall.search(text),
      (page) {
        _results = page.results;
        _searched = text;
      },
    );
  }

  void _toggleItalian() {
    setState(() => _italianOnly = !_italianOnly);
    _search();
  }

  /// Aggiunge prezzi e immagini mancanti; se fallisce resta l'elenco com'e'.
  Future<void> _complete(int request) async {
    final results = _results;
    try {
      final completed = await context.read<ScryfallClient>().complete(results);
      if (!mounted || request != _request || _results != results) return;
      setState(() => _results = completed);
    } catch (error) {
      debugPrint('Prezzi non recuperati: $error');
    }
  }

  Future<void> _loadMore() {
    final scryfall = context.read<ScryfallClient>();
    final next = _next!;
    return _run(_request, () => scryfall.loadMore(next), (page) {
      _results = [..._results, ...page.results];
    });
  }

  Future<void> _run(
    int request,
    Future<SearchPageData> Function() load,
    void Function(SearchPageData page) apply,
  ) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await load();
      if (!mounted || request != _request) return;
      setState(() {
        apply(page);
        _next = page.next;
        _loading = false;
      });
      unawaited(_complete(request));
    } catch (error) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = error is ScryfallException
            ? error.message
            : 'Risposta non valida. Riprova.';
        _loading = false;
      });
    }
  }

  void _open(SearchResult result) {
    if (widget.onPick case final onPick?) {
      onPick(result.printing);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => AddCardPage(
          result: result,
          binderId: widget.binderId,
          slot: widget.slot,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (widget.showTitle)
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Text('Cerca', style: AppText.display),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
        child: TextField(
          controller: _text,
          onChanged: _onChanged,
          onSubmitted: (_) => _search(),
          textInputAction: TextInputAction.search,
          autocorrect: false,
          autofocus: !widget.showTitle && widget.initialText.isEmpty,
          decoration: const InputDecoration(
            hintText: 'Nome della carta Magic',
            prefixIcon: Icon(Icons.search),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
        child: AppChip(
          label: 'Solo nomi italiani',
          selected: _italianOnly,
          onTap: _toggleItalian,
        ),
      ),
      SizedBox(
        height: 3,
        child: _loading ? const LinearProgressIndicator() : null,
      ),
      Expanded(child: _body(context)),
    ],
  );

  Widget _body(BuildContext context) {
    if (_results.isEmpty) {
      if (_error case final error?) return _retry(error, _search);
      if (_loading) return const SizedBox.shrink();
      return EmptyMessage(
        _searched.isEmpty
            ? 'Scrivi il nome in inglese o in italiano.'
            : 'Nessuna carta trovata per "$_searched".',
      );
    }
    final library = context.watch<Library>();
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, bottomSpace(context)),
      itemCount: _results.length + 1,
      itemBuilder: (context, index) {
        if (index == _results.length) return _footer();
        final result = _results[index];
        final copies = library.copiesOf(result.printing.id);
        final price = result.priceCents;
        return CardTile(
          printing: result.printing,
          title: result.localizedName,
          detail: copies == 0 ? "Non ce l'hai" : 'Ne hai $copies',
          highlightDetail: copies > 0,
          trailing: Text(
            price == null ? '' : formatCents(price),
            style: AppText.strong,
          ),
          onTap: () => _open(result),
        );
      },
    );
  }

  Widget _footer() {
    if (_error case final error?) return _retry(error, _loadMore);
    if (_next == null) return const SizedBox.shrink();
    return TextButton(
      onPressed: _loading ? null : _loadMore,
      child: const Text('Mostra altre'),
    );
  }

  Widget _retry(String error, VoidCallback action) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      EmptyMessage(error),
      TextButton(onPressed: action, child: const Text('Riprova')),
    ],
  );
}
