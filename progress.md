# Progress

FOB Command is a mod for Defilade where each FOB runs itself in a mode you choose.
The full plan is in [MVP_DESIGN.md](MVP_DESIGN.md); what is left is in [backlog.md](backlog.md).

**Now:** v0.7.0 is installed, on game v0.1.256 with the DefiladeSE 1.1.3 loader. Single-player only.

| MVP step | State |
| --- | --- |
| 0. Probe | Done |
| 1. Panel (F6) | Done: modes, priority, queues |
| 2. Defend | Works in a match; digging in not built |
| 3. Search & Secure | Built, not yet seen in a match |
| 4. Purchase queues | Work in a match with two FOBs; unequal priorities not tried |
| 5. Search & Destroy, Eliminate | Not started |
| Defence network: outposts and crews | Built, not yet seen in a match |
| Defence network: trenches, nests, wire, mines | First ring built, not yet seen in a match |

## Log

### 2026-12-20: v0.6.0, squads joining fixed, outposts sooner, first defence ring

- Match on v0.5.0: Search & Secure worked well. But the main base (on Defend) bought squads through
  FOB 2's barracks; the game charged each time while the mod saw a failed order, so about five squads
  (around 1,300 supply) were trained that no FOB claimed, and it retried and paid again.
  - A building now belongs to the nearest of our bases, not the base the game names as host.
  - An order counts as placed when the game takes the supply, even if the barracks queue does not grow.
- The first outpost now comes with the first squad, ahead of further squads.
- New: a defence ring for FOBs on Defend or Search & Secure with two squads, toward the danger:
  fire trench 35 m out, two MG nests at its ends, wire 50 m out with a gap in the middle,
  tank traps 60 m out, six mines. One piece at a time, each once the last is dug; a squad digs.
  When the danger later comes from 60 degrees or more elsewhere, another ring, up to three.
  Panel: "Build defences". Order of works: crew, first outpost, defences, second outpost.
- MG nests use the game's direct build and are paid by the mod if the game does not charge.
  Trench, wire, traps and mines are planned as the player draws them; their cost is logged, not charged by the mod.
- 181 tests pass. Not yet seen in a match.
- Then: a FOB set to Defend or Search & Secure lays out its barracks at once, squad or not, and has first
  claim on supply: no other FOB buys until it is bought, however long it saves (v0.6.1, 185 tests pass).

### 2026-12-20: v0.7.0, Smart Auto diggers, wire placed

- Match on v0.6.0: the fire trench was planned and both MG nests built (the game did not charge; the mod paid 34 each).
  Wire was never placed: field_lines.lay_stroke only fits a line to the ground. Now trench.plan_line places it,
  as the player's own drawing does.
- Smart Auto: a digger the player switches to auto build is taken over. The game's auto is turned off for it,
  and each unfinished building, FOB, outpost or planned digging near a base gets the nearest free digger,
  which stays on it until done. A move order of the player's takes the digger back.
  F9 "Smart Auto diggers" off hands them back to the game's auto.
- 200 tests pass. Seen in a match: Smart Auto worked as intended, and squads joined their FOB again.

### 2026-12-20: v0.5.0, Search & Secure

- New mode. One squad holds the FOB; the others go after enemies our squads have seen within 150 m
  of it (F9 setting), following them every 10 s, and come back when none are left in range.
- While nothing is seen, one spare squad patrols six stops round the FOB at 60 % of that range.
- It does not guard flags. It builds, buys and staffs outposts as Defend does. The panel shows how many squads are hunting.
- Squads can only be given move orders, so hunting means moving onto the enemy; they fight on contact.
- 153 tests pass. Not yet seen in a match.

### 2026-12-20: v0.4.2, outposts aimed, army cap shared

- Match on v0.4.1: outposts were built and crewed, but placed oddly (toward the last danger seen, then the side),
  and one FOB took about 35 of a 60 army cap.
- Outposts now face the nearest flag or enemy base. Flags we already hold count as twice as far.
  Enemy main bases always count; enemy forward bases and outposts once our men or bases are within 150 m.
  An outpost goes just short of a flag within 120 m, and otherwise 75 to 105 m out.
- Each FOB keeps to 25 % of the game's army cap, and all FOBs together to 60 % (F9 settings).
  Squads in training and outpost crews count. The panel shows each FOB's use.
- Outpost crews are no longer taken as FOB squads.
- 143 tests pass. Not yet seen in a match.

