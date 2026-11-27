# Kitchen Clash: Cooking Duels — Godot 4

Een originele 2D tijdsmanagement-kookgame waarin je tegen een andere speler kookt.
Alle acht stappen van het plan zitten erin: solo, bot-duels, power-ups, progressie, drie restaurants,
online duels met een eigen server, de meta-laag, en polish en toegankelijkheid.

## Starten

1. Installeer **Godot 4.3 of nieuwer** (standaardversie, niet .NET).
2. Kies in Godot **Import** en selecteer `kitchen_clash/project.godot`.
3. Druk op **F5**.

### Online spelen (server)

De server is hetzelfde Godot-project, gestart in headless modus:

```bash
godot --headless --path kitchen_clash res://server/server.tscn -- --port 9080
```

Zet in de game bij **Instellingen → Server** het adres, bijvoorbeeld `ws://192.168.1.20:9080`.
Standaard staat er `ws://127.0.0.1:9080` (dezelfde computer). Voor spelen over internet zet je de server
op een VPS en gebruik je bij voorkeur `wss://` achter een reverse proxy.
Er is ook een exportpreset "Server (Linux)" die direct de server start.

### Exporteren

`export_presets.cfg` bevat presets voor Android, iOS, Web, Windows en de server. Alle presets nemen de
JSON-data mee (`data/*.json, data/levels/*.json`). Installeer eerst de export templates via
*Editor → Manage Export Templates*.

## Wat er in de game zit

### Stap 1 – Solo-kookloop
- Elk restaurant doorloopt rauw → koken → klaar → bijna aangebrand → aangebrand.
  Elke toestand heeft een eigen ring, kleur en vorm (vinkje, uitroepteken, kruis).
- Elke handeling kan met één tik. Slepen kan ook: bord naar klant, gare burger naar bord, topping naar bord, alles naar de prullenbak.
- Er zijn vijf klanttypes (Normaal, Haastig, VIP, Kind, Criticus) plus een **baas-klant** in level 10, 20 en 30.
- Klanten hebben 5 hartjes geduld. Een fout gerecht kost een hartje.
- Fooi = basis × hartjes × interieurbonus. Combo's lopen tot ×2,0. Na 10 klanten op rij met 5 hartjes krijg je Perfect Service (+50).

