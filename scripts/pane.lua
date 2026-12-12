-- The editor's place in the world: two planes floating in front of the camera
-- and the dimming behind them.
--
-- The back plane is opaque (the page, and a shadow of the text); the front one
-- sits a little nearer the camera and is clear except for the letters, so the
-- text has depth as the pane turns. Both hang off one parent, the scrim: a
-- screen-filling sheet behind them that faces the camera exactly, whose
-- dithered black is what dims the app. The planes swing in from the left about
-- the screen's vertical axis, a little too far, and settle turned P.tilt, right
-- edge away, where they keep breathing by a hair.
--
-- A third plane, the bubble, carries the popup (hint.lua). It floats nearer
-- the camera than the letters and never sits square to the page: it springs
-- out when the popup shows and keeps rocking on two axes, so the perspective
-- bends it a little differently every moment. pop_hit follows it exactly.
--
-- The scene is drawn through this overlay's own camera (app.drive), a copy of
-- the app's at the moment of opening, so the pane stays put whatever the app's
-- camera does meanwhile.
--
-- On a big desktop window the pane takes the left half (pane_size) and the
-- camera turns left by P.yaw_off as it swings in, so the app slides over to
-- the right half instead of hiding behind the page. The scrim rides the turned
-- camera (cam_turn), so the pane stays put on screen while the world moves.

-- A phone or tablet: the pane takes nearly all of the screen the system and
-- the gear leave, with as many columns as stay readable in a hand. Sets COLS,
-- P.hw, P.up and P.tilt, and returns the rows.
function pane_fit(s, kx, ky)
	local scale = s.scale
	if scale == nil or scale <= 0 then
		scale = 1
	end
	local edge = 0.012
	local left = s.inset.left / s.w
	local right = s.inset.right / s.w
	local side = left
	if right > side then
		side = right
	end
	local top = s.inset.top / s.h + edge
	-- the gear and its strip sit at the bottom, a finger tall
	local bottom = (s.inset.bottom + GEAR_DP * scale) / s.h + edge
	local fw = 0.5 - side - edge
	local fh = (1 - top - bottom) / 2
	P.tilt = 0.07
	-- the near edge of the turned pane comes out bigger, both ways: leave
	-- room for it
	local near = 1 - fw / kx * sin(P.tilt)
	fh = fh * near
	fw = fw * near
	local cols = flr(fw * 2 * s.w / scale / LETTER_DP)
	if cols > WIDE_COLS then
		cols = WIDE_COLS
	end
	if cols < 32 then
		cols = 32
	end
	-- rows that keep the canvas's pixels square on the screen
	local fit = fh * s.h * cols * CW / (fw * s.w * CH)
	local rows = flr(fit)
	if rows < 12 then
		-- a wide, short screen: narrower, so twelve rows still fit
		fw = fw * fit / 12
		rows = 12
	end
	if rows > 90 then
		rows = 90
	end
	COLS = cols
	P.hw = fw / kx
	P.up = (bottom - top) / 2 / ky
	return rows
end

-- A desktop: size the letters for reading, not to fill the window. A cell is
-- READ_DP logical pixels across, so the pane gets as many columns as fit at
-- that size, and a bigger window shows more of the file rather than bigger
-- text. A big landscape window (SPLIT_DP and wider) gives the pane only its
-- left half and turns the app to the right. Sets COLS, P.hw, P.hh_px,
-- P.cx, P.yaw_off and P.split, and returns the rows.
function pane_size(s, kx, ky)
	local scale = s.scale
	if scale == nil or scale <= 0 then
		scale = 1
	end
	local margin = 0.03
	P.split = s.w / scale >= SPLIT_DP and s.w >= s.h * 1.25
	local fw -- the pane's width, as a fraction of the window's
	if P.split then
		fw = 0.5 - margin * 1.5
		P.cx = margin + fw / 2
	else
		fw = 0.9
		P.cx = 0.5
	end
	-- the near edge of the turned pane comes out bigger: leave room for it
	local near = 1 - fw / 2 / kx * sin(P.tilt)
	fw = fw * near
	local cols = flr(fw * s.w / (READ_DP * scale))
	if cols > MAX_COLS then
		cols = MAX_COLS
	end
	if cols < MIN_COLS then
		cols = MIN_COLS
	end
	COLS = cols
	-- physical pixels a canvas pixel covers, the same both ways
	local k = fw * s.w / (cols * CW)
	local rows = flr(0.9 * near * s.h / (k * CH))
	if rows < 20 then
		rows = 20
	end
	if rows > 90 then
		rows = 90
	end
	P.hw = fw / 2 / kx
	P.hh_px = rows * CH * k
	-- the app's middle goes to the middle of what the pane leaves
	local shift = 0
	if P.split then
		shift = (P.cx + fw / 2 + 1) / 2 - 0.5
	end
	P.yaw_off = atan2(shift, kx)
	return rows
