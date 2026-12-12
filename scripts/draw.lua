-- Drawing the editor onto its two canvases.
--
-- CV is the back plane: the page, bars, line highlights and a dark shadow of
-- every letter. CF is the front plane: cleared to nothing, then the letters in
-- their real colours and the cursor, which are what should float. The popup
-- floats higher still, on a canvas of its own (hint.lua).
-- put() writes a run of text to both. Coordinates are whole pixels throughout
-- (the image calls read a float as a fraction of the image).

-- Themes. The first is Petrichor's own: the logo's night-navy outline, its
-- rain-cloud aqua and slate, the mint moss of its block and the peach, rose
-- and plum of its pillars. The rest are the same rain in other light. F6 steps
-- through them.
THEMES = {
	{
		name = "petrichor",
		bg = "0B1E2B", bar = "12303F", line = "10293A", side = "081822",
		box = "12293A", edge = "2E5566", pop_on = "1F4A5A",
		text = "D6EFE6", num = "3D6370", num_on = "9CCFC4", hint = "6E8E99",
		cursor = "98F0A8", pick = "7DD8CC", dirty = "E89A6A", err = "E0566E",
		ribbon = { "98F0A8", "7DD8CC", "6FA0B8", "E89A6A", "C44E6A", "8E2E78" },
		face_ok = "98F0A8", face_busy = "E8C27A", face_bad = "E0566E", face_nap = "6FA0B8",
		kind = {
			"7DD8CC", -- keyword: rain on glass
			"E8A878", -- string: wet clay
			"F08AA0", -- number: petal
			"4F7F6A", -- comment: moss in shade
			"8AA6B0", -- operator: slate
			"98F0A8", -- function: new moss
			"98F0A8", -- method
			"E8C27A", -- parameter: damp sand
			"D6EFE6", -- variable: mist
			"A8CBE0", -- property: drizzle
			"5FC08A", -- type: lichen
		},
		tex = "98F0A8", mod = "C080D0", snd = "E89A6A", miss = "E0566E",
	},
	{
		-- the storm before it: bruised violet sky, lightning, cold rain
		name = "storm",
		bg = "15132A", bar = "221F40", line = "1C1A36", side = "0E0C1E",
		box = "1E1B38", edge = "47427A", pop_on = "343060",
		text = "E4E2F4", num = "4E4A78", num_on = "B8B4E0", hint = "8A86B0",
		cursor = "FFF27A", pick = "8FB8FF", dirty = "FF9A6A", err = "FF5A78",
		ribbon = { "FFF27A", "8FB8FF", "6A7AE0", "B07AE8", "FF5A78", "FF9A6A" },
		face_ok = "8FE8C8", face_busy = "FFF27A", face_bad = "FF5A78", face_nap = "8FB8FF",
		kind = {
			"8FB8FF", "F0B880", "FF8AB8", "5A5888", "A0A0C8", "FFF27A",
			"FFF27A", "F0C890", "E4E2F4", "C0C8F0", "8FE8C8",
		},
		tex = "8FE8C8", mod = "D090F0", snd = "FF9A6A", miss = "FF5A78",
	},
	{
		-- the forest floor after it: dark loam, ferns, toadstools
		name = "moss",
		bg = "121A12", bar = "1C2A1C", line = "182418", side = "0C120C",
		box = "1A261A", edge = "3E5A3A", pop_on = "2C4A2C",
		text = "E2ECD6", num = "4A6040", num_on = "B4CCA0", hint = "7E9470",
		cursor = "D8F070", pick = "88D8B0", dirty = "E8945A", err = "E05A50",
		ribbon = { "D8F070", "88D8B0", "5FB070", "C8A060", "E8945A", "B05A50" },
		face_ok = "88D8B0", face_busy = "D8F070", face_bad = "E05A50", face_nap = "88B8D8",
		kind = {
			"88D8B0", "D8B070", "F09A88", "506A48", "9AAA8A", "D8F070",
			"D8F070", "E0C080", "E2ECD6", "B8D8A8", "5FC870",
		},
		tex = "88E080", mod = "C898D8", snd = "E8945A", miss = "E05A50",
	},
	{
		-- first light on wet stone: a pale page
		name = "dawn",
		bg = "E6EEEA", bar = "CCDCD6", line = "D8E6E0", side = "D4E2DC",
		box = "F2F8F4", edge = "8AA8A0", pop_on = "BCD8D0",
		text = "1E3440", num = "9AB0AA", num_on = "3E5A60", hint = "6A8488",
		cursor = "C0406A", pick = "1E7A80", dirty = "C06030", err = "C02840",
		ribbon = { "4AB070", "2A9A98", "4A78A0", "D08040", "C0406A", "7A3070" },
		face_ok = "2A8A58", face_busy = "B07818", face_bad = "C02840", face_nap = "4A78A0",
		kind = {
			"1E7A80", "A85A28", "C0406A", "7A9A88", "4A6068", "2A7A4A",
			"2A7A4A", "906010", "1E3440", "3A5A88", "4A8A30",
		},
		tex = "2A8A58", mod = "8A3A9A", snd = "C06030", miss = "C02840",
	},
	{
		-- the editor's first look, kept
		name = "night",
		bg = "112", bar = "223", line = "1A1A2C", side = "0C0C18",
		box = "1D1D30", edge = "445", pop_on = "34345A",
		text = "DDE", num = "556", num_on = "BBC", hint = "889",
		cursor = "FE0", pick = "5CF", dirty = "F76", err = "F55",
		ribbon = { "F76", "FA4", "FE8", "8E9", "5CF", "E7F" },
		face_ok = "8E9", face_busy = "FE8", face_bad = "F76", face_nap = "7CF",
		kind = {
			"7CF", "DA7", "F9A", "587", "9AB", "FE8",
			"FE8", "FB7", "DDE", "BCE", "8E9",
		},
		tex = "5E9", mod = "E7F", snd = "FA4", miss = "F55",
	},
}

