-- The keyboard and the pointer, turned into ed_key / ed_text / mouse calls.
--
-- cin() reports unshifted characters only, so the shifted row is mapped here.
-- Special keys repeat while held (the engine reports held, not repeats).

function keys_init()
	K.held = nil
	K.held_for = 0
	K.delay = 20
	K.rate = 3
	K.m1 = false
	K.last = 0
	K.special = {
		"up", "down", "left", "right", "pageup", "pagedown", "home", "end",
		"back", "del", "enter", "tab", "escape",
		"f2", "f3", "f4", "f5", "f6", "f8",
	}
	K.shift = {}
	local from = "1234567890-=[]\\;',./`"
	local to = "!@#$%^&*()_+{}|:\"<>?~"
	for i = 1, #from do
		local a = from:sub(i, i)
		local b = to:sub(i, i)
		K.shift[a] = b
	end
end

function shift_str(s)
	local out = ""
	for i = 1, #s do
		local c = s:sub(i, i)
		local m = K.shift[c]
		if m == nil then
			m = c:upper()
		end
		out = out .. m
	end
	return out
end

-- True on the press, and again on repeat while the key stays down.
function hit(k)
	if key(k, true) then
		K.held = k
		K.held_for = 0
		return true
	end
	if K.held == k then
		if key(k) then
			K.held_for = K.held_for + 1
			if K.held_for > K.delay then
				return ((K.held_for - K.delay) % K.rate) == 0
			end
			return false
		end
		K.held = nil
	end
	return false
end

function input_tick()
	local ctrl = key("ctrl") or key("win")
	local shift = key("shift")
	for i = 1, #K.special do
		local k = K.special[i]
		if hit(k) then
			ed_key(k, ctrl, shift)
		end
	end
	local typed = cin()
	if #typed > 0 then
		if ctrl then
			-- cin reports the character under a chord too: ctrl+s is a key, not an "s"
			for i = 1, #typed do
				local c = typed:sub(i, i)
				ed_key(c, true, shift)
			end
		else
			if shift then
				typed = shift_str(typed)
			end
			ed_text(typed)
		end
	end
	mouse_tick()
end

-- The pointer on the pane, as a canvas pixel, or nil when it's off it. The
-- pointer's ray (mus) starts at the camera this overlay set, and pane_hit
-- knows exactly where the plane is, tilt and all, so the pixel is exact.
function pane_pixel(m)
	if m.px ~= nil then
		return m.px, m.py -- a test naming the pixel outright
	end
	if m.vx == nil then
		return nil
	end
	return pane_hit(P.v.x, P.v.y, P.v.z, m.vx, m.vy, m.vz)
end

function mouse_tick()
	local m = mus()
	if MOUSE_FAKE ~= nil then
		m = MOUSE_FAKE
	end
	local click = m.m1 and not K.m1
	local drag = m.m1 and K.m1
	K.m1 = m.m1
	if E.focus == "gizmo" then
		gizmo_mouse(m, click, drag)
		return
	end
	if P.t < 0.99 then
		return
	end
	local scroll = m.scroll
	if scroll ~= nil and scroll ~= 0 then
		wheel(scroll)
	end
	local px, py = pane_pixel(m)
	if m.px == nil and m.vx ~= nil then
		-- the bubble floats in front of the pane: a ray that meets it lands there
		local qx, qy = pop_hit(P.v.x, P.v.y, P.v.z, m.vx, m.vy, m.vz)
		if qx ~= nil then
			px = qx
			py = qy
		end
	end
	if E.leaving then
		if click and px ~= nil then
			leave_click(px, py)
		end
		return
	end
	if px == nil then
		hint_hover(nil, nil)
		return
	end
	if click then
		mouse_click(px, py)
	elseif px ~= K.px or py ~= K.py then
		hint_hover(px, py)
	end
	K.px = px
	K.py = py
end

function wheel(lines)
	local step = flr(lines * 3)
	if step == 0 then
		if lines > 0 then
			step = 1
		else
			step = -1
		end
	end
	E.top = E.top - step
	local max = B.n - 3
	if E.top > max then
		E.top = max
	end
	if E.top < 1 then
		E.top = 1
	end
	E.redraw = true
end

-- A click on canvas pixel (px, py): the popup first, then the file list, then
-- the text.
function mouse_click(px, py)
	E.redraw = true
	if hint_click(px, py) then
		return
	end
	local col = px // CW
	local row = py // CH
	if row < 1 or row > E.body then
		return
	end
	if E.side and col < SIDE_W then
		files_click(row)
		return
	end
	if E.file == nil then
		return
	end
	E.focus = "text"
	local target = E.top + row - 1
	if target > B.n then
		target = B.n
	end
	E.cy = target
	local want = col - text_x() - GUT + E.left
	if want < 0 then
		want = 0
	end
	E.cx = col_from_disp(B.lines[E.cy], want)
	E.want = E.cx
	cursor_clamp()
end