### 2026-12-20: v0.4.1, barracks for new FOBs

- A FOB built during the match lays out its barracks as soon as it is up, in any mode and without squads,
  so diggers on auto build can raise it. Squads given to the FOB help dig, even in Manual mode.
- The main base does not do this. F9: "New FOBs lay out a barracks at once".
- 127 tests pass. Not yet seen in a match.

### 2026-12-20: v0.4.0, outposts and crews

- With a barracks and two squads, a defending FOB builds up to two outposts: toward the danger first, then a flag or a side.
- It hires a runner, two gunners, an observer, a second runner, a mortar crew and a drone pilot, and replaces losses.
  Outposts the player links to that FOB are crewed too.
- Outposts and hires alternate with squads in the same queue, under the same 300 floor.
- Panel: "Build outposts" on or off, and outpost and crew counts. F9: outposts per FOB.
- 119 tests pass. Not yet seen in a match.

### 2026-12-20: v0.3.2, bailed-out crews

- Fixed: FOB 2 took the lone crewman of a knocked-out digger for the MG team it had ordered, so the
  real team stayed outside its command. A new squad must now be about the size ordered, and within 30 m of the barracks.
- 89 tests pass. Not yet seen in a match.

### 2026-12-20: second match with purchase queues (v0.3.1)

- Two FOBs bought 1 barracks, 2 MG teams and 1 rifle squad. Each was charged once, and supply never
  went below 300 because of a FOB (lowest after a purchase: 302).
- FOBs stopped buying only while saving up above the floor. The player's own purchases took supply down
  to 15 at one point. So the early stop in the first match was most likely the floor too.

### 2026-12-20: v0.3.1, reasons for not buying

- The log says why a FOB is not buying, such as saving up (with price, floor and supply), no men, or enough squads.
  It writes a line when the reason changes, and every minute while a queued item is held up.
- The panel shows the same reason.
- 88 tests pass. Not yet seen in a match.

### 2026-12-20: first match with purchase queues

From the logs of a match on v0.3.0:

- The FOB sited a barracks for 170 supply, sent a squad to dig it, and it was finished about 20 seconds later.
- It bought an MG team for 186 supply. The squad joined the FOB when it was trained.
- The game charged both purchases itself, once each (692 to 522, and 605 to 419).
- Squads were sent to a flag, and taking a squad back by hand was noticed.
- The FOB bought nothing more in the last 3 minutes. The log does not say why. It may have
  been saving up above the 300 floor while the player was also spending.

### 2026-12-20: v0.3.0, purchase queues

- Each defending FOB builds a barracks, then queues MG, rifle and AT squads: 4, plus one per nearby flag.
- FOBs share supply in turns by priority and never go below 300 (adjustable).
- The panel shows each queue, with cancel, priority and pause.
- 77 tests pass, including checks that the game still has the functions the mod calls.

### 2026-12-20: v0.2.0, flags

- Defend also covers flags within 150 m of the FOB (adjustable).

### 2026-12-20: v0.1.0, Defend

- Squads given to a FOB spread around it and face threats. Confirmed in a match.
- Giving a squad your own order takes it back from the FOB.

### 2026-12-20: setup

- Installed the DefiladeSE loader and recorded the game's functions with a read-only probe (F7).

## Decisions

- FOBs may spend down to 300 supply without asking. Your own purchases ignore that limit.
- A FOB commands only squads it bought or that you gave it.
- FOBs use only enemies your side has spotted.
- All contact with the game's own code goes through `fob_command/game_link.gd`, because the game updates often.
- The game's package is not unpacked; we use only what the running game exposes.

## Working on it

Close Defilade first. From this folder:

```powershell
powershell -ExecutionPolicy Bypass -File tools\install.ps1
```

```powershell
powershell -ExecutionPolicy Bypass -File tools\test.ps1
```

The first copies the mod into the game. The second does that too, then runs all tests (about a minute).

**Logs:** `mods\DefiladeSE\defiladese_runtime.log` in the game folder. It restarts with each launch.

**Undo everything:** in the game folder, delete `mods` and `libsentry.windows.release.x86_64.dll`, then
rename `libsentry_orig.dll` to `libsentry.windows.release.x86_64.dll`. A backup of the original file and
the saves is in `Documents\Defilade Mod Backup 2026-12-20`. A Steam update or file check may remove the loader.
