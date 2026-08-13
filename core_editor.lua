-- core_editor.lua

-- The command-line editor flow shared by every program:
-- prompt, submit, validate, run, and re-arm. The app
-- supplies before_run() (what to do once a program
-- validates) and finish_run() (what a finished run means).

-- Macros (editor X=... sequences and recorded keyboard
-- macros) carry across levels through a per-level base.
-- Each editor run rebuilds the table from that base, so a
-- definition deleted from the program is dropped; only
-- carried base bindings survive a restart.

function clone_macros(src)
  local t = { }
  for k, v in pairs(src) do
    t[k] = v
  end
  return t
end

-- before_run() is supplied by the app and called by
-- start_program once a program validates: the maze resets
-- the level, draw does nothing (the trail persists, the
-- robot continues). The core names it but never defines
-- it.

-- Editor input processing

-- The editor runs the whole program from the start each
-- time. A miss or crash shows a modal that waits for Tab
-- (see draw_failed); a syntax error keeps the editor open
-- and shows its message on this prompt so the child fixes
-- it in place.

function input_prompt()
  if GS.invalid then
    return GS.invalid.msg
  end
  return "Commands:"
end

-- Submitting is an event now, not something a tick notices.
-- The runtime calls on_text_entered with the entered lines,
-- so the per-frame "did anything land?" poll is gone along
-- with the handle it polled.

function submit_program(lines)
  start_program(string.unlines(lines))
end

-- The prompt is written only where it genuinely changes:
-- arming a level, rejecting a program, and ending a run.
-- Anything that watched for a change instead would have to
-- remember the previous value to compare against, and that
-- remembered value is state this migration exists to remove.
--
-- show() only opens; over an already-open field it is
-- ignored and cannot change the prompt at all. Reconfigure
-- is what changes a live field, and the text is set
-- separately.

function open_editor(text)
  compy.input.show{
    prompt = input_prompt(),
    text = string.lines(text),
    on_text_entered = submit_program,
  }
end

function set_prompt(text)
  if compy.input.is_shown() then
    compy.input.configure{ prompt = input_prompt() }
    compy.input.set_text(string.lines(text))
  else
    open_editor(text)
  end
end

-- The reject path: a failed validation keeps the typed
-- text on screen, marks it invalid, and re-prompts.

function reject_program(text, bad, lines)
  sfx.wrong()
  GS.invalid = bad
  GS.program = text
  echo_lines = lines
  set_prompt(text)
end

-- Any submit clears the previous run's crash marker; it
-- otherwise persists through Tab so it stays visible while
-- the child edits.

function start_program(text)
  GS.failed = nil
  GS.crash = nil
  local lines = string.lines(text)
  macros = clone_macros(GS.base_macros)
  local bad = validate_program(lines)
  if bad then
    reject_program(text, bad, lines)
    return
  end
  GS.invalid = nil
  GS.program = text
  before_run()
  echo_lines = lines
  process_input(lines, 0)
  GS.running = true
end

function editor_idle()
  return not player.anim and 0 == #(player.queue)
end

-- What is left on the tick is the game's own question, not
-- the editor's: has the queue drained? Nothing sends an
-- event for an animation ending, so this one stays a poll.
--
-- The prompt comes back here because this is the moment the
-- run ends -- once, not once per frame. Which runs get it
-- back is finish_run's decision, read from what it leaves
-- behind: a win starts an animation, a miss drops
-- ctrl_update, and a crash does neither -- that is the case
-- the child edits and retries from. Testing what finish_run
-- left is how the previous shape behaved too, one frame
-- later, because it re-prompted from the following tick.

function rearm_input()
  if not editor_idle() then
    return
  end
  if not GS.running then
    return
  end
  finish_run()
  if ctrl_update and editor_idle() then
    set_prompt(GS.program or "")
  end
end

-- Arm the command editor with initial text. editor()
-- starts empty; rearm_editor() keeps the last program.
--
-- It goes through set_prompt rather than opening directly:
-- a level can arm while a field from the previous one is
-- still up, and opening over an open field is ignored --
-- which would silently drop both the text and the prompt
-- this was called to set.

function arm_editor(text)
  ctrl_pressed = nil
  ctrl_update = rearm_input
  set_prompt(text)
end

function editor()
  arm_editor("")
end

function rearm_editor()
  arm_editor(GS.program or "")
end