-- Take theme i's colours (the first when i is nil).
function theme_use(i)
	if i == nil or THEMES[i] == nil then
		i = 1
	end
	C.theme = i
	local t = THEMES[i]
	for k, v in pairs(t) do
		if k ~= "name" then
			C[k] = v
		end
	end
	C.shade = {}
	return t.name
end

function theme_next()
	local i = C.theme + 1
	if THEMES[i] == nil then
		i = 1
	end
	say("theme: " .. theme_use(i))
	E.redraw = true
end

function colors_init()
	theme_use(1)
	C.shade = {}
	C.hex = {}
	local digits = "0123456789ABCDEF"
	for i = 1, 16 do
		local d = digits:sub(i, i)
		C.hex[d] = i - 1
		local low = d:lower()
		C.hex[low] = i - 1
		C.hex[i - 1] = d
	end
end

-- The shadow of a colour: the same hue, much darker. Cached per colour.
function shade(c)
	local s = C.shade[c]
	if s ~= nil then
		return s
	end
	s = ""
	local step = 1
	if #c >= 6 then
		step = 2
	end
	for i = 0, 2 do
		local d = c:sub(i * step + 1, i * step + 1)
		local v = C.hex[d]
		if v == nil then
			v = 8
		end
		v = (v * 5) // 16 + 1
		s = s .. C.hex[v]
	end
	C.shade[c] = s
	return s
end

function put(s, x, y, c)
	CF:text(s, x, y, c, true)
	local sh = shade(c)
	CV:text(s, x, y, sh, true)
end

-- the column the text area starts at, and how many text columns it has
function text_x()
	if E.side then
		return SIDE_W
	end
	return 0
end

function text_cols()
	return COLS - text_x() - GUT
end

function pad_num(n, width)
	local s = tostring(n)
	while #s < width do
		s = " " .. s
	end
	return s
end