end

-- The camera's frame for a view turned to `yaw`: f forward, r right, u up.
function cam_frame(yaw, pitch)
	local cp = cos(pitch)
	local sp = sin(pitch)
	local cy = cos(yaw)
	local sy = sin(yaw)
	P.f = { cy * cp, sy * cp, sp }
	P.r = { sy, -cy, 0 }
	P.u = { -cy * sp, -sy * sp, cp }
end

-- Turn the editor's camera to `yaw` and carry the scrim (and with it every
-- plane) along, so the pane holds still on screen while the app turns.
function cam_turn(yaw)
	if P.yaw == yaw then
		return
	end
	P.yaw = yaw
	local v = P.v
	cam_frame(yaw, v.pitch)
	P.cam.rot = { yaw, v.pitch }
	cam(P.cam)
	local d = P.dist + P.gap
	local sc = P.scrim
	sc.x = v.x + P.f[1] * d
	sc.y = v.y + P.f[2] * d
	sc.z = v.z + P.f[3] * d
	sc.rz = yaw - tau / 4
end

function pane_open()
	-- a refit keeps the view it opened on: the camera is the editor's now
	local v = P.keep_v
	if v == nil then
		v = app.view()
	end
	if v == nil then
		return false
	end
	P.v = v
	app.drive(true)
	-- measure in the frame the scene was last drawn with: the app's on the
	-- first open, the editor's (turned P.yaw) on a refit
	local yaw = v.yaw
	if P.keep_v ~= nil and P.yaw ~= nil then
		yaw = P.yaw
	end
	local pos = { v.x, v.y, v.z }
	local rot = { yaw, v.pitch }
	P.cam = { pos = pos, rot = rot }
	cam(P.cam)
	cam_frame(yaw, v.pitch)

	-- How big is a world unit on screen, at the pane's distance? Ask the
	-- engine rather than assume a field of view.
	P.dist = 1.0
	local cx = v.x + P.f[1] * P.dist
	local cyy = v.y + P.f[2] * P.dist
	local cz = v.z + P.f[3] * P.dist
	local kx = 0.6
	local ky = 1.0
	local pr = app.project(cx + P.r[1] * 0.1, cyy + P.r[2] * 0.1, cz + P.r[3] * 0.1)
	if pr ~= nil and pr.x > 0.5 then
		kx = (pr.x - 0.5) / 0.1
	end
	local pu = app.project(cx + P.u[1] * 0.1, cyy + P.u[2] * 0.1, cz + P.u[3] * 0.1)
	if pu ~= nil and pu.y < 0.5 then
		ky = (0.5 - pu.y) / 0.1
	end

	-- the canvases take the window's shape, so the pane can fill it evenly
	local aspect = gui.h / gui.w
	local s = attr()
	if s ~= nil and s.w > 0 then
		-- the window itself: the gui may not have taken its shape yet
		aspect = s.h / s.w
	end
	P.touch = s ~= nil and s.touch == true
	P.win_w = 0
	P.win_h = 0
	if s ~= nil then
		P.win_w = s.w
		P.win_h = s.h
	end
	P.refit_at = 0
	P.tilt = 0.15
	P.up = 0 -- how far above the middle of the view the pane sits
	P.cx = 0.5 -- where the middle of the pane sits on screen, across
	P.yaw_off = 0 -- how far the camera turns, to slide the app aside
	P.split = false
	P.hh_px = nil
	local rows
	if P.touch then
		rows = pane_fit(s, kx, ky)
	elseif s ~= nil and s.w > 0 then
		rows = pane_size(s, kx, ky)
	else
		COLS = MIN_COLS
		rows = 30
		P.hw = 0.45 / kx
	end
	-- the pane's rest, across, in the scrim's frame
	P.rest = (P.cx - 0.5) / kx
	-- The scene renders well under the window's size (an app's look is low
	-- res on purpose), and the pane is in the scene: at 720 across its letters
	-- come out as mush. While the editor is up it renders at the window's own
	-- width; the engine gives the app's back when it sleeps or closes.
	if s ~= nil and s.w > 0 then
		local res = s.w
		if res > MAX_RES then
			res = MAX_RES
		end
		attr({ resolution = res })
	end
	E.rows = rows
	E.body = rows - 2
	P.w = COLS * CW
	P.h = rows * CH
	-- a texture keeps the size it was first given, so a refit to another
	-- shape draws under new names
	P.fit = (P.fit or 0) + 1
	if P.fit > 1 then
		local n = tostring(P.fit)
		CANVAS = "ec_canvas" .. n
		FRONT = "ec_front" .. n
	end
	CV = img(P.w, P.h) -- the back plane: the page
	CF = img(P.w, P.h) -- the front plane: letters on nothing
	CV:rect(0, 0, P.w, P.h, C.bg)
	CF:clr()
	tex(CANVAS, CV)
	tex(FRONT, CF)

	P.hh = P.hw * kx / ky * (P.h / P.w) / aspect
	if P.hh_px ~= nil then
		P.hh = P.hh_px / s.h / 2 / ky
	end
	if not P.touch and P.hh > 0.47 / ky then
		P.hh = 0.47 / ky
	end

	if P.dimg == nil then
		dither_init()
	end

	-- Mesh corners snap to 1/16 unit, far too coarse at this size: build the
	-- planes 32 times bigger and shrink the entities, and keep the size they
	-- really came out at, since the pointer maths needs the true one.
	local big = 32
	local hw = flr(P.hw * big * 16 + 0.5) / 16
	local hh = flr(P.hh * big * 16 + 0.5) / 16
	P.hw = hw / big
	P.hh = hh / big
	local quad = { { -hw, 0, -hh }, { hw, 0, -hh }, { hw, 0, hh }, { -hw, 0, hh } }
	local uv = { { 0, 1 }, { 1, 1 }, { 1, 0 }, { 0, 0 } }
	P.mesh_back = { t = CANVAS, q = quad, u = uv }
	mod("ec_pane", P.mesh_back)
	P.mesh_front = { t = FRONT, q = quad, u = uv }
	mod("ec_glass", P.mesh_front)

	-- the scrim, behind the planes, big enough to cover the screen
	P.gap = 0.3
	local far = (P.dist + P.gap) / P.dist * 1.2
	local sw = 0.5 / kx * far
	local sh = 0.5 / ky * far
	local squad = { { -sw, 0, -sh }, { sw, 0, -sh }, { sw, 0, sh }, { -sw, 0, sh } }
	-- the dither is square: show as much of it as the longer side takes, so
	-- a tall window doesn't read past the texture's edge
	local umax = 1
	local vmax = sh / sw
	if vmax > 1 then
		umax = sw / sh
		vmax = 1
	end
	local suv = { { 0, vmax }, { umax, vmax }, { umax, 0 }, { 0, 0 } }
	tex("ec_dim", P.dimg[0])
	P.mesh_scrim = { t = "ec_dim", q = squad, u = suv }
	mod("ec_scrim", P.mesh_scrim)

	local d = P.dist + P.gap
	P.scrim = make("ec_scrim", v.x + P.f[1] * d, v.y + P.f[2] * d, v.z + P.f[3] * d)
	P.scrim.unlit = true
	P.scrim.zyx = true
	P.scrim.rz = yaw - tau / 4
	P.scrim.rx = v.pitch
	P.yaw = yaw

	P.back = make("ec_pane", 0, -P.gap, P.up)
	P.back.unlit = true
	P.back.scale = 1 / big
	lot(P.scrim, P.back)
	P.lift = 0.006 -- how far the letters float off the page
	P.front = make("ec_glass", 0, -P.gap - P.lift, P.up)
	P.front.unlit = true
	P.front.scale = 1 / big
	lot(P.scrim, P.front)

	-- the bubble: the popup's own canvas and plane. Its pixels are the size of
	-- the pane's, so a popup is drawn the same and only lifted.
	P.pw = 256
	P.ph = 96
	CP = img(P.pw, P.ph)
	CP:clr()
	tex("ec_pop", CP)
	local bw = flr(P.hw * P.pw / P.w * big * 16 + 0.5) / 16
	local bh = flr(P.hh * P.ph / P.h * big * 16 + 0.5) / 16
	P.bw = bw / big
	P.bh = bh / big
	local bquad = { { -bw, 0, -bh }, { bw, 0, -bh }, { bw, 0, bh }, { -bw, 0, bh } }
	P.mesh_pop = { t = "ec_pop", q = bquad, u = uv }
	mod("ec_bubble", P.mesh_pop)
	P.pop = make("ec_bubble", 0, -P.gap - P.lift, 0)
	P.pop.unlit = true
	P.pop.scale = 0.0001
	lot(P.scrim, P.pop)
	P.big = big
	P.pop_lift = 0.035 -- how far the bubble floats off the letters
	P.pop_s = 0 -- how far out it has sprung: 0 hidden, 1 full size
	P.pop_v = 0
	P.pop_cx = 0 -- the pane pixel under the bubble's centre
	P.pop_cy = 0
	P.pop_c = { 0, 0, 0 }
	P.pop_a = 0
	P.pop_b = 0

	P.gen = 0
	P.names_at = 0
	P.nudge = 0 -- the kick moving through the lines gives the tilt
	P.nudge_v = 0
	P.nudge_cy = E.cy
	-- a split pane dims the app less: it is half the point
	P.dim_to = P.dim_max
	if P.split then
		P.dim_to = 4
	end
	P.t = 0
	P.goal = 1
	P.level = -1
	P.closing = false
	pane_place()
	return true
