import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/theme.dart';
import '../data/library.dart';
import '../data/market_prices.dart';
import '../data/scryfall_client.dart';
import '../domain/money.dart';
import '../domain/printing.dart';
import 'add_card_page.dart';
import 'scan_page.dart';
import 'widgets/card_tile.dart';
import 'widgets/common.dart';

/// Ricerca aperta da un'altra pagina, con una destinazione gia' scelta.
class SearchPage extends StatelessWidget {
  const SearchPage({
    super.key,
    this.binderId,
    this.slot,
    this.wishlistId,
    this.initialText = '',
    this.title = 'Aggiungi carta',
    this.onPick,
  });

  final String? binderId;
  final int? slot;
  final String? wishlistId;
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
      wishlistId: wishlistId,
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
    this.wishlistId,
    this.initialText = '',
    this.onPick,
  });

  final bool showTitle;
  final String? binderId;
  final int? slot;
  final String? wishlistId;
  final String initialText;

  /// Se presente, il tocco restituisce la stampa invece di aggiungerla.
  final ValueChanged<Printing>? onPick;

  @override
  State<SearchView> createState() => _SearchViewState();
}

/// Nome proposto mentre si scrive.
typedef _Suggestion = ({String name, String? localizedName});

/// Prima si sceglie il nome, poi la stampa: le liste restano corte e veloci.
class _SearchViewState extends State<SearchView> {
  static const _recentKey = 'recent_searches';
  static const _recentLimit = 10;

  late final _text = TextEditingController(text: widget.initialText);
  Timer? _debounce;

  /// Cambia a ogni ricerca: le risposte di quelle superate vengono ignorate.
  int _request = 0;
  List<String> _recent = const [];
  List<_Suggestion> _suggestions = const [];
  List<SearchResult> _results = const [];
  Uri? _next;
  String? _error;
  VoidCallback? _retryAction;
  bool _loading = false;

  /// Testo dell'ultima ricerca conclusa, vuoto se non ce n'e' una.
  String _searched = '';
  bool _italianOnly = false;

