# Medieval World Simulation (Godot 4, GDScript)

## Owner
Ibrahim. New to Godot: explain editor steps plainly, one at a time.

## The idea
His childhood game, played with friends on squared paper: drawing maps and cities, editing every square.
The player is one lord leading a dynasty who may rise to king. Build a place by hand, then defend it.
Full design: docs/DESIGN_ROADMAP.txt (v1.0, 22 Dec 2026). Keep its CONFIRMED / PROPOSED / UNDECIDED labels.

## His requirements
- Square grid. Manual wall and shape building, plus some ready-made buildings.
- One shared city model for blueprint (top-down), rotatable 3D city and third-person lord views.

## Current state: prototype 1
- main.gd holds everything; main.tscn is one node. Placeholder shapes, made-up costs.
- Has: walls that auto-join, half-round towers, gates, drag-sized buildings, timber/stone with full refund,
  Tab to switch views, WASD walking with simple collision.
- Lacks: ready-made stamps, elevation, saving, roads, time, workers, population, combat.
- Tested headless in Godot 4.3: placing, removing and view switching run without script errors
  (the "Parameter m is null" messages come from the headless renderer). Visuals and mouse input are untested.

## Proposed order (Claude's suggestion, not yet agreed by Ibrahim)
Change from the design doc: build and playtest in small steps instead of specifying everything first.
1. Building: stamps (including saving your own designs), elevation, saving.
2. Living town: time, workers, food, timber, stone; walls rise over days.
3. Threat: recruit troops, survive one raid or siege. Stop and have friends play it.
4. Neighborhood: small map, 2-3 rival lords, travel, scouting with imperfect information.
5. Dynasty and vassals.
6. Wider world: kingdoms, trade, espionage, the road to king.

## Open question for Ibrahim
On paper, what was most exciting: designing the city, the attack, or dealings between friends?

## Working rules
- Run Godot headless after changes to catch errors, then ask Ibrahim to playtest.
- Split main.gd (city model / views / UI) before adding large features.
- Use git, commit each working step.