end

-- The dimming: a black sheet with holes. Entities don't blend, but they do skip
-- clear texels, so an ordered dither gives the steps between clear and dark,
-- and stepping through them is the fade.
function dither_init()
	P.dim_max = 12
	P.dimg = {}
	local bayer = { 0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5 }
	for level = 0, P.dim_max do
		local t = img(4, 4)
		t:clr()
		for i = 0, 15 do
			if bayer[i + 1] < level then
				local x = i % 4
				local y = i // 4
				t:pixel(x, y, "012")
			end
		end
		local size = 4
		while size < 256 do
			local n = img(size * 2, size * 2)
			n:clr()
			n:blit(t, 0, 0)
			n:blit(t, size, 0)
			n:blit(t, 0, size)
			n:blit(t, size, size)
			t = n
			size = size * 2
		end
		P.dimg[level] = t
	end
end

-- Put the planes where P.t (0 swung away, 1 open) says.
function pane_place()
	local e = 1 - P.t
	local flat = 1 - e * e * e -- ease out
	-- the swing goes past its rest and comes back
	local back = 1 - e * e * e + 1.1 * e * e * (1 - e)
	-- and once open the pane breathes: a hair of turn, slowly
	local breath = sin(E.frame * 0.017) * 0.011 * flat
	P.ang = -1.4 + (P.tilt + 1.4) * back + breath + P.nudge * flat
	P.x = -P.hw * 1.8 * (1 - flat) + P.rest * flat
	-- the app slides aside as the pane comes in, and back as it goes
	cam_turn(P.v.yaw + P.yaw_off * flat)
	P.back.rz = P.ang
	P.back.x = P.x
	P.front.rz = P.ang
	P.front.x = P.x
	local level = flr(flat * P.dim_to + 0.5)
	if level ~= P.level then
		P.level = level
		-- the same texture name, repainted: the scrim's uvs stay valid
		tex("ec_dim", P.dimg[level])
	end
