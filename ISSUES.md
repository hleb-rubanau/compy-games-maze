# Known issues

Open defects found by reading, not yet fixed. One heading each.

## A level jump can leave the command widget shown with game controls live

**Found 2026-08-31**, reviewing the compy input-API migration. Not introduced by it —
this is the game's own level sequencing.

**What happens.** `jump_level` → `start_level` → `cur_controls()` (`maze_logic.lua`)
re-arms the control mode for the level being entered: `apply_attrs` sets
`cur_controls = maze.controls`, and a level declaring `controls = keys`
(`levels.lua`) makes that `handle_key`. **Nothing on that path hides the command
widget** — `compy.input.hide()` appears only in `to_menu` (`maze_main.lua`) and
`toDrawMenu` (`draw_main.lua`), the two menu exits.

So jumping from an **editor** level, where the widget is shown, to a level with
`controls = keys` leaves the widget shown *and* `ctrl_pressed` live. Every key
after that both drives the robot and types into the widget.

**How to reach it.** On the sandbox track, from an editor level, submit a jump
command that lands on a `keys` level — `3,` reaches `intro` (`levels.lua`), whose
attributes include `controls = keys`.

**Why it has not been seen.** The shipped level order puts the `keys` levels before
the editor ones, so an ordinary forward run never makes this jump. The invariant is
held by the level list, not by the code.

**Note on what is NOT wrong here.** Clearing `ctrl_pressed` to switch control modes
is correct and is the shape the host's guide recommends — read the hardware early,
turn it into a variable the rest of the logic runs on. The defect is that the jump
path re-arms the mode without hiding the widget, not the mode mechanism itself.
A fix belongs at `start_level`, which is the one place every entry into a level
passes through.

## `SYSTEM_KEYS` is looked up by key name but only filled by member name

**Found 2026-08-31**, same reading. `game_key` (`maze_main.lua`) and `drawGameKey`
(`draw_main.lua`) do `SYSTEM_KEYS[k]` with `k` a LÖVE key name, but the table is
only ever populated as `SYSTEM_KEYS.menu`, which is bound to `love.mousepressed`.
The lookup can therefore never hit, and the branch is dead.

Harmless — the `elseif` behind it does the real work — but it reads as though
system keys are dispatched here, and they are not.
