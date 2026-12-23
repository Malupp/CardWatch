import 'package:sqflite/sqflite.dart';

/// Apertura e schema del database locale.
abstract final class AppDatabase {
  static const fileName = 'cardwatch.db';
  static const schemaVersion = 2;

  /// [factory] permette ai test di usare un database in memoria.
  static Future<Database> open({DatabaseFactory? factory, String? path}) {
    return (factory ?? databaseFactory).openDatabase(
      path ?? fileName,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        singleInstance: path != inMemoryDatabasePath,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) async {
          for (final statement in [...schemaV1, ...schemaV2]) {
            await db.execute(statement);
          }
        },
        onUpgrade: (db, from, _) async {
          if (from < 2) {
            for (final statement in schemaV2) {
              await db.execute(statement);
            }
          }
        },
      ),
    );
  }

  /// Prezzi Cardmarket.
  static const schemaV2 = [
    'ALTER TABLE printings ADD COLUMN cardmarket_id INTEGER',
    '''
CREATE TABLE market_history (
  cardmarket_id INTEGER NOT NULL,
  day TEXT NOT NULL,
  cents INTEGER CHECK (cents >= 0),
  foil_cents INTEGER CHECK (foil_cents >= 0),
  PRIMARY KEY (cardmarket_id, day)
)''',
  ];

  static const schemaV1 = [
    '''
CREATE TABLE printings (
  id TEXT PRIMARY KEY NOT NULL,
  game_id TEXT NOT NULL,
  name TEXT NOT NULL,
  set_name TEXT NOT NULL,
  set_code TEXT,
  collector_number TEXT,
  image_url TEXT,
  needs_review INTEGER NOT NULL DEFAULT 0 CHECK (needs_review IN (0, 1))
)''',
    '''
CREATE TABLE binders (
  id TEXT PRIMARY KEY NOT NULL,
  game_id TEXT NOT NULL,
  name TEXT NOT NULL,
  format TEXT NOT NULL,
  cover TEXT NOT NULL,
  created_at TEXT NOT NULL
)''',
    '''
CREATE TABLE owned_cards (
  id TEXT PRIMARY KEY NOT NULL,
  printing_id TEXT NOT NULL REFERENCES printings(id),
  language TEXT,
  card_condition TEXT,
  is_foil INTEGER NOT NULL CHECK (is_foil IN (0, 1)),
  quantity INTEGER NOT NULL CHECK (quantity > 0),
  binder_id TEXT REFERENCES binders(id),
  slot INTEGER CHECK (slot >= 0),
  created_at TEXT NOT NULL,
  CHECK ((binder_id IS NULL) = (slot IS NULL)),
  UNIQUE (binder_id, slot)
)''',
    '''
CREATE TABLE tracked_cards (
  id TEXT PRIMARY KEY NOT NULL,
  printing_id TEXT NOT NULL REFERENCES printings(id),
  source TEXT NOT NULL,
  language TEXT,
  card_condition TEXT,
  is_foil INTEGER NOT NULL CHECK (is_foil IN (0, 1)),
  target_cents INTEGER CHECK (target_cents >= 0),
  last_success_at TEXT,
  last_error TEXT,
  created_at TEXT NOT NULL
)''',
    '''
CREATE TABLE price_points (
  tracked_id TEXT NOT NULL REFERENCES tracked_cards(id) ON DELETE CASCADE,
  day TEXT NOT NULL,
  cents INTEGER NOT NULL CHECK (cents >= 0),
  PRIMARY KEY (tracked_id, day)
)''',
    '''
CREATE TABLE meta (
  name TEXT PRIMARY KEY NOT NULL,
  content TEXT NOT NULL
)''',
    'CREATE INDEX owned_cards_printing ON owned_cards(printing_id)',
    'CREATE INDEX tracked_cards_printing ON tracked_cards(printing_id)',
  ];
}
