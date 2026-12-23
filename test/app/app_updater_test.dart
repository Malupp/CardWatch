import 'dart:convert';
import 'dart:io';

import 'package:card_watch/app/app_updater.dart';
import 'package:card_watch/app/auto_backup.dart';
import 'package:card_watch/data/library.dart';
import 'package:card_watch/domain/printing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/test_database.dart';
import '../ui/app_harness.dart';

http.Response release(String tag, {int size = 4}) => http.Response.bytes(
  utf8.encode(
    jsonEncode({
      'tag_name': tag,
      'body': 'Novità',
      'assets': [
        {
          'name': 'CardWatch.apk',
          'size': size,
          'browser_download_url': 'https://example.test/app.apk',
        },
      ],
    }),
  ),
  200,
);

void main() {
  late SharedPreferences preferences;
  late Directory folder;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    folder = Directory.systemTemp.createTempSync();
  });
  tearDown(() => folder.deleteSync(recursive: true));

  AppUpdater updater(MockClientHandler handler, {String version = '2.0.0'}) =>
      AppUpdater(
        FakeDevice(),
        client: MockClient(handler),
        preferences: preferences,
        version: version,
        folder: Directory('${folder.path}/updates'),
      );

  test('confronta le versioni per numero', () {
    expect(AppUpdater.isNewer('2.10.0', '2.9.9'), isTrue);
    expect(AppUpdater.isNewer('2.0.1', '2.0'), isTrue);
    expect(AppUpdater.isNewer('2.0', '2.0.0'), isFalse);
    expect(AppUpdater.isNewer('1.9.9', '2.0.0'), isFalse);
  });

  test('propone solo versioni nuove, una volta al giorno', () async {
    var requests = 0;
    final app = updater((_) async {
      requests++;
      return release('v2.1.0');
    });
    final day = DateTime(2026, 12, 24);
    final found = await app.check(daily: true, now: day);
    expect(found!.version, '2.1.0');
    expect(found.notes, 'Novità');
    expect(await app.check(daily: true, now: day), isNull);
    expect(await app.check(now: day), isNotNull);
    expect(requests, 2);

    expect(await updater((_) async => release('v2.0.0')).check(), isNull);
    expect(
      await updater((_) async => http.Response('', 404)).check(),
      isNull,
    );
    await expectLater(
      updater((_) async => http.Response('', 500)).check(),
      throwsException,
    );
  });

  test('le build di prova non controllano', () async {
    final app = updater((_) async => fail('richiesta inattesa'), version: '');
    expect(await app.check(), isNull);
  });

  test('scarta i download incompleti e quelli annullati', () async {
    Future<File?> download(int size, {bool proceed = true}) async {
      final app = updater(
        (request) async => request.url.host == 'example.test'
            ? http.Response('abcd', 200)
            : release('v3.0.0', size: size),
      );
      return app.download((await app.check())!, (_) => proceed);
    }

    expect((await download(4))!.readAsStringSync(), 'abcd');
    expect(await download(4, proceed: false), isNull);
    await expectLater(download(9), throwsException);
  });

  test('il backup automatico e settimanale e salta le raccolte vuote', () async {
    final db = await openTestDatabase();
    addTearDown(db.close);
    final library = Library(db);
    await library.refresh();
    final device = FakeDevice();
    final backup = AutoBackup(device, preferences: preferences);
    final start = DateTime(2026, 12, 1, 12);

    await backup.saveIfDue(library, now: start);
    expect(device.backups, isEmpty);

    await library.addCard(
      printing: const Printing(
        id: 'scryfall:tst/1',
        gameId: GameIds.magic,
        name: 'Drago',
        setName: 'Set',
      ),
      quantity: 1,
      isFoil: false,
    );
    for (final days in [0, 3, 8]) {
      await backup.saveIfDue(library, now: start.add(Duration(days: days)));
    }
    expect(device.backups, [
      'cardwatch-auto-2026-12-01.json',
      'cardwatch-auto-2026-12-09.json',
    ]);
    await backup.setEnabled(false);
    await backup.saveIfDue(library, now: DateTime(2027));
    expect(device.backups, hasLength(2));
  });
}
