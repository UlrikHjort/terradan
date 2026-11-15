# Terradan

A turn-based 4X strategy game in the spirit of the early-90s classics,
written in Ada 2012 with GtkAda (Gtk3 + Cairo). Graphics are deliberately
simple; the focus is on gameplay.

![The main map: cities, roads, units and the mini-map](docs/screenshots/map.png)

| City screen | Technology tree |
|---|---|
| ![City screen with build queue](docs/screenshots/city.png) | ![Technology tree](docs/screenshots/tree.png) |

![History graph of the known civilizations](docs/screenshots/history.png)

This is an independent hobby project. It is not affiliated with or
endorsed by the owners of any commercial strategy game.

## Build and run

    gprbuild -P terradan.gpr
    bin/terradan

Requires GNAT and GtkAda (Debian/Ubuntu: `gnat gprbuild libgtkada-dev`).

## Features

* World that wraps east-west (60x40, 80x50 or 100x62), generated from layered noise:
  continents, climate bands, hills/mountains, rivers, special resources,
  tribal villages.
* 11 terrain types, roads, railroads (free movement, +1 shield),
  irrigation, mines, clearing forest/jungle/swamp.
* Cities with a 21-tile radius, automatic citizen placement with a
  selectable focus (balanced/food/production/trade), food storage and
  growth, shields and unit upkeep, trade split into tax/luxury/science,
  corruption by distance to the palace, happiness and civil disorder.
* 58 technologies, 31 unit types (land, sea and air; ships carry units),
  19 city improvements and 11 wonders.
* Governments: Despotism, Monarchy, Republic, Democracy (+ Anarchy).
* Combat in hit-point rounds with terrain, river, fortification,
  veteran, city walls and pikemen bonuses; stacks die together outside
  cities; zones of control. Hover over an enemy to see your attack odds.
* Diplomacy: peace, 16-turn ceasefires and war. Each AI remembers how it
  feels about every civilization (broken treaties, captured cities,
  gifts, refused demands). Talk to them to trade technologies, give
  gifts or demand tribute; AIs offer trades, demand tribute from you and
  swap technologies with their friends.
* Barbarians: land uprisings and seaborne raids that grow with the era;
  they can take and hold cities. A bounty is paid for each one killed.
* Caravans: open trade routes (one-off gold and science plus permanent
  extra trade) or carry shields to a wonder.
* Two ways to win: conquest, or be the first to launch the Space Colony
  (needs Space Flight and a Factory; caravans cannot help); otherwise the game is decided on score in 1975.
* Map options: small/normal/large, sparse/average/abundant land,
  continents/islands/pangaea, barbarians on/off.
* The AI explores by sea, ferries settlers to other islands and sends
  invasion fleets.
* Planned go-to routes are drawn on the map with the number of turns;
  attacks with less than 50% odds ask for confirmation.
* Diplomats (Writing) and Spies (Espionage): move one into a foreign city
  to establish an embassy (see their treasury, research and cities),
  investigate it, steal a technology, sabotage production or a building,
  or incite a revolt for gold. Missions anger the victim; a diplomat in
  your own city makes enemy missions there less likely to succeed.
* Click tiles in the city screen to choose where citizens work.
* Build queues: line up to 6 items per city; the next one starts by
  itself when production completes.
* Celebrations ("We Love the King Day"): size 3+ cities with no unhappy
  and at least half happy citizens celebrate. Under Despotism or Monarchy
  they lose the tile penalty and gain +1 trade on trade tiles; under
  Republic or Democracy they grow by one each turn.
* The modern age: Steel, The Corporation, Refining, Automobile, Mass
  Production, Flight, Advanced Flight, Computers, Rocketry, Nuclear
  Fission and Recycling bring Armor, Mech. Inf., Battleships, Carriers,
  Fighters, Bombers and Nuclear missiles, plus Power Plants, Mass Transit,
  Recycling Centers, SDI Defense and the Manhattan Project. Space Flight
  now needs Computers and Rocketry.
* Aircraft fly over any terrain, ignore zones of control and must end in
  a city or on a carrier (Fighters the same turn, Bombers by the next) or
  they are lost. Only Fighters can attack aircraft in flight, and they
  defend twice as well against air attacks.
* Nuclear weapons: once anyone has built the Manhattan Project, Nuclear
  missiles can be built. A strike destroys every unit within one tile,
  halves the city, leaves fallout and turns the whole world against the
  attacker. An SDI Defense shoots down missiles aimed within 3 tiles.
* Pollution: productive cities (shields over 20) and, with the later
  industrial techs, big cities pollute nearby tiles, which then yield half.
  Settlers clean it up (P). Mass Transit stops pollution from people,
  Recycling Centers cut factory pollution by two thirds and Hoover Dam
  halves it. The city screen shows the risk.
