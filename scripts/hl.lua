-- What the text means: tokens for colour, problems for the gutter, and what
-- each string names in the app.
--
-- Tokens come from the engine's language analysis (app.lex), the same one the
-- language server uses, redone a moment after each change. On top of them,
-- every string is looked at in its place: an argument of a command that takes
-- an asset is checked against the app's own textures, models and sounds
-- (app.names), and one that takes a colour is read as a colour.
--
--   HL.tok[line]  flat: column, length, kind, ...        HL.cnt[line] its size
--   HL.ext[line]  flat: column, length, what, value, ... HL.ecnt[line]
--                 `what` is "tex", "mod", "snd", "miss" (an asset command's
--                 string that names nothing) or "hex" (value: the colour)
--   HL.problem[line]  the first problem on that line

function hl_init()
	HL.tok = {}
	HL.cnt = {}
	HL.ext = {}
	HL.ecnt = {}
	HL.problem = {}
	HL.ver = -1
	HL.lint_ver = -1
	HL.seen = -1
	HL.seen_at = 0
	HL.tex = {}
	HL.mod = {}
	HL.snd = {}
	HL.list = {}
	HL.list_kind = {}
	HL.list_n = 0
	-- commands whose strings name an asset, and what kind they may name
	HL.asset = {
		make = "any", tile = "any", ray = "any", anim = "tex",
		smpl = "snd", asset = "any",
	}
	-- commands whose string defines a name rather than using one (`tex` and
	-- `mod` read by name too, so a name they don't know is left alone)
	HL.define = { tex = "tex", mod = "mod", img = "tex" }
	-- of those, the ones whose string is worth hinting: it often names one
	-- that's there already (img makes a new one, so it isn't)
	HL.lookup = { tex = "tex", mod = "mod" }
	-- commands and fields whose strings are colours
	HL.color = {
		fill = true, rect = true, rrect = true, line = true, text = true,
		pixel = true, fog = true, lamp = true, circ = true, sky = true,
		tint = true, color = true, clr = true,
	}
end

-- The app's asset names, as sets and as one list for the hint popup.
function names_load()
	HL.tex = {}
	HL.mod = {}
	HL.snd = {}
	HL.list = {}
	HL.list_kind = {}
	HL.list_n = 0
	if app.names == nil then
		return
	end
	local n = app.names()
	if n == nil then
		return
	end
	names_take(n.tex, HL.tex, "tex")
	names_take(n.mod, HL.mod, "mod")
	names_take(n.snd, HL.snd, "snd")
	HL.ver = -1
end

function names_take(list, set, kind)
	for i = 1, #list do
		local name = list[i]
		-- the editor's own textures and models aren't the app's
		if name:sub(1, 3) ~= "ec_" then
			set[name] = true
			HL.list_n = HL.list_n + 1
			HL.list[HL.list_n] = name
			HL.list_kind[HL.list_n] = kind
		end
	end
end

function hl_tick()
	if E.file == nil then
		return
	end
	if E.ver ~= HL.seen then
		HL.seen = E.ver
		HL.seen_at = E.frame
	end
	-- colour follows the typing closely; problems wait for a pause
	if HL.ver ~= E.ver and E.frame - HL.seen_at >= 2 then
		lex_now()
	end
	if HL.lint_ver ~= E.ver and E.frame - HL.seen_at >= 25 then
		lint_now()
	end
end

function lex_now()
	HL.ver = E.ver
	HL.tok = {}
	HL.cnt = {}
	HL.ext = {}
	HL.ecnt = {}
	E.redraw = true
	if app.lex == nil or not is_script(E.file) then
		return
	end
	local text = buf_text()
	local t = app.lex(text)
	for i = 1, #t, 4 do
		local li = t[i]
		local row = HL.tok[li]
		local n = 0
		if row == nil then
			row = {}
			HL.tok[li] = row
		else
			n = HL.cnt[li]
		end
		row[n + 1] = t[i + 1]
		row[n + 2] = t[i + 2]
		row[n + 3] = t[i + 3]
		HL.cnt[li] = n + 3
		if t[i + 3] == 2 and li <= B.n then
			classify(li, t[i + 1], t[i + 2])
		end
	end
end

function lint_now()
	HL.lint_ver = E.ver
	HL.problem = {}
	E.redraw = true
	if app.lint == nil or not is_script(E.file) then
		return
	end
	local text = buf_text()
	local list = app.lint(text)
	for i = 1, #list do
		local p = list[i]
		if HL.problem[p.line] == nil then
			HL.problem[p.line] = p.msg
		end
	end
end

