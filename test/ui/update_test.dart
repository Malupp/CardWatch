import 'dart:io';

import 'package:card_watch/app/app_updater.dart';
import 'package:flutter/widgets.dart' show Scrollable;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../app/app_updater_test.dart' show release;
import 'app_harness.dart';

void main() {
  testWidgets('propone l aggiornamento, salva una copia e installa', (
    tester,
  ) async {
    final app = await AppHarness.create(tester);
    final folder = Directory.systemTemp.createTempSync();
    addTearDown(() => folder.deleteSync(recursive: true));
    await app.card('Drago');
    await app.start(
      updater: AppUpdater(
        app.device,
        version: '2.0.0',
        folder: Directory('${folder.path}/updates'),
        client: MockClient(
          (request) async => request.url.host == 'example.test'
              ? http.Response('abcd', 200)
              : release('v2.1.0'),
        ),
      ),
    );
    expect(find.text('CardWatch 2.1.0'), findsOneWidget);
    expect(find.text('Novità'), findsOneWidget);
    expect(app.device.backups, isEmpty);

    await app.tap(find.text('Aggiorna'));
    expect(app.device.backups, hasLength(1));
    expect(app.device.installed.single, endsWith('CardWatch-2.1.0.apk'));

    await app.tap(find.text('Più tardi'));
    expect(find.text('CardWatch 2.1.0'), findsNothing);
    expect(app.library.totalCopies, 1);
    await app.close();
  });

  testWidgets('la versione si legge nelle impostazioni', (tester) async {
    final app = await AppHarness.create(tester);
    await app.start();
    await app.tap(find.byTooltip('Impostazioni'));
    await tester.scrollUntilVisible(
      find.text('CardWatch, versione di prova'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await app.close();
  });
}
