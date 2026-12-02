-- Being closed by the engine, and waking up again.
--
-- The engine calls close() when the app under the editor is about to be
-- dropped: the window is closing, another app is loading, the console said
-- load, exit or reset. True lets it go ahead. With unsaved changes the editor
-- says false, asks, and closes itself (app.close) once that is settled; the
-- engine then carries on with what it was doing. app.stay() calls it off.
--
-- wake() comes when the editor is shown again after sleeping (its own key
-- only puts it away), and when the app reloaded under it: either way the
-- engine may have dropped the pane's models.

LEAVE_W = 28 -- the question's width in columns
LEAVE_KEYS = { "save", "drop", "back" }

function close()
	if E.ready ~= true or not E.dirty then
		return true
	end
	E.leaving = true
	E.redraw = true
	return false
end

function wake()
	if E.ready ~= true then
		return
	end
	pane_restore()
end

-- Where the question sits on the pane, in pixels.
function leave_box()
	local w = LEAVE_W * CW
	local h = CH * 5
	local x = (P.w - w) // 2
	local y = (P.h - h) // 2
	return x, y, w, h
end

-- The left edge and width of button i.
function leave_button(i)
	local x = leave_box()
	local bw = 8 * CW
	return x + CW + (i - 1) * (bw + CW), bw
end

function leave_draw()
	local x, y, w, h = leave_box()
	CF:rect(x - 2, y - 2, w + 4, h + 4, C.dirty)
	CF:rect(x, y, w, h, C.bar)
	put("unsaved changes (o_o)", x + CW, y + CH // 2, C.text)
	for i = 1, #LEAVE_KEYS do
		local bx, bw = leave_button(i)
		local word = LEAVE_KEYS[i]
		local first = word:sub(1, 1)
		CF:rect(bx, y + CH * 3 - 2, bw, CH + 3, C.pop_on)
		put(first .. ":" .. word, bx + CW, y + CH * 3, C.text)
	end
end

function leave_save()
	save_file()
	if E.dirty then
		-- it said why; the question stays up
		return
	end
	E.leaving = false
	pane_close()
end

function leave_drop()
	E.leaving = false
	E.dirty = false
	pane_close()
end

function leave_stay()
	E.leaving = false
	app.stay()
	say("staying")
end

function leave_pick(i)
	E.redraw = true
	if i == 1 then
		leave_save()
	elseif i == 2 then
		leave_drop()
	else
		leave_stay()
	end
end

-- A key or a typed letter while the question is up.
function leave_key(k)
	local c = k:sub(1, 1)
	if k == "enter" or k == "s" then
		leave_pick(1)
	elseif k == "d" then
		leave_pick(2)
	elseif k == "escape" or c == "c" or c == "b" then
		leave_pick(3)
	end
end

function leave_click(px, py)
	local x, y = leave_box()
	if py < y + CH * 3 - 2 or py > y + CH * 4 + 1 then
		return
	end
	for i = 1, #LEAVE_KEYS do
		local bx, bw = leave_button(i)
		if px >= bx and px < bx + bw then
			leave_pick(i)
			return
		end
	end
end
