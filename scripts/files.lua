-- The file list down the left side: the edited app's files (app.list), scripts
-- first since they're what you came for. Up/down pick, enter or a click opens,
-- f2 or escape goes back to the text.

function files_init()
	F.list = {}
	F.n = 0
	F.sel = 1
	F.top = 1
	F.ask = nil
	F.text_ext = {
		lua = true, silt = true, txt = true, md = true, json = true,
		toml = true, wgsl = true, glsl = true, csv = true,
	}
end

function ext_of(path)
	local i = #path
	while i >= 1 do
		local c = path:sub(i, i)
		if c == "." then
			return path:sub(i + 1)
		end
		if c == "/" then
			break
		end
		i = i - 1
	end
	return ""
end

function files_load()
	local all = app.list()
	F.n = 0
	-- two passes: scripts, then everything else
	for pass = 1, 2 do
		for i = 1, #all do
			local p = all[i]
			local script = p:sub(1, 8) == "scripts/"
			if (pass == 1) == script then
				F.n = F.n + 1
				F.list[F.n] = p
			end
		end
	end
	if F.sel > F.n then
		F.sel = F.n
	end
	if F.sel < 1 then
		F.sel = 1
	end
	for i = 1, F.n do
		if F.list[i] == E.file then
			F.sel = i
		end
	end
end

-- The script to open first: main, or failing that the first one there is.
function files_first_script()
	local first = nil
	for i = 1, F.n do
		local p = F.list[i]
		if is_script(p) and p:sub(1, 8) == "scripts/" then
			if p == "scripts/main.lua" or p == "scripts/main.silt" then
				return p
			end
			if first == nil and p ~= "scripts/ignore.lua" then
				first = p
			end
		end
	end
	return first
end

function file_open(path)
	local ext = ext_of(path)
	if F.text_ext[ext] ~= true then
		say(path .. " isn't text")
		return false
	end
	if E.dirty and F.ask ~= path then
		F.ask = path
		say("unsaved changes: ctrl+s saves, enter again drops them")
		return false
	end
	F.ask = nil
	local text = app.read(path)
	if text == nil then
		say("could not read " .. path)
		return false
	end
	E.file = path
	buf_set(text)
	B.un = 0
	B.at = 0
	B.last_kind = ""
	E.cy = 1
	E.cx = 1
	E.want = 1
	E.top = 1
	E.left = 0
	E.dirty = false
	HL.ver = -1
	HL.lint_ver = -1
	HL.problem = {}
	lex_now()
	lint_now()
	E.redraw = true
	return true
end

function files_key(k, ctrl, shift)
	if k == "up" then
		F.sel = F.sel - 1
	elseif k == "down" then
		F.sel = F.sel + 1
	elseif k == "pageup" then
		F.sel = F.sel - E.body
	elseif k == "pagedown" then
		F.sel = F.sel + E.body
	elseif k == "enter" then
		files_pick()
	elseif k == "escape" then
		side_toggle()
	elseif k == "f5" then
		files_load()
		say("listed again")
	end
	if F.sel > F.n then
		F.sel = F.n
	end
	if F.sel < 1 then
		F.sel = 1
	end
	if F.sel < F.top then
		F.top = F.sel
	end
	if F.sel > F.top + E.body - 1 then
		F.top = F.sel - E.body + 1
	end
end

function files_pick()
	local p = F.list[F.sel]
	if p == nil then
		return
	end
	if file_open(p) then
		E.focus = "text"
		E.side = false
	end
end

function files_click(row)
	local i = F.top + row - 1
	if i < 1 or i > F.n then
		return
	end
	E.focus = "files"
	if F.sel == i then
		files_pick()
	else
		F.sel = i
	end
end

function files_draw()
	local w = SIDE_W * CW
	CV:rect(0, CH, w, E.body * CH, C.side)
	CV:rect(w - 1, CH, 1, E.body * CH, C.edge)
	for row = 1, E.body do
		local i = F.top + row - 1
		if i <= F.n then
			local p = F.list[i]
			local y = row * CH
			local c = C.hint
			if is_script(p) then
				c = C.text
			end
			if p == E.file then
				c = C.kind[6]
			end
			if i == F.sel then
				local bar = C.bar
				if E.focus == "files" then
					bar = "335"
				end
				CV:rect(0, y, w - 1, CH, bar)
			end
			-- scripts drop their folder; the rest keep it, cut to fit
			local name = p
			if p:sub(1, 8) == "scripts/" then
				name = p:sub(9)
			end
			if #name > SIDE_W - 2 then
				name = name:sub(#name - SIDE_W + 3)
			end
			put(name, 4, y + 1, c)
		end
	end
end

-- Open "path:line" (or just a path): another tool sending the source editor
-- to the code behind what it was editing (app.tool('edit', where)). The path
-- may be only the file's name, as an entity's `file` is (`main.lua`).
function goto_where(where)
	local path = where
	local line = nil
	local i = #where
	while i > 0 do
		local c = where:sub(i, i)
		if c == ":" then
			line = tonumber(where:sub(i + 1))
			if line ~= nil then
				path = where:sub(1, i - 1)
			end
			break
		end
		if c < "0" or c > "9" then
			break
		end
		i = i - 1
	end
	files_load()
	local found = nil
	for j = 1, F.n do
		local p = F.list[j]
		if p == path or p:sub(-#path - 1) == "/" .. path then
			found = p
			break
		end
	end
	if found == nil then
		say("no file " .. path .. " in the app")
		return false
	end
	if E.file ~= found and not file_open(found) then
		return false
	end
	E.focus = "text"
	E.side = false
	if line ~= nil then
		E.cy = line
		E.cx = 1
		E.want = 1
		-- the line in the middle of the pane, not at its edge
		E.top = line - E.body // 2
		if E.top < 1 then
			E.top = 1
		end
	end
	cursor_clamp()
	E.redraw = true
	return true
end
