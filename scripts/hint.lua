-- The popup under the cursor: asset names while typing a string a command
-- will look up, or a colour wheel for a string that is a colour.
--
-- It is drawn on its own canvas, CP, shown on the bubble: a plane in front of
-- both of the pane's (pane.lua). PU.x, PU.y stay in the pane's pixels, where
-- the popup would sit if it lay flat; BX, BY are the same corner on CP. What
-- it leaves on the pane itself is its shadow.
--
-- Asset hints open on typing in a string a command looks a name up from (as
-- an editor's completion does), not on the cursor merely arriving there. The
-- list sits just above the string, which is marked while it's up. Enter takes
-- the chosen one, up / down (or ctrl+n / ctrl+p, or the pointer resting on a
-- name) move the choice, and escape, or the cursor leaving the string, closes
-- it.
-- The wheel shows for the colour string the cursor is in, or the one the
-- pointer is over; clicking the disc sets hue and saturation, the bar beside
-- it sets brightness, and the string is rewritten in the form it had.

function hint_init()
	PU.kind = nil
	PU.open = false -- an asset hint session, opened by typing (hint_typed)
	PU.oline = 0
	PU.os = 0
	PU.pin = false
	PU.items = {}
	PU.kinds = {}
	PU.n = 0
	PU.sel = 1
	PU.x = 0
	PU.y = 0
	PU.w = 0
	PU.h = 0
	PU.line = 1
	PU.s = 1
	PU.e = 1
	PU.color = "FFF"
	PU.wheel = nil
	PU.size = 64
end

-- Work out what popup, if any, the cursor calls for. Runs before each draw.
function hint_update()
	if PU.pin then
		hint_place()
		return
	end
	PU.kind = nil
	if E.focus ~= "text" or E.file == nil then
		PU.open = false
		return
	end
	local line = B.lines[E.cy]
	local s, e = string_at(line, E.cx)
	if s == nil then
		PU.open = false
		return
	end
	local ctx = context(line, s)
	local body = line:sub(s + 1, e - 1)
	local typing = E.mode == "edit" or VI.ins
	local want = hint_want(ctx)
	-- the session lasts while the cursor stays in the string it opened in
	if PU.open and not (typing and want ~= nil and PU.oline == E.cy and PU.os == s) then
		PU.open = false
	end
	PU.line = E.cy
	PU.s = s
	PU.e = e
	if PU.open then
		local typed = line:sub(s + 1, E.cx - 1)
		hint_fill(typed, want)
		if PU.n > 0 then
			PU.kind = "asset"
			if PU.sel > PU.n then
				PU.sel = 1
			end
		end
	elseif is_hex(body) and (HL.color[ctx] == true or body:sub(1, 1) == "#") then
		PU.kind = "wheel"
		PU.color = hex_norm(body)
	end
	hint_place()
end

-- What kind of asset the command owning a string takes, or nil.
function hint_want(ctx)
	if ctx == nil then
		return nil
	end
	-- tex('name') and mod('name') read an existing one by name too
	return HL.asset[ctx] or HL.lookup[ctx]
end

-- Text was typed: in a string that names an asset, that opens the hints.
function hint_typed()
	if E.focus ~= "text" or E.file == nil or not (E.mode == "edit" or VI.ins) then
		return
	end
	local line = B.lines[E.cy]
	local s = string_at(line, E.cx)
	if s ~= nil and hint_want(context(line, s)) ~= nil then
		if not PU.open or PU.oline ~= E.cy or PU.os ~= s then
			PU.sel = 1
		end
		PU.open = true
		PU.oline = E.cy -- the string it opened in
		PU.os = s
	end
end

function hint_close()
	PU.open = false
	PU.kind = nil
	E.redraw = true
end

-- The string the hints are for, marked behind its letters (draw_line calls
-- this for each line, after the line's own background).
function hint_mark(li, y0, tx)
	if PU.kind ~= "asset" or li ~= PU.line then
		return
	end
	local line = B.lines[li]
	local e = PU.e
	if e > #line then
		e = #line
	end
	local a = disp_col(line, PU.s) - E.left
	local b = disp_col(line, e + 1) - E.left
	if a < 0 then
		a = 0
	end
	if b <= a then
		return
	end
	CV:rect(tx + a * CW - 1, y0, (b - a) * CW + 2, CH, C.pop_on)
	CV:rect(tx + a * CW - 1, y0 + CH - 1, (b - a) * CW + 2, 1, C[PU.kinds[PU.sel]] or C.edge)
end

function starts_with(s, prefix)
	return s:sub(1, #prefix) == prefix
end

function contains(s, part)
	local n = #part
	for i = 1, #s - n + 1 do
		if s:sub(i, i + n - 1) == part then
			return true
		end
	end
	return false
end

-- The names of the wanted kind that match what's typed: those starting with
-- it first, then those merely containing it.
function hint_fill(typed, want)
	PU.n = 0
	for pass = 1, 2 do
		for i = 1, HL.list_n do
			local name = HL.list[i]
			local kind = HL.list_kind[i]
			local fits = want == "any" and kind ~= "snd"
			if want == kind then
				fits = true
			end
			if fits and PU.n < 8 and name ~= typed then
				local head = starts_with(name, typed)
				local take = false
				if pass == 1 then
					take = head
				elseif not head then
					take = contains(name, typed)
				end
				if take then
					PU.n = PU.n + 1
					PU.items[PU.n] = name
					PU.kinds[PU.n] = kind
				end
			end
		end
	end
end

-- Where the popup goes: names just above their string (below when there's no
-- room); the wheel under it, or above when there's no room.
function hint_place()
	if PU.kind == nil then
		return
	end
	if PU.kind == "asset" then
		local longest = 4
		for i = 1, PU.n do
			if #PU.items[i] > longest then
				longest = #PU.items[i]
			end
		end
		PU.w = (longest + 6) * CW
		if PU.w > P.pw - 4 then
			PU.w = P.pw - 4
		end
		PU.h = PU.n * CH + 4
	else
		PU.w = PU.size + 24
		PU.h = PU.size + 8
	end
	local line = B.lines[PU.line]
	local d = disp_col(line, PU.s) - E.left
	PU.x = (text_x() + GUT + d) * CW
	if PU.x + PU.w > P.w then
		PU.x = P.w - PU.w
	end
	if PU.x < 0 then
		PU.x = 0
	end
	local row = PU.line - E.top + 1
	if PU.kind == "asset" then
		PU.y = row * CH - PU.h - 1
		if PU.y < CH then
			PU.y = (row + 1) * CH + 1
		end
		return
	end
	PU.y = (row + 1) * CH + 1
	if PU.y + PU.h > (E.rows - 1) * CH then
		PU.y = row * CH - PU.h - 1
	end
end

function hint_draw()
	if PU.kind == nil then
		return
	end
	if PU.w > P.pw - 4 then
		PU.w = P.pw - 4
	end
	-- a shadow on the letters, every other row so they show through
	for y = PU.y + 5, PU.y + PU.h + 3, 2 do
		CF:rect(PU.x + 5, y, PU.w, 1, "000")
	end
	CP:clr()
	local bx = (P.pw - PU.w) // 2
	local by = (P.ph - PU.h) // 2
	-- the rim takes the colour of what the popup is about
	local rim = C.edge
	if PU.kind == "asset" then
		rim = C[PU.kinds[PU.sel]]
	else
		rim = PU.color
	end
	CP:rrect(bx - 2, by - 2, PU.w + 4, PU.h + 4, 4, rim)
	CP:rrect(bx - 1, by - 1, PU.w + 2, PU.h + 2, 3, C.box)
	if PU.kind == "asset" then
		for i = 1, PU.n do
			local y = by + 2 + (i - 1) * CH
			local kind = PU.kinds[i]
			if i == PU.sel then
				CP:rrect(bx + 1, y, PU.w - 2, CH, 2, C.pop_on)
				CP:text(">", bx + 3, y + 1, C[kind], true)
			end
			CP:text(kind, bx + 3 + CW, y + 1, C.hint, true)
			CP:text(PU.items[i], bx + 5 * CW, y + 1, C[kind], true)
		end
		tex("ec_pop", CP)
		return
	end
	wheel_make()
	local wx = bx + 4
	local wy = by + 4
	CP:blit(PU.wheel, wx, wy)
	local r, g, b = hex_rgb(PU.color)
	local h, s, v = rgb_hsv(r, g, b)
	-- the brightness bar, in the colour's own hue
	local barx = wx + PU.size + 4
	for i = 0, 7 do
		local lv = 1 - i / 7
		local cr, cg, cb = hsv_rgb(h, s, lv)
		local c = rgb_hex(cr, cg, cb, 3)
		CP:rect(barx, wy + i * 8, 8, 8, c)
	end
	local my = wy + flr((1 - v) * (PU.size - 1))
	CP:rect(barx - 1, my - 1, 10, 3, "FFF")
	-- where this colour sits on the disc
	local half = PU.size / 2
	local ang = h * tau
	local mx = wx + flr(half + cos(ang) * s * (half - 1))
	local mz = wy + flr(half + sin(ang) * s * (half - 1))
	CP:rect(mx - 2, mz - 2, 5, 5, "000")
	CP:rect(mx - 1, mz - 1, 3, 3, "FFF")
	tex("ec_pop", CP)
end

-- The disc, drawn once: hue around, saturation out from the centre.
function wheel_make()
	if PU.wheel ~= nil then
		return
	end
	local size = PU.size
	local im = img(size, size)
	im:clr()
	local half = size / 2
	for y = 0, size - 1 do
		for x = 0, size - 1 do
			local dx = x + 0.5 - half
			local dy = y + 0.5 - half
			local d = sqrt(dx * dx + dy * dy) / half
			if d <= 1 then
				local a = atan2(dy, dx) / tau
				if a < 0 then
					a = a + 1
				end
				local r, g, b = hsv_rgb(a, d, 1)
				local c = rgb_hex(r, g, b, 3)
				im:pixel(x, y, c)
			end
		end
	end
	PU.wheel = im
end

-- Shift+Enter in a string that names a texture or a model: hand over to the
-- image editor or the model editor, opened on it (app.tool). True when the
-- cursor was in a string, so the key doesn't also break the line.
function asset_open()
	if E.focus ~= "text" or E.file == nil then
		return false
	end
	local line = B.lines[E.cy]
	local s, e = string_at(line, E.cx)
	if s == nil then
		return false
	end
	local name = line:sub(s + 1, e - 1)
	local ctx = context(line, s)
	local is_tex = HL.tex[name] == true
	local is_mod = HL.mod[name] == true
	local tool = nil
	-- a model loaded from a file brings a texture of the same name: the
	-- command says which one is meant
	local want = nil
	if ctx ~= nil then
		want = HL.asset[ctx] or HL.lookup[ctx] or HL.define[ctx]
	end
	if is_tex and (want == "tex" or not is_mod) then
		tool = "paint"
	elseif is_mod then
		tool = "model"
	end
	if tool == nil then
		say(name .. " is not a texture or model of the app")
		return true
	end
	if app.tool == nil then
		say("this chor can't open other tools (app.tool)")
		return true
	end
	-- the tools are apps of their own: one may not be in this chor
	if app.tool(tool, name) == nil then
		local what = "image editor"
		if tool == "model" then
			what = "model editor"
		end
		say("no " .. what .. " here to open " .. name)
	end
	return true
end

-- Keys the popup takes before the editor sees them.
function hint_key(k, ctrl, shift)
	if PU.kind ~= "asset" or PU.pin then
		return false
	end
	if k == "enter" and not ctrl and not shift then
		hint_accept()
		return true
	end
	if k == "escape" then
		hint_close()
		return true
	end
	if k == "down" and not ctrl then
		k = "n"
		ctrl = true
	elseif k == "up" and not ctrl then
		k = "p"
		ctrl = true
	end
	if ctrl and k == "n" then
		PU.sel = PU.sel + 1
		if PU.sel > PU.n then
			PU.sel = 1
		end
		return true
	end
	if ctrl and k == "p" then
		PU.sel = PU.sel - 1
		if PU.sel < 1 then
			PU.sel = PU.n
		end
		return true
	end
	return false
end

function hint_accept()
	local name = PU.items[PU.sel]
	if name == nil then
		return
	end
	undo_mark("hint")
	local line = B.lines[PU.line]
	local a = line:sub(1, PU.s)
	local b = line:sub(PU.e)
	if PU.e > #line then
		-- the string wasn't closed yet: close it with the quote it opened with
		b = line:sub(PU.s, PU.s)
	end
	a = a .. name
	B.lines[PU.line] = a .. b
	E.cy = PU.line
	E.cx = #a + 2
	E.want = E.cx
	PU.sel = 1
	PU.open = false
	PU.kind = nil
	touch()
	cursor_clamp()
end

function in_popup(px, py)
	return PU.kind ~= nil and px >= PU.x and px < PU.x + PU.w and py >= PU.y and py < PU.y + PU.h
end

-- The pointer moved to canvas pixel (px, py), or off the pane (nil): show the
-- wheel for a colour string under it, and keep it while the pointer is on it.
function hint_hover(px, py)
	if px == nil then
		if PU.pin then
			PU.pin = false
			E.redraw = true
		end
		return
	end
	if PU.pin and in_popup(px, py) then
		return
	end
	-- over the list of names: the one under the pointer becomes the choice
	if PU.kind == "asset" and in_popup(px, py) then
		local i = (py - PU.y - 2) // CH + 1
		if i >= 1 and i <= PU.n and i ~= PU.sel then
			PU.sel = i
			E.redraw = true
		end
		return
	end
	local col = px // CW - text_x() - GUT + E.left
	local row = py // CH
	local li = E.top + row - 1
	local found = false
	if row >= 1 and row <= E.body and li <= B.n and col >= 0 and E.file ~= nil then
		local ext = HL.ext[li]
		if ext ~= nil then
			local line = B.lines[li]
			local cx = col_from_disp(line, col)
			for j = 1, HL.ecnt[li], 4 do
				if ext[j + 2] == "hex" and cx >= ext[j] and cx < ext[j] + ext[j + 1] then
					found = true
					if not PU.pin or PU.line ~= li or PU.s ~= ext[j] then
						PU.pin = true
						PU.kind = "wheel"
						PU.line = li
						PU.s = ext[j]
						PU.e = ext[j] + ext[j + 1] - 1
						PU.color = ext[j + 3]
						E.redraw = true
					end
				end
			end
		end
	end
	if not found and PU.pin then
		PU.pin = false
		E.redraw = true
	end
end

-- A click on the popup. True when it took the click.
function hint_click(px, py)
	if not in_popup(px, py) then
		return false
	end
	if PU.kind == "asset" then
		local i = (py - PU.y - 2) // CH + 1
		if i >= 1 and i <= PU.n then
			PU.sel = i
			hint_accept()
		end
		return true
	end
	local r, g, b = hex_rgb(PU.color)
	local h, s, v = rgb_hsv(r, g, b)
	local wx = PU.x + 4
	local wy = PU.y + 4
	local half = PU.size / 2
	local dx = px + 0.5 - wx - half
	local dy = py + 0.5 - wy - half
	local d = sqrt(dx * dx + dy * dy) / half
	if d <= 1 then
		h = atan2(dy, dx) / tau
		if h < 0 then
			h = h + 1
		end
		s = d
		if v < 0.05 then
			v = 1
		end
	elseif px >= wx + PU.size + 2 then
		v = 1 - (py - wy) / (PU.size - 1)
		if v < 0 then
			v = 0
		end
		if v > 1 then
			v = 1
		end
	else
		return true
	end
	local nr, ng, nb = hsv_rgb(h, s, v)
	color_write(nr, ng, nb)
	return true
end

-- Rewrite the popup's string as a new colour, keeping its form: the "#", the
-- number of digits, and any alpha digits it carried.
function color_write(r, g, b)
	local line = B.lines[PU.line]
	local body = line:sub(PU.s + 1, PU.e - 1)
	local prefix = ""
	if body:sub(1, 1) == "#" then
		prefix = "#"
		body = body:sub(2)
	end
	local n = #body
	local out = ""
	if n == 3 or n == 4 then
		out = rgb_hex(r, g, b, 3)
		if n == 4 then
			out = out .. body:sub(4, 4)
		end
	else
		out = rgb_hex(r, g, b, 6)
		if n == 8 then
			out = out .. body:sub(7, 8)
		end
	end
	undo_mark("color")
	local a = line:sub(1, PU.s)
	local z = line:sub(PU.e)
	a = a .. prefix
	a = a .. out
	B.lines[PU.line] = a .. z
	PU.color = out
	touch()
end

-- Colour maths. r, g, b, s, v are 0..1; h is 0..1 around the wheel.
function hex_rgb(c)
	local step = 1
	if #c >= 6 then
		step = 2
	end
	local out = { 0, 0, 0 }
	for i = 0, 2 do
		local d = c:sub(i * step + 1, i * step + 1)
		local hi = C.hex[d]
		if hi == nil then
			hi = 0
		end
		if step == 2 then
			local e = c:sub(i * 2 + 2, i * 2 + 2)
			local lo = C.hex[e]
			if lo == nil then
				lo = 0
			end
			out[i + 1] = (hi * 16 + lo) / 255
		else
			out[i + 1] = hi / 15
		end
	end
	return out[1], out[2], out[3]
end

function rgb_hex(r, g, b, digits)
	local list = { r, g, b }
	local out = ""
	for i = 1, 3 do
		local v = list[i]
		if digits == 3 then
			local n = flr(v * 15 + 0.5)
			out = out .. C.hex[n]
		else
			local n = flr(v * 255 + 0.5)
			out = out .. C.hex[n // 16]
			out = out .. C.hex[n % 16]
		end
	end
	return out
end

function rgb_hsv(r, g, b)
	local max = r
	if g > max then
		max = g
	end
	if b > max then
		max = b
	end
	local min = r
	if g < min then
		min = g
	end
	if b < min then
		min = b
	end
	local d = max - min
	local h = 0
	if d > 0 then
		if max == r then
			h = ((g - b) / d) % 6
		elseif max == g then
			h = (b - r) / d + 2
		else
			h = (r - g) / d + 4
		end
		h = h / 6
	end
	local s = 0
	if max > 0 then
		s = d / max
	end
	return h, s, max
end

function hsv_rgb(h, s, v)
	local i = flr(h * 6) % 6
	local f = h * 6 - flr(h * 6)
	local p = v * (1 - s)
	local q = v * (1 - f * s)
	local t = v * (1 - (1 - f) * s)
	if i == 0 then
		return v, t, p
	elseif i == 1 then
		return q, v, p
	elseif i == 2 then
		return p, v, t
	elseif i == 3 then
		return p, q, v
	elseif i == 4 then
		return t, p, v
	end
	return v, p, q
end
