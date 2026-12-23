# Medieval World: game review and proposed changes

23 December 2026. Written as a strategy and city-builder designer looking at the game as it is
at commit 2c8a63f. **Everything below is PROPOSED** (see DESIGN_ROADMAP.txt section 9) until Ibrahim
confirms it.

---

## 1. Where the game stands

**What is already strong**
- The planning table: paper filter, ink labels, real tower shapes. Few games look like this.
- "Lord, not god": plans become orders with priorities, and builders work through them.
- Walls join smoothly with towers, gates and each other.
- Finite land: forest, rock and iron run out, and the land changes when they do.
- The pasture tool (drag, merge, fence and barn included) feels like drawing on paper.
- Collision and clear "why not" messages.
- A small economy that is easy to read: one villager pool, and the lord sets the job numbers.

**The main problem in one sentence**
You can build a beautiful fortified town, but **nothing in the game needs it**. Walls, towers,
gates, roads, the chapel, the great hall and the soldiers have no effect on anything. Food is the
only pressure, and there is no threat, goal or failure apart from starving.

A city-builder works when every building answers a need, and needs come from pressure (winter,
raids, hungry or unhappy people, a lord above you asking for tax). This game has a fine
construction layer, but the layers underneath that create needs are not there yet.

---

## 2. Core issues (most important first)

### 2.1 No pressure and no goal
- No enemies, raids, seasons, money, taxes or demands from a liege.
- Defensive pieces (walls, towers, gates) do nothing, because nobody attacks and nobody's movement
  is blocked.
- Soldiers are a number that eats food and does nothing (manor 10 + 20 per barracks).

### 2.2 People are numbers; the figures are only decoration
- `Estate.population` is one float. Villagers have no age, no home of their own, no needs and no
  health.
- The figures in VillagerView are rebuilt from job counts every frame (`_sync`,
  scripts/views/villager_view.gd:56). If a job count drops, the newest figure of that job simply
  vanishes. If it rises, a new figure appears at a random home. Figures can't remember anything,
  so they can't carry, get hungry or be hurt in a raid.
- Above 300 figures they are scaled down, so what you see is not what is there.

### 2.3 No physical movement
- Figures walk in straight lines through walls, buildings, the river and the manor
  (villager_view.gd:169).
- Roads do nothing: no speed bonus, and no rule that buildings need to be reached. Gates do nothing
  because walls don't block anyone.
- Buildings have no door, so a building completely walled in works perfectly.

### 2.4 Goods teleport, so layout doesn't matter
- Everything goes straight into one shared stock and comes back out at the building site.
  A quarry 200 m from the nearest storehouse works as well as one next door.
- In Songs of Syx, Dwarf Fortress, Banished and Manor Lords, **the distance goods travel is what
  makes town layout a puzzle**. Without it, where you put things doesn't matter, apart from the
  forest and rock catchment.

### 2.5 Dead ends: goods and buildings with no use
| Thing | What it does now |
|---|---|
| Wool, leather | Pile up, used for nothing |
| Chapel | Nothing |
| Great hall | 8 homes (cheaper homes exist) |
| Towers, walls, gates | Nothing (no enemies, no blocking) |
| Roads | Nothing |
| Soldiers | Eat food |
| Unassigned adults | Nothing |

### 2.6 The starting village is invisible
`BASE_HOMES = 150` (economy.gd:46). The 150 starting people live in a village that has no
buildings: every one of them "lives" at the manor door (economy.gd:158). You can't see, demolish,
improve or defend the old village.

### 2.7 Time passes but nothing changes
The calendar has seasons, but harvests, food use and work are the same all year. This makes the
granary pointless and planning ahead unnecessary. (Ibrahim said "not now" to seasons on 22 Dec.
Section 5.6 explains why it may be time.)

