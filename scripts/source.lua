-- Finding the source of an entity, and writing a move back into it (gizmo.lua).
--
-- By the time an entity exists its position is just three numbers, so the
-- source is searched for `make("asset", x, y, z)` calls whose first three
-- position arguments are plain numbers and equal the entity's position. The
-- engine also stamps each entity with the file and line of the make() that
-- created it (app.ents: file, line, col); when a matching call sits there it
-- is the origin for certain. Without a stamp, or once the lines have moved,
-- a match counts only if it is the only one.

function fmt_num(v)
	local n = flr(v * 1000 + 0.5)
	local s = string.format("%.3f", n / 1000)
	-- drop trailing zeros, and the point if nothing follows it
	local e = #s
	while e > 1 do
		local c = s:sub(e, e)
		if c ~= "0" then
			break
		end
		e = e - 1
	end
	if s:sub(e, e) == "." then
		e = e - 1
	end
	s = s:sub(1, e)
	if s == "-0" then
		s = "0"
	end
	return s
end

function skip_blank(line, i)
	while i <= #line do
		local c = line:sub(i, i)
		if c ~= " " and c ~= "\t" then
			break
		end
		i = i + 1
	end
	return i
end

-- A plain number starting at column i of a line: its last column and value,
-- or nil when what's there is anything else (a name, a call, arithmetic).
function read_number(line, i)
	local s = i
	if line:sub(i, i) == "-" then
		i = i + 1
	end
	local digits = 0
	while i <= #line do
		local c = line:sub(i, i)
		if is_digit(c) then
			digits = digits + 1
		elseif c ~= "." then
			break
		end
		i = i + 1
	end
	if digits == 0 then
		return nil
	end
	local text = line:sub(s, i - 1)
	local v = tonumber(text)
	if v == nil then
		return nil
	end
	-- it has to be the whole argument
	local after = skip_blank(line, i)
	local c = line:sub(after, after)
	if c ~= "," and c ~= ")" then
		return nil
	end
	return i - 1, v
end

-- The make() calls on one line with constant positions. Adds a record per
-- call to `out`: asset, the three values, and the columns of each number.
function scan_line(line, file, li, out)
	local from = 1
	while true do
		local at = find_in(line, "make(", from)
		if at == nil then
			return
		end
		from = at + 5
		local before = ""
		if at > 1 then
			before = line:sub(at - 1, at - 1)
		end
		local i = skip_blank(line, at + 5)
		local q = line:sub(i, i)
		if not is_word(before) and (q == "\"" or q == "'") then
			local close = find_in(line, q, i + 1)
			if close ~= nil then
				local asset = line:sub(i + 1, close - 1)
				local rec = { file = file, line = li, asset = asset, at = at }
				local ok = true
				i = skip_blank(line, close + 1)
				for k = 1, 3 do
					if ok and line:sub(i, i) == "," then
						i = skip_blank(line, i + 1)
						local e, v = read_number(line, i)
						if e == nil then
							ok = false
						else
							local ks = tostring(k)
							rec["c" .. ks] = i
							rec["e" .. ks] = e
							rec["v" .. ks] = v
							i = skip_blank(line, e + 1)
						end
					else
						ok = false
					end
				end
				if ok then
					out.n = out.n + 1
					out[out.n] = rec
				end
			end
		end
	end
end

function near(a, b)
	local d = a - b
	return d < 0.0005 and d > -0.0005
end

-- The file name of a path: "scripts/main.lua" -> "main.lua".
function base_name(path)
	local from = 1
	for i = 1, #path do
		if path:sub(i, i) == "/" then
			from = i + 1
		end
	end
	return path:sub(from)
end

-- The make() call that put `asset` at exactly (x, y, z), or nil. `e` is the
-- entity from app.ents, for its stamp; it may be nil.
function source_find(asset, x, y, z, e)
	local found = nil
	local stamped = nil
	local gap = 0
	local count = 0
	local out = { n = 0 }
	for f = 1, F.n do
		local path = F.list[f]
		if is_script(path) and path:sub(1, 8) == "scripts/" then
			if path == E.file then
				for li = 1, B.n do
					scan_line(B.lines[li], path, li, out)
				end
			else
				local text = app.read(path)
				if text ~= nil then
					local li = 1
					local start = 1
					for i = 1, #text do
						local c = text:sub(i, i)
						if c == "\n" then
							local line = text:sub(start, i - 1)
							scan_line(line, path, li, out)
							li = li + 1
							start = i + 1
						end
					end
				end
			end
		end
	end
	for i = 1, out.n do
		local r = out[i]
		if r.asset == asset and near(r.v1, x) and near(r.v2, y) and near(r.v3, z) then
			count = count + 1
			found = r
			if e ~= nil and e.file ~= nil and r.line == e.line then
				local name = base_name(r.file)
				if name == e.file then
					-- two calls on the stamped line: the nearer column wins
					local d = r.at - e.col
					if d < 0 then
						d = -d
					end
					if stamped == nil or d < gap then
						stamped = r
						gap = d
					end
				end
			end
		end
	end
	if stamped ~= nil then
		return stamped
	end
	if count == 1 then
		return found
	end
	return nil
end

-- Swap the three numbers of a found call for a new position, in the open
-- buffer or straight in the file. Written without reloading: the running
-- entity is already where the gizmo put it.
function source_write(src, x, y, z)
	local sx = fmt_num(x)
	local sy = fmt_num(y)
	local sz = fmt_num(z)
	local vals = { sx, sy, sz }
	if src.file == E.file then
		local line = B.lines[src.line]
		line = patch_numbers(line, src, vals)
		undo_mark("")
		B.lines[src.line] = line
		touch()
		local all = buf_text()
		local ok = app.write(E.file, all)
		if ok then
			E.dirty = false
		end
		return ok
	end
	local text = app.read(src.file)
	if text == nil then
		return false
	end
	local out = ""
	local li = 1
	local start = 1
	for i = 1, #text do
		local c = text:sub(i, i)
		if c == "\n" then
			local line = text:sub(start, i - 1)
			if li == src.line then
				line = patch_numbers(line, src, vals)
			end
			out = out .. line
			out = out .. "\n"
			li = li + 1
			start = i + 1
		end
	end
	local rest = text:sub(start)
	out = out .. rest
	return app.write(src.file, out)
end

-- Replace from the last number back, so earlier columns stay where they were.
function patch_numbers(line, src, vals)
	local k = 3
	while k >= 1 do
		local ks = tostring(k)
		local c = src["c" .. ks]
		local e = src["e" .. ks]
		local a = line:sub(1, c - 1)
		local b = line:sub(e + 1)
		a = a .. vals[k]
		line = a .. b
		k = k - 1
	end
	return line
end
