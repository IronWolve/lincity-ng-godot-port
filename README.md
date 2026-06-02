# LinCity-NG — Godot Port

An **unofficial, fan-made port** of the classic [lincity-ng](https://github.com/lincity-ng/lincity-ng)
city/economy simulation to **Godot 4**, rebuilt in GDScript with the original game's **isometric
artwork, sound effects and music**. You lay out a city on a grid; buildings produce and consume
*commodities* that flow through a connected transport network; population grows or shrinks
based on how well their needs are met. Win by building a sustainable economy or by evacuating
your population to another world by rocket.

![Gameplay — an isometric city with the build dock, minimap panel and status bar](screenshots/gameplay.jpg)

> 💛 **A fan project, made for fun.** This is an **unofficial, fan-made port** — I'm just a player
> who loves the game, **not** one of the original developers, and this isn't affiliated with or
> endorsed by them. It started one evening because the original LinCity-NG (which is built on
> **SDL**) kept crashing on my Windows machine, and I thought, *"…why not try porting it to Godot?"*
>
> It's shared **as-is** — **no promises, no warranty, and no commitment** to support, maintain,
> finish, or fix anything. Expect rough edges; it may be incomplete or unbalanced. All the real
> credit — the game, its design, and its wonderful artwork, sound and music — belongs to the
> **LinCity-NG** project and the original **LinCity** authors. **Please go play and support the
> original!** (see [CREDITS.md](CREDITS.md)).
>
> **This port snapshot:** `v1` — built **2026-06-02**.
> **Based on upstream:** **LinCity-NG 2.15.0** (git snapshot **2025-05-30**).

> Mechanics, constants, art, sound and music were ported from **LinCity-NG 2.15.0 (git, 2025-05-30)** —
> the C++ source under `src/lincity/` and the assets under `data/`. Graphics, sound and music are the
> original LinCity-NG media (GPL + CC-BY-SA) — see [CREDITS.md](CREDITS.md).

---

## Downloads

Prebuilt binaries are attached to the [**Releases**](https://github.com/IronWolve/lincity-ng-godot-port/releases)
page (these are **not** in the source tree):

| Platform | File | Notes |
|----------|------|-------|
| Windows  | `lincity-ng-godot_windows_ver1.zip` | x86_64. Unzip and run the `.exe`. |
| Linux    | `lincity-ng-godot_linux_ver1.zip`   | x86_64. Unzip; the binary keeps its execute bit. |
| macOS    | `lincity-ng-godot_macos_ver1.zip`   | Universal (Intel + Apple Silicon). Ad-hoc signed, **not** notarized — first launch needs right-click → **Open**, or `xattr -dr com.apple.quarantine "LinCity-NG Godot.app"`. |

Each binary is self-contained (game data embedded). No installer.

---

## Running from source

Open the folder in **Godot 4.6.2** and press play, or from the CLI:

```bash
godot4 --path .                 # run the game
godot4 --path . --import        # (re)import assets / compile scripts
godot4 --headless --path . -s res://scripts/test_headless.gd   # economy smoke test
godot4 --headless --path . -s res://scripts/test_systems.gd    # save/load + sprite test
```

Exporting (Windows / Linux / macOS) uses the presets in `export_presets.cfg`; macOS export needs
ETC2-ASTC textures (already enabled in project settings) and the macOS export template.

### Controls
| Input | Action |
|-------|--------|
| Left-click | place selected building / inspect |
| Right-click | bulldoze (or query, if enabled in Options) |
| Build dock (left) | pick a building category, **Query**, **Bulldoze**, **Water**, **Evacuate**, **Trees**, **Terrain** |
| WASD / arrows | pan camera |
| Middle-mouse drag | pan camera |
| Mouse wheel | zoom |
| Speed buttons | Paused / Slow / Medium / Fast |
| **Space** | toggle pause |
| **F5 / F9** | quicksave / quickload |
| **F1** | toggle the in-game help browser |
| **Esc** | back out / cancel / close any menu or dialog |

A small starter town spawns on launch. Connect buildings to the road network or put them in
range of a **Market** — isolated buildings can't trade and sit idle. Power plants must reach a
**power line** (for high-voltage output) *and* a road (for fuel/labour); substations turn
high-voltage into the low-voltage that runs along roads. Floating HUD panels can be **dragged,
resized, and edge-snapped**.

---

## What's implemented

**Rendering** — full isometric renderer using the real LinCity-NG tile sprites, with sprite
anchoring from the original `images.xml` offsets, back-to-front z-ordering, build-stage /
animation frame selection (per-tile phased so identical buildings don't animate in lockstep),
**fill-level frames** (farms, mines, market, etc. show empty→low→med→full), **directional
transport, power-line and bridge tiles** (auto-selected from connections), and camera pan/zoom.
Falls back to coloured diamonds if a sprite is ever missing.

**Menus & maps** — a main menu with a **New Game** setup (terrain / map size / trees / starting
village), quick **scenario presets**, **Legacy Maps** (loads the original LinCity-NG `.scn.gz`
maps, plus "load from file…"), a slot-based **Load Game** (6 named slots + quicksave + autosave),
Options, Help, Credits and Quit. An **in-game help browser** (F1) renders the original
LinCity-NG help articles with clickable cross-links, and is movable / resizable.

![Main menu — scenarios, Legacy Maps, Load Game, Options](screenshots/menu.jpg)

**Faithful HUD** — using the original GUI icons: a **left build dock** of category icons that
open **flyout submenus** (popping out to whichever side has room); a **bottom-left speed panel**;
a right **tabbed minimap panel** (Map / Stats / $ / Eco) with overlay-toggle buttons; a **bottom
status bar**; an in-game **menu** (Esc) with Sound / Fullscreen / Save-Load / Help / Main-Menu /
Quit; and map **overlays** (pollution, power, fire/health/food/sport cover, coal & ore reserves,
and per-commodity transport flow) — applied to the minimap. Panels are movable, resizable and
snap to screen edges; a consistent green accent marks primary/confirm actions.

**Localization** — UI strings translated into **19 languages** via `assets/locale/strings.csv`,
selectable in Options.

**Audio** — pooled sound-effects player; building click sounds and contextual **ambient
soundscape** (road/rail traffic, harbour, working windmills & industry) that **rotate through
the original numbered sound variants**; and a music playlist (shuffle/loop) with track selection,
volume, and on/off persisted to config.

**Simulation** (`scripts/sim/`, fully decoupled from rendering):
- 10 commodities routed by **per-tile equilibration** through a **connected transport network**,
  plus a separate **high-voltage power-line network** feeding substations.
- 34 building types, data-driven from `BuildingDefs.gd` with the real costs (tech-scaled),
  recipes, storage, tech gates, pollution and upkeep.
- **Six residence tiers** (low/med/high-tech × low/high density) with per-tier birth/death churn.
- **Ground reserves**: ore spread across the map, coal in seams; mines deplete them and shut
  down / clear when exhausted.
- **Population & desirability**: food/water/power/jobs/goods, births/deaths, migration to and
  from an unhoused pool, and **shanty towns** that spawn when housing is short.
- **Range-accurate service cover** (market, health, fire, sports) stamped onto cover grids each
  tick; the health centre cuts pollution deaths.
- **Catastrophes** (optional, default **off**): **fire** can ignite, spread to neighbours, and
  destroy buildings — fought by fire stations; every fire event is reported in the message log.
- **Pollution** that drifts on the prevailing wind, cleared by parks; landfill tips leach.
- **Tech**: schools / universities / monuments produce it; it erodes over time.
- **Money**: income/goods/coal tax, dole, debt interest, upkeep, and **port import/export trade**
  with random multi-year embargoes.
- **Staged construction** for monuments and rockets (consume labour/materials over time).
- **Two win conditions**: the 6-bar **sustainability** track, and **rocket evacuation**
  (5 test launches, then 1000 colonists per successful launch; success chance = tech %).
- **Save / load** to `user://` (JSON) via `SaveLoad.gd`; audio/settings persisted to config.

---

## Architecture

```
scripts/
  Main.gd                 # iso rendering, input, camera, game loop, UI, audio + save wiring
  sim/
    Commodities.gd        # the 10 commodities
    BuildingDefs.gd       # data-driven building catalogue
    Construction.gd       # a placed building instance (inventory, pop, build/fire state)
    World.gd              # terrain, reserves, cover grids, money/tech/pool, stats
    Simulation.gd         # the daily tick engine (the port of simulate.cpp + modules)
    SaveLoad.gd           # JSON save/load (named slots + quicksave + autosave)
    LegacySave.gd         # parse/load original LinCity-NG .scn.gz / .sav maps
    Scenarios.gd          # starting-scenario presets + selection
    Config.gd             # persisted settings (audio, window, language, catastrophes, …)
  render/
    TileSprites.gd        # building id -> real sprite frames + anchor offsets, directional resolvers
  audio/
    AudioManager.gd       # sfx pool, building/ambient sounds, music playlist
  ui/
    MainMenu.gd, HelpBrowser.gd, OptionsMenu.gd, UiIcons.gd, Minimap.gd, EcoGraph.gd
  test_headless.gd        # economy smoke test (excluded from exports)
  test_systems.gd         # save/load + sprite/icon-resolution test (excluded from exports)
assets/                   # tiles/, sounds/, music/, gui/, help/, locale/  (original LinCity-NG media — see CREDITS.md)
scenes/main.tscn, scenes/main_menu.tscn
```

### The tick loop (`Simulation.tick()`)
Each in-game day (100 days = 1 month, 1200 = 1 year):
1. recompute service-cover grids
2. build transport networks + high-voltage power networks; distribute high-voltage
3. equilibrate commodities and run production (with reserve depletion & staged builds)
4. residences (needs, desirability, births/deaths, migration)
5. port trade · fire · shanty spawning · pollution · tech · money · sustainability check

### Distribution model
Commodities route by **per-tile equilibration** (after lincity's `transport.cpp`): transport
tiles buffer commodities up to their capacity and flow toward an equal fill-ratio, metered by a
transfer rate; markets act as relay hubs that bridge to in-range buildings. **Capacity tiers are
enforced** (track 200 < road 2000 < rail 20000 per commodity per tick), so short well-roaded
clusters equilibrate freely while long thin track lines bottleneck — reproducing real congestion:
you must connect producers to consumers, shortages cascade, and the transport tier matters.
High-voltage is a second, separate pool over power lines.

---

## Fidelity notes / remaining polish
- Births/deaths and a few high-throughput recipes are simplified/scaled (noted in code).
- Some balance constants (tech decay, interest) are this port's tuning rather than verbatim
  lincity values.
- A handful of shipped assets aren't yet wired to mechanics (e.g. flame/smoke sprite animation,
  terrain edge-tiling) — fires are simulated and reported but drawn simply.
- The build dock uses one representative icon per category rather than the original's per-tier
  sub-icons.

## Relationship to the original
This is a hobby experiment, **not a replacement** for LinCity-NG and not an attempt to compete
with it. If you enjoy this, please go play and support the original — it's the real thing and
deserves all the love: **https://github.com/lincity-ng/lincity-ng**

## Made with Godot
Built with the [**Godot Engine**](https://godotengine.org) (MIT) — a wonderful free and
open-source game engine. Huge thanks to the Godot community.

## Credits & license
See [CREDITS.md](CREDITS.md). Game design, mechanics and the bundled art / sound / music all come
from **LinCity-NG** (and the original **LinCity** by I J Peters & Greg Sharp) — the media is
dual-licensed **GPL v2 + CC-BY-SA v2**, and all credit goes to its authors. This fan port is
distributed under the **GPL v2 or later** — see [LICENSE](LICENSE).

## Trademarks & affiliation
*LinCity* and *LinCity-NG* are the names of their respective projects. *Godot* is a trademark of
the **Godot Foundation**. This is an independent fan project and is **not affiliated with,
sponsored by, or endorsed by** the LinCity-NG project, the original LinCity authors, or the Godot
Foundation. No third-party logos are used to imply any endorsement.
