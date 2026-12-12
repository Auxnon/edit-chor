-- The text being edited: B.lines[1..B.n], the cursor (E.cy, E.cx) and undo.
--
-- Lines are never removed from the table (silt's table deletes misbehave): a
-- delete shifts the rest down and lowers B.n, and everything reads B.n rather
-- than #B.lines. E.cx is a character index from 1, and may sit one past the
-- end of its line. E.ver goes up on every change, which is what tells the
-- highlighter its tokens are stale.

function buf_init()
	B.lines = { "" }
	B.n = 1
	B.undo = {}
	B.un = 0 -- snapshots held
	B.at = 0 -- how many are behind the current state (redo sits above)
	B.last_kind = ""
	B.last_frame = 0
	B.words = {}
	local set = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_"
	for i = 1, #set do
		local c = set:sub(i, i)
		B.words[c] = true
	end
end

function is_word(c)
	return B.words[c] == true
end

function touch()
	E.ver = E.ver + 1
	E.dirty = true
	flash_drop()
	E.redraw = true
end

-- Split on newlines by hand: silt has no gmatch.
function buf_set(text)
	B.n = 0
	local start = 1
	local len = #text
	local i = 1
	while i <= len do
		local c = text:sub(i, i)
		if c == "\n" then
			B.n = B.n + 1
			local l = text:sub(start, i - 1)
			B.lines[B.n] = l
			start = i + 1
		end
		i = i + 1
	end
	if start <= len then
		B.n = B.n + 1
		local l = text:sub(start, len)
		B.lines[B.n] = l
	end
	if B.n == 0 then
		B.n = 1
		B.lines[1] = ""
	end
	E.ver = E.ver + 1
end

function buf_text()
	local out = ""
	for i = 1, B.n do
		out = out .. B.lines[i]
		out = out .. "\n"
	end
	return out
end

function line_insert(at, s)
	local i = B.n
	while i >= at do
		B.lines[i + 1] = B.lines[i]
		i = i - 1
	end
	B.lines[at] = s
	B.n = B.n + 1
end

function line_remove(at)
	for i = at, B.n - 1 do
		B.lines[i] = B.lines[i + 1]
	end
	B.n = B.n - 1
	if B.n < 1 then
		B.n = 1
		B.lines[1] = ""
	end
end

-- Keep the cursor on a real line, and a real column for the current mode: vim's
-- normal mode sits on a character, everything else may sit past the last one.
function cursor_clamp()
	if E.cy > B.n then
		E.cy = B.n
	end
	if E.cy < 1 then
		E.cy = 1
	end
	local max = #B.lines[E.cy] + 1
	if E.mode == "vim" and VI.ins == false and max > 1 then
		max = max - 1
	end
	if E.cx > max then
		E.cx = max
	end
	if E.cx < 1 then
		E.cx = 1
	end
	scroll_to_cursor()
end

function scroll_to_cursor()
	if E.cy < E.top then
		E.top = E.cy
	end
	if E.cy > E.top + E.body - 1 then
		E.top = E.cy - E.body + 1
	end
	if E.top < 1 then
		E.top = 1
	end
	local line = B.lines[E.cy]
	local d = disp_col(line, E.cx)
	local width = text_cols()
	if d < E.left then
		E.left = d
	end
	if d > E.left + width - 2 then
		E.left = d - width + 2
	end
	if E.left < 0 then
		E.left = 0
	end
	E.redraw = true
end

-- Insert text at the cursor; newlines split the line.
function buf_insert(s)
	local line = B.lines[E.cy]
	local head = line:sub(1, E.cx - 1)
	local tail = line:sub(E.cx)
	local start = 1
	local len = #s
	local i = 1
	while i <= len do
		local c = s:sub(i, i)
		if c == "\n" then
			local piece = s:sub(start, i - 1)
			B.lines[E.cy] = head .. piece
			E.cy = E.cy + 1
			line_insert(E.cy, "")
			head = ""
			start = i + 1
		end
		i = i + 1
	end
	local rest = s:sub(start, len)
	head = head .. rest
	B.lines[E.cy] = head .. tail
	E.cx = #head + 1
	E.want = E.cx
	touch()
	cursor_clamp()
end

function indent_of(line)
	local i = 1
	while i <= #line do
		local c = line:sub(i, i)
		if c ~= " " and c ~= "\t" then
			break
		end
		i = i + 1
	end
	return line:sub(1, i - 1)
end

-- Enter: split the line and carry its indent down.
function buf_newline()
	local ind = indent_of(B.lines[E.cy])
	if #ind >= E.cx then
		ind = ind:sub(1, E.cx - 1)
	end
	local s = "\n" .. ind
	buf_insert(s)
end

function buf_backspace()
	local line = B.lines[E.cy]
	if E.cx > 1 then
		local a = line:sub(1, E.cx - 2)
		local b = line:sub(E.cx)
		B.lines[E.cy] = a .. b
		E.cx = E.cx - 1
	elseif E.cy > 1 then
		local prev = B.lines[E.cy - 1]
		E.cx = #prev + 1
		B.lines[E.cy - 1] = prev .. line
		line_remove(E.cy)
		E.cy = E.cy - 1
	else
		return
	end
	E.want = E.cx
	touch()
	cursor_clamp()
end

function buf_delete()
	local line = B.lines[E.cy]
	if E.cx <= #line then
		local a = line:sub(1, E.cx - 1)
		local b = line:sub(E.cx + 1)
		B.lines[E.cy] = a .. b
	elseif E.cy < B.n then
		B.lines[E.cy] = line .. B.lines[E.cy + 1]
		line_remove(E.cy + 1)
	else
		return
	end
	touch()
	cursor_clamp()
end

-- Replace columns from..to (inclusive) of the cursor's line.
function buf_replace(from, to, s)
	local line = B.lines[E.cy]
	local a = line:sub(1, from - 1)
	local b = line:sub(to + 1)
	a = a .. s
	B.lines[E.cy] = a .. b
	touch()
end

function buf_move(dx, dy)
	if dy ~= 0 then
		E.cy = E.cy + dy
		E.cx = E.want
	end
	if dx ~= 0 then
		E.cx = E.cx + dx
		local len = #B.lines[E.cy]
		if E.cx < 1 and E.cy > 1 and E.mode ~= "vim" then
			E.cy = E.cy - 1
			E.cx = #B.lines[E.cy] + 1
		elseif E.cx > len + 1 and E.cy < B.n and E.mode ~= "vim" then
			E.cy = E.cy + 1
			E.cx = 1
		end
		cursor_clamp()
		E.want = E.cx
	end
	cursor_clamp()
end

-- Undo keeps whole-buffer snapshots: simple, and a script is small. A run of
-- the same kind of edit (typing, deleting) within a second is one step.
function undo_mark(kind)
	if kind == B.last_kind and E.frame - B.last_frame < 60 and kind ~= "" then
		B.last_frame = E.frame
		return
	end
	B.last_kind = kind
	B.last_frame = E.frame
	local t = buf_text()
	local snap = { text = t, cy = E.cy, cx = E.cx }
	B.at = B.at + 1
	B.undo[B.at] = snap
	B.un = B.at
	if B.at > 200 then
		for i = 1, 100 do
			B.undo[i] = B.undo[i + 100]
		end
		B.at = B.at - 100
		B.un = B.at
	end
end

function undo_restore(snap)
	buf_set(snap.text)
	E.cy = snap.cy
	E.cx = snap.cx
	E.want = E.cx
	B.last_kind = ""
	touch()
	cursor_clamp()
end

function buf_undo()
	if B.at < 1 then
		say("nothing to undo")
		return
	end
	-- keep where we are, so redo can come back to it
	if B.at == B.un then
		local t = buf_text()
		local now = { text = t, cy = E.cy, cx = E.cx }
		B.undo[B.at + 1] = now
		B.un = B.at + 1
	end
	local snap = B.undo[B.at]
	B.at = B.at - 1
	undo_restore(snap)
end

function buf_redo()
	if B.at + 2 > B.un then
		say("nothing to redo")
		return
	end
	B.at = B.at + 1
	local snap = B.undo[B.at + 1]
	undo_restore(snap)
end

-- Tabs stay in the file and show as TAB_W spaces. Fixed width, not tab stops,
-- so the two directions of this mapping can't disagree.
function disp_col(line, cx)
	local d = 0
	local stop = cx - 1
	if stop > #line then
		stop = #line
	end
	for i = 1, stop do
		local c = line:sub(i, i)
		if c == "\t" then
			d = d + TAB_W
		else
			d = d + 1
		end
	end
	return d
end

-- The insertion point at display column `want` (from 0).
function col_from_disp(line, want)
	local d = 0
	for i = 1, #line do
		local c = line:sub(i, i)
		local w = 1
		if c == "\t" then
			w = TAB_W
		end
		if d + w > want then
			return i
		end
		d = d + w
	end
	return #line + 1
end

function expand(line)
	local out = ""
	local start = 1
	for i = 1, #line do
		local c = line:sub(i, i)
		if c == "\t" then
			local piece = line:sub(start, i - 1)
			out = out .. piece
			out = out .. "    "
			start = i + 1
		end
	end
	if start == 1 then
		return line
	end
	local rest = line:sub(start)
	return out .. rest
end
