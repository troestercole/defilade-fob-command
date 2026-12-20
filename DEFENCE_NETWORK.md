# Defence network: design

Each defending FOB builds a network of works that starts at its front and spreads
outward for as long as it is left in peace. Outposts and their crews are built (v0.4.0). The first ring (trench, two MG nests, wire, tank traps, mines) is built (v0.6.0); bunkers, towers, repair and spreading are not.

## Stages

"Front" is the side facing the danger: enemies seen nearby, otherwise away from the main base.
Distances are starting values.

| Stage | What the FOB builds | Where | Why at this point |
| --- | --- | --- | --- |
| 1. Fire trench | One 40 m trench; squads hold it instead of open ground | 35 m in front | Cover first; digging costs only labour |
| 2. Gun nests | Two machine gun nests with crossing fire | Ends of the trench | Firepower before obstacles |
| 3. Wire | One belt, with a gap every 20 m | 15 m beyond the trench | Holds attackers in front of the guns |
| 4. Outpost | Outpost and crew | 80 to 120 m out, toward a flag or the danger | Early warning once the base can hold |
| 5. Mines and tank traps | Mines beyond the wire, traps across vehicle approaches | 20 to 30 m beyond the trench | Cheap depth |
| 6. Flanks | Stages 1 to 3 again, left then right, joined to the first trench | 60 degrees each side | Attackers go round the front |
| 7. Spread | A second outpost, then works around each outpost and guarded flag | Up to 150 m | Neighbouring FOBs meet and join up |

## Rules that keep it sensible

- **One open work at a time per FOB.** The next starts when the last is finished, so there are no half-dug lines.
- **Men first.** Stage 1 needs two squads. At most a third of a FOB's squads dig, and nobody digs while the FOB is contested.
- **Repair before growth.** Broken wire, traps and nests are replaced before a new stage starts.
- **The danger picks the direction.** The side enemies come from is extended first. An abandoned side is not torn down.
- **Keep the ways open.** No works on the supply road, barracks doors, existing works or the player's own plans.
  Mines only go beyond the wire, away from the gaps and from our own routes.
- **The game has the last word.** Every piece is checked with the game's own placement rules. A refused
  piece is shortened or moved a few times, then skipped.

## Outpost crews

Hired in this order, one at a time, through the FOB's purchase queue:

1. Runner: digs the link trench and carries supplies (costs a man, no supply)
2. Two gunners (68 supply each)
3. Observer, sees 150 m (68)
4. A second runner
5. Mortar crew (250)
6. Drone pilot (204), only when supply is 500 above the floor

Lost men are replaced in the same order. The player's own hires count.

## Outpost sites

The game allows two outposts per FOB, 40 to 120 m away, and refuses sites too close to the enemy.
The FOB aims at the nearest flag or known enemy base (flags it holds count as twice as far), then the
danger it last saw. Two outposts never cover the same side, and none goes within 60 m of a spotted enemy.
Squads and crews keep to the FOB's share of the army cap. The first waits for a barracks and two squads.

## Spending

Works use the same queue and 300 supply floor as squads. After the barracks and two squads, the FOB
alternates: one squad, then one work or outpost hire. Base prices: trench 0, wire 2 a section, mine 4,
tank trap 7, gun nest 34, outpost 100.

## Control

- Panel, per FOB: **Defences: Off / Trenches / Full**, the current stage, and what is being dug.
- F9 settings: furthest reach (150 m) and outposts per FOB (2).

## Game functions

Names and arguments were listed from the running game (v0.1.256). Behaviour still has to be confirmed in a match.

| Need | Function |
| --- | --- |
| Outpost | `Supply.outpost_error(at, team)`, `Supply.build_outpost(at, team, front, base, found)` |
| Crew | `fob.outpost.runners.can_buy() / buy()`, `.garrison.can_buy(role) / buy(role)` |
| Trench | `TrenchBrush.lay_planned(...)`, `TrenchBrush.check_line(...)`, `game.trench.plan_stroke(...)` |
| Wire and traps | `FieldLines.check_ground(...)`, `game.trench.plan_line(line, job, team, meta)` |
| Mines and nests | `game.trench.can_place_job(cell, kind)`, `game.trench.plan_job(cell, kind, team)` |
| Digging | `squad.order_work(at)`, `game.trench.next_work(team, at, r)` |

Open questions for the first match test:

- Which of these charge the player, and which must we charge?
- Do our squads walk through their own wire gaps and avoid their own mines?
- Do squads ordered to a trench get down into it?

## Build order

1. **Outposts and crews.** Mostly self-contained: the game digs the link trench and runs the crew.
2. **Front line:** stages 1 to 3, with squads holding the trench.
3. **Depth and spread:** stages 5 to 7, and repair.