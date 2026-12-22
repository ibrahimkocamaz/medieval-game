# Medieval World Simulation (Godot 4, GDScript)

## Owner
Ibrahim. New to Godot: explain editor steps plainly, one at a time.

## The idea
His childhood game, played with friends on squared paper: drawing maps and cities, editing every square.
The player is one lord leading a dynasty who may rise to king. Build a place by hand, then defend it.
Full design: docs/DESIGN_ROADMAP.txt (v1.0, 22 Dec 2026). Keep its CONFIRMED / PROPOSED / UNDECIDED labels.

## His requirements (CONFIRMED with Ibrahim, 22 Dec 2026)
- Home base is the whole owned TERRITORY (town + surrounding land): one large buildable map,
  later placed inside a larger world map. Everything on the world map depends on it.
- The world is 3D. Build mode is a completely top-down, flat view: the real land seen
  through a "paper filter" (a mix of land and paper, not a pure blueprint), with the square grid.
- You paint squares to PLAN walls, roads, fields, etc. "You are a lord, not a god":
  painting creates plans; workers will build them over time with real materials.
- Single player first; multiplayer maybe later.
- Build piece by piece in the order the player experiences the game (not "specify everything first").
- Looks matter a lot; confirm visual direction with screenshots.

## Current state: step 1 "the planning table" (prototype 1 is in git history, commit 81a40eb)
- 256 x 256 squares, 2 m each (512 m territory; scale is PROPOSED). Generated land: valley with
  manor, forests, river on the east, mountains to the north. Same seed (1066) = same land.
- 3D view: orbit/zoom/pan. Tab: camera folds down into the orthographic paper-filter planning view.
- Planning tools: Wall, Road, Field (rectangle), Erase; brush size; Shift = straight line; undo.
- Plans show in 3D as pegged string outlines + wooden stakes for walls. Auto-saved to user://territory.json.
- Nothing gets built yet: no workers, time, or materials.

## Architecture
- scripts/territory/territory.gd: the ONLY data model (terrain, structures, plans). Views read it.
- scripts/territory/territory_generator.gd: creates the land.
- scripts/views/*: terrain (+ water, planning overlay), forest, plan stakes, manor.
- scripts/camera_rig.gd: 3D camera + animated fold to top-down; its `eased` value drives the
  global shader parameter `paper_mix` (0 = 3D look, 1 = paper look) used by every shader.
- scripts/build_mode.gd: painting tools (the only thing that edits plans). scripts/ui/hud.gd: UI.
- shaders/: plans reach the GPU as an R8 texture (1 pixel per square), so all views agree.

## Next steps (PROPOSED)
1. Ibrahim playtests the planning table and look; adjust feel.
2. Time + workers + timber/stone: plans become construction sites and rise over days.
3. More plan types (buildings drawn as outlines, gates, towers, half-round pieces), elevation info.
4. Then threat/raids, the neighbourhood map, dynasty, wider world (see older order in git history).

## Working rules
- Run Godot headless after changes to catch errors, then ask Ibrahim to playtest.
- Keep data (Territory) separate from views; add new things as new scripts, not into main.gd.
- Use git, commit each working step.