end

-- The window changed shape (or the phone turned): everything here was
-- measured against the old one, the backdrop included. Build the pane again
-- on the same view, open as it was.
function pane_refit()
	local t = P.t
	local goal = P.goal
	local gen = P.gen
	P.keep_v = P.v
	P.scrim:kill()
	P.back:kill()
	P.front:kill()
	P.pop:kill()
	pane_open()
	P.keep_v = nil
	P.t = t
	P.goal = goal
	P.gen = gen
	pane_place()
	-- under fresh names, as after a reload
	pane_restore()
	if E.file ~= nil then
		cursor_clamp()
	end
	E.redraw = true
end

function pane_watch()
	if (E.frame % 10) ~= 0 then
		return
	end
	local s = attr()
	if s == nil or s.w <= 0 then
		return
	end
	if s.w ~= P.win_w or s.h ~= P.win_h then
		P.win_w = s.w
		P.win_h = s.h
		-- once it has stopped changing: the engine settles a resize late
		P.refit_at = E.frame + 30
		return
	end
	if P.refit_at > 0 and E.frame >= P.refit_at then
		P.refit_at = 0
		if not P.closing and not E.dozing then
			pane_refit()
		end
	end
end

function pane_tick()
	pane_watch()
	-- a reloaded app makes its textures in main(): list them once it has
	if P.names_at > 0 and E.frame >= P.names_at then
		P.names_at = 0
		names_load()
	end
	nudge_tick()
	local d = P.goal - P.t
	if d > -0.004 and d < 0.004 then
		P.t = P.goal
	else
		P.t = P.t + d * 0.14
	end
	pane_place()
	pop_tick()
	if P.closing and P.t < 0.02 then
		app.drive(false)
		app.close()
	elseif E.dozing and P.t < 0.02 then
		-- swung away: now really sleep. The engine keeps the view for us.
		E.dozing = false
		app.doze()
	end