  @override
  void initState() {
    super.initState();
    _loadRecent();
    if (widget.initialText.isNotEmpty) {
      _openName(widget.initialText, remember: false);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    super.dispose();
  }

  Future<void> _loadRecent() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _recent = preferences.getStringList(_recentKey) ?? const []);
  }

  Future<void> _remember(String name) async {
    final recent = [
      name,
      ..._recent.where((other) => other != name),
    ].take(_recentLimit).toList();
    setState(() => _recent = recent);
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList(_recentKey, recent);
  }

  void _onChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 180), _suggest);
    // Intanto restringe i nomi gia' proposti, senza aspettare la rete.
    final words = _text.text.toLowerCase().split(' ');
    final narrowed = [
      for (final suggestion in _suggestions)
        if (words.every(
          (suggestion.localizedName ?? suggestion.name).toLowerCase().contains,
        ))
          suggestion,
    ];
    if (narrowed.isNotEmpty && narrowed.length < _suggestions.length) {
      setState(() => _suggestions = narrowed);
    }
  }

  void _clear() {
    _debounce?.cancel();
    _request++;
    _text.clear();
    setState(_reset);
  }

  void _reset() {
    _suggestions = const [];
    _results = const [];
    _next = null;
    _error = null;
    _loading = false;
    _searched = '';
  }

  /// Propone i nomi, in italiano se in inglese non ce ne sono.
  Future<void> _suggest() async {
    final text = _text.text.trim();
    if (text.length < 2) {
      _request++;
      setState(_reset);
      return;
    }
    final scryfall = context.read<ScryfallClient>();
    final italianOnly = _italianOnly;
    await _run(
      retry: _suggest,
      load: () async {
        final english = italianOnly
            ? const <String>[]
            : await scryfall.suggest(text);
        if (english.isNotEmpty) {
          return [
            for (final name in english) (name: name, localizedName: null),
          ];
        }
        return [
          for (final card in await scryfall.suggestItalian(text))
            (name: card.printing.name, localizedName: card.localizedName),
        ];
      },
      apply: (List<_Suggestion> suggestions) {
        _reset();
        _suggestions = suggestions;
        _searched = text;
      },
    );
  }

  /// Mostra le stampe di una carta.
  Future<void> _openName(
    String name, {
    bool italian = false,
    bool remember = true,
  }) async {
    _debounce?.cancel();
    _text.text = name;
    if (remember) {
      FocusScope.of(context).unfocus();
      unawaited(_remember(name));
    }
    final scryfall = context.read<ScryfallClient>();
    await _showPrints(
      () => scryfall.printsOf(name, italian: italian || _italianOnly),
      retry: () =>
          _openName(name, italian: italian, remember: remember),
    );
  }

  /// Invio dalla tastiera: tutte le stampe che contengono il testo.
  Future<void> _searchAll() async {
    _debounce?.cancel();
    final text = _text.text.trim();
    if (text.length < 2) return;
    final scryfall = context.read<ScryfallClient>();
    final italianOnly = _italianOnly;
    await _showPrints(
      () => italianOnly ? scryfall.searchItalian(text) : scryfall.search(text),
      retry: _searchAll,
    );
  }

  Future<void> _showPrints(
    Future<SearchPageData> Function() load, {
    required VoidCallback retry,
  }) async {
    final text = _text.text;
    final done = await _run(
      retry: retry,
      load: load,
      apply: (SearchPageData page) {
        _reset();
        _results = page.results;
        _next = page.next;
        _searched = text;
      },
    );
    if (done) await _complete();
  }

  Future<void> _loadMore() async {
    final scryfall = context.read<ScryfallClient>();
    final next = _next!;
    final done = await _run(
      retry: _loadMore,
      load: () => scryfall.loadMore(next),
      apply: (SearchPageData page) {
        _results = [..._results, ...page.results];
        _next = page.next;
      },
    );
    if (done) await _complete();
  }

  /// Aggiunge prezzi e immagini mancanti; se fallisce resta l'elenco com'e'.
  Future<void> _complete() async {
    final request = _request;
    final results = _results;
    try {
      final completed = await context.read<ScryfallClient>().complete(results);
      if (!mounted || request != _request || _results != results) return;
      setState(() => _results = completed);
    } catch (error) {
      debugPrint('Prezzi non recuperati: $error');
    }
  }

  /// Restituisce `true` se la risposta e' arrivata ed e' ancora attuale.
  Future<bool> _run<T>({
    required Future<T> Function() load,
    required void Function(T value) apply,
    required VoidCallback retry,
  }) async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final value = await load();
      if (!mounted || request != _request) return false;
      setState(() {
        apply(value);
        _loading = false;
      });
      return true;
    } catch (error) {
      if (!mounted || request != _request) return false;
      setState(() {
        _error = error is ScryfallException
            ? error.message
            : 'Risposta non valida. Riprova.';
        _retryAction = retry;
        _loading = false;
      });
      return false;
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
          wishlistId: widget.wishlistId,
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
          onSubmitted: (_) => _searchAll(),
          textInputAction: TextInputAction.search,
          autocorrect: false,
          autofocus: !widget.showTitle && widget.initialText.isEmpty,
          decoration: InputDecoration(
            hintText: 'Nome della carta Magic',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Cancella',
              onPressed: _clear,
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AppChip(
              label: 'Solo nomi italiani',
              selected: _italianOnly,
              onTap: () {
                setState(() => _italianOnly = !_italianOnly);
                _suggest();
              },
            ),
            if (widget.onPick == null && widget.wishlistId == null)
              TextButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => ScanPage(binderId: widget.binderId),
                  ),
                ),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Scansiona'),
              ),
          ],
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
    final padding = EdgeInsets.fromLTRB(20, 0, 20, bottomSpace(context));
    if (_results.isNotEmpty) return _prints(context, padding);
    if (_error case final error?) return _retry(error);
    if (_suggestions.isNotEmpty) {
      return ListView(
        padding: padding,
        children: [
          for (final suggestion in _suggestions)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(suggestion.localizedName ?? suggestion.name),
              subtitle: suggestion.localizedName == null
                  ? null
                  : Text(suggestion.name),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _openName(
                suggestion.name,
                italian: suggestion.localizedName != null,
              ),
            ),
        ],
      );
    }
    if (_searched.isNotEmpty) {
      return EmptyMessage('Nessuna carta trovata per "$_searched".');
    }
    if (_loading) return const SizedBox.shrink();
    if (_recent.isEmpty) {
      return const EmptyMessage('Scrivi il nome in inglese o in italiano.');
    }
    return ListView(
      padding: padding,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text('Ricerche recenti', style: AppText.small),
        ),
        for (final name in _recent)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.history),
            title: Text(name),
            onTap: () => _openName(name),
          ),
      ],
    );
  }

  Widget _prints(BuildContext context, EdgeInsets padding) {
    final library = context.watch<Library>();
    final prices = context.watch<MarketPrices>();
    return ListView.builder(
      padding: padding,
      itemCount: _results.length + 1,
      itemBuilder: (context, index) {
        if (index == _results.length) return _footer();
        final result = _results[index];
        final copies = library.copiesOf(result.printing.id);
        final price = prices.of(result.printing, isFoil: false);
        final main = price?.main ?? result.priceCents;
        return CardTile(
          printing: result.printing,
          title: result.localizedName,
          detail: copies == 0 ? "Non ce l'hai" : 'Ne hai $copies',
          highlightDetail: copies > 0,
          smallImage: true,
          trailing: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (main != null) Text(formatCents(main), style: AppText.strong),
              if (price?.average30 case final average?)
                Text('30 gg ${formatCents(average)}', style: AppText.small),
            ],
          ),
          onTap: () => _open(result),
        );
      },
    );
  }

  Widget _footer() {
    if (_error case final error?) return _retry(error);
    if (_next == null) return const SizedBox.shrink();
    return TextButton(
      onPressed: _loading ? null : _loadMore,
      child: const Text('Mostra altre'),
    );
  }

  Widget _retry(String error) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      EmptyMessage(error),
      TextButton(onPressed: _retryAction, child: const Text('Riprova')),
    ],
  );
}
