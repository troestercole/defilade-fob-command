# FOB Command: MVP design

You are the theatre commander. You place FOBs and give each one a mode. Each FOB
has its own AI commander that builds, recruits and runs missions to suit that mode.

## Who controls what

| You | FOB commander (AI) |
| --- | --- |
| Place new FOBs | Place buildings around its FOB |
| Set each FOB's mode | Queue and buy units, down to 300 supply |
| Set each FOB's priority (low / normal / high) | Place outposts |
| Take over any unit at any time | Form squads into missions, reinforce, retreat |

Units you buy yourself stay yours. A FOB commands only the units it requested or
that you hand to it.

## Modes

| Mode | Looks for | Range | Prefers | Falls back when |
| --- | --- | --- | --- | --- |
| **Search & Destroy** | Enemy FOBs, outposts, buildings | Whole map, nearest known structure first | Armour, AT, rifle squads | Mission falls below 40% strength |
| **Search & Secure** | Enemy units | 250 m around the FOB | Rifle squads, MG teams, light vehicles | Target leaves the radius |
| **Defend** | Nothing; holds ground | The FOB, or the nearest flag if closer to the enemy | MG teams, AT, trenches, nests | Never; calls for reinforcements |
| **Eliminate** | Units, then FOBs, then everything else | Whole map | Balanced, largest groups | Mission falls below 25% strength |

Numbers are starting values and will be sliders in the F9 menu. Commanders use only
what your side has spotted, so they do not see through fog of war. With no known
target, the searching modes scout outward.

## Decision loop, per FOB, about every 3 seconds

1. **Sense:** own units, strength, supply, known enemies, threats to the FOB.
2. **Emergency check:** if the FOB is under attack, recall its nearest mission,
   whatever the mode.
3. **Build:** queue the next missing building for this mode (barracks first).
4. **Recruit:** queue the next unit the mode needs.
5. **Assign:** group idle squads into a mission of 2 to 4 and choose a target.
6. **Review:** continue, reinforce, retreat or finish each active mission.

FOBs take turns, so only one thinks per tick. An order is sent only when it changes,
so units are not interrupted by repeats.

## Spending and purchase queues

- **Floor:** FOBs spend freely, with no approval, as long as the purchase leaves at
  least **300 supply**. The floor is a slider. Your own purchases ignore it.
- **One queue per FOB:** steps 3 and 4 add buildings, units and outposts to the FOB's
  queue instead of buying at once. Up to 5 items wait in each queue.
- **Order of buying:** FOBs take turns buying the first item in their queue. High
  priority gets 3 turns per round, normal 2, low 1.
- **Saving up:** if the next item is too expensive, FOB buying waits for it, so cheap
  units cannot starve a tank. After 60 seconds the turn passes to the next FOB.
- **Blocked items:** if an item cannot be bought for another reason (no manpower, no
  factory, no valid site), that FOB's turn is skipped. After 60 seconds the item is dropped.
- **Re-check before paying:** supply, manpower and need are checked again at purchase.
- **Mode change:** unpaid items that do not suit the new mode are removed. Paid ones finish.
- **FOB lost:** its unpaid queue is cleared.
- **Your control:** the panel shows each queue; you can cancel an item or pause a FOB.

## Game functions this would use

Names come from a community API dump dated 6 Dec 2026 (demo era). They must be
confirmed on v0.1.256.

| Need | Candidate functions |
| --- | --- |
| Find FOBs and changes | `Supply.fobs`, signals `fob_built`, `fob_lost`, `fob_captured` |
| Place buildings | `RtsCommander._facility_site(team, kind)`, `Supply.build_facility(at, team, kind)` |
| Place outposts | `Supply.outpost_error(at, team)`, `Supply.build_outpost(...)` |
| Request units | `Supply.producer(...)`, `Supply.train(...)`, `Supply.has_men(...)` |
| Money | `Supply.balance(team, force)`, `Supply.unit_price(team, tool)` |
| Known enemies | `RtsCommander.intel(team)`, `RtsCommander.threat_at(...)` |
| Give squads jobs | `RtsCommander._assign(sq, job)`, `Command._squad_attack(sq, t, is_house)` |
| Defend | `RtsCommander._garrison_point(team, f)`, `_post_line(sq, f, at)` |

`RtsCommander` is the game's own AI general. Reusing its job system means FOB units
should inherit its tactics instead of us writing movement and combat from scratch.

## Main risks

1. **Job format is unknown.** `_assign` takes a `job`, but the dump does not show its
   contents. The probe records real ones. Fallback: the player order functions on `Command`.
2. **Build drift.** The game is updating almost daily. All game calls go through one
   adapter file that checks each function exists and turns the feature off if not.
3. **The AI general may ignore the player's side.** The probe checks this. Fallback:
   our own site and target picking.
4. **Production may belong to the whole side, not a FOB.** If so, we tag units to the
   FOB that asked for them.

## Build order

| Step | Result | Done when |
| --- | --- | --- |
| 0. Probe | Real signatures and job samples from v0.1.256 | Report file written |
| 1. Panel | FOB list with mode and priority buttons | Modes persist through a match |
| 2. Defend | One FOB holds itself | Its squads take and keep positions |
| 3. Search & Secure | Patrol and chase inside the radius | Squads engage, then return |
| 4. Economy | Purchase queues; FOB builds and recruits for itself | FOB fills its roster unaided and never takes supply below 300 |
| 5. Search & Destroy, Eliminate | Map-wide missions, outposts | FOB destroys an enemy base unaided |

Defend comes first because it proves the order system with the least movement.

## Not in the MVP

Multiplayer, air and nuclear strikes, tunnels, FOBs cooperating on one attack, saving
modes between sessions. The mod stays off in online matches.