### 2.8 The code isn't ready for "many more buildings"
What a building does is spread over several places:
- Economy: `WORKPLACES`, `HOMES`, `STOREHOUSES` and `GRANARIES` (economy.gd:63-76)
- Blueprints: `CATALOG`
- Territory: `BUILDING_TYPES`
- Shaders: magic numbers (btype 12 = barn)
- StructureView: `STYLES`

Each new building means editing about five files. Adding 30 buildings this way will cause bugs.
Jobs are also saved by enum number (economy.gd:17), so reordering ever breaks saves.

---

## 3. Wrong or suspicious maths

Squares are 2 m, so one square = 4 m². The whole territory is 512 m x 512 m = 26 hectares.

| # | What | Now | Problem | Proposed fix |
|---|---|---|---|---|
| 1 | Population growth | 0.4%/day with food and free homes (economy.gd:43) | A game year is 120 days, so 1.004^120 = **+62% per year**. Real medieval natural growth was about 0.5-1% a year. The town doubles in about 1.5 game years, just because homes exist. | Small natural growth (about 3-5%/year) plus **immigration** in family groups when the town is attractive (free homes, food, satisfaction). Immigration is the lever the player controls. |
| 2 | Babies work at once | Adults are always 55% of the population | A new person adds 0.55 workers immediately. Starvation removes workers and children in the same proportion. | Three age groups: children, adults, elders. They age over game years (a short childhood, e.g. 3 game years, because a year is only 24 real minutes). |
| 3 | Food storage | Manor 500, granary 1500, start 400 (estate.gd:30) | 150 people eat 150 a day, so the manor holds **3.3 days**, you start with **2.7 days** of food, and a granary holds **10 days**. Any interruption kills people at once, and with winter this can't work. | 1 food = one person's daily ration. Manor about 3,000 (20 days), granary about 6,000 (one winter for 200 people). Start with about 60 days of food. |
| 4 | Tools are all-or-nothing | `tools_factor()`: 1.0 if tools > 0, else 0.75 (economy.gd:116) | 0.01 tools left = everyone works at 100%. 0 = everyone at 75%. | `0.75 + 0.25 * min(1, tools / workers)`: each worker needs one tool, and fewer tools means a gradual slow-down. |
| 5 | Workplaces count the same forest twice | `site_quality` counts forest squares near each workplace on its own (economy.gd:121) | Two lodges side by side both score 100% from the same 120 trees. | Each forest/rock/iron square belongs to the nearest workplace, so overlapping catchments share. The placement preview shows the shared part. |
| 6 | Efficiency is averaged | One efficiency per job, averaged over all workplaces | A bad lodge is hidden by a good one, and workers spread evenly whatever the spot. | Fill the best workplaces first, and show each workplace's own efficiency. |
| 7 | Animals | Fixed herd, never breeds or dies; cattle and pigs give food forever | Meat with no slaughter. Animals appear from nothing when a barn is built. No winter feed. | Herd grows by breeding up to pasture capacity; herders slaughter the extra for meat and leather. Sheep give wool. A new barn starts with a few animals (bought or brought). Later: hay in winter. |
| 8 | Field and pasture size | 1 farmer = 8 squares = **32 m²** and feeds 3 people. The 468 village field squares (0.19 ha) feed 150 people. A sheep grazes 8 m². | Real medieval farming needed about 1-1.5 ha per person, so 150 people need about 200 ha, **7 times the whole territory**. At 2 m squares, realistic farming is impossible. | Accept it as a game abstraction (Songs of Syx and Banished do the same), but write it down. Later, the **neighbourhood map** can have outlying villages and fields that send grain as rent, which fits the feudal design. Territory fields then act as town gardens and demesne land. |
| 9 | Stores full = work stops | Binary check (economy.gd:319) | Fine, but it never warns earlier. | Warn at 90%. |
| 10 | Starving people work fully | Output ignores hunger | Starvation only shrinks the population. | Hungry people work slower (e.g. 50%) before anyone dies. |
| 11 | Walking speed vs the clock | Figures walk 3 m/s, a day is 12 s (estate.gd:7) | A villager walks **36 m per game day**. Crossing the territory takes 14 days. Fine for decoration, but wrong as soon as distance should matter. | When logistics comes, the simulation must use its own travel time (e.g. 1 square = 1 game minute), not the figures' on-screen speed. Figures stay symbolic. |
| 12 | Every felled tree recounts the whole map | `land_changed` sets `_dirty`, so `recount()` scans all 65,536 squares and rebuilds catchments (economy.gd:103) | Runs every time a forest square empties. At 10x with several lodges, that can be several times per second. | Update only the affected workplace's catchment. |
| 13 | Soldiers only cost food | No pay, no equipment | Soldiers can't be weighed against the treasury. | Comes with money (section 5.5). |

