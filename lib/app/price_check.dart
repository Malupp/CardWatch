import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../data/app_database.dart';
import '../data/library.dart';
import '../data/market_prices.dart';
import '../domain/wishlist.dart';
import 'price_notifications.dart';

const _taskName = 'cardwatch_daily_prices';
const _registeredKey = 'daily_prices_registered';

/// Registra il controllo in background, una volta sola.
///
/// Parte ogni sei ore, ma scarica solo se c'e' un listino nuovo: in pratica
/// una volta al giorno, con piu' occasioni se il telefono era offline.
Future<void> schedulePriceCheck(SharedPreferences preferences) async {
  if (!Platform.isAndroid) return;
  final manager = Workmanager();
  await manager.initialize(priceCheckDispatcher);
  if (!(preferences.getBool(_registeredKey) ?? false)) {
    // La v1 aveva registrato controlli che non esistono piu'.
    await manager.cancelAll();
  }
  await manager.registerPeriodicTask(
    _taskName,
    _taskName,
    frequency: const Duration(hours: 6),
    initialDelay: const Duration(hours: 1),
    constraints: Constraints(networkType: NetworkType.connected),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
  );
  await preferences.setBool(_registeredKey, true);
}

@pragma('vm:entry-point')
void priceCheckDispatcher() {
  Workmanager().executeTask((_, _) async {
    try {
      return await _checkInBackground();
    } catch (error) {
      debugPrint('Controllo dei prezzi non riuscito: $error');
      return false;
    }
  });
}

/// Restituisce `false` se va ritentato.
Future<bool> _checkInBackground() async {
  final prices = MarketPrices(preferences: await SharedPreferences.getInstance());
  if (!prices.automatic) return true;
  // Il database non va chiuso: Android condivide la connessione con l'app,
  // che potrebbe essere aperta.
  final library = Library(await AppDatabase.open());
  await library.refresh();
  final alerts = await checkPrices(library, prices);
  await PriceNotifications().show(alerts);
  return prices.error == null;
}

/// Aggiorna il listino se serve, salva lo storico e raccoglie i nuovi avvisi.
Future<List<WishlistAlert>> checkPrices(
  Library library,
  MarketPrices prices,
) async {
  await prices.load();
  await prices.updateIfNeeded();
  final guide = prices.guide;
  if (guide == null) return const [];
  await library.recordMarketPrices(guide);
  return library.collectAlerts(guide);
}
