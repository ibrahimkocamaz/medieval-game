# UI Guidelines: Instructions for Claude

Read this before creating or changing any screen, panel or button. The goal: **the town is the interface.** The player should look at the town, not read about it.

The icons are in `ui/icons/` as white SVG files. Tint them in Godot with `modulate`. Pixel sizes below are for a 1280 x 720 window.

---

## 1. Five rules

1. **Icon plus number, not a sentence.** Write `[wood icon] 34`, never `Timber: 34`.
2. **Show it on the map first.** Highlight the building, draw the field size, mark the problem at its place. Use a panel only for what the map can't show.
3. **One panel at a time.** Selecting something new replaces the open panel. Esc or clicking empty ground closes it.
4. **Explain on hover.** Names, shortcuts and details live in tooltips, not permanently on screen.
5. **Quiet until something is wrong.** Red appears only when the player must act.

**Text limit:** with nothing selected, the only words on screen are the date. A panel may have one title and up to three short labels. If a design needs more, move it to a tooltip.

## 2. Fixed places

| Place | Contains | Never contains |
|---|---|---|
| Top left | Date, pause, play, fast | Anything else |
| Top center | Free workers / all workers, lived-in homes / homes, approval | Stocks |
| Top right | Food, firewood, timber, stone | More than 4 items |
| Left, under the date | Up to 3 alert icons | Text |
| Bottom center | 6 build categories | Shortcut lists |
| Bottom right | View switch: Blueprint, City, Lord | |
| Above the view switch | Panel for the selected thing | A second panel |
| Middle | Nothing. It belongs to the town | |

- Keep 16 px from the screen edge.
- Clicking the stocks opens the full list of goods. Only the four most important stay visible.
- In Lord view, hide the build bar.

## 3. Colors

| Name | Hex | Use |
|---|---|---|
| Iron | `#23251f` | Panel background, fully solid |
| Iron light | `#363930` | Buttons inside a panel |
| Iron hover | `#4a4d42` | Hover, empty part of a bar |
| Limewash | `#f0ede3` | Text and icons |
| Muted | `#bdb9aa` | Less important text |
| Wheat | `#d9a441` | Selected things and workers. Use Iron-colored icons on top |
| Madder | `#a93f26` | Danger only |
| Danger text | `#ff9d7a` | A stock number that is too low |
| Ink | `#28425a` | Walls and building outlines in Blueprint |
| Paper | `#eef2f1` | Blueprint background, with `#b9cbd3` grid lines |

Color is never the only signal: a problem also gets an alert icon.

## 4. Type and sizes

- **Grenze** SemiBold, 28 px: panel titles only
- **Alegreya Sans** ExtraBold, 28 px: the one key number in a panel
- **Alegreya Sans** Bold, 18 px: everything else. Nothing smaller than 16 px
- Turn on lining numerals (OpenType feature `lnum`), so numbers have equal height
- Both fonts are free on Google Fonts

| Item | Size |
|---|---|
| Top bar | 48 px high |
| Build button | 56 x 56, icon 30 |
| Other buttons | 44 x 44 or larger, icon 24 |
| Worker slot | 80 x 80, icon 42 |
| Panel | 296 wide, 16 padding, 18 between rows, corners 8 |

## 5. Building panel

Every building uses the same layout, top to bottom:

1. Icon, name, close button
2. **Worker slots.** Filled = Wheat tile with the person icon, one per worker. Empty = dashed tile with +. Click + to add a worker, click a filled tile to remove one
3. **Output:** goods icon and one big number, such as `+20 per month`
4. **Storage:** a bar and `32 / 50`
5. Move, pause, demolish. Demolish asks for confirmation

- Never write "2/3 workers assigned". The slots already show it.
- More than 6 slots, as in big fields: show `- 7 / 10 +` instead of tiles.
- This section replaces the text examples in the old family document.

## 6. Building and dragging

- Pressing a build category opens a row of building icons above the bar. Hovering shows the name and cost.
- While dragging, show one small tag near the cursor and nothing else:

| Drawing | Tag shows |
|---|---|
| House | `4 x 6`, then 2 home icons |
| Field | `20 x 16`, then person icon and 8, then food icon and the yearly harvest |
| Wall | Length, then stone icon and cost |

- More than 4 homes or workers: one icon and a number.
- Valid area = Wheat. Invalid area = Madder, plus an X on the squares causing the problem.
- Keep the tag inside the screen and away from the build bar.

## 7. Blueprint view

It should feel like drawing on squared paper: pale paper, thin blue grid, ink outlines, no 3D shading. Each house shows one home icon per home.

## 8. Alerts

- An alert is one red square with an icon. Hover explains it in one sentence. Click moves the camera to the problem.
- Show at most 3, most urgent first: food, firewood, attack, homeless people, building without workers.
- A building with no workers also gets a small icon floating above it.
- Good news never uses red and disappears by itself after 5 seconds.

## 9. Tooltips

- Appear after 0.4 seconds.
- First line: name and shortcut. Second line: one short explanation.
- Example: `Firewood` / `96 left. You need 180 for winter.`

## 10. How to build it in Godot

- Make one `Theme` resource with all colors, fonts and sizes. No colors or font sizes inside scripts.
- Use Control nodes with anchors and containers, so it works at other window sizes. Do not position by hand.
- Create small reusable scenes: `StatItem` (icon + number), `IconButton`, `WorkerSlots`, `BuildingPanel`, `CursorTag`, `AlertIcon`.
- Put the UI in its own `CanvasLayer` and folder. It reads game data and sends signals. It never changes game rules.
- Set project stretch mode to `canvas_items` with aspect `expand`.

**Order of work.** Stop after each step so Ibrahim can test:

1. Theme, top bar and view switch. Delete the old text HUD
2. Build bar and cursor tag
3. Building panel
4. Tooltips
5. Alerts

## 11. Check before finishing

- [ ] With nothing selected, the date is the only text besides numbers
- [ ] Only one panel can be open
- [ ] Every icon has a tooltip
- [ ] The middle of the screen is empty
- [ ] Nothing overlaps at 1280 x 720 and 1920 x 1080
- [ ] Red appears only when the player must act
- [ ] Clicking a button never also builds on the map behind it
