-- After a save that only swapped function bodies: show which ones, by a
-- tint over their lines and a bar down their left edge that fade away.

FLASH_T = 100 -- frames it lasts
FLASH_BG = { "14262C", "152A33", "17303B", "183642" } -- faint to full
FLASH_BAR = { "2B5A55", "3F8A78", "5DBB98", "8E9" }

-- The column `needle` starts at in `line`, as plain text, or nil.
function plain_at(line, needle)
	local n = #needle
	local last = #line - n + 1
	for i = 1, last do
		if line:sub(i, i + n - 1) == needle then
			return i
		end
	end
	return nil
end

-- Where function `name` is in the buffer: its first and last line, or nil.
-- The end is the first `end` at the indent the function started at.
function scope_of(name)
	local a = "function " .. name
	local b = name .. " = function"
	for li = 1, B.n do
		local line = B.lines[li]
		local at = plain_at(line, a)
		local ok = false
		if at ~= nil then
			-- not a longer name that starts the same
			local after = line:sub(at + #a, at + #a)
			ok = after == "(" or after == " " or after == ""
		elseif plain_at(line, b) ~= nil then
			ok = true
		end
		if ok then
			local indent = 0
			while indent < #line do
				local c = line:sub(indent + 1, indent + 1)
				if c ~= " " and c ~= "\t" then
					break
				end
				indent = indent + 1
			end
			local lead = line:sub(1, indent)
			lead = lead .. "end"
			for lj = li + 1, B.n do
				local l2 = B.lines[lj]
				if l2:sub(1, #lead) == lead then
					local nx = l2:sub(#lead + 1, #lead + 1)
					if nx == "" or nx == " " or nx == ")" or nx == "," or nx == ";" then
						return li, lj
					end
				end
			end
			return li, li
		end
	end
	return nil, nil
end

function flash_scopes(names)
	E.flash = {}
	local n = 0
	for i = 1, #names do
		local a, b = scope_of(names[i])
		if a ~= nil then
			n = n + 1
			E.flash[n] = { a, b }
		end
	end
	E.flash_n = n
	E.flash_t = 0
	if n > 0 then
		E.flash_t = FLASH_T
		E.redraw = true
	end
end

-- 0 for no flash on this line, else how strong (1..4).
function flash_level(li)
	if E.flash_t == nil or E.flash_t <= 0 then
		return 0
	end
	for i = 1, E.flash_n do
		local f = E.flash[i]
		if li >= f[1] and li <= f[2] then
			local lv = (E.flash_t * 4 + FLASH_T - 1) // FLASH_T
			if lv > 4 then
				lv = 4
			end
			return lv
		end
	end
	return 0
end

-- Count down, redrawing only when the strength steps.
function flash_tick()
	if E.flash_t == nil or E.flash_t <= 0 then
		return
	end
	local was = (E.flash_t * 4 + FLASH_T - 1) // FLASH_T
	E.flash_t = E.flash_t - 1
	local now = (E.flash_t * 4 + FLASH_T - 1) // FLASH_T
	if now ~= was then
		E.redraw = true
	end
end

-- An edit moves lines: the marks would be on the wrong ones.
function flash_drop()
	if E.flash_t ~= nil and E.flash_t > 0 then
		E.flash_t = 0
		E.redraw = true
	end
end