end

-- Moving through the lines kicks the pane's tilt by a hair, up one way and
-- down the other, and a spring settles it back.
function nudge_tick()
	local cy = E.cy
	if P.nudge_cy ~= cy then
		local d = cy - P.nudge_cy
		if d > 3 then
			d = 3
		end
		if d < -3 then
			d = -3
		end
		P.nudge_v = P.nudge_v + d * NUDGE
		P.nudge_cy = cy
	end
	P.nudge_v = (P.nudge_v - P.nudge * 0.1) * 0.82
	P.nudge = P.nudge + P.nudge_v
	if P.nudge > 0.03 then
		P.nudge = 0.03
	elseif P.nudge < -0.03 then
		P.nudge = -0.03
	end
	if P.nudge_v < 0.00001 and P.nudge_v > -0.00001 and P.nudge < 0.0001 and P.nudge > -0.0001 then
		P.nudge = 0
		P.nudge_v = 0
	end
end

-- The bubble, each frame: sprung out or in, rocked, and set over the popup.
-- Its place is worked out in the scrim's frame (x right, y away, z up), the
-- same numbers pop_hit turns back into a pixel.
function pop_tick()
	local want = 0
	if PU.kind ~= nil and P.t > 0.9 and E.focus ~= "gizmo" then
		want = 1
	end
	-- a loose spring: it overshoots a little and settles
	P.pop_v = (P.pop_v + (want - P.pop_s) * 0.2) * 0.7
	P.pop_s = P.pop_s + P.pop_v
	if want == 0 and P.pop_s < 0.02 then
		P.pop_s = 0
		P.pop_v = 0
		P.pop.scale = 0.0001
		return
	end
	local s = P.pop_s
	if s < 0.02 then
		s = 0.02
	end
	if PU.kind ~= nil then
		-- the canvas holds the popup centred, so its centre is the popup's
		P.pop_cx = PU.x + PU.w / 2
		P.pop_cy = PU.y + PU.h / 2
	end
	local t = E.frame
	local lean = (1 - s) * 0.7 -- it swings square as it arrives
	P.pop_a = P.ang + sin(t * 0.043) * 0.075 + lean
	P.pop_b = sin(t * 0.031 + 1.3) * 0.06 - lean * 0.5
	local ca = cos(P.ang)
	local sa = sin(P.ang)
	local lx = (P.pop_cx / P.w * 2 - 1) * P.hw
	local lz = (1 - P.pop_cy / P.h * 2) * P.hh
	local lift = P.pop_lift * s
	local c = P.pop_c
	c[1] = P.x + ca * lx + sa * lift
	c[2] = -P.gap - P.lift + sa * lx - ca * lift
	c[3] = lz + P.up
	P.pop.x = c[1]
	P.pop.y = c[2]
	P.pop.z = c[3]
	P.pop.rz = P.pop_a
	P.pop.rx = P.pop_b
	P.pop.scale = s / P.big
