import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/library.dart';
import '../data/market_prices.dart';
import '../data/scryfall_client.dart';
import '../ui/home_shell.dart';
import 'theme.dart';

class CardWatchApp extends StatelessWidget {
  const CardWatchApp({
    super.key,
    required this.library,
    required this.prices,
    required this.scryfall,
  });

  final Library library;
  final MarketPrices prices;
  final ScryfallClient scryfall;

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: library),
      ChangeNotifierProvider.value(value: prices),
      Provider.value(value: scryfall),
    ],
    child: MaterialApp(
      title: 'CardWatch',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const HomeShell(),
    ),
  );
}
