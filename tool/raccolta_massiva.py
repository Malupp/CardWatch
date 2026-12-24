"""Crea un backup con 10.000 carte vere, per provare l'app sotto sforzo.

Uso: python3 tool/raccolta_massiva.py uscita.json
Ripristinandolo si sostituisce la raccolta: salvare prima un backup.
"""

import json
import sys
import time
import urllib.parse
import urllib.request

CARDS = 10000
BIG_BINDER = 4000
UNPLACED = 200
NOW = "2026-12-24T00:00:00.000Z"
HEADERS = {"User-Agent": "CardWatch-test/1.0", "Accept": "application/json"}


def fetch(url):
    for attempt in range(5):
        try:
            request = urllib.request.Request(url, headers=HEADERS)
            with urllib.request.urlopen(request, timeout=60) as response:
                return json.load(response)
        except OSError:
            time.sleep(5 * (attempt + 1))
    raise SystemExit(f"Scryfall non risponde: {url}")


# Una carta leggibile, per provare la scansione dalla galleria.
card = fetch("https://api.scryfall.com/cards/fdn/227")
request = urllib.request.Request(card["image_uris"]["large"], headers=HEADERS)
with urllib.request.urlopen(request, timeout=60) as response:
    with open("carta-di-prova.jpg", "wb") as image:
        image.write(response.read())
print(card["name"], card["set"], card["collector_number"])

query = "game:paper lang:en year>=2019 -is:digital"
url = "https://api.scryfall.com/cards/search?" + urllib.parse.urlencode(
    {"q": query, "unique": "prints", "order": "released"}
)
printings = {}
while len(printings) < CARDS:
    page = fetch(url)
    for card in page["data"]:
        images = card.get("image_uris") or card.get("card_faces", [{}])[0].get("image_uris")
        if not images or len(printings) == CARDS:
            continue
        key = f"scryfall:{card['set']}/{card['collector_number']}"
        printings[key] = {
            "id": key,
            "game_id": "magic",
            "name": card["name"],
            "set_name": card["set_name"],
            "set_code": card["set"],
            "collector_number": card["collector_number"],
            "image_url": images["normal"],
            "cardmarket_id": card.get("cardmarket_id"),
            "needs_review": 0,
        }
    if not page["has_more"]:
        break
    url = page["next_page"]
    time.sleep(0.15)

ids = list(printings)
formats = ["grid3x3", "grid4x3", "grid4x4"]
covers = ["black", "yellow", "red", "green", "blue", "purple", "teal", "brown"]
binders = [
    {
        "id": f"b{i}",
        "game_id": "magic",
        "name": "Enorme" if i == 0 else f"Raccoglitore {i} dal nome piuttosto lungo",
        "format": "grid4x4" if i == 0 else formats[i % 3],
        "cover": covers[i % len(covers)],
        "created_at": NOW,
    }
    for i in range(25)
]
free = dict.fromkeys((b["id"] for b in binders), 0)
owned = []
for i, printing in enumerate(ids):
    binder = None
    if i < BIG_BINDER:
        binder = "b0"
    elif i < len(ids) - UNPLACED:
        binder = f"b{1 + i % 24}"
    slot = None
    if binder:
        slot = free[binder]
        # Qualche tasca vuota, come in un raccoglitore vero.
        free[binder] += 2 if i % 17 == 0 else 1
    owned.append(
        {
            "id": f"c{i}",
            "printing_id": printing,
            "language": ["it", "en", "ja"][i % 3],
            "card_condition": ["Near Mint", "Slightly Played", "Poor"][i % 3],
            "is_foil": int(i % 9 == 0),
            "quantity": 999 if i % 500 == 0 else 1 + i % 4,
            "binder_id": binder,
            "slot": slot,
            "created_at": NOW,
        }
    )
wishlists = [
    {"id": f"w{i}", "game_id": "magic", "name": f"Wishlist {i}", "created_at": NOW}
    for i in range(3)
]
wishes = [
    {
        "id": f"d{i}",
        "wishlist_id": f"w{i % 3}",
        "printing_id": printing,
        "is_foil": 0,
        "quantity": 4,
        "target_cents": None,
        "alerted": 0,
        "created_at": NOW,
    }
    for i, printing in enumerate(ids[:3000])
]
backup = {
    "format": "cardwatch-backup",
    "version": 3,
    "tables": {
        "printings": list(printings.values()),
        "binders": binders,
        "owned_cards": owned,
        "market_history": [],
        "wishlists": wishlists,
        "wishlist_cards": wishes,
        "meta": [],
    },
}
with open(sys.argv[1], "w", encoding="utf-8") as output:
    json.dump(backup, output, ensure_ascii=False)
print(len(ids), "stampe,", sum(card["quantity"] for card in owned), "copie")
