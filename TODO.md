# LinCity-NG Godot — TODO / Parity Backlog

Status after the big parity pass. `[ ]` todo · `[~]` partial/approximated · `[x]` done.
Priority: 🔴 high · 🟡 medium · 🟢 polish.

## Simulation / game logic
- [x] 🔴 **Vehicles & traffic** — animated cars on the road network (Vehicles.gd), capped by
  population, with a traffic overlay. *(Vehicle sounds still TODO.)*
- [x] 🔴 **Transport** — true per-tile routing: transport tiles buffer commodities up to their
  capacity (track/road/rail) and flow toward equal fill-ratio, metered by TRANSPORT_RATE, so
  low-capacity links congest and long supply lines lag. Markets relay to in-range buildings.
- [x] 🔴 **Evacuate tool** — clears residents (→ pool) and stored goods from a building.
- [x] 🔴 **Water / flood build tool** — lay water; bulldoze to dig it out.
- [x] 🟡 **Coal survey** — £1,000,000 one-time gate on the coal-reserve overlay.
- [x] 🟡 **Ore mine → lake** on exhaustion.
- [x] 🟡 **Commune → parkland** after ~10 idle years.
- [x] 🟡 **Port import + trade embargoes** (random multi-year per-commodity restrictions).
- [x] 🟡 **Burnt-tile ruin** left after a fire, clears after ~1 year.
- [~] 🟡 **Map generation** — generators (delta/desert/temperate/swamp), altitude noise, tree
  growth. Full river-drainage basins still approximate.
- [x] 🟡 **Configurable map size** (Options: 48–96).
- [~] 🟡 **Pollution model** — single grid + NE drift + parks; not yet split air/ground/water.
- [x] 🟢 **Bridges** — transport over a river costs 30× (bridge) and the tiles where the span
  meets land now render as sloped ramps (bridge_<kind>_slope1), flat over open water.
- [x] 🟡 **Residence tiers** — all 6 lincity types (LL/ML/HL/LH/MH/HH) with per-tier birth/death-
  rate modifiers (slums churn fast, hi-tech towers are stable), faithful BR/DR formula.
- [~] 🟢 **Tech-decay** formula (still simplified).
- [x] 🟡 **Fire spreading** — burning buildings ignite flammable, uncovered neighbours; gated by
  the new **Catastrophes** option (Options screen, default off).
- [x] 🟡 **Health centre teeth** — health cover now cuts pollution deaths ~4× and lowers the
  emigration/death rate (on top of its existing labor/goods cost & desirability bonus).
- [x] 🟡 **Service-cover warm-up** (~3 months before health/fire/sport cover activates).
- [x] 🟡 **In-the-red restrictions + −2bn credit cap** (paid builds blocked while in debt).
- [x] 🟢 **people_pool decay**.
- [~] 🟢 **Tip buried-waste** — full tips now leach pollution into the ground; re-excavation still TODO.
- [x] 🟡 **Windmill tech-scaling** — low-tech windmill output rises with tech (up to 2×), shown in the inspector.
- [x] 🟡 **University needs students** — can't build a university without ≥1 per 4 schools (lincity rule).
- [~] 🟢 **Monument** — staged build + tech fades by 40% tech (exact expiry still simplified).
- [x] 🟢 **Multiple rockets** (pad rebuilds after launch).
- [x] 🟢 **MIN_RES_POPULATION** floor.
- [x] 🟢 **Tree growth/spread** + plantable trees (tree tool).

## Save / load / scenarios
- [x] 🔴 **Continue / autosave** (autosaves to a "continue" slot on returning to menu).
- [x] 🟡 **Quicksave / quickload** (F5/F9).
- [x] 🔴 **6 named save slots + metadata** — Save/Load… screen shows year/money/pop per slot.
- [x] 🔴 **Load original `.scn.gz` / .sav maps** — LegacySave.gd reads the gzip-XML; all 6 bundled scenarios load (Rocket_98 = 3037 buildings). Menu: "Legacy Maps…" + load-from-file picker.
- [~] 🟢 **Save in original .scn.gz format** — "Export .scn.gz…" writes the 2130 gzip-XML (round-trips through our loader). Full C++-engine round-trip not verified (some original fields are written as defaults).

## Options / settings
- [x] 🔴 **Options screen** + persistent `user://config.json` (Config.gd / OptionsMenu.gd).
- [x] 🔴 **Volume sliders** (SFX + music) and on/off toggles.
- [x] 🟡 **Music track selector** (prev/next + label).
- [x] 🟡 **Car-animation toggle**, **world-size**, **fullscreen**, **right-click=query** toggles.
- [x] 🟡 **Resolution picker** (Options: 1280×720 … 1920×1080, windowed).
- [x] 🔴 **Localization** — 19 languages. EVERY visible UI string now goes through tr(): build-
  category dock labels, status/stat bars, speed & overlay names, dialogs, tooltips, page names.
  Translation CSV harvested from the original .po catalogs and extended — category names, speed/
  overlay labels and other port-specific strings filled (commodity-derived labels reuse the real
  upstream term per language; the rest curated across the 19 locales). Help/tutorial localized;
  language picker in Options.

