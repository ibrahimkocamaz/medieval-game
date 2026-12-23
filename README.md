# Medieval World

A medieval world simulation made in **Godot 4** (GDScript). You play **one lord** who leads a
noble family. You build and defend your own territory by hand, and you may one day rise to become king.

The idea comes from a childhood game played with friends on squared paper: drawing maps and
cities, editing every square, then defending them. This game keeps that feeling of planning a
place square by square on paper, and shows the result as a living 3D world.

> **Status:** early playable prototype, built step by step and playtested along the way.

---

## The vision

- **Your territory is your home base.** It is a large, buildable map: your town plus the land
  around it, with fields, forests, hills, rivers and iron veins. It sits inside a larger world
  map of other lords and kingdoms, and everything you do in the world depends on what your
  territory can produce and defend.
- **Two ways to see the same land:**
  - **The land in 3D:** a living world you can rotate, zoom and (later) walk through as the lord.
  - **The planning table:** a completely top-down view, like your land laid out on paper, with a
    square grid. Here you *plan*: you paint walls, roads and fields, and place gates, towers and
    buildings.
- **You are a lord, not a god.** What you draw are **orders**. Your people build them over time
  with real materials (an "instant build" switch exists for testing).
- **People, not numbers.** Everyone belongs to a trade (peasants, woodsmen, quarrymen, miners,
  smiths, soldiers, labourers). They eat, need homes, grow in families, arrive or leave, and can be
  trained in new trades.
- **A world that doesn't wait for you.** Rival lords, vassals, trade, diplomacy, spies and
  armies will act on their own interests, with imperfect information.

The full long-term design is in [`docs/DESIGN_ROADMAP.txt`](docs/DESIGN_ROADMAP.txt). It is used as a
map of where the game is heading. Each layer is designed in detail when we reach it.

## What works today

**Land**
- A generated 512 m × 512 m territory (256 × 256 squares of 2 m): a valley with the manor and
  village fields, forests, a river, rocky hills and mountains to the north, and iron veins.

**Planning and building**
- The camera folds smoothly from 3D into the top-down **planning table**, which has a paper
  filter, a grid and contour lines. Rock, forest and iron are marked on the map.
- **Starting village:** a manor, a well, a few cottages and a field; no fixed population: people are born, age,
  move in when the village is good to live in, and leave when it isn't. "New start" resets to it.
- **Economy:** about 30 jobs and production chains (bread, ale, planks, charcoal and iron, tools, weapons, armour,
  cloth and clothes, leather, bricks), seasons with an autumn harvest and winter firewood, needs and satisfaction,
  tax and silver, merchants at a market square.
- **People walk real paths:** walls and buildings block, gates and bridges let them through, roads are quicker;
  goods are carried to the nearest store, so layout matters.
- **Army:** paid spearmen, archers and men-at-arms plus a villager levy; equipment from the armoury; training on
  training yards and archery ranges.
- **Drawn:** walls and roads as a line that follows the mouse with one bend; fields as rectangles; brush size and undo.
- **Ready-made pieces**, with a preview, rotation and red outlines where they don't fit:
  - Gates: postern, gate, large gate, gatehouse.
  - Towers: turret, round, great round, square, half-round.
  - Buildings: cottage, house, longhouse, workshop, storehouse, L-shaped barracks, great hall,
    cross-shaped chapel, granary, forager's hut, woodcutter's lodge, quarry, mine.
- **Clean joins:** walls, towers and gates join without seams. Thick walls get a wall-walk,
  battlements sit on the outer edges, round towers close onto walls, gates go through thick
  walls, and doors lead from the wall-walk into towers and gatehouses.
- **Orders list with priorities.** Builders work the top order first, and walls rise with
  scaffolding. Demolishing works too: workers tear things down and half the materials come back.

**Economy**
- **Villagers and jobs:** one pool of villagers; you choose how many work each job (farmers,
  foragers, woodcutters, quarrymen, miners, smiths, soldiers, builders), up to the places your
  fields and workplaces offer.
