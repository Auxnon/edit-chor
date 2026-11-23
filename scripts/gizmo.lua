-- Move mode (F4): the pane swings away, and the app's entities can be dragged.
--
-- Click an entity to select it; three arrows appear on it, one per axis. Drag
-- an arrow to slide the entity along that axis (shift snaps to quarters), or
-- nudge with the arrow keys and pageup/pagedown. Enter opens the line that
-- made it; F4 or escape goes back to the text.
--
-- A move is written back into the source when the editor can tell the
-- entity's position is a constant: exactly one `make("asset", x, y, z)` in the
-- app's scripts has that asset and plain numbers equal to where the entity
-- stood when it was selected. Then nothing has moved it since it was made, and
-- those three numbers are the ones to change. Anything else (a position worked
-- out by code, an entity code has moved since, two identical calls) is still
-- moved live, but its source is left alone and the status line says so.

function gizmo_init()
	G.sel = nil
	G.src = nil
	G.drag = 0
	G.made = false
	G.note = ""
	G.h = {}
	G.axis = { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } }
	G.tex = { "ec_ax", "ec_ay", "ec_az" }
	G.col = { "F44", "4E4", "48F" }
	G.tick = 0
end

-- An arrow along +x: two crossed strips with a wider head, both faces of
-- each, so it shows from any side. `turn` says which axis it should run along.
function arrow_mesh(turn, texture)
	-- in sixteenths (mesh corners snap to 1/16 unit): 16 long, shrunk by the
	-- entity's scale
	local w = 0.5
	local hw = 1.5
	local pts = {
		{ 0, -w, 0 }, { 13, -w, 0 }, { 13, w, 0 }, { 0, w, 0 },
		{ 0, 0, -w }, { 13, 0, -w }, { 13, 0, w }, { 0, 0, w },
		{ 13, -hw, 0 }, { 16, -0.125, 0 }, { 16, 0.125, 0 }, { 13, hw, 0 },
		{ 13, 0, -hw }, { 16, 0, -0.125 }, { 16, 0, 0.125 }, { 13, 0, hw },
	}
	local q = {}
	local n = 0
	for pass = 1, 2 do
		for quad = 0, 3 do
			for k = 1, 4 do
				local idx = quad * 4 + k
				if pass == 2 then
					idx = quad * 4 + 5 - k
				end
				local p = pts[idx]
				local out = nil
				if turn == 1 then
					out = { p[1], p[2], p[3] }
				elseif turn == 2 then
					out = { p[2], p[1], p[3] }
				else
					out = { p[3], p[2], p[1] }
				end
				n = n + 1
				q[n] = out
			end
		end
	end
	local mesh = { t = texture, q = q }
	return mesh
end

function gizmo_make()
	if G.made then
		return
	end
	G.made = true
	for i = 1, 3 do
		local im = nimg(2, 2)
		im:fill(G.col[i])
		tex(G.tex[i], im)
		local mesh = arrow_mesh(i, G.tex[i])
		local name = "ec_arrow" .. tostring(i)
		mod(name, mesh)
		local e = make(name, 0, 0, -1000)
		e.unlit = true
		G.h[i] = e
	end
end

-- After the app reloads (pane_restore): the arrows' models are gone too.
function gizmo_remake()
	if not G.made then
		return
	end
	for i = 1, 3 do
		local im = nimg(2, 2)
		im:fill(G.col[i])
		tex(G.tex[i], im)
		local mesh = arrow_mesh(i, G.tex[i])
		local name = "ec_arrow" .. tostring(i)
		name = name .. "_"
		name = name .. tostring(P.gen)
		mod(name, mesh)
		local e = G.h[i]
		e.asset = name
	end
end

function gizmo_toggle()
	if E.focus == "gizmo" then
		gizmo_leave()
		return
	end
	if app.ents == nil then
		say("this engine has no app.ents: move mode needs a newer chor")
		return
	end
	gizmo_make()
	G.back = E.focus
	E.focus = "gizmo"
	P.goal = 0
	G.sel = nil
	G.src = nil
	G.drag = 0
	gizmo_note("MOVE: CLICK AN ENTITY, DRAG AN ARROW. F4 RETURNS")
end

function gizmo_leave()
	E.focus = G.back
	if E.focus == "gizmo" or E.focus == nil then
		E.focus = "text"
	end
	P.goal = 1
	G.sel = nil
	gizmo_hide()
	gui:clr()
	E.redraw = true
end

function gizmo_hide()
	for i = 1, 3 do
		local e = G.h[i]
		if e ~= nil then
			e.z = -1000
		end
	end
end

-- The pane is away in this mode, so the status goes on the gui layer.
function gizmo_note(s)
	G.note = s
	gui:clr()
	gui:rect(0, 0, gui.w, 12, "000A")
	gui:text(s, 4, 2, "FFF")
end

function ent_by_id(id)
	local list = app.ents()
	for i = 1, #list do
		local e = list[i]
		if e.id == id then
			return e
		end
	end
	return nil
end

function gizmo_select(id)
	local e = ent_by_id(id)
	if e == nil then
		return
	end
	G.sel = e
	G.src = source_find(e.asset, e.x, e.y, e.z, e)
	gizmo_place()
	gizmo_describe()
end

