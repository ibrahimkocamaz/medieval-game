# Medieval World Simulation (Godot 4, GDScript)

## Owner
Ibrahim. New to Godot: explain editor steps plainly, one at a time.

## The idea
His childhood game, played with friends on squared paper: drawing maps and cities, editing every square.
The player is one lord leading a dynasty who may rise to king. Build a place by hand, then defend it.
Full design: docs/DESIGN_ROADMAP.txt (v1.0, 22 Dec 2026). Keep its CONFIRMED / PROPOSED / UNDECIDED labels.
Game review with proposed changes and open decisions: docs/GAME_REVIEW.md (23 Dec 2026, all PROPOSED).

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
- Planning tools (keys 1-9): Wall, Gate, Tower, Building, Road, Field, Pasture, Erase (also X), Demolish; brush; undo.
- Gates, towers and buildings are READY-MADE PIECES (Ibrahim: "keep them as set buildings", realistic sizes,
  no 6x6 gates), defined in scripts/territory/blueprints.gd. Pick one from the picker above the toolbar,
  R rotates, click places; pieces never overlap; Erase/Demolish always remove a whole piece.
  Gates: postern 1, gate 2, large gate 3, gatehouse 3x2. Towers: turret 2x2, round 3x3, great 4x4, square 3x3,
  half-round 3x2 (flat side north at rotation 0). Buildings: cottage, house, longhouse, workshop, storehouse,
  L-shaped barracks, great hall, cross-shaped chapel. Gates/towers may be set into built wall squares.
  Walls and roads are DRAWN AS A LINE (Ibrahim, 23 Dec, "like Songs of Syx"): drag from a square, the line goes
  to the mouse with one bend, first along the axis the mouse first moved on (BuildMode._path_cells, _first_axis),
  as thick as the brush; planned on release with its length shown. Fields/pastures drag rectangles; erase and
  demolish stay freehand (Shift = straight line for them).
  R over a placed piece turns it in place (Territory.rotate_piece, undoable); the piece row has a Rotate button.
  Towers are drawn on the planning table in their real shape (round / square / D) by StructureView
  (paper_ink.gdshader), not as squares.
  Ink labels with the piece name are shown on the planning table (Label3D in StructureView).
- COLLISION (Ibrahim, 24 Dec): plans never overlap (Territory.why_not gives the reason; erase or demolish first).
  Fields, pastures and buildings can't go on forest (woodcutters clear it first); walls, gates, towers and roads
  may cut through forest. Blocked strokes/pieces show a message (Territory.blocked_text).
- ROAD THROUGH A WALL makes a gate (BuildMode._gates_for_road): the wall squares the road crosses become a gate
  as wide as the road (postern 1, gate 2, large gate 3, wider = side by side), only if the road is on both sides.
- Each stroke = one ORDER. Orders list (right): Up/Down to set priority, X to cancel; hovering
  highlights it on the map. Workers fill the top order first (CONFIRMED by Ibrahim: priorities).
- Time: Pause/1x/3x/10x (Space pauses).
- "Build instantly (testing)" switch, ON by default (Ibrahim: build everything instantly for now):
  orders finish at once, free of cost; undo still works. The timed system stays behind the switch.
- People, not workers (Ibrahim: no idle workers, realistic). Population 150 (CONFIRMED), adults = 55%.
  Ibrahim said NOT now: service days, skills/masons, seasons. Army matters: soldiers compete with workers.
