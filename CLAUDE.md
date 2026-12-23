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
- Planning tools: Select (Esc; the planning table OPENS WITH SELECT, Ibrahim: no tool picked at first), 1 Wall,
  2 Palisade, 3 Road, 4 Gate, 5 Tower, 6 Building, 7 Field, 8 Pasture, 9 Zone, 0 Erase (also X), Delete = Demolish.
  Select: click a building -> details panel (left; Economy.describe_piece: size, built/planned %, door side,
  homes, storage, workers, recipe, site, carrying share, output now, herd, cost) with Rotate / Remove / Close.
  DOORS on the planning table (Ibrahim: like the city gates, "simple diagonal line, that's it"; he rejected
  arrows, a filled square and a floor-plan swing): the building outline is left open on the door square's edge
  and one diagonal line (the open leaf) is drawn there, BOLD dark ink (linear 0.03) with a light paper edge so it
  reads over kit roofs ("too weak" otherwise) - plan_overlay.gdshader draw_door()/door_shape(), door_tex (side
  bits per square, main._update_doors from WalkGrid.entrances), hover_door for the placement preview
  (Territory.door_for works for unplaced pieces). No door: Blueprints "door": "none" (the well).
  The details panel does not mention the door (only "Cut off" when nobody can reach it).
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
- BIG STEP (Ibrahim 24 Dec "do all, just not the raids"; see docs/GAME_REVIEW.md, all numbers PROPOSED):
  - STARTING LORDSHIP (TerritoryGenerator.add_village; Ibrahim 24 Dec: "an ongoing lordship, bare minimum, but a small
    settlement already, walled, with a small castle"): small castle = the manor as keep inside a curtain wall with
    4 round towers and a gatehouse into the town; the walled town south of it (shares the castle's south wall),
    round corner towers, gatehouse on the old road (south, off the map), west gate to the road to the field;
    inside 3 cottages + 4 houses (64 homes), 2 wells, granary; outside the west gate one 16x10 field (8 farmers).
    50 people (16 children, 29 adults, 5 elders; Ibrahim 25 Dec "start with 50 people"), Estate.START_*; start food
    1430 to last the first spring. Untouched, it grows to 64 by year 2 and needs more fields/tools by year 3. Save version 5 (old versions copied to user://territory_old_v<N>.json).
  - GATES: the opening is the full width of the gate's squares (Ibrahim: a postern must be at least one square);
    the stone pillars stand just outside, in the wall ends (StructureView._build_gate).
    No fixed population: births, ageing (children 3 game years, adults 14, elders 4), deaths, families of 4 move in
    when satisfaction > 50 and there are homes + food, people leave when unhappy / homeless / starving.
    "New start" button (HUD info panel, confirm dialog) -> main.reset_game() (static start_fresh, reload scene).
  - DATA IN ONE PLACE: scripts/sim/catalog.gd (GOODS, JOBS, ANIMALS, SOLDIERS, SEASON_FACTORS) and Blueprints
    (pieces with "homes", "work", "storage", "serves", "soldiers", "cost", "door"; LOOKS = building looks + planning
    wash colour, sent to the overlay shader as look_palette). Jobs and goods are saved by KEY.
  - WALKING (scripts/sim/walk_grid.gd): built walls/palisades/towers/buildings and water block, gates and bridges
    pass, roads cheaper. AStarGrid2D paths for villagers; doors (Territory.entrance_of, door side per blueprint);
    walking distance to the nearest food / goods store (Dial's algorithm). A building whose door can't be reached is
    cut off (no work, warning). VillagerView: persistent figures walk real paths, carry loads to stores; soldiers
    drill on yards or guard gates/towers; unassigned villagers carry goods.
  - ECONOMY (economy.gd): workers fill the best workplaces first; output x site x haul factor 1/(1+dist/225)
    (carriers = unassigned adults raise it); recipes (mill, bakery, brewery, sawpit, charcoal, bloomery, smithy,
    weaponsmith, bowyer, carpenter, armourer, tannery, weaver, tailor, clay pit, brick kiln); fishers (water),
    hunters/foragers (forest), foresters plant trees, forest spreads by itself (Territory.saplings, 60 days).
    Herds breed up to pasture capacity, herders slaughter above 80% (meat, hides), shear (wool), milk.
    Tools work gradually (0.75 + 0.25 x tools/workers). Food spoils; people eat a share of every food in store.
  - SEASONS: crops sown spring, harvest autumn (factors in Catalog), winter firewood, snow/autumn colours
    (global shader param season_look, prop shader foliage/snows). Granary 6000, manor 3000 food.
  - NEEDS -> SATISFACTION: food, homes, warmth, water (wells), variety, clothes, faith (staffed chapel/church),
    ale (tavern), safety (military strength). Satisfaction changes work speed, immigration, leaving. Tax (None/Low/
    Normal/High) brings silver; retinue wages; unpaid soldiers leave. Merchants come 10 days each season to a
    market square reachable from the old road (Trade tab, buy/sell).
  - MILITARY (military.gd): retinue spearmen/archers/men-at-arms share places (manor 4 + barracks 20); levy =
    villagers who keep their job, drill part time, "Call up" stops their work. Kits from the armoury (spears,
    shields, bows, mail); training 0-80% (levy 40%) on training yard / archery range zones (size = room), drill
    setting Guard/Half/Drill, fades without drill; squads of 10; strength. NO RAIDS YET (Ibrahim: not now).
  - ZONES (Zone tool 9, Plan.ZONE pieces dragged as rectangles): training yard, archery range, market square,
    stockyard (goods storage per square), vegetable garden (gardeners). ZoneView props, terrain shader ground.
  - MAP: road across water = wooden bridge (BridgeView, BRIDGE_COST); palisade = cheap timber wall (PalisadeView),
    road across a palisade or wall across a road makes a (wooden) gate; clay deposits by the river; soil
    fertility (field tool shows it; farms yield x fertility).
  - HUD (cleaned up 24 Dec, Ibrahim: "ui cleanup"): slim top bar = date + season work, speed, key numbers with
    tooltips (people, happy, silver, food), Stores (G) / Planning / Help (H) / Menu. Stores panel lists EVERY good
    by group, also those at 0 (faded), with change per day (Ibrahim: see exactly what I have, under a menu).
    Warnings under the bar (first 2, "+N more"). Bottom-left buttons Jobs (J) / People (P) / Army (K) / Trade (T)
    open one page at a time. Menu: build instantly (testing), interface size, save, restart, New start. Orders list
    only when there are orders. Building picker grouped (Blueprints.CATEGORIES), tooltips say what a piece does.
    Esc closes panels.
- Walls rise with scaffolding then get battlements; roads become dirt; fields get ploughed.
  Demolish tool (8): paint over built squares -> demolition order; workers tear down, 50% materials back.
  Cancelling a half-done demolition creates a "(repair)" order. Simple bobbing worker figures (Ibrahim: keep simple).
- All costs/speeds/rates are PROPOSED placeholders (construction.gd, economy.gd, estate.gd).
- Save: user://territory.json (v3: plans, progress, orders, pieces, estate). Older saves still load.
- Interface scales with the window (stretch canvas_items/expand, base 1920x1080, window starts maximized).
  Ctrl/Cmd + = / - changes UI size (user://settings.cfg). Ibrahim: 1280 base too big, fixed pixels too small.

## Visual overhaul (started 24 Dec 2026, Ibrahim: "complete visual overhaul", free assets)
- Free CC0 packs only so far; credits in CREDITS.md. One style: Quaternius.
- Buildings: Quaternius Medieval Village MegaKit (Standard, free) in assets/quaternius_village (glTF + textures).
  Its pieces are made for a 2 m grid (walls 2.0 m wide, 3 m storeys, roofs named in metres) = our squares.
  scripts/views/village_kit.gd (VillageKit.build) builds every building from pieces: a wall per outline square
  (door piece + Door_1_Round leaf on the door square, Window_Wide_Round1 in window walls), corner posts,
  1 storey (2 when the look's height >= 4.5), kit roof Roof_RoundTiles_WxL nearest to the footprint (stretched).
  Look -> walls: stone = uneven brick, timber = plaster, else brick below / plaster above. The well keeps its own model.
  Kit models STAY VISIBLE on the planning table (Ibrahim liked the roofs showing there; hiding them was rejected).
- Castle walls, towers and gates take the kit's uneven-brick stone (wall.gdshader, triplanar; main._stone_from_kit).
  The manor is built from kit pieces (2 storeys stone) with a round tower and the kit's tower roof (ManorView).
- TREES ARE OUR OWN LOW-POLY SHAPES (Ibrahim, 25 Dec: "if we can't use all trees at once, use the low poly trees";
  kit trees near + simple far was rejected). ForestView keeps chunked MultiMeshes (16 squares) and a KIT_TREES switch
  (false) for the Stylized Nature MegaKit trees (assets/quaternius_nature); ore rocks use the kit's Rock_Medium_1.
  KitMesh.load_mesh + kit_prop.gdshader (textures + seasons/snow/paper) draw kit models in MultiMeshes.
  ALL kit textures must be imported VRAM compressed + mipmaps + size limit 1024 (they came lossless without
  mipmaps = huge GPU cost, Ibrahim saw the FPS drop); set this in the .png.import files of any new pack.
- Animals: Quaternius Farm Animals (assets/quaternius_animals, FBX: Sheep, Cow, Pig, Horse) as animated scenes per
  animal in PastureView (scale to real size in MODELS; cattle walk, sheep/pigs only have Idle; loops set in code).
- Building footings on slopes use the kit stone (VillageKit._stone).
- PEOPLE (assets/quaternius_people, PeopleKit): free Quaternius outfits (peasant for villagers/levy, hooded ranger
  for soldiers) have no heads; PeopleKit cuts the head (+ forearms/hands for men; women's outfit has gloved hands)
  out of the free "Superhero" base body by bone weights, adds eyes, eyebrows, hair (tinted, kit hair is grey) and
  beards, and MERGES everything into ONE skinned mesh on the outfit's skin (cached per outfit/sex/hair/beard, LODs
  generated, unused vertices dropped). Universal Animation Library drives all (same 65-bone rig; Godot import drops
  "_Loop" from names: Walk, Idle). VillagerView: one character per figure, animation by state/job (WORK_ANIM),
  advanced manually: every frame within ANIM_NEAR, every 3rd frame farther; shadows only within SHADOWS_NEAR;
  hidden beyond PEOPLE_VISIBLE. Props (logs, sacks, spears, bows) still simple MultiMeshes.
  Cost (test, retina full window): ~11 people = no visible cost; 260 on screen = ~24 FPS (from ~33).
- LOW-POLY PACKS (25 Dec, Ibrahim: "maybe we need more low res libraries"):
  - Low Poly Medieval Village (assets/lowpoly_village, flat colours, NOT IN GIT: licence forbids redistributing raw
    files and the repo is public; .gitignore). Used for: TREES (ForestView uses its Tree_Oak/Birch/Oak_Large/Pine/
    Pine_Tall when present, tinted darker LOWPOLY_TINT, pines evergreen; ~6 ms more than our shapes at a high view,
    our shapes stay the fallback), CROPS (FieldView: Crop_Wheat tile per finished field square, sown spring, grows
    and ripens green->gold in summer, cut square by square in autumn, bare in winter; no shadows - they cost ~20 FPS),
    ZONE PROPS (ZoneView: armour stands + weapon rack, archery targets, market stalls, woodpiles/crates/barrels/sacks,
    cabbage/pumpkin beds + scarecrow).
  - Avramania Props, Tools & Fencing (CC0, assets/avramania_props): tools in hands (PeopleKit.give_tool on hand_r,
    rotation -70 x; VillagerView.TOOLS: axe woodcutters, hammer builders/quarrymen/miners/smiths/carpenters, shovel
    farmers/gardeners/foresters).
  - RG Poly Small Props (assets/rgpoly_props, NOT IN GIT): unpacked, unused (about 5x scale).
  - Village NPC Kit Lite: same Quaternius parts we already use; not used.
  - kit_prop shader split: kit_prop.gdshader (cut-out leaves) / kit_prop_solid.gdshader (no cut-out, for flat models),
    shared kit_prop.gdshaderinc. KitMesh picks cut-out only for textured alpha-scissor materials; material metas
    "source" (model material name) and "tint" (own colour).
- WATER: SphereX Stylized Water (MIT, addons/spherex_water; Ibrahim downloaded it 25 Dec): shaders/water_kit.gdshader
  = their water_core with PAPER defined (our addition: flat waves and pale paper with ink ripples when paper_mix = 1),
  "valley" preset (muted colours, shore foam). TerrainView._water_mesh: one quad per square over water + 1 square
  margin, world space, at water_level (their waves are computed in world space). Old flat-plane water.gdshader is the
  fallback. Cost: small (51-55 FPS over the river in the test).
- WALKING LOOKS (Ibrahim 25 Dec: "walk animations are funny, animals float"): measured with foot-bone tracking.
  Villagers: Walk clip is made for 0.975 m/s (feet planted); they walked 3 m/s -> now WALK_SPEED 1.3 (x road/field
  cost factor) and the clip plays at pace / 0.975 (VillagerView). Animals: the pack's sheep/pigs have no walk and
  the cow's walk holds its legs still for half the loop, so PastureView walks them itself (_walk_legs): hip swing
  SWING, knee lift KNEE on the forward swing, four-beat order, rhythm from leg length and PACE; idle when grazing.
  Planted-foot slide now ~0.08 m/s (animals), ~0.24 (villagers, turns/stops), was 0.3-2 m/s.
  The animal walk starts from the IDLE's first frame (their rest pose has twisted, flat hooves), front knees bend
  back and hind hocks forward, and the hooves' own FOOT bones (children of the root, not of the legs) are moved
  to the leg tips each frame (else the hoof stays behind and the mesh stretches). Ibrahim: the first version was
  "creepy as hell" - check gait strips (8 frames side view) before showing animal motion.
- VILLAGER TURNING (Ibrahim: "turning left and right after a couple of steps"): grid paths zig-zag (straight,
  diagonal, straight) and the figure snapped to face each square. VillagerView._straighten takes out the
  staircase (straight lines over walkable squares no harder to cross, so roads are kept) and the heading turns
  smoothly (lerp_angle) toward where the feet go, and is kept when they stop. Measured: left-right reversals per
  10 s of walking 12.2 -> 0.3, snaps 307 -> 7.
- FOOD BALANCE (Ibrahim 25 Dec: "so many people for a tiny farm", "almost all my people farm"): a farmer now works
  20 field squares (FIELD_SQUARES_PER_FARMER, was 8) and makes 8 grain/day (was 3); other food jobs doubled
  (gardener 5, forager 3.5, fisher 4.5, hunter 2.5 meat). Start jobs: 4 farmers (was 8). Measured: 4 farmers ->
  30 food/day for 19 people; 2 years untouched -> grows to 28 (all homes), food never runs out (low ~250 in the
  first spring). One farmer feeds ~7 people.
- START AT WORK (Ibrahim: people shouldn't all walk out from the keep when the game loads): the first people made
  (start or load) are placed where they would go first and begin there (VillagerView._start_at_work).
- HOMES, ROADS, MARKET (Ibrahim 25 Dec):
  - Every person belongs to a house: Economy.house_people fills houses nearest the manor first (residents[id],
    homeless); the details panel shows "Lives here: N of M". VillagerView figures get a house (p.house) with
    room for them and go home to its door.
  - BUILDINGS MUST TOUCH A ROAD (or a gate): Territory.touches_road in place_problem ("road" ->
    "Buildings must touch a road: draw a road to it first"). The starting village's buildings sit against roads.
  - Starting village has a small market square (8x7) on the west road. Free villagers (_carrier) carry a far
    workplace's goods 25% of the time, else mostly go to the market and talk (state "chat", Idle_Talking clip,
    15-40 s, facing the middle), or rest at their own house.
- LOOK SWITCH (Ibrahim 25 Dec: "use medieval voxel assets for village, walls and everything. lets try"):
  Menu > "Look: Classic / Voxel" (user://settings.cfg [look] style; switching saves and reloads the scene).
  VoxelKit (scripts/views/voxel_kit.gd) with assets/voxel_medieval (NOT in git, no licence): buildings take the
  nearest of its 3 houses fitted to the footprint (long ones a row, wings one each; fronts face the door, pack
  fronts are -z), towers Tower_Complex (3+ squares) / Tower_Simple, gates the Arc, gatehouses Wall_Entrance,
  finished wall runs lined with Wall_Simple(_Windows) pieces fitted to the run (outer face, pack +z, away from
  the manor), the keep = wide house + tower, market stalls = its shops. Walls under construction, wells, trees,
  people, fields keep their normal look. Tests force it with VoxelKit._on = 1 (never write the settings file).
  Cost: ~25 FPS vs ~33 classic in the test.
- Pastures: herds breed in fractions; PastureView shows int(animals) (it used to add/remove one every frame).
- Still procedural: palisade, bridges, zones.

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
5. DONE 24 Dec: the big step above (village start, walking, chains, seasons, people, military, zones, map items).
   Not done yet: raids (Ibrahim: later), manual guard posts, horses/cavalry, beehives/chickens, hay for winter,
   saplings shown before they grow, disease.
Later: first raid, neighbourhood map, dynasty, wider world, walking as the lord.

## Working rules
- Run Godot headless after changes to catch errors, then ask Ibrahim to playtest.
- Test runs MUST pass `-- --no-save` (never load, overwrite or delete his real save).
- Keep data (Territory) separate from views; add new things as new scripts, not into main.gd.
- Use git, commit each working step.
