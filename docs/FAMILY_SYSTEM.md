# People and families: instructions for Claude

26 December 2026. **Replaces the "1 family = 3 adults" system** (FAMILY SYSTEM steps 1-5 in CLAUDE.md).
Do NOT build its old step 4 (fields) or step 5 (militia). Written from the code at commit 66b2cc2.

Labels: **[ASKED]** Ibrahim asked for it. **[PROPOSED]** suggested to him, to test and tune.

---

## 1. The idea

- People are individuals with a name, age, parents, spouse, home and job. [ASKED]
- They are born, marry and die, and have a family tree. [ASKED]
- Children are visible on the map. There are no elders: adults work until they die. [ASKED]
- Jobs are for single people, not families. [ASKED]
- **1 home = 1 married couple + their unmarried children.** Homes are counted in couples, never in beds. [PROPOSED, agreed to try]
- Families have loyalty. [ASKED]

Two words that must not be mixed:

| Word | Meaning |
|---|---|
| **Household** | The people living in one home |
| **Family** | A bloodline with a surname. Any size, may live in many homes |

## 2. Ages

**1 game month = 1 year of life**, so 0.1 year per game day (`Estate.DAYS_PER_MONTH` is 10). [PROPOSED]

| Age | Stage | |
|---|---|---|
| 0-15 | Child | Lives with parents, does not work, eats half |
| 16+ | Adult | Works, eats 1. Never retires |

Chance of death per month:

| Age | Chance |
|---|---|
| 0-15 | 0.2% |
| 16-49 | 0.5% |
| 50-59 | 5% |
| 60-69 | 12% |
| 70+ | 25% |

Hunger, disease and war are extra, not included here.

## 3. Homes

| Piece | Homes now | Homes new |
|---|---|---|
| Cottage 4x3 | 1 | 1 |
| House 6x4 | 2 | 2 |
| Longhouse 9x4 | 3 | 3 |
| Townhouse 4x6 | 2 | **4** (two floors) |
| Camp | 5 | 5 |

- Keep `Families.living_spaces()` (12 squares per home, max 4). Add `"floors": 2` to the townhouse.
- **There is no bed limit.** Children sleep in their parents' home.
- About 2.8 workers and 1.4 children live in each home once a town has settled, so 1,000 people need about 240 homes.

## 4. Life events

Check each person once a month. Spread the checks over the 10 days (for example `id % 10`), so everything does not happen on day 1.

**Birth**
- The mother is married and 18-42, has fewer than **3 children under 16**, and her last birth was at least 2 months ago.
- Chance: 25% per month. Halve it when food runs out.
- The baby gets the father's surname and lives in the mother's home.

**Marriage**
- A single woman of 18-45 and a single man of 18-55, at most 12 years apart. Never parent and child, or brother and sister.
- Chance: 50% per month for each woman who has a match **and a home**:
  1. his or her home, if no married couple lives there (the parents died: they inherit it)
  2. otherwise an empty home
  3. otherwise they wait
- The wife takes her husband's family. Her parents stay in the tree. Her children under 16 come with her.

**Leaving home**
- Turning 16 changes nothing about where someone lives.
- Someone of 28 or older, never married and still living with their parents, leaves the town.

**Death**
- The spouse keeps the home and may marry again.
- If both parents die, the children keep the home. The oldest child of 16+ is its head.
- If only children under 16 remain, relatives take them in, otherwise any other household.
- A home with nobody left is empty.

**Never remove the dead from memory.** Move them to `ancestors` (id, name, sex, born, died, father, mother, spouse), or the family tree breaks. The old `_remove()` sets parents to 0: do not bring that part back.

## 5. Settlers

Keep the current approval table and first-year bonus, but count **couples**:

| Approval | Couples per month | First 12 months |
|---|---|---|
| 75%+ | 2 | 3 |
| 50-74% | 1 | 2 |
| 25-49% | 0 | 0 |
| Under 25% | 1 household leaves | 1 household leaves |

- A couple is 20-32 years old, with 0 to 2 small children, and needs 1 empty home.
- Waiting couples from the town get empty homes first.
- **Start:** 5 couples aged 36-48, each with one grown child of 16-19. That is 15 workers, the same as today.

## 6. Jobs

- **1 job slot = 1 person.** Use the slots from before the family system: `git show a5c9e3b:scripts/territory/blueprints.gd` (woodcutter 4, forager 3, quarry 6 and so on).
- Output rates in `Catalog.JOBS` are already per person. Set `Economy.PER_FAMILY` to 1, then remove it.
- Fields: **1 person works 40 squares**, `ceil(squares / 40)` workers. 320 squares needs 8 people.
- Children never work. Retinue soldiers stay as they are (hired from outside).

