import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../domain/money.dart';
import '../domain/wishlist.dart';

/// Notifiche per le carte scese al prezzo obiettivo. Solo su Android.
class PriceNotifications {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'price_targets',
      'Prezzi obiettivo',
      channelDescription: 'Carte delle wishlist scese al prezzo scelto',
    ),
  );

  Future<void> _prepare() async {
    if (_ready) return;
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
      ),
    );
    _ready = true;
  }

  /// Chiede il permesso. Restituisce `false` se non e' concesso.
  Future<bool> requestPermission() async {
    if (!Platform.isAndroid) return false;
    await _prepare();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return await android?.requestNotificationsPermission() ?? false;
  }

  Future<void> show(List<WishlistAlert> alerts) async {
    if (!Platform.isAndroid || alerts.isEmpty) return;
    await _prepare();
    for (final (:id, :title, :body) in messagesFor(alerts)) {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: _details,
      );
    }
  }

  /// Fino a tre carte una notifica ciascuna, oltre una sola riassuntiva.
  static List<({int id, String title, String body})> messagesFor(
    List<WishlistAlert> alerts,
  ) => alerts.length <= 3
      ? [
          for (final alert in alerts)
            (
              // Id diversi: una notifica non cancella quella di un'altra carta.
              id: alert.card.id.hashCode & 0x7fffffff,
              title:
                  '${alert.card.printing.name} a '
                  '${formatCents(alert.priceCents)}',
              body: 'Il tuo obiettivo era '
                  '${formatCents(alert.card.targetCents!)}',
            ),
        ]
      : [
          (
            id: alerts.map((a) => a.card.id).join().hashCode & 0x7fffffff,
            title: '${alerts.length} carte al prezzo obiettivo',
            body: alerts.map((a) => a.card.printing.name).join(', '),
          ),
        ];
}