Building costs (a wall square = 6 worker-days and 12 stone, about 20 m³ of masonry) are cheap
compared with real life (roughly 3x), but that is acceptable for a game.

---

## 4. What to learn from other games

Take the mechanics, not the look or content.

**Dwarf Fortress**
- Take: a stockpile and hauling economy; workshops with input and output; seasons with trade
  caravans; sieges and ambushes that walk in from the map edge; military squads with uniforms
  (equipment sets) and training schedules; needs and moods.
- Skip: its micromanagement and its interface.

**Songs of Syx**
- Take:
  - **Rooms and zones painted freely**, where size sets capacity (exactly the "paint squares"
    idea).
  - Thousands of simple individuals.
  - Idle people working as haulers.
  - Warehouses whose distance matters.
  - Needs (food variety, drink, clothes, temple, bath) driving happiness and immigration.
  - Divisions of soldiers trained in training rooms to a cap, with equipment from stockpiles.
  - Raiders.
  - Farms with fertility and harvest timing.
- This is the closest model for this game's scale.

**Manor Lords** (the most relevant medieval example)
- Take:
  - **Levies are villagers**: they keep working, store their weapons at home or in the armoury, and
    stop working when called up.
  - A paid **retinue** of full-time men-at-arms.
  - Approval decides whether families move in.
  - Burgage plots with backyards (gardens, chickens).
  - The region map supplies goods.

**Banished**
- Take: seasons with planting and harvest; food variety for health; **coats from wool and leather
  for winter** (a use for both); firewood for winter; ageing and education; nomads arriving as
  immigrants.

**Stronghold**
- Take: popularity from food, rations, tax and religion, with tax as the money lever; weapons and
  armour made from chains (bow, pike, armour) and stored in an armoury; walls, gates and towers
  that matter because enemies must path through them; height giving archers range.

**Farthest Frontier**
- Take: crop rotation and soil fertility; disease from dirty water; raider waves that scale with
  town wealth; tower range.

---

## 5. Proposed changes

### 5.1 Foundation (before adding many buildings)

**A. One definition per building.** Every Blueprints entry says what it does:
```
"bakery": {"name": "Bakery", "kind": BUILDING, "rows": [...], "door": "S",
           "job": "baker", "slots": 2, "recipe": {"in": {"flour": 1}, "out": {"bread": 1.2}},
           "look": "workshop", "cost": {"timber": 20, "stone": 10}}
"cottage": {..., "homes": 6}
"granary": {..., "storage": {"food": 6000}}
```
Economy, HUD, views and shaders read only from this. Goods and jobs are saved by **name**, not
number.

**B. Doors.** Each piece marks one door edge. A building whose door can't be reached by walking is
"cut off" and doesn't work, with a warning. The planning table shows the door as a small gap or
arrow.

**C. A real starting village.** The generator places about 20 cottages and houses around the manor
(placed pieces, so they can be demolished and improved) instead of 150 invisible homes.

**D. Fix the maths** in section 3, items 1, 3, 4, 5, 10 and 12. These are small changes.

### 5.2 Movement: walls block, gates let through, roads are faster
- A **walk grid** over the 256x256 squares, built from Territory:
  - water, walls, towers and building squares block
  - gates and doors pass
  - roads cost 0.5, grass 1, forest 2, steep slopes 3