### Stap 2 – Lokaal bot-duel
- Twee keukens met **dezelfde seed**: beide spelers krijgen exact dezelfde klantenreeks.
- Jouw keuken is groot, de tegenstander staat **live als mini-weergave** rechtsboven, met score, combo en weggelopen klanten.
- Een duel duurt 90 s (Snel) of 180 s (Standaard), of je speelt "Eerst tot 400".
- Score = munten (fooien en combo's inbegrepen) − aangebrand eten − 30 per weggelopen klant.
  Bij gelijkspel wint wie de minste klanten verloor, daarna de hoogste combo.
- Op het resultaatscherm staan de statistieken naast elkaar, met knoppen voor revanche en replay.

### Stap 3 – Power-ups en bots
- Er zijn 8 power-ups: Pepper Bomb, Gladde Vloer, Spitsuur, Rookgordijn, Bevroren Koelkast, Chef-schild, Turbobrander en Rustige Muziek.
- Je kiest een loadout van 3 en laadt die op met de meter. Elke geserveerde portie vult de meter, en een hogere combo vult hem sneller.
- Er geldt een **cooldown van 8 s**. Sabotage kan nooit meer dan **25% van een duel** ontregelen. Het Chef-schild houdt de volgende sabotage tegen.
- Een inkomende sabotage geeft een grote waarschuwing, geluid, trilling en schermschudden.
- Er zijn 5 botniveaus: Leerling, Kok, Souschef, Chef en Meesterchef. Reactietijd, foutkans, kans op aanbranden en power-upgebruik staan in `data/bots.json`.
  Bots gebruiken dezelfde acties als een speler en maken menselijke foutjes.

### Stap 4 – Progressie
- **Upgrades** per restaurant:
  - Apparaten: −10% kooktijd per niveau, een extra plek op niveau 3, langzamer aanbranden.
  - Ingrediënten: +15% prijs per niveau.
  - Interieur: tafels, vloer, licht, planten en muziek geven meer geduld en meer fooi.
- In ranked worden upgrades **genormaliseerd**. In casual, vrienden- en botduels kies je zelf of ze meetellen.
- XP en chef-level 1–100. Elk level geeft een beloning (munten, om de 5 levels edelstenen, om de 10 levels een kist).
- Alles wordt lokaal opgeslagen. `Save.export_blob()` en `import_blob()` zijn de aansluiting voor een cloud save.

### Stap 5 – Drie restaurants, data-gedreven
- **Burger Shack**: geen gimmick.
- **Sunny Bakery**: deeg moet eerst rijzen in de rijskast voordat het de oven in kan (`input_from`-ketting).
- **Pizza Volcano**: elke pizza moet gesneden worden. Het mes is gewoon een topping in de data.
- Elk restaurant heeft 30 levels. Level 6 is het eerste bot-duel, in level 10, 20 en 30 komt de baas-klant, en sommige levels hebben een tijdslimiet.
- De sterdoelen zijn **gekalibreerd door de Chef-bot** te laten spelen (`tests/calibrate.tscn`).
- Op de wereldkaart staan ook de 5 geplande restaurants (Noodle Rocket, Taco Fiesta, Frosty Scoops, Ocean Grill en Midnight Diner) met hun gimmick, als "binnenkort".

### Stap 6 – Online duels
- Er zijn drie online varianten: Casual, Ranked (Elo, start 1000, K = 32) en **Vriendenduel met een kamercode**.
- Er zijn zes leagues van brons tot meesterchef, elk met 3 divisies.
- Een seizoen duurt 4 weken en eindigt met een soft reset: je rating gaat halverwege terug naar 1000.
- Matchmaking zoekt op rating, en het venster wordt breder naarmate je langer wacht. Na 10 s zonder tegenstander speel je tegen een bot van jouw niveau.
  Die bot staat duidelijk als bot aangegeven en telt niet voor je rang.
- **Netcode:**
  - Je eigen keuken draait lokaal, dus je input reageert direct.
  - Alleen gebeurtenissen gaan naar de server: bestelling, weggelopen klant, aangebrand eten, power-up en emote.
  - Daarnaast gaat er 8× per seconde een kleine snapshot heen voor de mini-weergave.
  - De server houdt de **gezaghebbende score** bij, loopt de klok en kiest de winnaar.
  - Onmogelijk snelle of te hoge bestellingen tellen niet mee en worden gemarkeerd.
- Verlies je de verbinding, dan kun je binnen 15 s terugkomen. Daarna verlies je de match.

### Stap 7 – Meta
- Dagelijkse login met een cyclus van 7 dagen; dag 7 geeft een gouden kist.
- Elke dag 3 opdrachten, bijvoorbeeld "Win 2 duels" of "Haal een combo van 12".
- Er zijn kisten van hout, zilver en goud, die je met sleutels opent. Duelwinst geeft een sleutel.
- **Chef Pass** per seizoen, met een gratis en een premium track. De premium track bevat alleen cosmetica en gemak en geeft nooit voordeel in ranked.
- Je personaliseert je chef-avatar met huid, haar, kapsel, muts, schort en accessoire. Er zijn ook keuken-skins.
- Duel-extra's:
  - 4 vaste emotes: Lekker!, Oeps!, Te heet!, GG.
  - **Replays** van je laatste 10 duels, exact nagespeeld uit de opgeslagen acties.
  - **Chef Cup**: een wekelijks knock-out-toernooi met 8 chefs.
- Je profiel toont winrate, hoogste combo en favoriete restaurant.
- Vrienden voeg je toe met hun spelerscode. Clubs hebben maximaal 30 leden en een weekdoel.
- Ranglijsten zijn er voor de wereld, je land, je vrienden en je club. Vrienden, clubs en ranglijsten hebben de server nodig.

### Stap 8 – Polish en toegankelijkheid
- **Toegankelijkheid:**
  - Kleurenblindmodus: de kleuren worden blauw en oranje, en elke toestand heeft altijd ook een vorm.
  - Grotere tekst.
  - Minder flitsen en schudden.
  - Linkshandige modus: de duel-HUD wordt gespiegeld.
  - Graphics-kwaliteit hoog of laag.
  - Taal: Nederlands of Engels.
- Alles is zonder geluid te spelen.
- **Geluid:** alle geluiden en muziek worden in code gemaakt, met sissen, frituurbubbels, ka-ching, deurbel, "hmpf" en een combo-ding met oplopende toon.
  De muziek wordt sneller in de laatste 15 s.
- Geen dark patterns: prijzen staan er altijd bij, er zijn geen verplichte advertenties en kopen met echt geld zit er niet in.

## Mapstructuur

```
kitchen_clash/
├── project.godot / export_presets.cfg
├── scenes/main.tscn            # enige game-scene; schermen worden in code gebouwd
├── server/server.gd(.tscn)     # duelserver (headless Godot, WebSocket)
├── data/                       # ALLE inhoud en balans
│   ├── balance.json  recipes.json  appliances.json  customers.json
│   ├── restaurants.json  restaurants_planned.json
│   ├── powerups.json  duel.json  bots.json
│   ├── progression.json  meta.json  strings.json (NL/EN)
│   ├── levels/<restaurant>.json   # 30 levels per restaurant
│   └── schemas/*.schema.json      # JSON Schema per databestand
├── scripts/
│   ├── app.gd                  # schermwissel
│   ├── core/                   # LOGICA, geen rendering
│   │   ├── game_state.gd       # één keuken: vaste 1/60 s-stappen, act_*(), events, snapshots, actielog
│   │   ├── duel.gd             # twee keukens, klok, score, meter, power-ups, replays
│   │   ├── bot.gd              # AI-chef (zelfde acties als een speler)
│   │   ├── data_db.gd  save_game.gd  meta.gd   # autoloads DB, Save, Meta
│   ├── view/                   # RENDERING: kitchen_view.gd, art.gd, art2.gd, sfx.gd
│   ├── ui/                     # alle schermen en HUD's
│   └── net/net_client.gd       # autoload Net
├── tests/                      # testrunner, kalibratie, visuele/online smoke-test
└── tools/gen_levels.py         # genereert de 30 levels per restaurant
```

## Testen

```bash
godot --headless --path kitchen_clash res://tests/test_runner.tscn
```

De testrunner doet het volgende:
1. Compileert alle scripts.
2. Laat een bot alle 87 solo-levels spelen.
3. Speelt bot-tegen-bot-duels in elk restaurant, met power-ups.
4. Controleert dat replays exact dezelfde uitslag geven.
5. Test de 25%-sabotagegrens.
6. Test progressie, quests en snapshots.

Op de ontwikkelmachine eindigde hij met `failures=0`.

Online is getest met een server en twee clients, waarbij in elke client een bot speelde:
- De match werd gevonden.
- De servertelling was gelijk aan de lokale score.
- De Elo veranderde met +16 en −16.
- Na 10 s zonder tegenstander startte de bot-terugval.
- Vrienden, clubs, ranglijsten en vriendenkamers werkten.
- Een onmogelijke bestelling werd gemarkeerd.

## Grenzen van deze versie
- **5 van de 8 restaurants** zijn alleen ontworpen: ze staan op de kaart met hun gimmick, maar zijn nog niet speelbaar.
- De muziek is één gegenereerde track voor alle restaurants. Een eigen track per restaurant volgt nog.
- Er is geen account-login: de server herkent spelers aan een spelerscode die de app zelf maakt.
  Voor een echte release heb je inloggen nodig, bijvoorbeeld via Google Play of Game Center.
- De Chef Cup is offline, tegen bots. Een online toernooi op de server volgt nog.
- Team Kitchen 2v2 is gemarkeerd als "later", zoals in het plan.
- De art is getekend in code, als placeholder in de gewenste stijl. Elke tekenfunctie kan door een sprite worden vervangen.
- De balans is met bots gekalibreerd. Echte spelers moeten het nog testen.

## Online zetten (gratis): web-app + server

1. **GitHub:** maak een lege repository en push dit project. De workflow `.github/workflows/web.yml` bouwt bij elke push de
   web-app en zet hem op GitHub Pages (Settings → Pages → Source: *GitHub Actions*).
2. **Render.com:** *New → Blueprint* en kies de repository. `render.yaml` start de server (Dockerfile) op het gratis plan.
   Je krijgt een adres zoals `https://kitchen-clash-server.onrender.com`.
3. Zet dat adres als `wss://…` in `data/net.json` → `web_default_server`, of geef het mee in de link:
   `https://<naam>.github.io/<repo>/?server=wss://kitchen-clash-server.onrender.com`.
4. Op de telefoon: open de link → iPhone: Safari → Deel → **Zet op beginscherm**; Android: Chrome → ⋮ → **App installeren**.

De gratis server slaapt na 15 minuten zonder spelers; de eerste verbinding maakt hem wakker (tot ~1 minuut).
Ratings op de gratis server kunnen bij een herstart verdwijnen.
