import 'package:card_watch/data/app_database.dart';
import 'package:card_watch/domain/printing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Database in memoria, nuovo e isolato per ogni test.
Future<Database> openTestDatabase() {
  sqfliteFfiInit();
  return AppDatabase.open(
    factory: databaseFactoryFfiNoIsolate,
    path: inMemoryDatabasePath,
  );
}

Printing printing(String id, {String gameId = GameIds.magic}) =>
    Printing(id: id, gameId: gameId, name: 'Carta $id', setName: 'Set di prova');
