# CardWatch

Raccoglitore virtuale per le carte collezionabili che possiedi. Per ora supporta Magic: The Gathering, con dati e immagini di Scryfall.

## Funzioni

- Più raccoglitori separati, con pagine 3x3, 4x3 o 4x4
- Carte spostabili trascinandole, anche fra pagine, o toccando carta e tasca
- Ricerca in inglese e in italiano, con scelta della stampa, lingua, condizione, finitura e copie
- Prezzi giornalieri di Cardmarket: tendenza, medie e offerta minima
- Valore della raccolta e dei raccoglitori, con andamento nel tempo
- Wishlist con costo totale e mancante, set interi e avvisi al prezzo obiettivo
- Ricerca nella raccolta e nel singolo raccoglitore
- Simulazione di vendita, con commissioni, condizione e carte in blocco regolabili
- Aggiunta da foto, di una carta o di una pagina intera, letta sul telefono
- Carte di prova da stampare in formato reale, solo testo
- PDF di raccolta, raccoglitore, wishlist o singola carta
- Consultazione offline della raccolta già scaricata
- Backup automatico ogni settimana e prima degli aggiornamenti, più backup e ripristino su file
- Import automatico dei dati della versione 1

Altri giochi arrivano nelle prossime fasi: vedi `codex/progress.md`.

## Installazione

Scarica l'APK dell'ultima versione dalle [Releases](https://github.com/Malupp/CardWatch/releases/latest) e aprilo sul telefono: Android chiede di autorizzare l'installazione da questa fonte. Poi è l'app a proporre gli aggiornamenti. Serve Android 7 o successivo.

CardWatch è un progetto amatoriale e gratuito, non approvato da Wizards of the Coast, Scryfall o Cardmarket.

## Sviluppo

Serve Flutter 3.47 o successivo.

```bash
flutter pub get
flutter test
flutter run
```

Non servono token né file `.env`.

I test del database usano la libreria SQLite di sistema: su Linux installa `libsqlite3-dev`.

La CI pubblica due allegati per ogni esecuzione: le schermate dell'app e un APK di prova, che si installa accanto alla versione normale.

## Struttura

```
lib/
  app/      tema e radice dell'app
  data/     database, repository, stato osservabile, Scryfall, backup
  export/   creazione dei PDF
  domain/   modelli e regole senza dipendenze da Flutter
  legacy/   lettura dei dati della versione 1
  ui/       pagine e widget
```
