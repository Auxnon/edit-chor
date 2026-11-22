-- Vim keys (F3 switches them on and off).
--
-- Normal mode: h j k l, w b e, 0 ^ $, gg G, counts; i a I A o O; x, r, J;
-- d c y with w e b $ 0 or doubled (dd cc yy), D C; p P; u and ctrl+r;
-- ctrl+a / ctrl+x add to the number or flip the boolean at or after the
-- cursor; / searches, n N repeat; :w :q :wq :<line>.
-- Insert mode is the plain editor until escape.

function vim_init()
	VI.ins = false
	VI.pend = ""
	VI.count = ""
	VI.reg = ""
	VI.reg_line = false
	VI.cmd = nil
	VI.find = ""
end

function vim_count()
	local n = 1
	if VI.count ~= "" then
		n = tonumber(VI.count)
	end
	VI.count = ""
	return n
end

function vim_key(k, ctrl, shift)
	if VI.cmd ~= nil then
		if k == "enter" then
			vim_run()
		elseif k == "escape" then
			VI.cmd = nil
		elseif k == "back" then
			VI.cmd = VI.cmd:sub(1, #VI.cmd - 1)
			if VI.cmd == "" then
				VI.cmd = nil
			end
		end
		return
	end
	if VI.ins then
		if k == "escape" then
			VI.ins = false
			if E.cx > 1 then
				E.cx = E.cx - 1
			end
			B.last_kind = ""
			cursor_clamp()
		else
			plain_key(k, ctrl, shift)
		end
		return
	end
	if ctrl then
		if k == "a" then
			undo_mark("")
			local n = vim_count()
			bump(n)
		elseif k == "x" then
			undo_mark("")
			local n = vim_count()
			bump(-n)
		elseif k == "r" then
			buf_redo()
		elseif k == "d" then
			buf_move(0, E.body // 2)
		elseif k == "u" then
			buf_move(0, -(E.body // 2))
		end
		return
	end
	if k == "escape" then
		VI.pend = ""
		VI.count = ""
	elseif k == "up" then
		buf_move(0, -1)
	elseif k == "down" or k == "enter" then
		buf_move(0, 1)
	elseif k == "left" or k == "back" then
		buf_move(-1, 0)
	elseif k == "right" then
		buf_move(1, 0)
	elseif k == "pageup" then
		buf_move(0, -E.body)
	elseif k == "pagedown" then
		buf_move(0, E.body)
	elseif k == "home" then
		E.cx = 1
		cursor_clamp()
	elseif k == "end" then
		E.cx = #B.lines[E.cy]
		cursor_clamp()
	end
end

function vim_text(s)
	for i = 1, #s do
		local c = s:sub(i, i)
		if VI.cmd ~= nil then
			VI.cmd = VI.cmd .. c
		elseif VI.ins then
			buf_insert(c)
		else
			vim_char(c)
		end
	end
end

-- Enter insert mode. Everything typed until escape is one undo step, as in
-- vim; `marked` says the caller already took the snapshot to undo to.
function vim_insert(marked)
	if not marked then
		undo_mark("")
	end
	VI.ins = true
end

-- Where a motion lands on the cursor's line, from column `from`: the column,
-- or nil when `c` isn't a motion.
function vim_target(c, from)
	local line = B.lines[E.cy]
	local len = #line
	local i = from
	if c == "w" then
		if i > len then
			return len + 1
		end
		local ch = line:sub(i, i)
		local first = is_word(ch)
		local blank = ch == " " or ch == "\t"
		while i <= len and not blank do
			ch = line:sub(i, i)
			if is_word(ch) ~= first or ch == " " or ch == "\t" then
				break
			end
			i = i + 1
		end
		while i <= len do
			ch = line:sub(i, i)
			if ch ~= " " and ch ~= "\t" then
				break
			end
			i = i + 1
		end
		return i
	elseif c == "e" then
		i = i + 1
		while i <= len do
			local ch = line:sub(i, i)
			if ch ~= " " and ch ~= "\t" then
				break
			end
			i = i + 1
		end
		if i > len then
			return len
		end
		local ch = line:sub(i, i)
		local first = is_word(ch)
		while i < len do
			local nx = line:sub(i + 1, i + 1)
			if is_word(nx) ~= first or nx == " " or nx == "\t" then
				break
			end
			i = i + 1
		end
		return i
	elseif c == "b" then
		i = i - 1
		while i >= 1 do
			local ch = line:sub(i, i)
			if ch ~= " " and ch ~= "\t" then
				break
			end
			i = i - 1
		end
		if i < 1 then
			return 1
		end
		local ch = line:sub(i, i)
		local first = is_word(ch)
		while i > 1 do
			local pv = line:sub(i - 1, i - 1)
			if is_word(pv) ~= first or pv == " " or pv == "\t" then
				break
			end
			i = i - 1
		end
		return i
	elseif c == "$" then
		return len + 1
	elseif c == "0" then
		return 1
	elseif c == "^" then
		local ind = indent_of(line)
		return #ind + 1
	end
	return nil
end

-- d, c or y over columns a..b (inclusive) of the cursor's line.
function vim_span(op, a, b)
	local line = B.lines[E.cy]
	if b < a then
		return
	end
	VI.reg = line:sub(a, b)
	VI.reg_line = false
	if op == "y" then
		E.cx = a
	else
		buf_replace(a, b, "")
		E.cx = a
		if op == "c" then
			vim_insert(true)
		end
	end
	E.want = E.cx
	cursor_clamp()
end

-- dd, cc, yy over n lines.
function vim_lines(op, n)
	local last = E.cy + n - 1
	if last > B.n then
		last = B.n
	end
	local text = ""
	for i = E.cy, last do
		text = text .. B.lines[i]
		text = text .. "\n"
	end
	VI.reg = text
	VI.reg_line = true
	if op == "y" then
		return
	end
	if op == "c" then
		local ind = indent_of(B.lines[E.cy])
		for i = E.cy + 1, last do
			line_remove(E.cy + 1)
		end
		B.lines[E.cy] = ind
		E.cx = #ind + 1
		vim_insert(true)
	else
		for i = E.cy, last do
			line_remove(E.cy)
		end
		E.cx = 1
	end
	touch()
	E.want = E.cx
	cursor_clamp()
end

function vim_paste(after)
	if VI.reg == "" then
		return
	end
	undo_mark("")
	if VI.reg_line then
		local at = E.cy
		if after then
			at = E.cy + 1
		end
		local start = 1
		local text = VI.reg
		local row = at
		for i = 1, #text do
			local c = text:sub(i, i)
			if c == "\n" then
				local l = text:sub(start, i - 1)
				line_insert(row, l)
				row = row + 1
				start = i + 1
			end
		end
		E.cy = at
		E.cx = 1
		touch()
	else
		if after and #B.lines[E.cy] > 0 then
			E.cx = E.cx + 1
		end
		buf_insert(VI.reg)
		E.cx = E.cx - 1
	end
	E.want = E.cx
	cursor_clamp()
end

function vim_char(c)
	-- a count, except a leading 0, which is the motion
	if is_digit(c) and (c ~= "0" or VI.count ~= "") and VI.pend ~= "r" then
		VI.count = VI.count .. c
		return
	end
	local pend = VI.pend
	VI.pend = ""
	if pend == "r" then
		local line = B.lines[E.cy]
		if E.cx <= #line then
			undo_mark("")
			buf_replace(E.cx, E.cx, c)
		end
		VI.count = ""
		return
	end
	if pend == "g" then
		if c == "g" then
			local had = VI.count ~= ""
			local n = vim_count()
			if not had then
				n = 1
			end
			E.cy = n
			E.cx = 1
			cursor_clamp()
		end
		VI.count = ""
		return
	end
	if pend == "d" or pend == "c" or pend == "y" then
		local n = vim_count()
		if pend ~= "y" then
			undo_mark("")
		end
		if c == pend then
			vim_lines(pend, n)
			return
		end
		local to = E.cx
		for i = 1, n do
			local t = vim_target(c, to)
			if t == nil then
				return
			end
			to = t
		end
		-- cw stops at the end of the word, as vim's does
		if pend == "c" and c == "w" then
			local line = B.lines[E.cy]
			while to > E.cx + 1 do
				local ch = line:sub(to - 1, to - 1)
				if ch ~= " " and ch ~= "\t" then
					break
				end
				to = to - 1
			end
		end
		if to >= E.cx then
			if c == "e" then
				to = to + 1
			end
			vim_span(pend, E.cx, to - 1)
		else
			vim_span(pend, to, E.cx - 1)
		end
		return
	end

	local counted = VI.count ~= ""
	local n = vim_count()
	if c == "h" then
		buf_move(-n, 0)
	elseif c == "l" then
		buf_move(n, 0)
	elseif c == "j" then
		buf_move(0, n)
	elseif c == "k" then
		buf_move(0, -n)
	elseif c == "w" or c == "b" or c == "e" or c == "$" or c == "0" or c == "^" then
		for i = 1, n do
			local line = B.lines[E.cy]
			local t = vim_target(c, E.cx)
			if c == "w" and t > #line and E.cy < B.n then
				E.cy = E.cy + 1
				local ind = indent_of(B.lines[E.cy])
				t = #ind + 1
			elseif c == "b" and E.cx == 1 and E.cy > 1 then
				E.cy = E.cy - 1
				t = #B.lines[E.cy]
			end
			E.cx = t
		end
		E.want = E.cx
		cursor_clamp()
	elseif c == "G" then
		E.cy = B.n
		if counted then
			E.cy = n
		end
		E.cx = 1
		cursor_clamp()
	elseif c == "i" then
		vim_insert(false)
	elseif c == "a" then
		vim_insert(false)
		if #B.lines[E.cy] > 0 then
			E.cx = E.cx + 1
		end
	elseif c == "I" then
		local ind = indent_of(B.lines[E.cy])
		E.cx = #ind + 1
		vim_insert(false)
	elseif c == "A" then
		E.cx = #B.lines[E.cy] + 1
		vim_insert(false)
	elseif c == "o" then
		vim_insert(false)
		E.cx = #B.lines[E.cy] + 1
		buf_newline()
	elseif c == "O" then
		vim_insert(false)
		local ind = indent_of(B.lines[E.cy])
		line_insert(E.cy, ind)
		E.cx = #ind + 1
		touch()
	elseif c == "x" then
		local line = B.lines[E.cy]
		local to = E.cx + n - 1
		if to > #line then
			to = #line
		end
		undo_mark("")
		vim_span("d", E.cx, to)
	elseif c == "D" then
		undo_mark("")
		vim_span("d", E.cx, #B.lines[E.cy])
	elseif c == "C" then
		undo_mark("")
		local len = #B.lines[E.cy]
		if E.cx <= len then
			vim_span("c", E.cx, len)
		else
			vim_insert(true)
		end
	elseif c == "J" then
		if E.cy < B.n then
			undo_mark("")
			local a = B.lines[E.cy]
			local b = B.lines[E.cy + 1]
			local ind = indent_of(b)
			b = b:sub(#ind + 1)
			E.cx = #a + 1
			a = a .. " "
			B.lines[E.cy] = a .. b
			line_remove(E.cy + 1)
			touch()
		end
	elseif c == "p" then
		vim_paste(true)
	elseif c == "P" then
		vim_paste(false)
	elseif c == "u" then
		buf_undo()
	elseif c == ":" or c == "/" then
		VI.cmd = c
	elseif c == "n" then
		vim_search(1)
	elseif c == "N" then
		vim_search(-1)
	elseif c == "d" or c == "c" or c == "y" or c == "g" or c == "r" then
		VI.pend = c
		if n > 1 then
			VI.count = tostring(n)
		end
		return
	end
	cursor_clamp()
end

-- The column `part` starts at in `s`, at or after `from`, or nil.
function find_in(s, part, from)
	local n = #part
	if n == 0 then
		return nil
	end
	for i = from, #s - n + 1 do
		if s:sub(i, i + n - 1) == part then
			return i
		end
	end
	return nil
end

function vim_search(dir)
	if VI.find == "" then
		return
	end
	local li = E.cy
	local from = E.cx + 1
	for step = 0, B.n do
		local at = nil
		if dir > 0 then
			at = find_in(B.lines[li], VI.find, from)
		else
			-- the last match before the cursor on this line
			local stop = #B.lines[li] + 1
			if step == 0 then
				stop = E.cx
			end
			local i = find_in(B.lines[li], VI.find, 1)
			while i ~= nil and i < stop do
				at = i
				i = find_in(B.lines[li], VI.find, i + 1)
			end
		end
		if at ~= nil then
			E.cy = li
			E.cx = at
			E.want = at
			cursor_clamp()
			return
		end
		li = li + dir
		if li > B.n then
			li = 1
		end
		if li < 1 then
			li = B.n
		end
		from = 1
	end
	say("not found: " .. VI.find)
end

-- Run the command line: ":w", ":q", ":wq", ":12", or "/text".
function vim_run()
	local cmd = VI.cmd
	VI.cmd = nil
	local head = cmd:sub(1, 1)
	local rest = cmd:sub(2)
	if head == "/" then
		VI.find = rest
		vim_search(1)
		return
	end
	if rest == "w" then
		save_file()
	elseif rest == "q" then
		if E.dirty then
			say("unsaved changes: :w first, or :q! to drop them")
		else
			pane_close()
		end
	elseif rest == "q!" then
		pane_close()
	elseif rest == "wq" or rest == "x" then
		save_file()
		pane_close()
	else
		local n = tonumber(rest)
		if n ~= nil then
			E.cy = flr(n)
			E.cx = 1
			cursor_clamp()
		else
			say("not a command: " .. rest)
		end
	end
end
