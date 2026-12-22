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

## Current state: step 4 "the economy" (step 1 = 844eeee, step 2a = fe9ef31, prototype 1 = 81a40eb)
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
- Time: Pause/1x/3x/10x (Space pauses).
- "Build instantly (testing)" switch, ON by default (Ibrahim: build everything instantly for now):
  orders finish at once, free of cost; undo still works. The timed system stays behind the switch.
- People, not workers (Ibrahim: no idle workers, realistic). Population 150 (CONFIRMED), adults = 55%.
  Ibrahim said NOT now: service days, skills/masons, seasons. Army matters: soldiers compete with workers.
- ECONOMY (scripts/sim/economy.gd), Ibrahim's choices: jobs by PRIORITY LIST (food jobs first, enough
  to feed everyone), goods in ONE SHARED STOCK (no hauling yet). Jobs: farmers (1 per 8 field squares),
  foragers / woodcutters (forager's hut, woodcutter's lodge: forest nearby), quarrymen (quarry: rock nearby),
  miners (mine: IRON deposits nearby - Territory.deposits, generated from the seed, not saved; one vein ~100 m
  from the manor; shown rust-red on the planning table, as rocky clearings with ore rocks in 3D), smiths (workshop: iron + timber -> tools), soldiers (manor 10 + 20 per barracks),
  builders (only when instant building is off). Leftover adults = "other work". Everyone eats 1 food/day;
  no tools -> 75% work (0.6 made feeding everyone impossible: 1.8 food x 55% adults < 1). Red warnings in the
  top panel (economy.warnings) for tools, food, starving, homes. Homes: 150 old village + houses. Storage per good 1000 + 1000 per storehouse.
  Population grows with food and free homes, starves without food. Labour panel (bottom left) reorders jobs.
  Planning table shows resources: rock = grey hatching, forest = green wash (ground_type_tex). Placing a
  forest/rock workplace shows the counted area (dashed square, NEARBY=12) and a big coloured efficiency label.
  The land starts with ploughed village fields (TerritoryGenerator.add_village_fields; also added to
  pre-economy saves on load, save version 3). All rates PROPOSED.
- Walls rise with scaffolding then get battlements; roads become dirt; fields get ploughed.
  Demolish tool (8): paint over built squares -> demolition order; workers tear down, 50% materials back.
  Cancelling a half-done demolition creates a "(repair)" order. Simple bobbing worker figures (Ibrahim: keep simple).
- All costs/speeds/rates are PROPOSED placeholders (construction.gd, economy.gd, estate.gd).
- Save: user://territory.json (v3: plans, progress, orders, pieces, estate). Older saves still load.
- Interface scales with the window (stretch canvas_items/expand, base 1920x1080, window starts maximized).
  Ctrl/Cmd + = / - changes UI size (user://settings.cfg). Ibrahim: 1280 base too big, fixed pixels too small.

## Architecture
- scripts/territory/territory.gd: land + plans + build progress + orders + placed pieces. The ONLY world data.
- scripts/territory/blueprints.gd: catalogue of ready-made pieces (footprints as rows of '#').
- scripts/sim/estate.gd: calendar, population, stock, job priority. economy.gd: jobs, production, food,
  growth. construction.gd: building rules (its builders come from Economy).
- scripts/views/*: terrain (+ water, planning overlay), forest, stakes, walls (+ anything under
  construction), structures (finished gates/towers/buildings + labels), workers, manor.
- Walls are ONE generated mesh (wall_view.gd), not per-square boxes: top follows ground corners (no seams),
  battlements only on outer edges (thick walls get a walkway), walls pointing into a tower extend to its
  centre (no gaps at round towers), gate pillars close wall ends. Ibrahim: smooth joins are very important.
- Gates: a gate placed on a thick wall reaches through its whole thickness (BuildMode._piece_cells);
  touching gate squares are drawn as ONE gate (StructureView groups them), battlements on outer edges only.
- Ibrahim rejected lean-to roofs for buildings against walls (removed). Buildings keep pitched roofs.
- Barracks/buildings next to walls: no special joining for now (Ibrahim tried two versions, removed both).
- Where a wall-walk meets a tower or a gatehouse end: a wooden door at wall-walk height.
- scripts/camera_rig.gd: camera; its `eased` value drives the global shader parameter
  `paper_mix` (0 = 3D look, 1 = paper look) used by every shader.
- scripts/build_mode.gd: painting tools. scripts/ui/hud.gd: UI. main.gd wires it all.
- Plans, progress and order ids reach the GPU as small textures (1 pixel per square).
- Colours hard-coded in shaders are sRGB; convert with pow(c, 2.2) (see wall.gdshader).
- R8 flag textures store 1 as 1/255 in shaders: test with > 0.001, not > 0.5.

## Next steps (PROPOSED)
1. Ibrahim playtests the economy; tune rates.
2. Walking as the lord; a first threat (raid) testing walls and soldiers.
3. Then the neighbourhood map, dynasty, wider world.

## Working rules
- Run Godot headless after changes to catch errors, then ask Ibrahim to playtest.
- Test runs MUST pass `-- --no-save` (never load, overwrite or delete his real save).
- Keep data (Territory) separate from views; add new things as new scripts, not into main.gd.
- Use git, commit each working step.