function is_script(path)
	if path == nil then
		return false
	end
	local n = #path
	return path:sub(n - 3) == ".lua" or path:sub(n - 4) == ".silt"
end

function ext_add(li, col, len, what, value)
	local row = HL.ext[li]
	local n = 0
	if row == nil then
		row = {}
		HL.ext[li] = row
	else
		n = HL.ecnt[li]
	end
	row[n + 1] = col
	row[n + 2] = len
	row[n + 3] = what
	row[n + 4] = value
	HL.ecnt[li] = n + 4
end

-- What the string at col..col+len-1 of a line is, by where it stands.
function classify(li, col, len)
	local line = B.lines[li]
	local q = line:sub(col, col)
	if (q ~= "\"" and q ~= "'") or len < 3 then
		return
	end
	local body = line:sub(col + 1, col + len - 2)
	local ctx = context(line, col)
	local what = string_kind(body, ctx)
	if what ~= nil then
		local value = false
		if what == "hex" then
			value = hex_norm(body)
		end
		ext_add(li, col, len, what, value)
	end
end

function string_kind(body, ctx)
	if ctx ~= nil then
		local want = HL.asset[ctx]
		if want ~= nil then
			if (want == "any" or want == "mod") and HL.mod[body] == true then
				return "mod"
			end
			if (want == "any" or want == "tex") and HL.tex[body] == true then
				return "tex"
			end
			if want == "snd" and HL.snd[body] == true then
				return "snd"
			end
			if HL.list_n > 0 then
				return "miss"
			end
			return nil
		end
		local def = HL.define[ctx]
		if def ~= nil then
			if HL[def][body] == true then
				return def
			end
			return nil
		end
	end
	if is_hex(body) and (HL.color[ctx] == true or body:sub(1, 1) == "#") then
		return "hex"
	end
	return nil
end

-- The command a position on a line is an argument of: the name before the
-- nearest unclosed "(" or "{" to its left (`make(`, `sky:fill(`, `cam {`), or
-- the field being assigned (`e.asset = `). nil when there's neither.
function context(line, col)
	local depth = 0
	local i = col - 1
	while i >= 1 do
		local c = line:sub(i, i)
		if c == ")" or c == "}" then
			depth = depth + 1
		elseif c == "(" or c == "{" then
			if depth == 0 then
				return word_before(line, i - 1)
			end
			depth = depth - 1
		end
		i = i - 1
	end
	-- no call: an assignment?
	i = col - 1
	while i >= 1 do
		local c = line:sub(i, i)
		if c ~= " " and c ~= "\t" then
			break
		end
		i = i - 1
	end
	if i >= 1 then
		local c = line:sub(i, i)
		if c == "=" then
			return word_before(line, i - 1)
		end
	end
	return nil
end

function word_before(line, i)
	while i >= 1 do
		local c = line:sub(i, i)
		if c ~= " " and c ~= "\t" then
			break
		end
		i = i - 1
	end
	local e = i
	while i >= 1 do
		local c = line:sub(i, i)
		if not is_word(c) then
			break
		end
		i = i - 1
	end
	if e <= i then
		return nil
	end
	return line:sub(i + 1, e)
end

-- A colour the engine would take: 3, 4, 6 or 8 hex digits, "#" optional.
function is_hex(s)
	local from = 1
	if s:sub(1, 1) == "#" then
		from = 2
	end
	local n = #s - from + 1
	if n ~= 3 and n ~= 4 and n ~= 6 and n ~= 8 then
		return false
	end
	for i = from, #s do
		local c = s:sub(i, i)
		if C.hex[c] == nil then
			return false
		end
	end
	return true
end

-- The colour without its "#", for drawing.
function hex_norm(s)
	if s:sub(1, 1) == "#" then
		return s:sub(2)
	end
	return s
end

-- The quoted string on a line that column cx sits in (between its quotes, or
-- on the closing one): the columns of its two quotes, or nil.
function string_at(line, cx)
	local i = 1
	local len = #line
	while i <= len do
		local c = line:sub(i, i)
		if c == "-" and line:sub(i + 1, i + 1) == "-" then
			return nil
		end
		if c == "\"" or c == "'" then
			local j = i + 1
			while j <= len do
				local d = line:sub(j, j)
				if d == "\\" then
					j = j + 1
				elseif d == c then
					break
				end
				j = j + 1
			end
			if j > len then
				-- no closing quote yet: it runs to the end of the line
				if cx > i then
					return i, len + 1
				end
				return nil
			end
			if cx > i and cx <= j then
				return i, j
			end
			i = j
		end
		i = i + 1
	end
	return nil
end
