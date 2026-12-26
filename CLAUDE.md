# Medieval World Simulation (Godot 4, GDScript)

## READ FIRST: note from another Claude (chat with Ibrahim, 26 Dec 2026)
Ibrahim did not like the "1 family = 3 adults" system and wants individual people back: names, family trees, births,
deaths, visible children, single-person jobs, loyalty. The new plan is **docs/FAMILY_SYSTEM.md**. Where it disagrees
with the FAMILY SYSTEM entries below, the new document wins.

What I changed (documents only, NO game code):
- docs/FAMILY_SYSTEM.md: new. Rules, numbers, build order in 8 steps, and checks.
- docs/UI_GUIDELINES.md: worker slots instead of family slots; matching small wording changes.
- CLAUDE.md: this note.

Before you start:
- STOP the old plan: do not build FAMILY SYSTEM step 4 (fields) or step 5 (militia).
- Do NOT revert the family commits (358921f, 433d59f, 575c023). Later UI work sits on top of them. Copy the old named
  people from `git show a5c9e3b:scripts/sim/folk.gd` instead.
- `Economy.assign()` refills jobs in JOB_ORDER, so a death can take a worker from another job. Ibrahim wants the place
  left empty when nobody is free (document, section 6).
- I read the code but did not run the game. The numbers come from a separate simulation. If the code shows something
  different, trust the code and tell Ibrahim.