function draw_all()
	CV:rect(0, 0, P.w, P.h, C.bg)
	CF:clr()
	hint_update()
	draw_title()
	if E.side then
		files_draw()
	end
	if E.file ~= nil then
		for row = 1, E.body do
			local li = E.top + row - 1
			if li <= B.n then
				draw_line(row, li)
			end
		end
	elseif not E.side then
		put("no file open: f2 lists the app's files", 16, CH * 3, C.hint)
	end
	draw_status()
	corners()
	hint_draw()
	if E.leaving then
		leave_draw()
	end
	tex(FRONT, CF)
end

function draw_title()
	CV:rect(0, 0, P.w, CH, C.bar)
	-- a ribbon under the title, one stripe per colour the editor speaks in
	local n = #C.ribbon
	local seg = P.w // n
	for i = 1, n do
		CV:rect((i - 1) * seg, CH - 1, seg + 1, 1, C.ribbon[i])
	end
	local name = E.file
	if name == nil then
		name = "edit-chor"
	end
	-- a face that says how things stand, then the file
	local face, fc = mood()
	put(face, 4, 1, fc)
	local nx = 4 + (#face + 1) * CW
	put(name, nx, 1, C.text)
	if E.dirty then
		put("*", nx + (#name + 1) * CW, 1, C.dirty)
	end
	local right = "EDIT"
	if E.mode == "vim" then
		if VI.ins then
			right = "VIM INSERT"
		else
			right = "VIM NORMAL"
		end
	end
	if E.paused then
		right = "PAUSED  " .. right
	end
	put(right, P.w - (#right + 1) * CW, 1, C.pick)
end

-- The editor's mood: asleep while the app is paused, worried over a problem,
-- busy with unsaved changes, otherwise content. It blinks now and then.
function mood()
	if E.paused then
		return "(-.-)z", C.face_nap
	end
	local bad = false
	for _ in pairs(HL.problem) do
		bad = true
		break
	end
	if bad then
		return "(>_<)", C.face_bad
	end
	if E.dirty then
		return "(o_o)", C.face_busy
	end
	if (E.frame // 20) % 9 == 0 then
		return "(-_-)", C.face_ok
	end
	return "(^_^)", C.face_ok
end

function draw_status()
	local y = (E.rows - 1) * CH
	CV:rect(0, y, P.w, CH, C.bar)
	local left = ""
	local color = C.hint
	if VI.cmd ~= nil and E.mode == "vim" then
		left = VI.cmd
		color = C.text
	elseif E.msg_t > 0 then
		left = E.msg
		color = C.text
	else
		local p = HL.problem[E.cy]
		if p ~= nil and E.file ~= nil then
			left = p
			color = C.err
		else
			left = "ctrl+s save  f2 files  f3 vim  f4 move  f8 pause"
		end
	end
	local pos = tostring(E.cy) .. ":"
	pos = pos .. tostring(E.cx)
	local room = COLS - #pos - 3
	if #left > room then
		left = left:sub(1, room)
	end
	put(left, 4, y + 1, color)
	put(pos, P.w - (#pos + 1) * CW, y + 1, C.num_on)
end

-- One line of text: gutter, colours from the tokens, what its strings name,
-- colour swatches, the cursor.
function draw_line(row, li)
	local line = B.lines[li]
	local y0 = row * CH
	local y = y0 + 1
	local x0 = text_x() * CW
	local tx = x0 + GUT * CW
	local width = text_cols()
	local here = li == E.cy and E.focus == "text"
	local fl = flash_level(li)
	if fl > 0 then
		CV:rect(x0, y0, P.w - x0, CH, FLASH_BG[fl])
		CF:rect(x0 + GUT * CW - 3, y0, 2, CH, FLASH_BAR[fl])
	end
	if here then
		CV:rect(x0, y0, P.w - x0, CH, C.line)
	end
	hint_mark(li, y0, x0 + GUT * CW)
	local nc = C.num
	if here then
		nc = C.num_on
	end
	if HL.problem[li] ~= nil then
		nc = C.err
	end
	local num = pad_num(li, GUT - 1)
	put(num, x0, y, nc)

	local disp = expand(line)
	local tabs = #disp ~= #line
	local n = #disp - E.left
	if n > width then
		n = width
	end
	local cc = {}
	for i = 1, n do
		cc[i] = C.text
	end

	local toks = HL.tok[li]
	if toks ~= nil then
		local cnt = HL.cnt[li]
		for j = 1, cnt, 3 do
			local a = toks[j] - 1
			local b = a + toks[j + 1] - 1
			if tabs then
				a = disp_col(line, toks[j])
				b = disp_col(line, toks[j] + toks[j + 1]) - 1
			end
			local c = C.kind[toks[j + 2]]
			if c ~= nil then
				paint(cc, n, a, b, c)
			end
		end
	end

	local ext = HL.ext[li]
	if ext ~= nil then
		for j = 1, HL.ecnt[li], 4 do
			local a = ext[j] - 1
			local b = a + ext[j + 1] - 1
			if tabs then
				a = disp_col(line, ext[j])
				b = disp_col(line, ext[j] + ext[j + 1]) - 1
			end
			local kind = ext[j + 2]
			if kind == "hex" then
				-- the quotes become swatches of the colour they hold
				swatch(cc, n, a, tx, y0, ext[j + 3])
				swatch(cc, n, b, tx, y0, ext[j + 3])
			else
				paint(cc, n, a + 1, b - 1, C[kind])
				-- a name nothing defines: underline it
				if kind == "miss" then
					local ua = a + 1 - E.left
					local ub = b - 1 - E.left
					if ua < 0 then
						ua = 0
					end
					if ub >= n then
						ub = n - 1
					end
					if ub >= ua then
						CV:rect(tx + ua * CW, y0 + CH - 1, (ub - ua + 1) * CW, 1, C.miss)
					end
				end
			end
		end
	end

	if here then
		local d = disp_col(line, E.cx) - E.left
		if d >= 0 and d < width then
			local block = E.mode == "vim" and VI.ins == false
			if block then
				CF:rect(tx + d * CW, y0, CW, CH, C.cursor)
				if d < n then
					cc[d + 1] = C.bg
				end
			elseif (E.frame // 20) % 2 == 0 or E.frame - K.last < 20 then
				CF:rect(tx + d * CW, y0, 2, CH, C.cursor)
			end
		end
	end

	if n < 1 then
		return
	end
	local vis = disp:sub(E.left + 1, E.left + n)
	-- One draw call per colour run. Letters are drawn with transparency, so
	-- each has to be drawn once, in its final colour.
	local i = 1
	while i <= n do
		local c = cc[i]
		local j = i
		while j < n do
			if cc[j + 1] ~= c then
				break
			end
			j = j + 1
		end
		if c ~= false then
			local run = vis:sub(i, j)
			put(run, tx + (i - 1) * CW, y, c)
		end
		i = j + 1
	end
end

-- Colour display columns a..b (from 0, before scrolling) of a line's cells.
function paint(cc, n, a, b, c)
	local from = a - E.left + 1
	local to = b - E.left + 1
	if from < 1 then
		from = 1
	end
	if to > n then
		to = n
	end
	for i = from, to do
		cc[i] = c
	end
end

function swatch(cc, n, col, tx, y0, color)
	local i = col - E.left + 1
	if i < 1 or i > n then
		return
	end
	cc[i] = false
	local x = tx + (i - 1) * CW
	CF:rect(x + 1, y0 + 1, CW - 2, CH - 2, color)
	CV:rect(x, y0, CW, CH, "000")
end

-- Round the page: clear the corner pixels of both canvases, so the app shows
-- through where a sharp corner would be.
function corners()
	local cut = { 5, 3, 2, 1, 1 }
	for i = 1, #cut do
		local n = cut[i]
		local y = i - 1
		local yb = P.h - i
		CV:rect(0, y, n, 1, "0000")
		CV:rect(P.w - n, y, n, 1, "0000")
		CV:rect(0, yb, n, 1, "0000")
		CV:rect(P.w - n, yb, n, 1, "0000")
		CF:rect(0, y, n, 1, "0000")
		CF:rect(P.w - n, y, n, 1, "0000")
		CF:rect(0, yb, n, 1, "0000")
		CF:rect(P.w - n, yb, n, 1, "0000")
	end
end
