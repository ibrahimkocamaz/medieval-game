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

## Current state: step 2a "plans get built" (step 1 = commit 844eeee, prototype 1 = 81a40eb)
- 256 x 256 squares, 2 m each (512 m territory; scale is PROPOSED). Generated land: valley with
  manor, forests, river on the east, mountains to the north. Same seed (1066) = same land.
- 3D view: orbit/zoom/pan (trackpad scroll + pinch + -/= keys too). Tab folds the camera into the
  orthographic paper-filter planning view.
- Planning tools (keys 1-8): Wall, Gate, Tower, Building, Road, Field, Erase, Demolish; brush; Shift line; undo.
- Gates, towers and buildings are READY-MADE PIECES (Ibrahim: "keep them as set buildings", realistic sizes,
  no 6x6 gates), defined in scripts/territory/blueprints.gd. Pick one from the picker above the toolbar,
  R rotates, click places; pieces never overlap; Erase/Demolish always remove a whole piece.
  Gates: postern 1, gate 2, large gate 3, gatehouse 3x2. Towers: turret 2x2, round 3x3, great 4x4, square 3x3,
  half-round 3x2 (flat side north at rotation 0). Buildings: cottage, house, longhouse, workshop, storehouse,
  L-shaped barracks, great hall, cross-shaped chapel. Gates/towers may be set into built wall squares.
  Walls, roads and fields are still painted square by square.
  R over a placed piece turns it in place (Territory.rotate_piece, undoable); the piece row has a Rotate button.
  Towers are drawn on the planning table in their real shape (round / square / D) by StructureView
  (paper_ink.gdshader), not as squares.
  Ink labels with the piece name are shown on the planning table (Label3D in StructureView).
- Each stroke = one ORDER. Orders list (right): Up/Down to set priority, X to cancel; hovering
  highlights it on the map. Workers fill the top order first (CONFIRMED by Ibrahim: priorities).
- Time: Pause/1x/3x/10x (Space pauses). Stone/timber stock, no production yet.
- "Build instantly (testing)" switch, ON by default (Ibrahim: build everything instantly for now):
  orders finish at once, free of cost; undo still works. The timed system stays behind the switch.
- People, not workers (Ibrahim: no idle workers, realistic). Population 150 (CONFIRMED). In estate.gd:
  adults = pop x 0.55; farmers = pop / 3 (everyone fed, soldiers too); soldiers set by the lord (+/-),
  capped so farming is covered; builders = adults - farmers - soldiers. Spare builders = "other work".
  Ibrahim said NOT now: service days, skills/masons, seasons. Army matters: soldiers compete with builders.
- Walls rise with scaffolding then get battlements; roads become dirt; fields get ploughed.
  Demolish tool (5): paint over built squares -> demolition order; workers tear down, 50% materials back.
  Cancelling a half-done demolition creates a "(repair)" order. Simple bobbing worker figures (Ibrahim: keep simple).
- All costs/speeds are PROPOSED placeholders in scripts/sim/construction.gd and estate.gd.
- Save: user://territory.json (v2: plans, progress, orders, estate). Step 1 saves still load.

## Architecture
- scripts/territory/territory.gd: land + plans + build progress + orders + placed pieces. The ONLY world data.
- scripts/territory/blueprints.gd: catalogue of ready-made pieces (footprints as rows of '#').
- scripts/sim/estate.gd: calendar, workers, stores. scripts/sim/construction.gd: building rules.
- scripts/views/*: terrain (+ water, planning overlay), forest, stakes, walls (+ anything under
  construction), structures (finished gates/towers/buildings + labels), workers, manor.
- Walls are ONE generated mesh (wall_view.gd), not per-square boxes: top follows ground corners (no seams),
  battlements only on outer edges (thick walls get a walkway), walls pointing into a tower extend to its
  centre (no gaps at round towers), gate pillars close wall ends. Ibrahim: smooth joins are very important.
- Gates: a gate placed on a thick wall reaches through its whole thickness (BuildMode._piece_cells);
  touching gate squares are drawn as ONE gate (StructureView groups them), battlements on outer edges only.
- Ibrahim rejected lean-to roofs for buildings against walls (removed). Buildings keep pitched roofs.
- A Barracks touching a wall: ONLY the strip of squares next to the wall joins like a tower (stone, at
  exactly wall height, battlements on its open edges, so the wall-walk carries on across it); the rest keeps
  its tiled roof with walls raised to wall height (Ibrahim: "not the full barracks", "match the height").
- Where a wall-walk meets a tower or a gatehouse end: a wooden door at wall-walk height.
- scripts/camera_rig.gd: camera; its `eased` value drives the global shader parameter
  `paper_mix` (0 = 3D look, 1 = paper look) used by every shader.
- scripts/build_mode.gd: painting tools. scripts/ui/hud.gd: UI. main.gd wires it all.
- Plans, progress and order ids reach the GPU as small textures (1 pixel per square).
- Colours hard-coded in shaders are sRGB; convert with pow(c, 2.2) (see wall.gdshader).
- R8 flag textures store 1 as 1/255 in shaders: test with > 0.001, not > 0.5.

## Next steps (PROPOSED)
1. Ibrahim playtests step 2a; tune speeds and costs.
2. Step 2b: woodcutters and a quarry so timber/stone are produced (trees really disappear).
3. Building uses: houses limit population, barracks house soldiers, storehouses hold goods.
4. Then threat/raids, the neighbourhood map, dynasty, wider world.

## Working rules
- Run Godot headless after changes to catch errors, then ask Ibrahim to playtest.
- Test runs MUST pass `-- --no-save` (never load, overwrite or delete his real save).
- Keep data (Territory) separate from views; add new things as new scripts, not into main.gd.
- Use git, commit each working step.