- Do step 1 only, then let Ibrahim test. When all steps are done, remove this note and update the entries below.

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
- The world is TOP-DOWN 2D, drawn in code, no asset packs (Ibrahim, 24 Dec 2026: "a lot easier for us to just use
  code ... keep the game as light as possible so we can just focus on features"; this replaces "the world is 3D").
  Build mode (planning table) is the same map seen through a "paper filter" (a mix of land and paper, not a pure
  blueprint), with the square grid.
- You paint squares to PLAN walls, roads, fields, etc. "You are a lord, not a god":
  painting creates plans; workers will build them over time with real materials.
- Single player first; multiplayer maybe later.
- Build piece by piece in the order the player experiences the game (not "specify everything first").
- Looks matter a lot; confirm visual direction with screenshots.

## Current state: step 4 "the economy" (step 1 = 844eeee, step 2a = fe9ef31, prototype 1 = 81a40eb)
- 256 x 256 squares, 2 m each (512 m territory; scale is PROPOSED). Generated land: valley with
  manor, forests, river on the east, mountains to the north. Same seed (1066) = same land.
- 2D view: zoom toward the mouse (wheel / pinch / -/=), pan (middle or right drag, WASD/arrows). Tab blends into
  the paper-filter planning table (0.35 s).
- Planning tools: Select (Esc; the planning table OPENS WITH SELECT, Ibrahim: no tool picked at first), 1 Wall,
  2 Palisade, 3 Road, 4 Gate, 5 Tower, 6 Building, 7 Field, 8 Pasture, 9 Zone, 0 Erase (also X), Delete = Demolish.
  Select: click a building -> details panel (left; Economy.describe_piece: size, built/planned %, door side,
  homes, storage, workers, recipe, site, carrying share, output now, herd, cost) with Rotate / Remove / Close.
  DOORS on the planning table (Ibrahim: like the city gates, "simple diagonal line, that's it"; he rejected
  arrows, a filled square and a floor-plan swing): the building outline is left open on the door square's edge
  and one diagonal line (the open leaf) is drawn there, BOLD dark ink (linear 0.03) with a light paper edge so it
  reads over roofs ("too weak" otherwise) - map2d.gdshader draw_door()/door_shape(), door_tex (side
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
  Towers are drawn in their real shape (round / square / D) by WorldView, not as squares.
  Ink labels with the piece name are shown on the planning table (LabelLayer, screen space).
- HOVER CARD (Ibrahim 24 Dec: from above every building looks alike): pointing at a piece on the land view (or with
  the Select tool) outlines it (HoverView: gold edge of its squares; towers and the well in their real round/D shape
  via WorldView.piece_outline) and shows a card beside the mouse (scripts/ui/hover_card.gd): name, picker group,
  Economy.describe_piece lines without cost. STORES show how full they are (Ibrahim): stock is one pool per kind,
  each store holds its share (its room / room of all such stores), e.g. "Holds 947 food - fullest: grain 12%" plus
  EVERY good it holds "Grain: 729 of 6000 (12%)" (Ibrahim: no "and N more") (Economy._store_lines). Hidden while placing/painting, over the UI, or mid-blend.
- PEOPLE BY NAME - REPLACED 25 Dec by the family system (no names/ages; see FAMILY SYSTEM step 2). Old notes: (Ibrahim 24 Dec: "each person to have real name, info, what they are, what are they doing"):
  scripts/sim/folk.gd (Folk, main.folk, saved as "folk"; old saves generate people from the counts). Each person:
  first + family name (medieval English lists), sex, age (human years: child 0-13, adult 14-55, elder 56+, aged
  at the stage's pace and held at the edge until the numbers move them), household, home (house id), job,
  workplace id, levy, spouse/father/mother. Estate/Economy still own the NUMBERS; Folk.update follows them (oldest
  child grows up, oldest adult grows old, oldest elder dies (toast), baby to a couple, family of 4 arrives,
  homeless/jobless leave first). Economy.house_people asks Folk (families kept together); main._update_folk
  gives jobs from Economy.workers + workplaces (retinue takes men first). VillagerView: one figure per person
  (max 400: workers, unassigned, children (smaller, play near home/market), elders (grey, slower, home/market)),
  VillagerView.activity(pid) says what they do now. Hover a villager on the land view: gold ring + card (name,
  role and age, Now: activity, family, household, home, work, levy). House cards list residents by household,
  workplaces their workers by name. People page (P): townsfolk list by household, click a name to go to them.
  CLICK a villager (Ibrahim: they walk away from the mouse) -> PersonPanel (scripts/ui/person_panel.gd) pinned top
  left, live "Now:", ring stays on them; Follow (F) keeps the camera on them until the view is dragged/moved
  (CameraRig.panned); click open ground / Esc / Tab closes; clicking another villager switches.
  The selected villager has a TAG above them on the map (PersonPanel._tag) with what they do now (Ibrahim 25 Dec).
  VillagerView.activity() is exact: job + place + load + distance ("Carrying 12 grain to the Granary - 40 m to go",
  "Hammering at the anvil in the Smithy - making tools" from the furniture they stand at, "Asleep in bed in the
  House", farmers by season, "Following tracks through the forest"). Hunters/foragers/foresters go to real forest.
- INTERIORS (Ibrahim 25 Dec: "every building will have interior. and people wont wait outside"; he chose ready-made
  layouts, realistic sizes, toggle key + button): scripts/territory/interiors.gd (Interiors, main.interiors) holds a
  furnished floor plan per building key (LAYOUTS, metres at rotation 0, door on the south side; turned with the piece)
  and the spots people use (USES: sleep / sit / work / store). Buildings are LIFE-SIZE now (cottage 4x3 = 8x6 m, 6
  homes; house 5x4, 8; longhouse 9x4, 14; townhouse 4x5, 12; hall 11x7; workshops 4x3..5x4; storehouse 8x5). The door
  is the layout's door square (bottom row nearest the middle, or "door_cell" for the cross-shaped chapel/church) when
  free (Territory.door_for). InteriorView (scripts/views/interior_view.gd, over WorldView): floors, walls with the
  doorway, furniture; I key / "Interiors (I)" top-bar button lifts the roofs (WorldView fades them), not on the planning
  table. VillagerView: people walk in through the door to their spot (home = bed/bench/hearth, craft/service workers at
  their workstation, deliveries into the store's stacks; _go_in, _route) and are hidden under the roof unless lifted.
- COLLISION (Ibrahim, 24 Dec): plans never overlap (Territory.why_not gives the reason; erase or demolish first).
  Fields, pastures, buildings and towers can't go on forest (woodcutters clear it first; towers added by Ibrahim
  24 Dec); walls, gates and roads may cut through forest. Blocked strokes/pieces show a message (Territory.blocked_text).
- ROAD THROUGH A WALL makes a gate (BuildMode._gates_for_road): the wall squares the road crosses become a gate
  as wide as the road (postern 1, gate 2, large gate 3, wider = side by side), only if the road is on both sides.
- Each stroke = one ORDER. Orders list (right): Up/Down to set priority, X to cancel; hovering
  highlights it on the map. Workers fill the top order first (CONFIRMED by Ibrahim: priorities).
- CALENDAR (Ibrahim 25 Dec: a month like Manor Lords, 20-25 real min at 1x, but only 10 days "because i dont want
  someone walking all day to reach the storage"): 12 months x 10 days (Estate.DAYS_PER_MONTH, MONTHS from March; Spring
  Mar-May ... Winter Dec-Feb, harvest September), a day = 135 s at 1x (SECONDS_PER_DAY), month 22.5 min, year 120 days =
  4.5 h; people walk ~440 m a game day. Date "6 September, Year 1". Per-day rates unchanged in game days.
- FAMILY SYSTEM step 1 BUILT (houses + settlers): scripts/sim/families.gd (Families: all the numbers). Estate.families
  (saved, + settled_month); people() = families x 3, all adults (children/elders getters are 0). Living spaces = 1 family
  per 12 squares of a home, max 4, min side 3 (cottage 4x3 = 1, house 6x4 = 2, longhouse 9x4 = 3, townhouse 4x6 = 2,
  camp 5; Blueprints "homes" is only a flag now; great hall no homes). Economy.spaces / homes (= spaces x 3, people units)
  / free_spaces / settlers_next / no_family_reason. SETTLERS on day 1 of each month (Economy._people): approval 75%+ 2
  families, 50%+ 1, 25%+ 0, under 25% one leaves; +1 in the first 12 months at 50%+; capped by free spaces. Folk: one
  household of 3 adults per family (couple + grown child, or + a sibling), arrives/leaves whole (unassigned first, then
  homeless), no ageing/births/deaths. Progress NEEDS in families: Hamlet 7, Village 12 + hall, Small town 20 + guard
  room, Town 40.
- FAMILY SYSTEM step 2 BUILT (jobs). Ibrahim 25 Dec (after I first kept named people): "one job slot is for a family of
  3 ... no more ages, no more names of people ... people are single people, jobs are for families". So: NO person names,
  ages, spouses or children anywhere. Folk = families only: 3 figures per family (decoration, sex only for drawing), all
  sharing the family's home, job, workplace; labels "Woodcutter family" / "Family without work"; toasts "2 new families
  moved in (6 people)". Estate.jobs and every work "slots" count FAMILIES (Blueprints slots = his doc table: woodcutter
  3, sawpit 2, forester 2, charcoal 3, hunter 2, forager 4, quarry/mine 4, windmill 3, bakery 3, smithy 2, smelter 2,
  brewery 2, tannery 3, weaver 3; the rest OURS). + / - adds/removes one family ("No free families"). Fields: 1 family
  per 120 squares (Economy.farm_units). Output per family = 3 x the old per-person rates (Economy.PER_FAMILY) until step 3.
  Builders: families x 3 people of build speed. Retinue soldiers are NOT families (hired from outside, counted one by
  one, no figures until step 5). Top bar: "5 (15 people)", single-person icon "Free N" in PEOPLE (Ibrahim: "dont show free people as family. show individual"; red at 0, warning). COUNTS SHOWN IN PEOPLE (Ibrahim 25 Dec: "dont count people as families. show as individual people"): top bar
  people "15", homes "15 / 21" people, stage needs "21 people", settlers "6 people move in (2 families)", toasts "6 new
  people moved in", warnings in people. Families stay the unit for jobs/homes underneath (building tiles = families), housed / spaces. Building panel:
  family icon "Families - 2 / 3 + (6 people)"; cards "Woodcutters: 2 / 3 families (6 people)". People page lists
  families. Old saves: jobs in people -> ceil(/3), named people made again.
- FAMILY SYSTEM step 3 BUILT (food + fuel). UNITS KEPT (Ibrahim: "go"): 1 game food = 1 person-day, month = 10 days, so
  doc numbers x 30 (Families.DOC_FOOD): eating 30 a family a month (unchanged). Per family: farming 120 squares x 0.4 x
  30 x soil a year (farmer out 2.0 per 20-square unit), hunting 120 a month (meat 4 per person-day, no season; the hut's
  2 families = the doc's cap of 8), foraging 150 a month Apr-Sep only (Catalog "months": "forage", Economy.month_factor),
  capped at 1 a month per forest square within 12 (Economy._work_units, workplace "forest"); fishing 3, gardens 3 (OURS).
  Wood burned = timber 1 a family a month, 2 in Dec-Feb (Economy.FIREWOOD). Woodcutters keep 1.2 per person (timber also
  builds). Spoilage per day = doc monthly / 10 (grain 0.1%, veg 0.5%, meat/fish 0.8%, bread 1%; kitchen x0.6). Warnings
  Sep-Nov: food under 6 months (10 if farming only), timber under 9 per family. Doc 3-year test (20 families, 10 farming
  on 1200 squares, 3 woodcutting, 180 doc food + 180 timber from 1 Jan) passes: lowest food 101 doc, never hungry.
  Next: fields (step 4), militia (step 5).
- FAMILY SYSTEM (Ibrahim 25 Dec, his doc pasted in chat): 1 family = 3 adults, families are the unit for
  homes / jobs / food; his answers: militia output = (3 - away)/3; foraging capped by forest (1 food/month per 30 forest
  squares within 12, Apr-Sep), hunting 8/month per ground; no granary/storehouse families; spoilage stays (per month:
  grain 1%, veg 5%, meat/fish 8%, bread 10%); no separate firewood (families burn timber 1/month, 2 in Dec-Feb); keep our
  approval formula; paid soldiers stay as the lord's retinue HIRED FROM OUTSIDE (fee 20/25/50 silver + wage, barracks /
  guard room places, kit, 10 days training), separate from families; families give militia (2 each). Build in his order
  (houses + settlers, jobs, food/firewood, fields, militia), stopping after each for him to test.
- Time: Pause/1x/3x/10x (Space pauses). OLDER PACE (Ibrahim 25 Dec, chose "both, balanced"): a game day was 30 s at 1x
  (Estate.SECONDS_PER_DAY, was 12) and people walk 3.25 m/s (VillagerView.WALK_SPEED, was 1.3), about 100 m of walking
  a game day; before, carrying across town took weeks (a spear order took 33 days, now about 6). A year = 1 h at 1x.
- "Build instantly (testing)" switch, ON by default (Ibrahim: build everything instantly for now):
  orders finish at once, free of cost; undo still works. The timed system stays behind the switch.
- BIG STEP (Ibrahim 24 Dec "do all, just not the raids"; see docs/GAME_REVIEW.md, all numbers PROPOSED):
  - NEW START (Ibrahim 25 Dec, replaces the walled-town start completely; "the lord lost his home"): 10 people
    (Estate.START_PEOPLE 2 children, 7 adults, 1 elder), no jobs, a cart of supplies (START_STOCK ~880 food, timber,
    stone, tools, 2 spears/shields, 100 silver) on EMPTY land, NO ROAD (Ibrahim 25 Dec: "remove the road and let me
    set up the camp where i want"). The lord places the CAMP (Building > Manor > Camp, first in the picker; once, before
    the hall; pitched at once, no order; WorldView._draw_camp tents + cart + fire; homes 10, storage food 1500 / goods
    400 / arms 20, water 12). TIME WAITS (main: dt 0) until the camp exists. Then the manor hall. Campers MOVE INTO real homes as soon as one has room (Ibrahim 25 Dec;
    Folk.house: camp homes are used last, households kept together). The camp PACKS UP BY
    ITSELF (Economy.camp_can_go / pack_camp, checked by main once a second, toast) once a manor hall exists, the other
    homes house everyone and the other stores hold every good in stock. Warnings guide each step. A hall + 80-square
    field + 4 farmers reaches 19 people in year 1. Save version 7 (older saves copied to user://territory_old_v<N>.json).
  - MODULAR MANOR (Ibrahim 25 Dec: "manor needs to be modular", ready-made rooms): Building tool group "Manor".
    "manor_hall" ("manor": "hall", 6x4, NO homes (Ibrahim 25 Dec: "why are people living in my manor hall"), storage 1000/300/20, water 20) is placed first and only once; rooms
    ("manor": "room") must share a side with the hall or another room (Territory.place_problem with key; reasons
    manor_first / manor_twice / manor_touch): Lord's chamber (+3 mood, no homes), Storeroom (food 1500, goods 400),
    Kitchen (food spoils x0.6), Guard room (6 soldier places, arms 30), Manor chapel (faith 25, no priest), Solar
    (+10% tax). Territory.manor_id() = the hall, else the camp (cached, reset on plans_changed); manor_door() /
    manor_centre() follow it (homeless, fallback store, road network seed, guards, camera). Economy.BASE_STORAGE and
    MANOR_WATER are 0: all storage and water come from pieces. No fixed keep any more (structures unused).
    Later: manor rank (Hall -> Manor house -> Fortified manor -> Castle) from rooms; joined roofs.
  - GATES: the opening is the full width of the gate's squares (Ibrahim: a postern must be at least one square);
    the stone pillars stand just outside, in the wall ends.
    No fixed population: births, ageing (children 3 game years, adults 14, elders 4), deaths, NEWCOMERS move in
    (Ibrahim 25 Dec "why not 1 or 2": Economy.NEWCOMERS = one person, a couple, couple + 1 or 2 children, weighted;
    next_group shrinks to fit the free homes; Folk.incoming makes them and names them in a toast)
    when satisfaction > 50 and there are free homes + food (Economy.no_family_reason; Ibrahim 25 Dec "takes forever to
    reach 20": arrival_rate = a family about every 6 days at 60%, was ~40; camp + 3 cottages reaches 20 on day ~17;
    warning "No new families will come: ..." before the Village stage; people chip tooltip "Next family of 4: in N days"), people leave when unhappy / homeless / starving.
    "New start" button (HUD info panel, confirm dialog) -> main.reset_game() (static start_fresh, reload scene).
  - DATA IN ONE PLACE: scripts/sim/catalog.gd (GOODS, JOBS, ANIMALS, SOLDIERS, SEASON_FACTORS) and Blueprints
    (pieces with "homes", "work", "storage", "serves", "soldiers", "cost", "door"; LOOKS = building looks + planning
    wash colour, sent to the overlay shader as look_palette). Jobs and goods are saved by KEY.
  - WALKING (scripts/sim/walk_grid.gd): built walls/palisades/towers/buildings and water block, gates and bridges
    pass, roads cheaper. AStarGrid2D paths for villagers; doors (Territory.entrance_of, door side per blueprint);
    walking distance to the nearest food / goods store (Dial's algorithm). A building whose door can't be reached is
    cut off (no work, warning). VillagerView: persistent figures walk real paths, carry loads to stores; soldiers
    drill on yards or guard gates/towers; unassigned villagers carry goods.
  - ECONOMY (economy.gd): workers fill the best workplaces first; output x site. CARRYING IS REAL (Ibrahim 25 Dec,
    scripts/sim/haulage.gd, economy.haulage, saved as "piles"): what is made waits on the workplace's PILE (fields:
    one pile out on the fields) until a figure carries a load (up to 100) to the store of its kind nearest BY WALKING
    (WalkGrid.nearest_store follows the walking-distance field; carts measure along the roads); only then
    is it in stock (Stores rates = used + delivered). Workers carry their own after 2 work rounds; villagers without
    work fetch from the fullest piles. A full pile (20 days of output) stops that work ("Goods are piling up" warning,
    card "Waiting to be carried"). Piles without figures (no view, figure cap) go to the stores by themselves.
    Still instant: workshop inputs from the stores, building materials, eating. recipes (mill, bakery, brewery, sawpit, charcoal, smelter (key "bloomery"), smithy,
    weaponsmith, bowyer, carpenter, armourer, tannery, weaver, tailor, clay pit, brick kiln); fishers (water),
    hunters/foragers (forest), foresters plant trees, forest spreads by itself (Territory.saplings, 60 days).
    Herds breed up to pasture capacity, herders slaughter above 80% (meat, hides), shear (wool), milk.
    Tools work gradually (0.75 + 0.25 x tools/workers). Food spoils; people eat a share of every food in store.
  - SEASONS: crops sown spring, harvest autumn (factors in Catalog), winter firewood, snow/autumn colours
    (global shader param season_look: map2d autumn trees/grass, snow, ice). Granary 6000, manor 3000 food.
  - NEEDS -> SATISFACTION: food, homes, warmth, water (wells), variety, clothes, faith (staffed chapel/church),
    ale (tavern), safety (military strength). Satisfaction changes work speed, immigration, leaving. Tax (None/Low/
    Normal/High) brings silver; retinue wages; unpaid soldiers leave. Merchants come 10 days each season to a
    market square reachable from the old road (Trade tab, buy/sell).
  - MILITARY (military.gd): retinue spearmen/archers/men-at-arms share places (barracks 20; the manor has none since 25 Dec); levy =
    villagers who keep their job, "Call up" stops their work. Kits from the armoury (spears, shields, bows, mail);
    squads of 10; strength = soldiers x power x kit. NO training level and NO Guard/Half/Drill setting (Ibrahim 25 Dec:
    "drill should be only to train new soldiers. lets not complicate"): only recruits train (see SOLDIERS NEED
    BARRACKS AND TRAINING), serving soldiers stand guard. NO RAIDS YET (Ibrahim: not now).
  - ZONES (Zone tool 9, Plan.ZONE pieces dragged as rectangles): training yard, archery range, market square,
    stockyard (goods storage per square), vegetable garden (gardeners). WorldView props, map2d ground.
  - MAP: road across water = wooden bridge (map2d, BRIDGE_COST); palisade = cheap timber wall (map2d stakes),
    road across a palisade or wall across a road makes a (wooden) gate; clay deposits by the river; soil
    fertility (field tool shows it; farms yield x fertility).
  - PROGRESSIVE BUILD MENU (Ibrahim 25 Dec: "at the beginning just camp, then woodcutter etc."; manor hall only after
    a certain population; "dont gray it out, better if they be shown progressively"): scripts/sim/progress.gd (Progress,
    main.progress). Estate.stage (saved, never goes down) 0 Arrival (camp only; tools Select/Building/Erase/Demolish),
    1 Camp (camp made: woodcutter, forager, hunter, cottage, well; Road, Field), 2 Hamlet (7 families: manor hall + first
    rooms, house, granary, storehouse, sawpit, quarry, fisher, forester, barns, garden; Pasture, Zone, Palisade),
    3 Village (12 families + a built hall: crafts, mill, tavern, chapel, mine/smelter, carts, market, guard room, solar, manor
    chapel), 4 Small town (20 families + a built guard room: military buildings and arms makers; Wall, Gate, Tower), 5 Town (40 families:
    church, townhouse, great hall, watermill, gatehouse, great tower). Locked tools, groups and pieces are HIDDEN, not
    greyed (HUD.refresh_build_menu, _refresh_pieces filters; BuildMode.set_tool/set_blueprint/_place refuse them;
    fix_blueprints picks an open one). Rooms show only once a hall stands; the camp only until it is made. main checks
    every 30 frames; a toast names what opened. Top bar: "<Stage>: People N", its tooltip says what the next stage needs.
    The camp counts as on a road. All thresholds PROPOSED (Progress.NEEDS / PIECES / TOOLS).
  - THE LORD ON THE LAND (Ibrahim 25 Dec: "lets see the lord ... for now as lord in manor"; own banner and character
    come later): scripts/views/lord_view.gd (LordView, main.lord_view, above VillagerView). Appears once the camp is made;
    lives at the manor (hall, else camp; walks over when the hall replaces it), stands at its door, walks its grounds,
    goes to look over a random built building. Larger figure: blue cloak with gold edge, red tunic, gold circlet, sword,
    gold ring on the ground. Hover -> HoverCard "The Lord" with what he does now. Not saved (starts at the manor door).
  - BUILDING CARD (Ibrahim 25 Dec: what each is for and its cost; "floating info not under the menu", "short info
    dont write a book"): pointing at a piece button shows HUD.piece_card above the piece panel: name + size, the
    Blueprints.ABOUT line (keep these short), "Cost: ... days" (Blueprints.build_cost; zones per square; camp free)
    and "(need N more stone)" when short.
  - TOP BAR PEOPLE (Ibrahim 25 Dec: "People 66" read as 66 workers): "People N (homes H)" and "Workers A (F free)" =
    adults (only they work) and those without a job; tooltips explain children grow up (~1/3 a year) and elders rest.
  - NO JUMPY UI (Ibrahim 25 Dec: "the ui is so jumpy ... the boxes expand then collapse"): never rebuild child
    controls on a refresh (reuse them; remove_child before queue_free), anchor panels to the corner they grow from (the
    building panel: bottom right, grow up/left, fitted deferred), top-bar boxes only grow (HUD._keep_widths), stock
    changes sit UNDER their number (two small lines; labels keep their room when empty), warnings have a fixed width.
    Second round (Ibrahim: "still here ... specially at building menus"): every rebuilt list removes old rows with
    remove_child before queue_free; the build picker is anchored bottom centre (HUD._fit_piece_panel, now and deferred)
    and the piece card re-placed deferred. Test jumpiness by logging rects on RenderingServer.frame_pre_draw (what is
    drawn), not in _process (before deferred layout).
  - UI KIT (Ibrahim 25 Dec: "i want a layout and ui like this"; his kit = docs/UI_GUIDELINES.md + ui/icons/*.svg,
    "dont mind the isometric view": the world stays top-down). READ docs/UI_GUIDELINES.md before any UI work. Its order:
    1 theme + top bar + view switch (DONE 25 Dec), 2 build bar + cursor tag, 3 building panel, 4 tooltips, 5 alerts;
    stop after each for Ibrahim to test. scripts/ui/ui_theme.gd (UiTheme): all colours (Iron #23251f panels, Limewash
    text, Wheat = selected, Madder/danger text only when he must act), fonts (ui/fonts: Grenze SemiBold titles, Alegreya
    Sans Bold/ExtraBold, lining numerals, OFL), sizes = kit px x UiTheme.S (1.2, base 1920; full 1.5 was too big before),
    icon_button / stat / bar_panel helpers, icon(name). Extra icons in kit style: coin, menu, help. Top left: date (season
    work in tooltip) + pause/play/fast (fast = x3, again x10). Top centre: people, free workers / adults, housed / homes,
    approval (click: People page). Top right (Ibrahim 25 Dec: "see if we are going plus or minus ... add stone, iron"):
    food, timber, planks, stone, iron, tools, silver (HUD.STOCK_CHIPS; icons planks/iron/tools drawn in kit style), each
    with its change PER MONTH beside it (green +, muted -, danger only if it runs out within a month; hidden at 0); tooltips
    per month too (no firewood good: winter fuel is timber; click: all goods). Bottom right view switch: Blueprint (planning table) / City / Lord (land view, camera follows the lord,
    zooms to <= 45 m, panning ends it), then Interiors, Help, Menu (menu/help open above it; one of menu/help/stores open).
    Speed: pause / x1 / x3 / x10, one button each (Ibrahim: "we have 3 speed up ... make it 3"; icon fastest.svg).
    BUILD BAR (step 2, Ibrahim 25 Dec: "simplify the build section ... hammer icon to open buildings, roads icons, wall
    icons, delete icons"): bottom centre, planning table only: HUD.BUILD_CATS = hammer Buildings, road Roads, wall Walls
    (palisade, wall, gate, tower), wheat Farms (field, pasture), flag Zones, demolish Remove (erase, demolish), then Undo.
    A category with several tools shows them as a row above the bar (tool_row, first row of piece_panel); clicking the
    open category again = Select (Esc). Locked tools/categories hidden (Progress). The old text toolbar, brush buttons,
    Rotate button and long hint line are gone ([ ] brush, R rotate, Ctrl+Z still work, said in tooltips). CURSOR TAG
    (HUD.cursor_tag): BuildMode.hover_info + site_text beside the mouse, danger colour when blocked, never over the bar
    (replaces site_label). PAGES DOCK (Ibrahim 25 Dec: "fix the bottom left ... looks out of place"): icon bar like the
    view switch (HUD.PAGE_ICONS: axe Jobs, family People, shield Army, orders Orders, scales Trade; new icons drawn in kit
    style), the open page has a title row (icon, Grenze name, close X). Page contents are still the old wordy layout.
    BUILDING PANEL (kit step 3 DONE 25 Dec; Ibrahim: "why you are still using that ugly ui ... there is a beautiful family
    add ui"): scripts/ui/building_panel.gd (BuildingPanel = HUD.details_panel), above the view switch, one panel at a time
    with menu/help/stores. Icon + Grenze name (shrinks to fit) + close; FAMILY SLOTS: Wheat tile with the family icon per
    family, dashed tile with + per empty place (click + adds a family, click a family removes it), > 6 places "- 7 / 10 +";
    "- 2 / 3 +" buttons under the tiles on every workplace (Ibrahim 25 Dec: "show plus or minus as we did in the old version"; minus.svg drawn in kit style); houses show one tile per living space; output = goods icon + "+74 per month" (Economy.output_per_month); storage bar
    "32 / 50" (stores: their share; workplaces: pile waiting); Pause (Economy.toggle_pause, piece "paused", families go
    free) and Demolish (click twice). The old wordy lines are the title's tooltip. No Move button yet (R still rotates
    on the planning table). Still old style until their step: warnings text (alerts, step 5), tooltips (step 4).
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

## Look: TOP-DOWN 2D, DRAWN IN CODE (Ibrahim 24 Dec 2026: "okay start it. lets see what well end up with")
- No asset packs. Before that, in 3D, he tried and dropped: Quaternius / Low Poly Medieval Village / Avramania /
  RG Poly kits (moved to ~/GodotProjects/medieval-world-assets-backup, in git history up to d35d7d6), the voxel pack,
  the Castle Wall Kit brick, kit trees. The whole 3D version is in git history up to c2cb105.
- Land view is colourful (grass, forest crowns, river with ripples/foam/ice, stone walls with merlons and SE
  shadows, gable roofs, market stalls, people and animals from above). The 2D look is still open to change.
- Water: the SphereX 3D water addon was removed (3D only); "just keep water" now means the 2D water in map2d.
- ROADS (Ibrahim 25 Dec): buildings may be placed WITHOUT a road (the old "must touch a road" rule is gone). Off the
  roads a load is carried at x0.65 pace (VillagerView.LOADED_OFF_ROAD; roads are also quicker to walk). CARTS KEEP TO
  BUILT ROADS (WalkGrid.road_astar / road_path / cart_stop): carters only load at piles with a road beside the building
  (or the fields) and unload at stores with a road (VillagerView._carter, _cart_stop, _cart_store, _cart_path).
  HOMES without a built road beside them: need "roads" (Economy.road_homes_share, weight 1) = share of housed people
  living on a road; warning + card line. Workplaces/stores without a road: card "No road: carts can't reach it".
  A BARN counts as on a road when the road touches its PASTURE (Economy.road_cells/has_road; carts load at the fence).
  ROAD NETWORK (Ibrahim 25 Dec: "roads need to be connected to the road network to count"): only built road/gate/bridge
  squares joined to the roads leaving the map edge or to the manor door count (WalkGrid.network, _find_network,
  touches_network); carts' road_astar holds only those. A lone road beside a house does nothing.
- WORKERS PER BUILDING (Ibrahim 25 Dec: "each workshop needs to have add people option"): click a building on the
  land view (or Select on the planning table) -> details panel with "Workers - n / places +" (Shift = 5). Economy.
  change_staff sets the piece's "staff" (saved in pieces) and moves the job's total (Estate.jobs) with it. assign fills
  workplaces with a staff number first (up to it), then the rest best first, then leftovers where there is room (staff
  follows). The Jobs page still sets totals. Rotate/Remove only on the planning table.
- LEAVING (fixed 25 Dec, Ibrahim: workers never left): Folk._leave picks anyone (household together, homeless first,
  jobless only slightly more likely). When adults fall below the jobs set, Estate.fit_jobs(hint) lowers the jobs: the
  leaver's / new elder's own job first, then from the end of JOB_ORDER (compares with roundi(adults_f) like Folk).

## Architecture
- scripts/territory/territory.gd: land + plans + build progress + orders + placed pieces. The ONLY world data.
- scripts/territory/blueprints.gd: catalogue of ready-made pieces (footprints as rows of '#').
- scripts/sim/estate.gd: calendar, population, chosen job numbers, stock. economy.gd: jobs, production, food,
  growth. construction.gd: building rules (its builders come from Economy).
- scripts/views/* (all Node2D, world units = metres, x = east, y = south = the territory's z):
  - map_view.gd + shaders/map2d.gdshader: ONE quad over the territory; the shader draws per square from the data
    textures (main._textures): ground, deposits, water, tree crowns, roads/bridges, crops by season, pastures and
    fences, zone grounds, walls/gates/palisades with shadows, dashed plan outlines, snow, and the paper layer
    (grid, ink plans, doors, hover brush, fertility) mixed in by paper_mix. canvas_item: no `return` in fragment.
  - world_view.gd: keep, buildings (gable roofs per rectangle, building sites by progress), towers in their shape,
    zone props, field labels, placement ghost (show_ghost/clear_ghost; redraws only when the ghost changes; field
    labels are cached until plans change). Redraws on plans_changed, wall sites, paper changes.
  - interior_view.gd: insides of buildings when the roofs are lifted (I).
  - hover_view.gd: outline of the piece under the mouse (land view).
  - label_layer.gd: piece names on the planning table, in screen space (CanvasLayer "Labels").
  - villager_view.gd / pasture_view.gd: people (one figure per Folk person) and animals drawn from above.
- main.tscn: Main (Node2D), CameraRig (Camera2D), MapView, WorldView, PastureView, VillagerView, Labels, BuildMode,
  UI (CanvasLayer 10, hud.gd; paper_grain.gdshader is the HUD's paper).
- Walls: smooth joins are very important to Ibrahim (no seams, merlons only on outer edges). map2d wall_top():
  flagstone walkway between parapets with merlons on open sides; walls continue under a tower to its middle
  (wall_into_tower) so round towers leave no gap. Towers cast their shadow in their own shape (WorldView), never as
  squares (Ibrahim: square bases/shadows looked out of place). Roads: road_colour() ruts along the way, pebbles,
  ragged grass verges; bridges: planks, rails, posts. Gates: stone sides, open doors, portcullis line.
  A gate placed on a thick wall reaches through its whole thickness (BuildMode._piece_cells).
- Ibrahim rejected lean-to roofs for buildings against walls (removed). Buildings keep pitched roofs.
- Barracks/buildings next to walls: no special joining for now (Ibrahim tried two versions, removed both).
- scripts/camera_rig.gd: Camera2D (target in metres, view_height = metres shown top to bottom); its `eased` value
  drives the global shader parameter `paper_mix` (0 = land, 1 = paper). mouse_world() for BuildMode.
- scripts/build_mode.gd: painting tools. scripts/ui/hud.gd: UI. main.gd wires it all.
- Plans, progress and order ids reach the GPU as small textures (1 pixel per square).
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
   facing the manor. Pasture squares keep their barn's id (building_bytes, Territory.pasture_owner); touching squares
   of the same animals are ONE pasture (Territory.pasture_at / pastures), one fence around it (never against a barn).
   Ibrahim 25 Dec: a rectangle touching a pasture of the PICKED animal extends it with no minimum size (another barn
   only if it is 6x6+); touching a pasture of another animal it is a NEW pasture (min 6x6, own barn, fence between). Each barn keeps
   its own animals (Economy.ANIMALS: capacity, grazing squares each, output per herder); herders = new job (enum
   value 8, saved by number; 2 per barn). Sheep -> wool, cattle -> food + leather, pigs -> food (new goods wool,
   leather). PastureView draws the post-and-rail fence, a gate on the side nearest the manor, and grazing animals.
   Still to come: mill, bakery, butcher, market, weaver/tanner for wool/leather, breeding.
4. Finish the town and the map (ask Ibrahim what is missing on the map).
5. DONE 24 Dec: the big step above (village start, walking, chains, seasons, people, military, zones, map items).
   Not done yet: raids (Ibrahim: later), manual guard posts, horses/cavalry, beehives/chickens, hay for winter,
   saplings shown before they grow, disease.
- ARMS ORDERS (Ibrahim 25 Dec: one SHARED screen, not per armoury): Orders page (O, dock button) per arms good
  (Catalog.ORDER_GOODS spears/shields/bows/mail): Make N (one-off, Estate.orders[good].make, float) and Keep spare N
  (topped up). Economy.order_wanted(good) = make + missing spare (stock + Haulage.pending); arms workshops only work
  while wanted ("No orders: resting" on the card), all workshops of the kind share it; carriers take arms to the
  nearest armoury (WalkGrid stores "arms"). NO RETINUE SOLDIER WITHOUT HIS KIT: Economy.kits_for() caps spearmen/
  archers/men-at-arms by arms in store (best first); the rest "wait for their kit" (warning, Army page). Levy unchanged.
  Arrows later (with raids). SHORT OF INPUTS (Ibrahim 25 Dec: card said "0.8 spears a day" but nothing came): Economy
  records made_share / short_of per job each tick; cards show "Short of iron: 0 in store - ..." and the real rate, the
  Orders page says Stopped/Slowed, warning "<Job> stopped: no <good>". Arms piles carry from 0.99 (rounding).
- SOLDIERS NEED BARRACKS AND TRAINING (Ibrahim 25 Dec): soldier places come only from barracks (Economy.MANOR_SOLDIERS
  0; the start has no soldiers); no recruits of a type without its ground (training yard; archers: archery range).
  New retinue soldiers are RECRUITS (Estate.recruits, days trained each) for Military.RECRUIT_DAYS (10) on their ground
  (sharing its room) before they serve as full soldiers (Estate.serving: counts, guards, strength). Army page shows
  recruits / why short.
- CARTS (Ibrahim 25 Dec): Cart shed (Town, 5x3, 3 carter places) -> job carter (kind "carry"): carters only carry,
  load 300 (Haulage.CART_LOAD) vs 100, x1.5 pace, push a handcart (VillagerView._draw_cart), go to the fullest pile
  (one cart per pile, piles of 15+). When no pile a cart can reach waits, carters leave the cart and carry BY HAND
  (VillagerView._carting false: load 100, off-road pace) instead of waiting in the shed (Ibrahim 25 Dec).
NEXT BIG STEP after the 2D city building is set up (Ibrahim 24 Dec, "just notice down"; docs/DESIGN_ROADMAP.txt
"CHANGES SINCE 1.0"): the lord has LOST HIS HOME and starts with a few trusted followers on a HUGE generated world
map (like Songs of Syx): locations, connections, trade routes, neighbour cities and towns. He picks a territory
there; that opens the city map. Don't build it before he says so.
Later: first raid, dynasty, walking as the lord (UNDECIDED after the 2D move).

## Working rules
- Run Godot headless after changes to catch errors, then ask Ibrahim to playtest.
- Test runs MUST pass `-- --no-save` (never load, overwrite or delete his real save).
- Keep data (Territory) separate from views; add new things as new scripts, not into main.gd.
- Use git, commit each working step.
