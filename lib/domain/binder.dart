/// Tasche per pagina: colonne x righe.
enum BinderFormat {
  grid3x3(3, 3),
  grid4x3(4, 3),
  grid4x4(4, 4);

  const BinderFormat(this.columns, this.rows);

  final int columns;
  final int rows;

  int get slotsPerPage => columns * rows;
  String get label => '${columns}x$rows';

  /// Pagina (da 0) che contiene la tasca [slot].
  int pageOf(int slot) => slot ~/ slotsPerPage;
}

enum BinderCover {
  black('Nera'),
  yellow('Gialla'),
  white('Bianca'),
  red('Rossa'),
  orange('Arancione'),
  green('Verde'),
  teal('Ottanio'),
  blue('Blu'),
  purple('Viola'),
  pink('Rosa'),
  brown('Marrone');

  const BinderCover(this.label);

  final String label;
}

/// Un raccoglitore contiene carte di un solo gioco.
class Binder {
  const Binder({
    required this.id,
    required this.gameId,
    required this.name,
    required this.format,
    required this.cover,
  });

  factory Binder.fromRow(Map<String, Object?> row) => Binder(
    id: row['id']! as String,
    gameId: row['game_id']! as String,
    name: row['name']! as String,
    format: BinderFormat.values.byName(row['format']! as String),
    cover: BinderCover.values.byName(row['cover']! as String),
  );

  final String id;
  final String gameId;
  final String name;
  final BinderFormat format;
  final BinderCover cover;
}