## UI / HUD
- [x] 🔴 **Dialogs**: New-Invention popup, bulldoze-expensive warning, coal-survey confirm,
  rocket-launch (Launch/Later/Go-to), City Statistics, Credits.
- [x] 🟢 **Money digit-grouping** — shows "$32 966 733" everywhere.
- [x] 🟡 **Trade dialogs** — Port export/import per-commodity toggles AND market per-commodity relay
  toggles (Trade button when a port or market is selected; a disabled commodity isn't buffered/relayed).
- [x] 🔴 **Query / MPS info pages** — inspector cycles Inventory / Production / Ground (› button).
- [x] 🟡 **PBar** — Stats tab shows ▲/▼/· month-over-month trend (coloured) AND a slim fill-bar per
  metric, proportional to that metric's running peak.
- [x] 🟡 **Economy-graph** — log-scale population line + linear others, plus the 6 sustain bars.
- [x] 🟡 **Minimap click-to-jump**.
- [x] 🟡 **Overlays**: pollution, power, fire/health/food/sport cover, coal & ore reserve,
  **traffic, starvation, unemployment, terrain-height**, plus **per-commodity flow** (food/goods/
  ore/coal load on the transport net, a congestion heat-map) — round buttons + `v` cycle.
- [x] 🟡 **Hide-tall-buildings** toggle (`h`).
- [x] 🟡 **Drag-to-build** roads/track/rail/power line.
- [x] 🟡 **Coverage-radius preview** — selecting a ranged building (fire/health/market/sport) shows
  its service disc on the map at the hover tile before placing.
- [x] 🟢 **Edge-scroll panning**.
- [x] 🟢 **Tree/terrain tools** — tree, water, and a fertile↔dry terrain-paint tool.
- [x] 🟢 **Zoom-to-cursor** + `+/-` keys.
- [x] 🟢 **Control parity** — right-click=query option; distinct **Query** tool (`Q`).
- [~] 🟢 **Scenario briefing** — shown as a status message, not a dialog.
- [x] 🟢 **Draggable windows** — info panel, Map/Stats panel, Help & Options all drag by their title; all closable.
- [x] 🟢 **Parkpond** — hold Shift while placing a Park to lay a pond.
- [x] 🟢 **FPS counter** (status bar).
- [x] 🟢 **Credits screen** (main menu).
- [x] 🟢 **Building animations** — mines, industry, windmills, fire station, sports, commune animate while active.
- [x] 🟢 **Keyboard shortcuts** — `+/-` zoom, `v` overlay cycle, `Q` query, `h` hide, `I`, Esc,
  Space, F1, F5/F9, F11, m/n (info pages), Alt+Enter & F11 fullscreen.

## Help / tutorial
- [x] All help articles + tutorial pages ported & reachable.
- [x] 🟡 **Context help** — right-click a build icon opens that building's help page.
- [ ] 🟢 Multi-language help · draggable help window · interactive tutorial.

## Audio
- [x] 🟢 **Music selection by tech level**.
- [~] 🟡 **Per-action building sounds** (play building sound on select; build/bulldoze sfx).
- [x] 🟡 **Vehicle/ambient sounds** — sparse contextual one-shots (rail/harbor/water) every ~24s.
- [~] 🟢 **Ambient sounds** — rail/harbor/water wired (sparse); raze/build variants still single.

## Menus / screens
- [x] 🟡 **Main-menu background artwork** — uses the original menu_back.png (other screen
  backgrounds bundled and available for later use).
- [x] 🟡 **New Game setup screen** — pick terrain generator + map size + trees + village,
  then start free-play. (Quick scenario presets still available too.)

## Gameplay gating
- [x] 🔴 **Tech-gating** — buildings can't be built until their tech requirement is met;
  locked buildings are greyed out in the build flyout; "New invention" notice now matches
  a building actually unlocking.

---
### Deferred by design (impractical to do well here)
Nothing major outstanding. Legacy .scn.gz load/export, a true per-tile transport router with
congestion, all 6 residence tiers, bridge-ramp art, per-commodity flow overlays, and full-coverage
UI localization across 19 languages are all implemented. Remaining items are minor polish
(air/ground/water pollution split, river-drainage basins, finance inspector page, a few keybind
niceties) — tractable future increments, not parity gaps.
