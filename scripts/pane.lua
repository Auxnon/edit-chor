-- The editor's place in the world: two planes floating in front of the camera
-- and the dimming behind them.
--
-- The back plane is opaque (the page, and a shadow of the text); the front one
-- sits a little nearer the camera and is clear except for the letters, so the
-- text has depth as the pane turns. Both hang off one parent, the scrim: a
-- screen-filling sheet behind them that faces the camera exactly, whose
-- dithered black is what dims the app. The planes swing in from the left about
-- the screen's vertical axis and rest turned P.tilt, right edge away.
--
-- The scene is drawn through this overlay's own camera (app.drive), a copy of
-- the app's at the moment of opening, so the pane stays put whatever the app's
-- camera does meanwhile.

function pane_open()
	local v = app.view()
	if v == nil then
		return false
	end
	P.v = v
	app.drive(true)
	local pos = { v.x, v.y, v.z }
	local rot = { v.yaw, v.pitch }
	P.cam = { pos = pos, rot = rot }
	cam(P.cam)

	-- the camera's frame: f forward, r right, u up
	local cp = cos(v.pitch)
	local sp = sin(v.pitch)
	local cy = cos(v.yaw)
	local sy = sin(v.yaw)
	P.f = { cy * cp, sy * cp, sp }
	P.r = { sy, -cy, 0 }
	P.u = { -cy * sp, -sy * sp, cp }

	-- the canvases take the window's shape, so the pane can fill it evenly
	local aspect = gui.h / gui.w
	-- a little flatter than the window: the near edge of a turned pane is
	-- taller on screen than its middle
	local rows = flr(COLS * CW * aspect * 0.88 / CH)
	if rows < 20 then
		rows = 20
	end
	if rows > 50 then
		rows = 50
	end
	E.rows = rows
	E.body = rows - 2
	P.w = COLS * CW
	P.h = rows * CH
	CV = nimg(P.w, P.h) -- the back plane: the page
	CF = nimg(P.w, P.h) -- the front plane: letters on nothing
	CV:rect(0, 0, P.w, P.h, "112")
	CF:clr()
	tex(CANVAS, CV)
	tex("ec_front", CF)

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
	P.hw = 0.45 / kx -- 90% of the screen across
	P.hh = P.hw * kx / ky * (P.h / P.w) / aspect
	if P.hh > 0.47 / ky then
		P.hh = 0.47 / ky
	end

	dither_init()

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
	P.mesh_front = { t = "ec_front", q = quad, u = uv }
	mod("ec_glass", P.mesh_front)

	-- the scrim, behind the planes, big enough to cover the screen
	P.gap = 0.3
	local far = (P.dist + P.gap) / P.dist * 1.2
	local sw = 0.5 / kx * far
	local sh = 0.5 / ky * far
	local squad = { { -sw, 0, -sh }, { sw, 0, -sh }, { sw, 0, sh }, { -sw, 0, sh } }
	local vmax = sh / sw
	local suv = { { 0, vmax }, { 1, vmax }, { 1, 0 }, { 0, 0 } }
	tex("ec_dim", P.dimg[0])
	P.mesh_scrim = { t = "ec_dim", q = squad, u = suv }
	mod("ec_scrim", P.mesh_scrim)

	local d = P.dist + P.gap
	P.scrim = make("ec_scrim", v.x + P.f[1] * d, v.y + P.f[2] * d, v.z + P.f[3] * d)
	P.scrim.unlit = true
	P.scrim.zyx = true
	P.scrim.rz = v.yaw - tau / 4
	P.scrim.rx = v.pitch

	P.back = make("ec_pane", 0, -P.gap, 0)
	P.back.unlit = true
	P.back.scale = 1 / big
	lot(P.scrim, P.back)
	P.lift = 0.006 -- how far the letters float off the page
	P.front = make("ec_glass", 0, -P.gap - P.lift, 0)
	P.front.unlit = true
	P.front.scale = 1 / big
	lot(P.scrim, P.front)

	P.tilt = 0.15
	P.gen = 0
	P.names_at = 0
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
		local t = nimg(4, 4)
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
			local n = nimg(size * 2, size * 2)
			n:clr()
			n:img(t, 0, 0)
			n:img(t, size, 0)
			n:img(t, 0, size)
			n:img(t, size, size)
			t = n
			size = size * 2
		end
		P.dimg[level] = t
	end
end

-- Put the planes where P.t (0 swung away, 1 open) says.
function pane_place()
	local e = 1 - P.t
	e = 1 - e * e * e -- ease out
	P.ang = -1.4 + (P.tilt + 1.4) * e
	P.x = -P.hw * 1.8 * (1 - e)
	P.back.rz = P.ang
	P.back.x = P.x
	P.front.rz = P.ang
	P.front.x = P.x
	local level = flr(e * P.dim_max + 0.5)
	if level ~= P.level then
		P.level = level
		-- the same texture name, repainted: the scrim's uvs stay valid
		tex("ec_dim", P.dimg[level])
	end
end

function pane_tick()
	-- a reloaded app makes its textures in main(): list them once it has
	if P.names_at > 0 and E.frame >= P.names_at then
		P.names_at = 0
		names_load()
	end
	local d = P.goal - P.t
	if d == 0 then
		return
	end
	if d > -0.004 and d < 0.004 then
		P.t = P.goal
	else
		P.t = P.t + d * 0.14
	end
	pane_place()
	if P.closing and P.t < 0.02 then
		app.drive(false)
		app.close()
	end
end

-- Reloading the app resets the engine's camera and drops every model, this
-- overlay's included, and repacks the textures the models were mapped to. So
-- after a reload: take the view again, build the models again and hand them
-- back to their entities.
function pane_restore()
	app.drive(true)
	cam(P.cam)
	tex(CANVAS, CV)
	tex("ec_front", CF)
	tex("ec_dim", P.dimg[P.level])
	-- under new names: an entity given the name it already has keeps its old
	-- model, mapped to where the textures used to be
	P.gen = P.gen + 1
	local g = tostring(P.gen)
	local back = "ec_pane" .. g
	local front = "ec_glass" .. g
	local scrim = "ec_scrim" .. g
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
	local px = P.v.x + f[1] * depth + r[1] * P.x
	local py = P.v.y + f[2] * depth + r[2] * P.x
	local pz = P.v.z + f[3] * depth + r[3] * P.x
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
	local lz = (1 - (py + 0.5) / P.h * 2) * P.hh
	local depth = P.dist - P.lift
	local x = P.v.x + f[1] * depth + r[1] * P.x + (r[1] * ca + f[1] * sa) * lx + u[1] * lz
	local y = P.v.y + f[2] * depth + r[2] * P.x + (r[2] * ca + f[2] * sa) * lx + u[2] * lz
	local z = P.v.z + f[3] * depth + r[3] * P.x + (r[3] * ca + f[3] * sa) * lx + u[3] * lz
	return x, y, z
end