- Godot's `AStarGrid2D` does this out of the box and is fast enough for 65k squares.
- Later, for hundreds of walkers or an army: flow fields to common targets (storehouses, the gate,
  the manor).
- Figures become **persistent**: each has a home, a job and a path, and walks real paths around
  walls and through gates.
- This also gives raids a basis: enemies have to find a way in.

### 5.3 Logistics-lite (layout matters, without carrying every log)
- Real item-by-item hauling (Dwarf Fortress) is expensive and the player has to micromanage it.
  Proposed middle way, like Songs of Syx's efficiency from distance:
  - Each workplace delivers to the **nearest storage it can walk to** (storehouse, granary,
    stockyard).
  - `efficiency = work_time / (work_time + round_trip_time)`, where the round trip comes from the
    walk grid (roads make it shorter).
  - **Idle (unassigned) adults become carriers** and raise the efficiency of distant workplaces. So
    the "unassigned" people finally do something.
- The figures keep showing logs and stones being carried, now along real paths.
- **Upgrade path:** if this feels too abstract, later real loads can move along the same paths.

### 5.4 Production chains (Ibrahim's step 3: "many more buildings")
Each chain gives an existing dead-end good a use, or feeds a need from 5.5.

| Chain | Buildings | Why |
|---|---|---|
| Grain → flour → bread | Fields → **windmill/watermill** → **bakery** | Bread is worth more food per grain, and a watermill uses the river |
| Barley → ale | Fields → **brewery** → **tavern** | Drink need; tavern = satisfaction |
| Wool → cloth → clothes | Sheepfold → **weaver** → **tailor** | Clothing need; gambesons for soldiers |
| Hides → leather → goods | Cowshed → **tannery** → **cobbler / saddler** | Shoes, shields and saddles |
| Timber → planks | Woodcutter → **sawpit** | Better buildings need planks, not logs |
| Timber → charcoal; ore → iron | **Charcoal burner** → **bloomery** | Iron from ore needs fuel, which puts pressure on the forest |
| Iron → tools / weapons / armour | **Smithy**, **weaponsmith**, **armourer**, **bowyer-fletcher** | Military equipment (5.6) |
| Clay → bricks, pots | **Clay pit** (by the river) → **brick kiln** | A second building material |
| Limestone → mortar | **Lime kiln** | Stone walls need mortar (optional depth) |
| River → fish | **Fisher's hut** on the bank | Food variety, and a use for the river |
| Forest → game | **Hunter's lodge** | Meat and hides without pastures |
| Trees | **Forester's hut** (plants trees) | Forest regrowth, so the map doesn't go bare forever |
| Honey, vegetables, eggs | **Beehives**, **gardens**, **chicken coop** | Food variety; feathers for arrows |
| Horses | **Horse pasture** + **stables** | Cavalry and carts |

### 5.5 People: needs, satisfaction, money
- **Age groups** (children, adults, elders) with ageing.
- **Needs**, worked out per household group, not per person (DESIGN_ROADMAP section E):
  - food amount and **variety** (bread, meat, fish, vegetables)
  - home quality
  - **warmth** (firewood in winter, clothes)
  - **clothing**
  - **faith** (chapel within walking reach)
  - **drink** (well, ale)
  - **safety** (soldiers and walls against the threat level)
- **Satisfaction** (0-100) decides:
  - immigration and emigration
  - work speed
  - later, unrest and loyalty
- **Money (silver):**
  - Household tax with a rate slider (more tax means less satisfaction, as in Stronghold).
  - Wages for full-time soldiers.
  - A **market** where merchants visit each season (as in Dwarf Fortress caravans): sell wool,
    cloth and leather; buy iron, salt and wine.
  - Merchants arrive by the road from the map edge, so roads matter.

### 5.6 Military (the biggest missing system)

**Two kinds of soldier, as in Manor Lords:**
- **Levy:** villagers with weapons who keep their normal job. When the bell rings they stop work,
  take their gear from the armoury and muster. Cheap, but they cost production while called up.
