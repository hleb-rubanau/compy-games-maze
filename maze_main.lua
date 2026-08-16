-- main.lua

-- Maze game: guide a player to the destination!

require("core_constants")
require("maze_constants")
require("controls")
require("core_sprites")
require("maze_decorations")
require("core_render")
require("maze_render")
require("core_editor")
require("levels")
require("player")
require("core_anim")
require("maze_logic")
require("keyboard_graphics")
require("macro")
require("maze_plan")
require("script")
require("menu")

sfx = compy.audio

-- The Compy runtime font, captured before any drawing
-- swaps fonts in; layout math that runs outside the draw
-- pass (grid_opts) measures with it.

hud_font = gfx.getFont()

-- Echo of entered commands (one line per Enter).

echo_lines = { }

-- Marker for queue entries with no source (keyboard
-- input on non-editor levels).

NO_REF = { }

-- Game State

macros = { }

level_index = 1
maze = levels[level_index]
cur_controls = editor
cur_progression = portal
cur_legend = nil
cur_grid = false
cur_background = nil

GS = {
  init = false,
  mode = "menu",
  grid = nil,
  goal_map = { },
  box_map = { },
  box_goal_map = { },
  box_goal_count = 0,
  filled_count = 0,
  won = false,
  celebrating = false,
  running = false,
  base_macros = { }
}

function ensure_init()
  GS.init = true
end

-- Main Loop

-- Tab moves the level on: forward after a win, back to the
-- start after a failed run, and a plain restart otherwise.
--
-- It used to be found by watching the key each frame and
-- comparing against last frame -- which is a press,
-- described the long way. A press is something the runtime
-- can be asked for directly, and one that is asked for
-- arrives even while the command editor is open, which is
-- why the frame-watching existed at all.
--
-- Repeats are dropped: watching for the edge ignored a held
-- key, and without saying so here a held Tab would walk
-- through the levels.
--
-- The press still travels on afterwards, reaching the
-- command field on editor levels exactly as it did before.
-- A tab landing in the field is odd, but it is the odd
-- thing this game already does, and not this migration's to
-- decide.
--
-- Every combination the frame-watching answered to is
-- listed, because watching a key ignores modifiers entirely.
-- The list is the honest form of that: it says which
-- gestures the game claims, and invites the author to drop
-- the ones nobody meant. alt+tab is here for completeness --
-- the desktop usually takes it before any program sees it.

TAB_COMBOS = {
  "tab",
  "shift+tab",
  "ctrl+tab",
  "alt+tab",
  "ctrl+shift+tab",
  "ctrl+alt+tab",
  "alt+shift+tab",
  "ctrl+alt+shift+tab"
}

function tab_progression()
  if GS.mode ~= "game" then
    return
  end
  if GS.celebrating or GS.won then
    next_level()
  elseif GS.failed then
    reset_after_fail()
  else
    reset_level()
  end
end

for _, combo in ipairs(TAB_COMBOS) do
  compy.input.shortcuts.keypressed[combo] =
      compy.input.fn.side_run(
        compy.input.fn.ignore_repeat(tab_progression))
end

-- Return to the start menu, dropping game input. The
-- command field goes with it: nothing else can close one,
-- so a field left open here would sit over the menu for the
-- rest of the session, taking a share of every key the menu
-- is trying to read.

function to_menu()
  GS.mode = "menu"
  ctrl_update = nil
  ctrl_pressed = nil
  compy.input.hide()
end

-- Advance the running program one frame: progress any
-- animation, then either keep its tracks turning or pull
-- the next command. Stepping pauses during a win.

function step_program(dt)
  if player.anim then
    advance_anim(dt)
  end
  if player.anim then
    update_track_offsets(dt)
  elseif not GS.celebrating then
    execute_next()
  end
end

function love.update(dt)
  ensure_init()
  if GS.mode ~= "game" then
    return
  end
  step_program(dt)
  if ctrl_update then
    ctrl_update(dt)
  end
end

function love.draw()
  if not GS.init then
    return
  end
  if GS.mode == "menu" then
    menu_draw()
  else
    draw_scene()
  end
end

SYSTEM_KEYS = { }

function SYSTEM_KEYS.menu()
  cur_grid = not cur_grid
  sfx.sword()
end

love.mousepressed = SYSTEM_KEYS.menu

-- Shift+Esc steps back one level within the game: a game
-- level returns to the track menu; the menu is the top
-- level, so it is a no-op there (UX standard -- leaving the
-- game to the console is Ctrl+Esc / the host).
--
-- It is registered as a combo rather than matched by hand
-- inside the key handler, and that is what makes it reach
-- editor levels: a combo is offered the key before the
-- command field is, so an active field no longer hides the
-- gesture. The typed "<" command stays as it is -- children
-- who learned it keep it, and retiring it is the author's
-- call, not this migration's.
--
-- The handler consumes: without that the same press would
-- also reach the field, which clears it, so one keystroke
-- would leave the game AND wipe the draft behind it.
--
-- No repeat filter, deliberately: the hand-matched version
-- had none either (this program's key handler never
-- received the repeat flag), and a second firing finds
-- GS.mode already off "game" and does nothing.

function on_escape()
  if GS.mode == "game" then
    to_menu()
  end
end

-- RISK, while the framework's own shortcuts are loosely gated:
-- the two Ctrl variants below fire here on the press and are
-- then undone on the release, because the platform reserves
-- Ctrl+Escape without excluding the other modifiers and reads
-- these chords as its own. Remove this note once framework
-- shortcuts match their modifier set exactly.
compy.input.shortcuts.keypressed["shift+escape"] =
    compy.input.fn.stop_here(on_escape)
compy.input.shortcuts.keypressed["alt+shift+escape"] =
    compy.input.fn.stop_here(on_escape)
compy.input.shortcuts.keypressed["ctrl+shift+escape"] =
    compy.input.fn.stop_here(on_escape)
compy.input.shortcuts.keypressed["ctrl+alt+shift+escape"] =
    compy.input.fn.stop_here(on_escape)

-- The whole press is passed on, not just the key name: the
-- plan buffer needs to know whether it is a fresh press or
-- the keyboard repeating, and only the press itself can say
-- so. Direct-control levels ignore the extra arguments and
-- keep repeating, which is how holding a direction has
-- always queued a run of moves there.

function game_key(k, sk, isrepeat)
  local fn = SYSTEM_KEYS[k]
  if fn then
    fn()
  elseif ctrl_pressed then
    ctrl_pressed(k, sk, isrepeat)
  end
end

-- Declared as a hook rather than left as love.keypressed,
-- because combos are registered on this same channel above:
-- Shift+Esc and the Tab family are offered every press
-- first and can take one, so this no longer sees them all.
-- Written as a plain callback it would read as though it
-- did. The other channels here are still callbacks --
-- nothing is registered ahead of them, so nothing about
-- them is hidden.
--
-- Bare Escape stops here and goes no further, as it always
-- has; the shifted form was taken by a combo before this
-- ran.

compy.input.hooks.keypressed = function(k, sk, isrepeat)
  if k == "escape" then
    return
  end
  if GS.mode == "menu" then
    menu_key(k)
  else
    game_key(k, sk, isrepeat)
  end
end

function love.keyreleased(k)
  release_shift(k)
end

function love.resize()
  if GS.init and GS.mode == "game" then
    init_grid(GRID.rows, GRID.cols, grid_opts())
  end
end