- ECONOMY (scripts/sim/economy.gd): ONE VILLAGER POOL, the lord sets how many villagers do each job with
  - / + in the Jobs panel (Ibrahim, 23 Dec: disliked trades + training, wants a pool with chosen numbers;
  trades version is in git history, commit 59baa40). Jobs: farmers (1 per 8 field squares), foragers
  (forager's hut, forest nearby), woodcutters (lodge, forest), quarrymen (quarry, rock), miners (mine, iron),
  smiths (workshop: iron + timber -> tools), soldiers (manor 10 + 20 per barracks), builders (only when instant
  build is off). The + button stops at the job's places; workers = min(chosen, places, adults left) in
  JOB_ORDER; the rest are "unassigned". No automatic food-first any more: warnings tell the lord.
  Start: 55 farmers, 10 soldiers, 17 unassigned. Saves from the trades version keep their numbers as jobs.
  Everyone eats 1 food/day; no tools -> 75% work.
  Homes: 150 old village + houses. Shared stock (no hauling). Storage: FOOD 500 (manor) + 1500 per GRANARY;
  other goods 1000 + 1000 per storehouse; when timber/stone/iron are full, that work stops (land not wasted).
  FINITE LAND (Ibrahim: "it's infinite"): forest squares hold 4 timber (was 10; felling must show), rock 40 stone, iron 15 (Territory.reserves /
  ore). Woodcutters, quarrymen, miners take from the nearest squares around their workplace first; empty forest
  -> grass (trees hidden), rock -> sand (quarry floor), iron -> gone. Building on forest clears it. The changed
  land (ground, deposits, reserves, ore) is saved. Foragers don't deplete. No forest regrowth yet.
  Mines need IRON deposits (Territory.deposits, generated from the seed; one vein ~100 m from the manor).
  The land starts with ploughed village fields (TerritoryGenerator.add_village_fields; added to pre-economy
  saves on load). Old saves without trades are split like the starting village. All rates PROPOSED.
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
- scripts/sim/estate.gd: calendar, population, chosen job numbers, stock. economy.gd: jobs, production, food,
  growth. construction.gd: building rules (its builders come from Economy).
- scripts/views/*: terrain (+ water, planning overlay), forest, stakes, walls (+ anything under
  construction), structures (finished gates/towers/buildings + labels), villagers, manor.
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

## Next steps (agreed order, 23 Dec)
Ibrahim: walking as the lord is one of the LAST things. Before that:
1. Villager pool with chosen job numbers - DONE.
2. Physical people: FIRST VERSION DONE (scripts/views/villager_view.gd): one figure per working adult (max 300)
   + up to 25 unassigned strolling; farmers on fields, woodcutters/quarrymen/miners walk to the next square the
   economy takes, work, carry a log/stone back; soldiers patrol; builders at sites. Goods still go straight to
   stock (no hauling); straight-line walking (no paths around walls yet). Fields labelled 'Field: N farmers'.
3. Many more ready-made buildings + livestock. LIVESTOCK FIRST VERSION DONE (24 Dec): Pasture tool (7) = drag a
   rectangle, min 6x6 (Economy.MIN_PASTURE); it comes WITH its fence and a barn (Ibrahim: no separate fence, no open
   field with animals; "comes with a small barn next to it"). Barn = ready-made piece with "animal" in Blueprints
   (sheepfold/sheep, cowshed/cattle, pigsty/pigs; picker "Animals:"), placed inside the rectangle against the edge
   facing the manor. Touching pasture squares are ONE pasture (Territory.pasture_at / pastures), one fence around it
   (fence sides never touch a barn); a rectangle touching a pasture takes that pasture's animal. Each barn keeps
   its own animals (Economy.ANIMALS: capacity, grazing squares each, output per herder); herders = new job (enum
   value 8, saved by number; 2 per barn). Sheep -> wool, cattle -> food + leather, pigs -> food (new goods wool,
   leather). PastureView draws the post-and-rail fence, a gate on the side nearest the manor, and grazing animals.
   Still to come: mill, bakery, butcher, market, weaver/tanner for wool/leather, breeding.
4. Finish the town and the map (ask Ibrahim what is missing on the map).
Later: first raid, neighbourhood map, dynasty, wider world, walking as the lord.

## Working rules
- Run Godot headless after changes to catch errors, then ask Ibrahim to playtest.
- Test runs MUST pass `-- --no-save` (never load, overwrite or delete his real save).
- Keep data (Territory) separate from views; add new things as new scripts, not into main.gd.
- Use git, commit each working step.
