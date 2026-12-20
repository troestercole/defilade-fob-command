# Backlog

In rough order. When something is finished, remove it here and add it to [progress.md](progress.md).

## Next

- [ ] **Check in a match:** every bought squad joins its FOB (v0.3.2), and FOBs with different
      priorities share supply as intended.
- [ ] **Defence network** (see [DEFENCE_NETWORK.md](DEFENCE_NETWORK.md)):
  - [x] Smart Auto checked in a match (v0.7.0): diggers went to separate jobs, built the sites, and a player's order took one back.
  - [ ] Check the wire, tank traps and mines are now placed and dug
  - [ ] Check the defence ring in a match: does each piece appear and get dug, what does the game charge, and are MG nests manned?
  - [ ] Bunkers and towers in the ring; repair before growth; spreading out to 150 m
  - [ ] Check outposts in a match: do sites now face flags and enemy bases, and does the army-cap share hold?
  - [ ] Army cap: squads are counted by men times a rifleman's weight, an estimate; check it against the game's own count
- [ ] **Rework troop allotments for vehicles** (before FOBs buy vehicles). Today a FOB's share is counted in men,
  and it buys only MG, rifle and AT squads in turn. With vehicles: count each unit by its own army-cap weight
  (tanks and IFVs weigh far more than a squad), give each FOB a mix to aim for (infantry, armour, support),
  include crews, and decide whether vehicles stay at the FOB or join missions.
  - [ ] Front line: fire trench, gun nests, wire
  - [ ] Mines, tank traps, flanks, spread and repair

## MVP

- [ ] **Search & Destroy:** find and destroy enemy FOBs, outposts and buildings.
- [ ] **Eliminate:** search the whole map and destroy units, FOBs and everything else.
- [x] **Search & Secure:** hunt enemy units within a set distance of the FOB, then return (v0.5.0).
  - [ ] Check in a match: do hunters chase sensibly, and does the patrol find enemies?
- [ ] **More buildings:** factory first, then the others as modes need them.
- [ ] **More units:** vehicles, and a different mix for each mode.
- [ ] **Missions:** group squads, reinforce them, and retreat when too weak.
- [ ] **Emergency recall:** a FOB under attack calls back its nearest mission.

## Known limits

- [ ] If you buy a squad at a barracks while its FOB is training one, the FOB may take yours.
- [ ] A three-man vehicle crew bailing out beside a barracks could still pass for an AT team in training there.
- [ ] Only diggers on auto build, or squads given to the FOB, build its barracks. The mod does not switch diggers to auto.
- [ ] A game update can break the mod. Run the tests after each one.

## After the MVP

- [ ] FOBs cooperating on one attack
- [ ] Modes saved between sessions
- [ ] Air strikes, tunnels and multiplayer