function gizmo_describe()
	local e = G.sel
	local s = "ENT " .. tostring(e.id)
	s = s .. " '"
	s = s .. e.asset:upper()
	s = s .. "' "
	local where = fmt_num(e.x) .. ","
	where = where .. fmt_num(e.y)
	where = where .. ","
	where = where .. fmt_num(e.z)
	s = s .. where
	if G.src ~= nil then
		s = s .. "  CONSTANT AT "
		local at = G.src.file:upper() .. ":"
		at = at .. tostring(G.src.line)
		s = s .. at
	else
		s = s .. "  PLACED BY CODE: MOVES AREN'T WRITTEN BACK"
	end
	gizmo_note(s)
end

-- Arrows on the selection, sized by distance so they stay the same on screen.
function gizmo_place()
	local e = G.sel
	if e == nil then
		gizmo_hide()
		return
	end
	local dx = e.x - P.v.x
	local dy = e.y - P.v.y
	local dz = e.z - P.v.z
	local dist = sqrt(dx * dx + dy * dy + dz * dz)
	G.size = dist * 0.18
	for i = 1, 3 do
		local h = G.h[i]
		h.x = e.x
		h.y = e.y
		h.z = e.z
		h.scale = G.size / 16
	end
end

function gizmo_tick()
	if E.focus ~= "gizmo" or G.sel == nil or G.drag ~= 0 then
		return
	end
	-- follow an entity the app itself is moving
	G.tick = G.tick + 1
	if G.tick % 6 == 0 then
		local e = ent_by_id(G.sel.id)
		if e == nil then
			G.sel = nil
			gizmo_hide()
			gizmo_note("THAT ENTITY IS GONE")
		elseif e.x ~= G.sel.x or e.y ~= G.sel.y or e.z ~= G.sel.z then
			G.sel = e
			G.src = nil
			gizmo_place()
			gizmo_describe()
		end
	end
end

-- How far along an axis through `o` the pointer's ray passes closest.
function axis_param(o, a, m)
	local wx = o[1] - P.v.x
	local wy = o[2] - P.v.y
	local wz = o[3] - P.v.z
	local b = a[1] * m.vx + a[2] * m.vy + a[3] * m.vz
	local d = a[1] * wx + a[2] * wy + a[3] * wz
	local e = m.vx * wx + m.vy * wy + m.vz * wz
	local den = 1 - b * b
	if den < 0.0001 then
		return nil
	end
	return (b * e - d) / den
end

function gizmo_mouse(m, click, drag)
	if click then
		local h = app.pick(true, m.x, m.y)
		local axis = 0
		if h ~= nil and G.sel ~= nil then
			for i = 1, 3 do
				if h.tex == G.tex[i] then
					axis = i
				end
			end
		end
		if axis > 0 then
			G.drag = axis
			G.from = { G.sel.x, G.sel.y, G.sel.z }
			G.s0 = axis_param(G.from, G.axis[axis], m)
			return
		end
		local hit = app.pick(false, m.x, m.y)
		if hit ~= nil and hit.kind == "ent" then
			gizmo_select(hit.id)
		else
			G.sel = nil
			gizmo_hide()
			gizmo_note("MOVE: CLICK AN ENTITY, DRAG AN ARROW. F4 RETURNS")
		end
		return
	end
	if G.drag == 0 then
		return
	end
	if drag then
		local a = G.axis[G.drag]
		local s = axis_param(G.from, a, m)
		if s ~= nil and G.s0 ~= nil then
			local by = s - G.s0
			if key("shift") then
				by = flr(by * 4 + 0.5) / 4
			end
			gizmo_put(G.from[1] + a[1] * by, G.from[2] + a[2] * by, G.from[3] + a[3] * by)
		end
		return
	end
	-- released
	G.drag = 0
	gizmo_commit()
end

function gizmo_put(x, y, z)
	local at = { x = x, y = y, z = z }
	app.put(G.sel.id, at)
	G.sel.x = x
	G.sel.y = y
	G.sel.z = z
	gizmo_place()
end

-- A move finished: write it into the source if the position is a constant.
function gizmo_commit()
	local e = G.sel
	if e == nil then
		return
	end
	if G.src ~= nil then
		local ok = source_write(G.src, e.x, e.y, e.z)
		if ok then
			G.src = source_find(e.asset, e.x, e.y, e.z, e)
		else
			G.src = nil
		end
	end
	gizmo_describe()
end

function gizmo_key(k, ctrl, shift)
	if k == "escape" then
		gizmo_leave()
		return
	end
	if G.sel == nil then
		return
	end
	local step = 0.25
	if shift then
		step = 1
	end
	local e = G.sel
	if k == "left" then
		gizmo_put(e.x - step, e.y, e.z)
	elseif k == "right" then
		gizmo_put(e.x + step, e.y, e.z)
	elseif k == "up" then
		gizmo_put(e.x, e.y + step, e.z)
	elseif k == "down" then
		gizmo_put(e.x, e.y - step, e.z)
	elseif k == "pageup" then
		gizmo_put(e.x, e.y, e.z + step)
	elseif k == "pagedown" then
		gizmo_put(e.x, e.y, e.z - step)
	elseif k == "enter" then
		if G.src ~= nil then
			local src = G.src
			gizmo_leave()
			if E.file ~= src.file then
				file_open(src.file)
			end
			if E.file == src.file then
				E.focus = "text"
				E.side = false
				E.cy = src.line
				E.cx = src.c1
				cursor_clamp()
			end
		end
		return
	else
		return
	end
	gizmo_commit()
end
