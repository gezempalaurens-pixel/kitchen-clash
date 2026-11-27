"""Generates data/levels/<restaurant>.json (30 levels each).
Coin targets are placeholders; tests/calibrate.tscn sets them by letting bots play.
Run: python3 tools/gen_levels.py"""
import json, os

ROOT = os.path.join(os.path.dirname(__file__), "..")
def L(nl, en): return {"nl": nl, "en": en}

PLAN = {
  "burger_shack": {
    "unlocks": [["burger", "cola"], ["fries"], ["burger_cheese"], ["burger_lettuce"], ["burger_deluxe"]],
    "bot": "leerling",
    "names": ["Eerste dienst", "Friet erbij", "Kaas!", "Groen en fris", "Volle zaak"],
  },
  "sunny_bakery": {
    "unlocks": [["cupcake_frosting", "coffee"], ["croissant"], ["cupcake_sprinkles"], ["cupcake_cherry"], ["cupcake_deluxe"]],
    "bot": "kok",
    "names": ["Ochtendkoffie", "Rijzend talent", "Spikkelfeest", "Kers op de taart", "Deluxe bakker"],
  },
  "pizza_volcano": {
    "unlocks": [["pizza_margherita", "lemonade"], ["pizza_pepperoni"], ["pizza_funghi"], ["pizza_special"], []],
    "bot": "souschef",
    "names": ["Heet van de pers", "Pittig!", "Paddenstoelenpad", "Speciale avond", "Vulkaanuitbarsting"],
  },
}
LATER = ["Lunchspits", "Vaste klanten", "Snelle handen", "Drukke dinsdag", "Feestavond", "Regenachtige dag",
         "Zaterdagdrukte", "Vroege vogels", "Late gasten", "Zondagsbrunch", "Hittegolf", "Marktdag",
         "Schoolreisje", "Tafel voor twintig", "Proeverij", "Prijsuitreiking", "Bruiloftsbuffet", "Stadsfeest",
         "Nachtdienst", "Recordpoging", "Groot diner", "Kampioenschap", "Gala-avond", "Topdrukte", "Eindbaas"]
LATER_EN = ["Lunch rush", "Regulars", "Quick hands", "Busy Tuesday", "Party night", "Rainy day",
         "Saturday crowd", "Early birds", "Late guests", "Sunday brunch", "Heatwave", "Market day",
         "School trip", "Table for twenty", "Tasting", "Award night", "Wedding buffet", "City festival",
         "Night shift", "Record attempt", "Grand dinner", "Championship", "Gala night", "Peak hour", "Final boss"]
NAMES_EN = {"burger_shack": ["First shift", "Add fries", "Cheese!", "Fresh and green", "Full house"],
            "sunny_bakery": ["Morning coffee", "Rising talent", "Sprinkle party", "Cherry on top", "Deluxe baker"],
            "pizza_volcano": ["Hot off the press", "Spicy!", "Mushroom path", "Special night", "Volcano eruption"]}