- **Retinue:** full-time, paid in silver plus food, and better trained. These are today's "soldiers".

**Unit types** (first set):

| Type | Equipment | Trains at | Role |
|---|---|---|---|
| Spearman | spear + shield (+ gambeson) | training yard | Holds gates and lines; cheap levy |
| Archer | bow + arrows | **archery range** | On walls and towers; height gives range |
| Man-at-arms | sword/spear, shield, **mail**, helmet | training yard | Retinue core, expensive |
| Crossbowman (later) | crossbow + bolts | archery range | Strong vs armour; less training needed |
| Mounted sergeant (later) | horse, lance, mail | training yard + stables | Fast response and pursuit |
| Knight (later) | horse, full armour | — | Nobles: links to the dynasty system |

**Equipment is made, stored and worn:**
- Goods: spear, shield, bow, arrows, gambeson, mail, helmet, horse.
- Each is made in a chain from 5.4 (e.g. mail = lots of iron at the armourer; gambeson = cloth from
  wool; shield = planks + leather).
- Kept in an **armoury**. Soldiers draw a **kit** per unit type (Dwarf Fortress uniforms). Missing
  pieces lower strength, and the HUD shows "12 spearmen, 8 without shields".

**Training (visible, not a timer):**
- Training grounds and archery ranges are **painted zones**, like the pasture tool. Size sets how
  many can drill at once (e.g. 4 squares per soldier).
- Each squad has **training 0-100%**:
  - Drilling raises it with diminishing returns: `gain/day = rate * (1 - training)`.
  - Levies cap at about 40%; the retinue can reach 80%.
  - The last 20% comes only from **real fighting** (experience).
  - Training decays slowly when nobody drills.
- Each squad has a **duty split**: drill vs guard.
- Figures drill on the yard and shoot at butts on the range.
- Note: Ibrahim rejected *training for workers* (23 Dec). This is different: it happens in places he
  paints, and only for soldiers. **Needs his OK.**

**Organisation and posts:**
- **Squads** of about 10 with a sergeant, and banners.
- Assign a squad to a **post**: a gate, a tower, a wall section (wall-walks exist already), a patrol
  route, or "drill".
- On guard they really stand there, so the defence is visible.

**Strength** (for later combat): `soldiers x weapon x armour x (0.4 + 0.6 x training) x morale`.

### 5.7 Threat: the first raid (gives the defences a purpose)
- **Bandits first:** a small group from the forest edge every few seasons. Later, a **rival lord's
  warband** from the road.
- **Warning:**
  - A watchtower or scouts give some days' notice.
  - Without them, the raiders arrive by surprise.
- **Raiders on the walk grid:**
  - They go for the granary, storehouse and herds.
  - Walls force them to the gates.
  - Archers on towers shoot further.
  - Closed gates hold until broken.
- **Outcomes:**
  - Stolen goods, burned fields and buildings (to repair), and dead villagers.
  - A satisfaction hit if undefended; a boost and experience if beaten off.
- Raid size grows with town wealth (as in Farthest Frontier), so a rich town without walls is in
  danger.

### 5.8 Seasons (deferred by Ibrahim on 22 Dec; reconsider)
Without seasons the granary, preserved food and winter clothes have no reason to exist.

Smallest useful version:
- Fields are sown in spring and harvested in late summer. The harvest goes into the granary.
- Winter: no farming, more firewood burned, and animals eat hay.
- The landscape changes colour (good for "looks matter").

### 5.9 The map ("finish the town and the map")
- **River:**
  - a **bridge** piece (2-4 squares long)
  - a ford
  - fishing
  - a watermill
  - clay on the banks
- **Soil fertility** per square, shown on the planning table like the forest wash. River meadows
  are best, hills are poor. Crop rotation and fallow later.
- **Forest:**
  - regrowth (slow, faster with a forester)
  - game animals
  - berries for foragers that run out and regrow
