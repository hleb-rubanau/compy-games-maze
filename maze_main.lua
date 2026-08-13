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

tab_was_down = false

function poll_tab_progression()
  local down = love.keyboard.isDown("tab")
  local edge = down and not tab_was_down
  if edge then
    if GS.celebrating or GS.won then
      next_level()
    elseif GS.failed then
      reset_after_fail()
    else
      reset_level()
    end
  end
  tab_was_down = down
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
  poll_tab_progression()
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

compy.input.shortcuts.keypressed["shift+escape"] =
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

function love.keypressed(k, sk, isrepeat)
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