TUT = {
  "burger_shack": {
    1: [("cook_start:patty", L("Tik op de doos met vlees: de burger gaat op de grill.", "Tap the meat box: the patty goes on the grill.")),
        ("base_placed", L("Tik op de broodmand: er komt een broodje op een bord.", "Tap the bun basket: a bun goes on a plate.")),
        ("to_plate", L("Groene ring? Tik op de pan: de burger gaat op het broodje.", "Green ring? Tap the pan: the patty goes on the bun.")),
        ("cup_placed", L("Tik op de bekers: er komt een beker onder de colatap.", "Tap the cups: a cup goes under the soda tap.")),
        ("order_complete", L("Tik op de klant: je geeft alles wat klaarstaat.", "Tap the customer to hand over everything that is ready."))],
    2: [("cook_start:potato", L("Nieuw: tik op de aardappels. Ze gaan in de friteuse.", "New: tap the potatoes. They go into the fryer.")),
        ("to_holder", L("Klaar? Tik op de friteuse: de friet gaat naar de warmhoudbak.", "Done? Tap the fryer: the fries go to the warmer."))],
    3: [("topping_added:cheese", L("Nieuw: kaas. Tik op een bord om het te kiezen en dan op de kaas.", "New: cheese. Tap a plate to select it, then tap the cheese."))],
  },
  "sunny_bakery": {
    1: [("base_placed", L("Tik op de cupcakes: er komt een cupcake op een bord.", "Tap the cupcakes: one goes on a plate.")),
        ("topping_added:frosting", L("Tik op het glazuur om de cupcake af te maken.", "Tap the frosting to finish the cupcake.")),
        ("cup_placed", L("Tik op de bekers voor koffie.", "Tap the cups for coffee.")),
        ("order_complete", L("Tik op de klant om te serveren.", "Tap the customer to serve."))],
    2: [("cook_start:dough", L("Nieuw: deeg moet eerst rijzen. Tik op het deeg.", "New: dough must rise first. Tap the dough.")),
        ("to_holder:risen_dough", L("Gerezen? Tik op de rijskast: het deeg gaat op het bakblik.", "Risen? Tap the proofer: the dough goes on the tray.")),
        ("cook_start:risen_dough", L("Tik op de oven: het gerezen deeg gaat erin.", "Tap the oven: the risen dough goes in.")),
        ("to_holder:croissant", L("Goudbruin? Tik op de oven: de croissants gaan in de vitrine.", "Golden? Tap the oven: croissants go to the shelf."))],
  },
  "pizza_volcano": {
    1: [("cook_start:pizza_dough", L("Tik op het deeg: een pizzabodem gaat de steenoven in.", "Tap the dough: a crust goes into the stone oven.")),
        ("base_placed", L("Tik op de plankjes: er komt een plank klaar.", "Tap the boards: a board is ready.")),
        ("to_plate", L("Bodem klaar? Tik op de oven: hij gaat op de plank.", "Crust ready? Tap the oven: it goes on the board.")),
        ("topping_added:mozzarella", L("Voeg saus en mozzarella toe.", "Add sauce and mozzarella.")),
        ("topping_added:cut", L("Snijden niet vergeten: tik op het pizzames!", "Don't forget to slice: tap the pizza cutter!"))],
  },
}

def req_for(n, customers):
    m = n % 5
    if m == 2: return [{"type": "max_lost", "value": 2}]
    if m == 3: return [{"type": "min_combo", "value": 3 + n // 10}]
    if m == 4: return [{"type": "no_burn"}]
    if m == 0: return [{"type": "max_lost", "value": 1}]
    return []

def lerp(a, b, t): return a + (b - a) * t

for rid, plan in PLAN.items():
    levels = []
    menu = []
    for n in range(1, 31):
        if n <= len(plan["unlocks"]):
            menu = menu + plan["unlocks"][n - 1]
        t = (n - 1) / 29.0
        name = plan["names"][n - 1] if n <= 5 else LATER[n - 6]
        name_en = NAMES_EN[rid][n - 1] if n <= 5 else LATER_EN[n - 6]
        if n == 6:
            levels.append({"id": n, "type": "duel", "name": L("Eerste duel", "First duel"), "seed": 6000 + n,
                           "bot": plan["bot"], "mode": "quick",
                           "goals": {"margin": [1, 40, 100], "requirements": []},
                           "tutorial": [{"until": "never", "text": L("Je eerste duel! Wie na 90 seconden de meeste punten heeft, wint. Vul je meter met serveren en gebruik je power-ups.", "Your first duel! Most points after 90 seconds wins. Serve to charge your meter and use power-ups.")}]})
            continue
        types = {"normal": 4}
        if n >= 3: types["hasty"] = 1 if n < 12 else 2
        if n >= 4: types["kid"] = 1
        if n >= 7: types["vip"] = 1
        if n >= 8: types["critic"] = 1
        customers = min(20, 6 + n // 2)
        lv = {
            "id": n, "type": "solo", "name": L(name, name_en), "seed": sum(map(ord, rid)) * 100 + n,
            "customers": customers,
            "time_limit": customers * 9 if n % 7 == 0 else 0,
            "recipes": list(menu),
            "max_items": 2 if n <= 2 else (3 if n <= 8 else 4),
            "customer_types": types,
            "spawn_interval": [round(lerp(4.8, 2.8, t), 2), round(lerp(6.8, 4.4, t), 2)],
            "patience_mult": round((1.3 if n <= 2 else (1.15 if n <= 4 else 1.0)), 2),
            "goals": {"coins": [0, 0, 0], "requirements": req_for(n, customers)},
            "tutorial": [{"until": u, "text": tx} for (u, tx) in TUT.get(rid, {}).get(n, [])],
        }
        if n in (10, 20, 30):
            lv["final_customer"] = "boss"
            lv["name"] = L("Baas: " + name, "Boss: " + name_en)
        levels.append(lv)
    json.dump({"restaurant": rid, "levels": levels}, open(os.path.join(ROOT, "data/levels", rid + ".json"), "w"), indent=2, ensure_ascii=False)
    print(rid, len(levels), "levels")