- **Wells and water:** a well within reach is a need, and bad water later brings disease.
- **Map edges:**
  - one or two **roads leading out**: where merchants come from, raiders arrive and the
    neighbourhood map connects
  - neighbouring villages visible as signs on the edge
- **Slopes:** building on a slope costs extra (levelling), and walls on hills are stronger.

### 5.10 Building catalogue (proposed additions)
- **Pieces:** ready-made, like now.
- **Zones:** painted rectangles, like the pasture. Size = capacity.

| Group | Pieces | Zones |
|---|---|---|
| Homes | burgage house (2 storeys), manor upgrades / keep | backyard garden plot |
| Food | windmill, watermill, bakery, brewery, butcher/smokehouse, fisher's hut, hunter's lodge, chicken coop, beehives, dairy | orchard, vegetable garden |
| Industry | sawpit, charcoal burner, bloomery, smithy, weaponsmith, armourer, bowyer-fletcher, tannery, weaver, tailor, cobbler, carpenter, potter, brick kiln, lime kiln, clay pit, forester's hut | timber/stone **stockyard** |
| Storage | warehouse (granary and storehouse exist) | stockyard |
| Services | market hall, tavern, well, church (chapel exists), healer, bathhouse, school (later) | **market square**, cemetery |
| Admin | town hall / steward's office (tax), gaol | |
| Military | armoury, stables, watchtower, siege workshop (later) | **training yard**, **archery range**, muster field |
| Defence | **palisade** (cheap timber wall for early game; stone walls later), wooden towers, drawbridge, moat/ditch (painted) | |
| Infrastructure | **bridge**, ford marker, dock (later) | |

A **palisade** is worth calling out. It gives an early, cheap timber defence and a reason to upgrade
to stone, a classic progression.

---

## 6. Proposed order

This keeps Ibrahim's agreed order (buildings and livestock → town and map → raid → walking lord
last) but puts the foundations first, so the many new buildings don't have to be rebuilt later.

| Phase | What | Why now |
|---|---|---|
| **0. Foundation** | One-place building definitions, doors, saves by name, real starting village, maths fixes (section 3) | Every later step adds buildings; doing this first saves rework |
| **1. Movement** | Walk grid, pathfinding, persistent figures, walls block, gates pass, roads faster, "cut off" warning | Makes walls, gates and roads mean something; raids need it |
| **2. Chains and buildings** | Section 5.4 chains, logistics-lite, idle carriers, market and merchants | Ibrahim's step 3; uses wool and leather |
| **3. People** | Age groups, needs, satisfaction, immigration, money and tax | Gives the new buildings a reason to exist |
| **4. Military** | Levy and retinue, unit types, armoury and kits, training zones, squads and posts | Ibrahim's request |
| **5. First raid** | Bandits on the walk grid, warning, damage and repair | Defences finally matter |
| **(5b) Seasons** | If Ibrahim agrees, best placed right after phase 2 | Makes granary and winter goods matter |
| **6. Map** | River crossings, fertility, regrowth, map-edge roads, neighbourhood map | Step 4 "finish the town and the map" |
| Later | Dynasty, vassals, wider world, walking as the lord | As agreed |

---

## 7. Decisions needed from Ibrahim

1. **Seasons:** still "not now", or add the simple version after the new buildings?
2. **Raids:** keep them late, or right after the military (phase 5) as proposed?
3. **Painted zones** for training yard, archery range, market square and stockyard (like the
   pasture tool): OK?
4. **Hauling:** logistics-lite (distance lowers efficiency, idle people carry) or real loads that
   move item by item?
5. **Farm size:** keep the game abstraction (tiny fields feed many), with outlying villages on the
   neighbourhood map later?
6. **Money:** add silver, tax and wages?
7. **Soldiers:** both levy (villagers called up) and paid retinue?
8. **Soldier training:** OK in the form of section 5.6 (painted yards, visible drilling), even
   though worker training was rejected?
