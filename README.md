# Ada Civilization

A turn-based 4X strategy game in the spirit of the early-90s classics,
written in Ada 2012 with GtkAda (Gtk3 + Cairo). Graphics are deliberately
simple; the focus is on gameplay.

## Build and run

    gprbuild -P civ.gpr
    ./civ

Requires GNAT and GtkAda (Debian/Ubuntu: `gnat gprbuild libgtkada-dev`).

## Features

* 80x50 world that wraps east-west, generated from layered noise:
  continents, climate bands, hills/mountains, rivers, special resources,
  tribal villages.
* 11 terrain types, roads, irrigation, mines, clearing forest/jungle/swamp.
* Cities with a 21-tile radius, automatic citizen placement with a
  selectable focus (balanced/food/production/trade), food storage and
  growth, shields and unit upkeep, trade split into tax/luxury/science,
  corruption by distance to the palace, happiness and civil disorder.
* 41 technologies, 19 unit types (land and sea, ships carry units),
  14 city improvements and 8 wonders.
* Governments: Despotism, Monarchy, Republic, Democracy (+ Anarchy).
* Combat in hit-point rounds with terrain, river, fortification,
  veteran, city walls and pikemen bonuses; stacks die together outside
  cities; zones of control. Hover over an enemy to see your attack odds.
* Diplomacy: contact, peace, war; AIs declare war and sue for peace.
* Computer opponents that expand, improve terrain, build, research,
  change government, defend and attack.
* Save/load (`civ_game.sav` in the current directory).

## Controls

| Key | Action |
| --- | --- |
| Arrows, keypad 1-9, Home/End/PgUp/PgDn | move selected unit (moving into an enemy attacks) |
| B | found city |
| R / I / M | road / irrigate (or clear land) / mine |
| A | automate settlers |
| F / S | fortify / sentry |
| X | explore automatically |
| G then click, or right-click | go to |
| Space / W / N | skip / wait / next unit |
| U / L | wake units on a ship / load onto a ship in a city |
| Shift+D | disband |
| C | centre on unit |
| + / - or mouse wheel | zoom |
| T | tax rates |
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
| `paths` | Dijkstra pathfinding |
| `setup` | map generation and new game |
| `ai` | computer players |
| `game_flow` | turn sequencing, save/load |
| `render` | Cairo drawing of tiles, cities, units |
| `ui`, `ui_dialogs` | GtkAda main window and dialogs |

## Testing

`sim.gpr` builds a headless simulation in which every civilization is
played by the AI (built with assertions and overflow checks):

    gprbuild -P sim.gpr
    obj/sim/sim_main 400 42      # turns, seed

`render_test.gpr` renders the map to a PNG without opening a window.
For GUI smoke tests, `CIV_AUTOSTART=<ms>` starts a game directly and
quits after the given time; `CIV_TESTDIALOG=city|research|civs` also
plays 60 turns and opens that dialog.
