-- Plain editing keys (the mode you get without F3), the number/boolean bump
-- both modes share, and saving.

function plain_key(k, ctrl, shift)
	if ctrl then
		if k == "z" then
			if shift then
				buf_redo()
			else
				buf_undo()
			end
		elseif k == "y" then
			buf_redo()
		elseif k == "left" then
			word_back()
		elseif k == "right" then
			word_fwd()
		elseif k == "up" then
			undo_mark("bump")
			bump(1)
		elseif k == "down" then
			undo_mark("bump")
			bump(-1)
		elseif k == "home" then
			E.cy = 1
			E.cx = 1
			cursor_clamp()
		elseif k == "end" then
			E.cy = B.n
			E.cx = #B.lines[B.n] + 1
			cursor_clamp()
		elseif k == "d" then
			undo_mark("line")
			line_remove(E.cy)
			touch()
			cursor_clamp()
		end
		return
	end
	if k == "up" then
		buf_move(0, -1)
	elseif k == "down" then
		buf_move(0, 1)
	elseif k == "left" then
		buf_move(-1, 0)
	elseif k == "right" then
		buf_move(1, 0)
	elseif k == "pageup" then
		buf_move(0, -E.body)
	elseif k == "pagedown" then
		buf_move(0, E.body)
	elseif k == "home" then
		local ind = indent_of(B.lines[E.cy])
		if E.cx == #ind + 1 then
			E.cx = 1
		else
			E.cx = #ind + 1
		end
		E.want = E.cx
		cursor_clamp()
	elseif k == "end" then
		E.cx = #B.lines[E.cy] + 1
		E.want = E.cx
		cursor_clamp()
	elseif k == "back" then
		undo_mark("del")
		buf_backspace()
	elseif k == "del" then
		undo_mark("del")
		buf_delete()
	elseif k == "enter" then
		undo_mark("enter")
		buf_newline()
	elseif k == "tab" then
		undo_mark("type")
		buf_insert("\t")
	elseif k == "escape" then
		side_toggle()
	end
end

function word_fwd()
	local line = B.lines[E.cy]
	local i = E.cx
	if i > #line then
		buf_move(1, 0)
		return
	end
	local c = line:sub(i, i)
	local first = is_word(c)
	while i <= #line do
		c = line:sub(i, i)
		if is_word(c) ~= first then
			break
		end
		i = i + 1
	end
	while i <= #line do
		c = line:sub(i, i)
		if c ~= " " and c ~= "\t" then
			break
		end
		i = i + 1
	end
	E.cx = i
	E.want = i
	cursor_clamp()
end

function word_back()
	local line = B.lines[E.cy]
	local i = E.cx - 1
	if i < 1 then
		buf_move(-1, 0)
		return
	end
	while i >= 1 do
		local c = line:sub(i, i)
		if c ~= " " and c ~= "\t" then
			break
		end
		i = i - 1
	end
	if i >= 1 then
		local c = line:sub(i, i)
		local first = is_word(c)
		while i >= 1 do
			c = line:sub(i, i)
			if is_word(c) ~= first then
				break
			end
			i = i - 1
		end
	end
	E.cx = i + 1
	E.want = E.cx
	cursor_clamp()
end

-- The number at or after column `from` of a line: its first and last column,
-- or nil. A minus sign belongs to it unless it follows a value (a - 1).
function number_at(line, from)
	local i = from
	local len = #line
	-- start inside a number? walk back to its first digit
	while i > 1 do
		local p = line:sub(i - 1, i - 1)
		local here = line:sub(i, i)
		if (is_digit(p) or p == ".") and (is_digit(here) or here == ".") then
			i = i - 1
		else
			break
		end
	end
	while i <= len do
		local c = line:sub(i, i)
		if is_digit(c) then
			local before = ""
			if i > 1 then
				before = line:sub(i - 1, i - 1)
			end
			-- digits inside a name (x2, v3) aren't a number
			if not (is_word(before) and not is_digit(before)) then
				break
			end
			while i <= len do
				c = line:sub(i, i)
				if not is_word(c) then
					break
				end
				i = i + 1
			end
		else
			i = i + 1
		end
	end
	if i > len then
		return nil
	end
	local s = i
	local e = i
	local dot = false
	while e < len do
		local c = line:sub(e + 1, e + 1)
		if is_digit(c) then
			e = e + 1
		elseif c == "." and not dot then
			local after = line:sub(e + 2, e + 2)
			if not is_digit(after) then
				break
			end
			dot = true
			e = e + 1
		else
			break
		end
	end
	if s > 1 then
		local sign = line:sub(s - 1, s - 1)
		if sign == "-" then
			local j = s - 2
			while j >= 1 do
				local c = line:sub(j, j)
				if c ~= " " then
					break
				end
				j = j - 1
			end
			local prev = ""
			if j >= 1 then
				prev = line:sub(j, j)
			end
			if not (is_word(prev) or prev == ")" or prev == "]") then
				s = s - 1
			end
		end
	end
	return s, e
