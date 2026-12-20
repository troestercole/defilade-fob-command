# Progress

FOB Command is a mod for Defilade where each FOB runs itself in a mode you choose.
The full plan is in [MVP_DESIGN.md](MVP_DESIGN.md); what is left is in [backlog.md](backlog.md).

**Now:** v0.3.2 is installed, on game v0.1.256 with the DefiladeSE 1.1.3 loader. Single-player only.

| MVP step | State |
| --- | --- |
| 0. Probe | Done |
| 1. Panel (F6) | Done: modes, priority, queues |
| 2. Defend | Works in a match; digging in not built |
| 3. Search & Secure | Not started |
| 4. Purchase queues | Work in a match with two FOBs; unequal priorities not tried |
| 5. Search & Destroy, Eliminate, outposts | Not started |

## Log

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
