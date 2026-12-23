/// Lingue selezionabili: codice salvato ed etichetta mostrata.
const cardLanguages = {
  'it': 'Italiano',
  'en': 'Inglese',
  'ja': 'Giapponese',
  'de': 'Tedesco',
  'fr': 'Francese',
  'es': 'Spagnolo',
};

/// Condizioni selezionabili: nome salvato ed etichetta breve.
const cardConditions = {
  'Near Mint': 'NM',
  'Slightly Played': 'SP',
  'Moderately Played': 'MP',
  'Heavily Played': 'HP',
  'Poor': 'PO',
};

/// Riassunto leggibile, ad esempio `Italiano, NM, foil`.
String describeAttributes({
  String? language,
  String? condition,
  required bool isFoil,
}) => [
  if (language != null) cardLanguages[language] ?? language,
  if (condition != null) cardConditions[condition] ?? condition,
  if (isFoil) 'foil',
].join(', ');