**When a worker dies, leaves or is called up**

1. A free spouse, son or daughter (16+) takes the place.
2. Otherwise the free adult who lives nearest.
3. Otherwise the place **stays empty**: output drops and the player gets one warning.

**Never take someone from another job.** Careful: `Economy.assign()` hands out workers again in `JOB_ORDER` on every call. When there are too few people, an early job silently takes workers from a later one. Change it so people keep their job, and only free people fill empty places.

Each workplace gets an "auto-fill" switch, on by default.

## 7. Food and fuel

- An adult eats 1 game food a day, a child 0.5.
- Fuel: 1 timber a month **per lived-in home**, 2 in December, January and February.
- Fewer people work than before (children eat too), so raise the harvest: `FIELD_YIELD` 0.4 -> **0.5**, farmer grain 2.0 -> **2.5** per 20-square unit. [PROPOSED]
- With this, about half of the workers should produce food, including a 20% reserve. Tell Ibrahim if it goes under 40% or over 60%.
- Stock warnings: count what people really eat, not families x 30.

## 8. Loyalty (build last)

- One number per **family**, 0-100, starting at 60. Never one per person.
- Each month it moves 5% of the way towards the town's approval, plus events: [PROPOSED]

| Event | Change |
|---|---|
| Moves to a better kind of home | +5 |
| Battle won | +5 |
| A relative dies in war | -15 |
| Hungry this month | -10 |
| Homeless this month | -10 |

- Under 25: refuses the levy, and is the first to leave.
- Over 75: comes first when the levy is called.

## 9. What the player sees

- Top bar: people, free workers, lived-in homes / homes.
- Building panel: **one tile per worker** with `person.svg`, dashed tile with +. More than 6 places: `- 7 / 10 +`, as it works now.
- House card: the household by name, `Miller: Thomas 34, Alice 31, Tom 8`.
- Person panel: name, age, job, home, family, loyalty and a button for the family tree.
- Toasts only for: settlers arriving, a worker's place left empty, a family dying out. Births and ordinary deaths go to a quiet list, or they will flood the screen: a town of 40 homes has about 4 births and 2 deaths a month.
- Children are small figures that play near home (they existed before: see the old VillagerView).
- Follow docs/UI_GUIDELINES.md and the "NO JUMPY UI" rules in CLAUDE.md.

## 10. Build order

**Do not revert the family commits.** They also hold the building panel, the calendar and the food balance. Copy only what is needed from `git show a5c9e3b:<file>`.

Stop after each step so Ibrahim can test, and commit each one.

1. **People:** bring back names, ages, spouse and parents in `folk.gd`. **Folk becomes the source of truth.** `Estate.families` goes away, and `people()`, `adults()` and `children` count Folk. The old Folk followed numbers kept by Estate: do not bring that back.
2. **Homes and settlers:** sections 3 and 5.
3. **Jobs:** section 6, with the building panel tiles.
4. **Birth, marriage, death:** section 4.
5. **Food and fuel:** section 7.
6. **Family tree and person panel.**
7. **Loyalty.**
8. **Militia:** talk to Ibrahim first. Single adults are called up, not families.

Also update `Progress.NEEDS`: families 7 / 12 / 20 / 40 become people 21 / 36 / 60 / 120.

**Saves:** raise `SAVE_VERSION` and keep the backup of old saves. Turn each old family into a couple with one grown child, and give names and ages. Old job numbers x 3, capped by the new slots.

## 11. Checks

- [ ] Every living person is in exactly one home, or homeless
- [ ] No home has two married couples
- [ ] Nobody under 16 has a job
- [ ] Workers with a job + free adults = all adults
- [ ] With no free people, a dead farmer's place stays empty and no other job loses a worker
- [ ] A dead woodcutter with a free son: the son takes the place
- [ ] A 320-square field asks for 8 people
- [ ] Parents and grandparents still show in the tree after they die
- [ ] Save and load keeps people, the dead and loyalty
- [ ] Long run at x10, homes growing by 1 a month to 40, approval 50-74%: compare with the table

| Month | Workers | Children | Lived-in homes |
|---|---|---|---|
| 12 | 33 | 22 | 17 |
| 24 | 62 | 45 | 28 |
| 36 | 93 | 60 | 40 |
| 120 | 111 | 59 | 40 |

These are averages of 60 simulated towns outside Godot, with enough food and no war. Being 20% off is fine. A town that keeps shrinking is not. With a limit of 2 children instead of 3, a town of 20 homes without settlers did shrink to about 11, so do not lower it without testing.

A very small town (about 5 homes) without settlers can still die out. That is expected.