end

-- The bubble's centre and its two axes (across, up) in world units.
function pop_frame()
	local ca = cos(P.pop_a)
	local sa = sin(P.pop_a)
	local cb = cos(P.pop_b)
	local sb = sin(P.pop_b)
	-- the entity turns about its own up by a, then about the scrim's right by b
	local e = { ca, sa * cb, sa * sb }
	local w = { 0, -sb, cb }
	local r = P.r
	local f = P.f
	local u = P.u
	local d = P.dist + P.gap
	local c = P.pop_c
	local out = {}
	for i = 1, 3 do
		out[i] = P.v[POP_AXIS[i]] + f[i] * d + r[i] * c[1] + f[i] * c[2] + u[i] * c[3]
		out[i + 3] = r[i] * e[1] + f[i] * e[2] + u[i] * e[3]
		out[i + 6] = r[i] * w[1] + f[i] * w[2] + u[i] * w[3]
	end
	return out
end

POP_AXIS = { "x", "y", "z" }

-- Where a ray meets the bubble, as the pane pixel the popup thinks in (its
-- PU.x, PU.y space), or nil when it misses the popup or none is showing.
function pop_hit(ox, oy, oz, dx, dy, dz)
	if PU.kind == nil or P.pop_s < 0.5 then
		return nil
	end
	local m = pop_frame()
	-- the normal: across x up
	local nx = m[5] * m[9] - m[6] * m[8]
	local ny = m[6] * m[7] - m[4] * m[9]
	local nz = m[4] * m[8] - m[5] * m[7]
	local dn = dx * nx + dy * ny + dz * nz
	if dn < 0.000001 and dn > -0.000001 then
		return nil
	end
	local t = ((m[1] - ox) * nx + (m[2] - oy) * ny + (m[3] - oz) * nz) / dn
	if t <= 0 then
		return nil
	end
	local hx = ox + dx * t - m[1]
	local hy = oy + dy * t - m[2]
	local hz = oz + dz * t - m[3]
	local lx = hx * m[4] + hy * m[5] + hz * m[6]
	local lz = hx * m[7] + hy * m[8] + hz * m[9]
	-- canvas pixels from the centre, then into the pane's pixel space
	local qx = lx / (P.bw * P.pop_s) * (P.pw / 2)
	local qy = -lz / (P.bh * P.pop_s) * (P.ph / 2)
	local px = flr(P.pop_cx + qx)
	local py = flr(P.pop_cy + qy)
	if not in_popup(px, py) then
		return nil
	end
	return px, py
end

-- The world point of a popup pixel (in PU.x, PU.y space) on the bubble: the
-- inverse of pop_hit, for tests.
function pop_point(px, py)
	local m = pop_frame()
	local lx = (px + 0.5 - P.pop_cx) / (P.pw / 2) * P.bw * P.pop_s
	local lz = -(py + 0.5 - P.pop_cy) / (P.ph / 2) * P.bh * P.pop_s
	return m[1] + m[4] * lx + m[7] * lz, m[2] + m[5] * lx + m[8] * lz, m[3] + m[6] * lx + m[9] * lz
end