- **Livestock:** drag out a pasture and it comes with its fence and a barn (sheepfold, cowshed
  or pigsty). Touching pastures join into one. Herders tend the animals: sheep give wool,
  cattle food and leather, pigs food.
- **Goods:** food, timber, stone, iron, tools, wool and leather, in one shared stock. Smiths make tools from
  iron and timber; without tools, people work slower.
- **Efficiency:** woodcutters and foragers depend on forest nearby, quarries on rock, mines on
  iron. The value is shown while you place them.
- **Finite land:** forests, rock and iron run out. Woodcutters fell the nearest trees first,
  leaving clearings; quarries and mines empty the ground around them, and their efficiency drops.
- **Storage:** food is kept in the manor and **granaries**, other goods in the manor and storehouses.
- **Population:** it grows with food and free homes. In hard times, people without work leave
  first, then skilled people, then peasants.
- Red warnings explain problems (food, tools, homes, idle workers) and what to do about them.

**Other**
- Time controls (pause, 1×, 3×, 10×), autosave, and an interface that scales with the window.

## Roadmap

The game is built **in layers, in the order a player experiences it**: playable, then
playtested, then adjusted. All numbers are placeholders until they've been played with.

| Step | Layer | Status |
|---|---|---|
| 1 | Territory, 3D view and the paper planning table | Done |
| 2 | Orders, priorities, builders and materials; demolition | Done |
| 3 | Gates, towers and buildings as ready-made pieces; smooth joins | Done |
| 4 | Economy: trades, workplaces, food, tools, homes, population | Done (tuning) |
| 5 | Walking through the town as the lord | Next options |
| 6 | First threat: raiders testing walls, gates and soldiers | Next options |
| 7 | The neighbourhood: a small world map, 2–3 rival lords, travel, scouting | Planned |
| 8 | Dynasty: family, succession, marriage; vassals and loyalty | Planned |
| 9 | The wider world: kingdoms, trade, diplomacy, espionage, the road to king | Planned |

Ideas on the list for later: seasons and harvests, carts and hauling, more trades and goods
(mill, smithy, market, stables), walls on hillsides, and multiplayer one day.

## Running the game

1. Install **Godot 4.8** (the standard version, not .NET) from https://godotengine.org/download
2. Clone this repository.
3. In Godot's Project Manager, click **Import** and choose `project.godot` in this folder, then
   click **Import & Edit**.
4. Press **F5** (or the ▶ button).

## Controls

**Looking over your land (3D)**
- `WASD` move · `Q` / `E` or right-drag rotate · `R` / `F` tilt
- Scroll, pinch, or `-` / `+` to zoom
- `Space` pause or resume · `Ctrl/Cmd` + `=` / `-` interface size
- `Tab` opens the planning table

**Planning table**
- `1` Wall · `2` Gate · `3` Tower · `4` Building · `5` Road · `6` Field · `7` Erase · `8` Demolish
- Left-drag draws (walls and roads: a line from the clicked square that bends the way you move first) and right-drag erases; `[` / `]` changes brush size
- Pieces: choose one in the row above the toolbar; `R` rotates it (or turns a placed piece under the mouse); click to place
- `Ctrl/Cmd` + `Z` undoes
- Middle-drag or `WASD` moves the map; scroll zooms

## Project layout

```
main.tscn / scripts/main.gd       wires everything together
scripts/territory/                 the land and plans (the only world data), generator, blueprints
scripts/sim/                       estate (people, stock), economy, construction
scripts/views/                     3D views: terrain, forest, walls, structures, workers, ...
scripts/build_mode.gd              planning tools
scripts/camera_rig.gd              camera and the fold into the planning table
scripts/ui/hud.gd                  interface
shaders/                           terrain, paper planning overlay, walls, buildings, ...
docs/DESIGN_ROADMAP.txt            the long-term design
```

All graphics are made in code (placeholder shapes and shaders), so there are no art files yet.

---

Made by Ibrahim Kocamaz, with help from Claude.
