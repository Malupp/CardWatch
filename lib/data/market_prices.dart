import 'dart:io';
import 'dart:isolate';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../domain/card_price.dart';
import '../domain/owned_card.dart';
import '../domain/printing.dart';
import 'price_guide.dart';

/// Prezzi Cardmarket di Magic, scaricati una volta al giorno.
class MarketPrices extends ChangeNotifier {
  MarketPrices({
    http.Client? client,
    Future<File> Function()? file,
    this._preferences,
    this._guide,
    Future<bool> Function()? onMobileData,
  }) : _client = client ?? http.Client(),
       _onMobileData = onMobileData ?? _isOnMobileData,
       _file = file ?? _defaultFile;

  static final _source = Uri.https(
    'downloads.s3.cardmarket.com',
    '/productCatalog/priceGuide/price_guide_1.json',
  );
  static const _automaticKey = 'automatic_prices';
  static const _mobileKey = 'prices_on_mobile_data';

  final http.Client _client;
  final Future<File> Function() _file;
  final Future<bool> Function() _onMobileData;
  final SharedPreferences? _preferences;
  PriceGuide? _guide;
  bool _updating = false;
  bool _waitingForWifi = false;
  String? _error;

  PriceGuide? get guide => _guide;
  bool get updating => _updating;

  /// Il listino andrebbe aggiornato, ma il telefono e' su rete mobile.
  bool get waitingForWifi => _waitingForWifi;

  /// Messaggio dell'ultimo aggiornamento, `null` se e' riuscito.
  String? get error => _error;

  bool get automatic => _preferences?.getBool(_automaticKey) ?? true;

  Future<void> setAutomatic(bool value) async {
    await _preferences?.setBool(_automaticKey, value);
    notifyListeners();
  }

  /// Il listino pesa quasi 30 MB: sulla rete mobile si scarica da solo
  /// unicamente se l'utente lo permette.
  bool get mobileData => _preferences?.getBool(_mobileKey) ?? false;

  Future<void> setMobileData(bool value) async {
    await _preferences?.setBool(_mobileKey, value);
    notifyListeners();
  }

  static Future<bool> _isOnMobileData() async {
    final networks = await Connectivity().checkConnectivity();
    return networks.contains(ConnectivityResult.mobile) &&
        !networks.contains(ConnectivityResult.wifi) &&
        !networks.contains(ConnectivityResult.ethernet);
  }

  static Future<File> _defaultFile() async =>
      File('${await getDatabasesPath()}/cardmarket_magic.bin');

  CardPrice? of(Printing printing, {required bool isFoil}) {
    final id = printing.cardmarketId;
    return id == null ? null : _guide?.price(id, isFoil: isFoil);
  }

  CardPrice? ofCard(OwnedCard card) => of(card.printing, isFoil: card.isFoil);

  /// Carica l'ultimo listino salvato, se c'e'.
  Future<void> load() async {
    try {
      final file = await _file();
      if (!file.existsSync()) return;
      _guide = PriceGuide.fromBytes(await file.readAsBytes());
      notifyListeners();
    } catch (error) {
      // Verra' sostituito dal prossimo aggiornamento.
      debugPrint('Listino salvato non leggibile: $error');
    }
  }

  /// Il listino esce di notte: ne serve uno nuovo ogni giorno dopo le 4.
  static bool isStale(DateTime downloadedAt, DateTime now) {
    var release = DateTime(now.year, now.month, now.day, 4);
    if (now.isBefore(release)) {
      release = DateTime(now.year, now.month, now.day - 1, 4);
    }
    return downloadedAt.isBefore(release);
  }

  /// Aggiorna se l'automatismo e' attivo e il listino e' vecchio.
  Future<bool> updateIfNeeded() async {
    if (!automatic || _isFresh) return false;
    // Il controllo in background potrebbe averlo gia' scaricato.
    await load();
    if (_isFresh) return false;
    if (!mobileData && await _onMobileData()) {
      _waitingForWifi = true;
      notifyListeners();
      return false;
    }
    return update();
  }

  bool get _isFresh => switch (_guide) {
    final guide? => !isStale(guide.downloadedAt, DateTime.now()),
    null => false,
  };

  /// Scarica il listino. In caso di errore resta valido quello precedente.
  Future<bool> update() async {
    if (_updating) return false;
    _updating = true;
    _waitingForWifi = false;
    _error = null;
    notifyListeners();
    try {
      final response = await _client
          .get(_source, headers: {'User-Agent': 'CardWatch/2.0'})
          .timeout(const Duration(minutes: 3));
      if (response.statusCode != 200) {
        throw HttpException('Risposta ${response.statusCode}');
      }
      final guide = await _parse(response.bodyBytes, DateTime.now());
      // Prima il file completo, poi il cambio di nome: mai un file a meta'.
      final file = await _file();
      final temporary = File(
        '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
      );
      await temporary.writeAsBytes(guide.toBytes(), flush: true);
      await temporary.rename(file.path);
      _guide = guide;
      return true;
    } on FormatException {
      _error = 'Cardmarket ha cambiato il formato dei prezzi.';
      return false;
    } catch (error) {
      debugPrint('Listino Cardmarket non scaricato: $error');
      _error = 'Prezzi Cardmarket non scaricati. Controlla la rete.';
      return false;
    } finally {
      _updating = false;
      notifyListeners();
    }
  }

  // Statico: la funzione inviata all'isolate non deve catturare `this`.
  static Future<PriceGuide> _parse(Uint8List bytes, DateTime now) =>
      Isolate.run(() => PriceGuide.parse(bytes, downloadedAt: now));
}