-- Take the view again, build the models again under new names and hand them
-- to their entities: after a refit (new sizes), and after a reload on an
-- older engine, which dropped every model and repacked every texture. This
-- one keeps an overlay's through the app's reload (see wake in leave.lua).
function pane_restore()
	app.drive(true)
	cam(P.cam)
	tex(CANVAS, CV)
	tex(FRONT, CF)
	tex("ec_dim", P.dimg[P.level])
	tex("ec_pop", CP)
	-- under new names: an entity given the name it already has keeps its old
	-- model, mapped to where the textures used to be
	P.gen = P.gen + 1
	local g = tostring(P.gen)
	local back = "ec_pane" .. g
	local front = "ec_glass" .. g
	local scrim = "ec_scrim" .. g
	local pop = "ec_bubble" .. g
	mod(pop, P.mesh_pop)
	P.pop.asset = pop
	mod(back, P.mesh_back)
	mod(front, P.mesh_front)
	mod(scrim, P.mesh_scrim)
	P.back.asset = back
	P.front.asset = front
	P.scrim.asset = scrim
	gizmo_remake()
	P.names_at = E.frame + 30
	E.redraw = true
end

function pane_close()
	P.closing = true
	P.goal = 0
end

-- Where a ray meets the front plane, as a canvas pixel, or nil. `o` is the
-- ray's origin and `d` its direction, in world units. The plane's frame is
-- worked out from the same numbers that place it, so this follows the pane
-- through its swing and its tilt exactly.
function pane_hit(ox, oy, oz, dx, dy, dz)
	local ca = cos(P.ang)
	local sa = sin(P.ang)
	local r = P.r
	local f = P.f
	local u = P.u
	-- the plane's right axis and normal: the parent's, turned P.ang about up
	local ex = r[1] * ca + f[1] * sa
	local ey = r[2] * ca + f[2] * sa
	local ez = r[3] * ca + f[3] * sa
	local nx = f[1] * ca - r[1] * sa
	local ny = f[2] * ca - r[2] * sa
	local nz = f[3] * ca - r[3] * sa
	-- its centre: along the view by its distance, across by the swing's offset
	local depth = P.dist - P.lift
	local px = P.v.x + f[1] * depth + r[1] * P.x + u[1] * P.up
	local py = P.v.y + f[2] * depth + r[2] * P.x + u[2] * P.up
	local pz = P.v.z + f[3] * depth + r[3] * P.x + u[3] * P.up
	local dn = dx * nx + dy * ny + dz * nz
	if dn < 0.000001 and dn > -0.000001 then
		return nil
	end
	local t = ((px - ox) * nx + (py - oy) * ny + (pz - oz) * nz) / dn
	if t <= 0 then
		return nil
	end
	local hx = ox + dx * t - px
	local hy = oy + dy * t - py
	local hz = oz + dz * t - pz
	local lx = hx * ex + hy * ey + hz * ez
	local lz = hx * u[1] + hy * u[2] + hz * u[3]
	local fu = (lx / P.hw + 1) / 2
	local fv = (1 - lz / P.hh) / 2
	if fu < 0 or fu >= 1 or fv < 0 or fv >= 1 then
		return nil
	end
	return flr(fu * P.w), flr(fv * P.h)
end

-- The world point of a canvas pixel on the front plane (the inverse of
-- pane_hit): tests aim rays with it.
function pane_point(px, py)
	local ca = cos(P.ang)
	local sa = sin(P.ang)
	local r = P.r
	local f = P.f
	local u = P.u
	local lx = ((px + 0.5) / P.w * 2 - 1) * P.hw
	local lz = (1 - (py + 0.5) / P.h * 2) * P.hh + P.up
	local depth = P.dist - P.lift
	local x = P.v.x + f[1] * depth + r[1] * P.x + (r[1] * ca + f[1] * sa) * lx + u[1] * lz
	local y = P.v.y + f[2] * depth + r[2] * P.x + (r[2] * ca + f[2] * sa) * lx + u[2] * lz
	local z = P.v.z + f[3] * depth + r[3] * P.x + (r[3] * ca + f[3] * sa) * lx + u[3] * lz
	return x, y, z
end
