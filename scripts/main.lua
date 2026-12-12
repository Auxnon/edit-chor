-- edit-chor: Petrichor64's source editor, an overlay over a running app.
--
-- main.lua owns the shared state tables and the frame: it waits for the app's
-- camera, opens the pane, then each loop reads input, eases the pane, refreshes
-- highlighting and redraws the canvas when something changed.
--
--   E   editor state: mode, focus, cursor, scroll, messages
--   B   the buffer: lines and their count           (buf.lua)
--   K   keyboard state and the shift map            (keys.lua)
--   P   the 3D pane, its camera and dimming         (pane.lua)
--   HL  tokens, problems and asset names            (hl.lua)
--   PU  the popup: asset hints or the colour wheel  (hint.lua)
--   F   the file list                               (files.lua)
--   VI  vim mode state                              (vim.lua)
--   G   the entity gizmo                            (gizmo.lua)
--   C   colours                                     (draw.lua)

CANVAS = "ec_canvas" -- the back plane's texture; pane_open renames both per fit
FRONT = "ec_front"
CW = 8 -- cell width, the font's advance
CH = 10 -- cell height
WIDE_COLS = 64 -- the most columns on a phone or tablet
MIN_COLS = 48 -- the fewest on a desktop
MAX_COLS = 100 -- the most on a desktop
COLS = WIDE_COLS -- pane_open sets it from the window
LETTER_DP = 9 -- the narrowest a letter may be on a touch screen, in dp
READ_DP = 14 -- a letter's width on a desktop, in logical pixels: easy reading
SPLIT_DP = 1100 -- a landscape window this wide (logical px) gets a split: pane left, app right
MAX_RES = 2560 -- the widest the scene is rendered while the editor is up
NUDGE = 0.0022 -- the tilt one line's move kicks the pane by, in radians
GEAR_DP = 48 -- the engine's gear and strip: a finger tall
TAB_W = 4
SIDE_W = 22 -- columns the file list takes when it's open
GUT = 5 -- gutter columns: line number and a space

E = {}
B = {}
K = {}
P = {}
HL = {}
PU = {}
F = {}
VI = {}
G = {}
C = {}

function state_init()
	E.frame = 0
	E.ready = false
	E.mode = "edit" -- "edit" or "vim"
	E.focus = "files" -- "files", "text" or "gizmo"
	E.side = true
	E.file = nil
	E.dirty = false
	E.ver = 0
	E.cy = 1
	E.cx = 1
	E.want = 1
	E.top = 1
	E.left = 0
	E.msg = ""
	E.msg_t = 0
	E.redraw = true
	E.paused = false
	E.rows = 30
	E.body = 28
end

function main()
	state_init()
	if app == nil then
		gui:text("EDIT-CHOR RUNS AS AN OVERLAY: CHOR GAME --OVERLAY EDIT-CHOR", 8, 8, "FFF")
		return
	end
	local front = { front = true }
	attr(front)
	colors_init()
	keys_init()
	buf_init()
	hl_init()
	hint_init()
	vim_init()
	gizmo_init()
	files_init()
end

function say(s)
	E.msg = s
	E.msg_t = 240
	E.redraw = true
end

-- The app's camera isn't known until it has drawn a frame, so the pane opens
-- a few loops in.
function boot_tick()
	if E.frame < 3 then
		return
	end
	local ok = pane_open()
	if ok then
		E.ready = true
		files_load()
		names_load()
		local first = files_first_script()
		if first ~= nil then
			file_open(first)
			E.focus = "text"
			E.side = false
		end
		if E.goto_where ~= nil then
			goto_where(E.goto_where)
			E.goto_where = nil
		end
		E.redraw = true
	end
end

function loop()
	if app == nil then
		return
	end
	E.frame = E.frame + 1
	if E.ready == false then
		boot_tick()
		return
	end
	input_tick()
	pane_tick()
	gizmo_tick()
	hl_tick()
	flash_tick()
	if E.msg_t > 0 then
		E.msg_t = E.msg_t - 1
		if E.msg_t == 0 then
			E.redraw = true
		end
	end
	-- a slow tick as well, so the cursor blinks
	if E.redraw or (E.frame % 20) == 0 then
		draw_all()
		tex(CANVAS, CV)
		E.redraw = false
	end
	if TEST_HOOK ~= nil then
		TEST_HOOK()
	end
end

-- Keys that mean the same everywhere. True when the key was taken.
function global_key(k, ctrl, shift)
	if ctrl and k == "s" then
		save_file()
		return true
	end
	if (ctrl and k == "b") or k == "f2" then
		side_toggle()
		return true
	end
	if k == "f3" then
		if E.mode == "edit" then
			E.mode = "vim"
			VI.ins = false
			say("vim keys")
		else
			E.mode = "edit"
			say("plain keys")
		end
		cursor_clamp()
		return true
	end
	if k == "f4" then
		gizmo_toggle()
		return true
	end
	if k == "f6" then
		theme_next()
		return true
	end
	if k == "f8" then
		E.paused = not E.paused
		app.pause(E.paused)
		if E.paused then
			say("app paused")
		else
			say("app running")
		end
		return true
	end
	return false
end

function side_toggle()
	if E.focus == "gizmo" then
		return
	end
	if E.side and E.focus == "files" then
		if E.file ~= nil then
			E.side = false
			E.focus = "text"
		end
	else
		E.side = true
		E.focus = "files"
		files_load()
	end
	E.redraw = true
end

-- Every key press and every typed run of text comes through these two, from
-- the keyboard (keys.lua) or from a test.
function ed_key(k, ctrl, shift)
	if E.dozing then
		return -- swinging away
	end
	E.redraw = true
	K.last = E.frame
	if E.leaving then
		leave_key(k)
		return
	end
	if global_key(k, ctrl, shift) then
		return
	end
	if E.focus == "gizmo" then
		gizmo_key(k, ctrl, shift)
	elseif E.focus == "files" then
		files_key(k, ctrl, shift)
	elseif k == "enter" and shift and not ctrl and asset_open() then
		return
	elseif hint_key(k, ctrl, shift) then
		return
	elseif E.mode == "vim" then
		vim_key(k, ctrl, shift)
	else
		plain_key(k, ctrl, shift)
	end
end

function ed_text(s)
	if E.dozing then
		return
	end
	E.redraw = true
	K.last = E.frame
	if E.leaving then
		leave_key(s)
		return
	end
	if E.focus ~= "text" then
		return
	end
	if E.mode == "vim" then
		vim_text(s)
	else
		undo_mark("type")
		buf_insert(s)
	end
	hint_typed()
end