end

function is_digit(c)
	return c >= "0" and c <= "9" and #c == 1
end

-- `true` or `false` at or after column `from`: first and last column, or nil.
function bool_at(line, from)
	local i = from
	-- inside a word? go to its start
	while i > 1 do
		local p = line:sub(i - 1, i - 1)
		if not is_word(p) then
			break
		end
		i = i - 1
	end
	local len = #line
	while i <= len do
		local c = line:sub(i, i)
		if is_word(c) then
			local e = i
			while e < len do
				local n = line:sub(e + 1, e + 1)
				if not is_word(n) then
					break
				end
				e = e + 1
			end
			local w = line:sub(i, e)
			if w == "true" or w == "false" then
				return i, e
			end
			i = e + 1
		else
			i = i + 1
		end
	end
	return nil
end

-- vim's ctrl+a / ctrl+x: add `by` to the number at or after the cursor, or
-- flip the boolean there, whichever comes first. A decimal steps in its last
-- place (0.05 -> 0.06), so tuning a constant keeps its precision.
function bump(by)
	local line = B.lines[E.cy]
	local ns, ne = number_at(line, E.cx)
	local bs, be = bool_at(line, E.cx)
	if bs ~= nil and (ns == nil or bs < ns) then
		local w = line:sub(bs, be)
		local to = "true"
		if w == "true" then
			to = "false"
		end
		buf_replace(bs, be, to)
		E.cx = bs
		E.want = E.cx
		cursor_clamp()
		return true
	end
	if ns == nil then
		say("no number or boolean here")
		return false
	end
	local text = line:sub(ns, ne)
	local places = 0
	for i = 1, #text do
		local c = text:sub(i, i)
		if c == "." then
			places = #text - i
		end
	end
	local v = tonumber(text)
	if v == nil then
		return false
	end
	local out = ""
	if places == 0 then
		local n = flr(v + by + 0.5)
		out = tostring(n)
	else
		local step = by
		for i = 1, places do
			step = step / 10
		end
		local fmt = "%." .. tostring(places)
		fmt = fmt .. "f"
		out = string.format(fmt, v + step)
	end
	buf_replace(ns, ne, out)
	E.cx = ns + #out - 1
	E.want = E.cx
	cursor_clamp()
	return true
end

-- Save: write the file and let the engine reload as little as it can.
function save_file()
	if E.file == nil then
		return
	end
	local text = buf_text()
	if app.swap == nil then
		-- an older engine: write and reload the lot
		local ok = app.write(E.file, text)
		if ok then
			E.dirty = false
			app.reload()
			pane_restore()
			say("saved, app reloaded")
		else
			say("could not write " .. E.file)
		end
		return
	end
	local r = app.swap(E.file, text)
	if r == nil then
		say("could not write " .. E.file)
		return
	end
	if r.kind == "err" then
		-- written, but the app keeps what it had
		E.dirty = false
		say("saved, not applied: " .. r.msg)
	elseif r.kind == "fn" then
		E.dirty = false
		local list = ""
		for i = 1, #r.names do
			if i > 1 then
				list = list .. ", "
			end
			list = list .. r.names[i]
		end
		flash_scopes(r.names)
		say("swapped " .. list)
	elseif r.kind == "root" then
		-- the engine reloaded the app and kept the pane as it was
		E.dirty = false
		say("app reloaded: " .. r.msg)
	else
		E.dirty = false
		say("saved")
	end
	names_load()
	lint_now()
end