* A council of advisors (V, or Reports > Advisors): domestic, military,
  science, foreign and environmental advice on what needs attention now,
  urgent matters in red: riots, starvation, undefended or threatened
  cities, expiring ceasefires, hostile neighbours, rivals building the
  Space Colony, aircraft low on fuel, pollution and the warming meter.
* Global warming: when the world has more than 12 polluted tiles the
  warming meter (shown in the side panel) rises; at 100% the climate
  shifts: grassland turns to desert or swamp, forests to jungle, and
  coasts are hit hardest.
* Reports: cities, civilizations and wonders, a clickable technology
  tree, a history graph (score, techs, military, cities) and
  demographics rankings.
* Obsolete units can be upgraded for gold in a city (Shift+U).
* Synthesized sound effects (needs `paplay`, `pw-play` or `aplay`;
  toggle under Game menu) and simple unit pictograms.
* Game menu options: map grid, and auto end turn once every unit has
  moved.
* Computer opponents that expand, improve terrain, build, research,
  change government and defend. They gather armies near a target
  city and storm it together (siege engines first), hunt raiders near
  their cities, and give up hopeless sieges. Each AI has its own
  temperament: some stay peaceful, others never stop eyeing their
  neighbours.
* Save/load with a file chooser, quick save/load and an autosave every
  5 turns, all in `~/.local/share/terradan/saves`.

## Controls

| Key | Action |
| --- | --- |
| Arrows, keypad 1-9, Home/End/PgUp/PgDn | move selected unit (moving into an enemy attacks) |
| B | found city |
| R / I / M | road (railroad on a road) / irrigate (or clear land) / mine |
| A | automate settlers |
| F / S | fortify / sentry |
| X | explore automatically |
| G then click, or right-click | go to |
| Space / W / N | skip / wait / next unit |
| P | clean up pollution (Settlers) |
| U / L | wake units on a ship / load onto a ship in a city |
| E | caravan in a city: trade route or help wonder |
| Shift+U | upgrade an obsolete unit (in a city) |
| F5 / F9 | quick save / quick load |
| # | toggle the map grid |
| Shift+D | disband |
| C | centre on unit |
| + / - or mouse wheel | zoom |
| T | tax rates |
| V | advisors |
| Enter | end turn |

Click your city to open the city screen. Shift-click a city to cycle
through units inside it. Middle-click centres the map; click the
mini-map to jump.

## Code layout

| File | Purpose |
| --- | --- |
| `civ_types` | core types and records |
| `rules` | static tables: terrain, units, techs, buildings, governments |
| `world` | global game state, geometry, unit/city bookkeeping, visibility |
| `logic` | city economy, research, movement, combat, settlers, turns |
| `advisors` | the council of advisors' advice for the human player |
| `paths` | Dijkstra pathfinding |
| `setup` | map generation and new game |
| `ai` | computer players, including sea transport |
| `barbarians` | barbarian raids |
| `sound` | synthesized sound effects |
| `game_flow` | turn sequencing, save/load |
| `render` | Cairo drawing of tiles, cities, units |
| `ui`, `ui_dialogs` | GtkAda main window and dialogs |

## Testing

`sim.gpr` builds a headless simulation in which every civilization is
played by the AI (built with assertions and overflow checks):

    gprbuild -P sim.gpr
    obj/sim/sim_main 400 42 ISLANDS LARGE   # turns, seed, shape, size

`obj/sim/human_main` (also built by `sim.gpr`) is a randomized "monkey"
that plays the human side through the same rules entry points as the
user interface, and checks game-state invariants (unit lists, ships and
cargo, worked tiles, citizens, relations, gold) after every turn, plus
save/load round trips every 40 turns:

    obj/sim/human_main 400 7 ISLANDS NORMAL        # turns, seed, shape, size
    obj/sim/human_main 300 7 CONTINENTS NORMAL rich  # start with most techs

`obj/sim/modern_main` runs scripted checks of the modern-age rules
(pollution, warming, aircraft fuel, carriers, air combat, nukes and SDI).

`render_test.gpr` renders the map (`render_main`) and all unit icons
(`icons_main`) to PNGs without opening a window.
For GUI smoke tests, `CIV_AUTOSTART=<ms>` starts a game directly and
quits after the given time; `CIV_TESTDIALOG=city|research|civs|tree|history|demo|advisors`
also plays 60 turns and opens that dialog (`none` opens nothing).
`CIV_TESTTURNS=<n>` changes the number of turns, `CIV_TESTSEED=<n>` the
map seed, and `CIV_TESTAI=1` lets the AI play your side meanwhile. The
README screenshots were made with
`CIV_TESTSEED=11 CIV_TESTTURNS=130 CIV_TESTAI=1 CIV_TESTDIALOG=city CIV_AUTOSTART=20000 bin/terradan`.

## License

MIT, see [LICENSE](LICENSE).
