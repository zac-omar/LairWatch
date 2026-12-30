-- LairWatch (1.28.08): edit mode, like the game's own in later expansions. A grid over the screen,
-- a box over each of Lair Watch's frames that you drag to move it (it snaps to the grid, the
-- screen's middle and edges, and the other boxes' edges and middles; hold Shift not to snap), a grip
-- on the windows' corner to resize them, and a small panel for the one you picked: its size, a
-- nudge of one unit each way, and back to its own place. /lairs edit, a key in Key Bindings, or the
-- button on the General page. Esc or Done leaves it. Locks don't hold in edit mode.
--
-- Where a frame stands is worked out from its anchors (GetPoint, its size and scale), not from
-- GetLeft, so a frame that is hidden right now still gets its box. A move is kept in the frame's own
-- place setting (panelPos, meterPos ...) with its own anchor point, so it still grows the way it did.

LairWatch = LairWatch or {};
local LW = LairWatch;
local ED = {};
LW.edit = ED;

local floor, max, min, abs = math.floor, math.max, math.min, math.abs;
local getn = table.getn;

local FONT = "Fonts\\FRIZQT__.TTF";
local WHITE = "Interface\\Buttons\\WHITE8X8";
local GRIP = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up";
local GRIP_DOWN = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down";
local GRIP_HL = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight";
ED.SNAP = 8;          -- how near (screen units) an edge must come to a line to snap to it
ED.GRID_LO, ED.GRID_HI = 16, 128;

local FRACT = {
	TOPLEFT = { 0, 1 }, TOP = { 0.5, 1 }, TOPRIGHT = { 1, 1 }, LEFT = { 0, 0.5 }, CENTER = { 0.5, 0.5 },
	RIGHT = { 1, 0.5 }, BOTTOMLEFT = { 0, 0 }, BOTTOM = { 0.5, 0 }, BOTTOMRIGHT = { 1, 0 },
};

local function Cfg()
	local cfg = LW.Settings and LW.Settings();
	return cfg or {};
end
local function Db()
	if not LW.Settings then
		return nil;
	end
	local _, db = LW.Settings();
	return db;
end

local function Screen()
	return UIParent:GetWidth() or 0, UIParent:GetHeight() or 0;
end

local function Round(v, n)
	local m = 10 ^ (n or 2);
	return floor(v * m + 0.5) / m;
end

-- ─── where a frame stands ─────────────────────────────────────────────────────────────────────

-- Its rectangle in UIParent's units: left, bottom, width, height. `w0`, `h0`: its size when it has
-- none yet (never laid out).
local function Rect(f, w0, h0, depth)
	depth = depth or 0;
	if not f or f == UIParent or depth > 8 then
		local W, H = Screen();
		return 0, 0, W, H;
	end
	local s = f.GetScale and f:GetScale() or 1;
	if not s or s <= 0 then
		s = 1;
	end
	local w, h = f:GetWidth() or 0, f:GetHeight() or 0;
	if w <= 0 then
		w = w0 or 32;
	end
	if h <= 0 then
		h = h0 or 32;
	end
	w, h = w * s, h * s;
	local p, rel, rp, x, y = f:GetPoint(1);
	if type(p) ~= "string" then
		local W, H = Screen();
		return (W - w) / 2, (H - h) / 2, w, h;
	end
	if type(rel) == "string" then
		rel = _G[rel];
	end
	local rl, rb, rw, rh = Rect(rel, nil, nil, depth + 1);
	local a = FRACT[rp or p] or FRACT.CENTER;
	local b = FRACT[p] or FRACT.CENTER;
	local px = rl + a[1] * rw + (tonumber(x) or 0) * s;
	local py = rb + a[2] * rh + (tonumber(y) or 0) * s;
	return px - b[1] * w, py - b[2] * h, w, h;
end
ED.Rect = Rect;

local function ElemRect(e)
	return Rect(e.frame, e.w0, e.h0);
end

-- Keeps a frame at `left`, `bottom` (UIParent's units), by its anchor point `point` (its own, when
-- not given), in its own place setting.
local function Keep(e, left, bottom, point)
	local f = e.frame;
	local s = f:GetScale() or 1;
	if s <= 0 then
		s = 1;
	end
	local _, _, w, h = ElemRect(e);
	point = point or f:GetPoint(1);
	if not FRACT[point] then
		point = "CENTER";
	end
	local b = FRACT[point];
	e.save({ point, "BOTTOMLEFT", Round((left + b[1] * w) / s), Round((bottom + b[2] * h) / s) });
	if e.place then
		e.place();
	end
end
ED.Keep = Keep;

-- ─── what can be moved ────────────────────────────────────────────────────────────────────────

local function Pos(key)
	return function(p)
		local db = Db();
		if db then
			db[key] = p;
		end
	end;
end

-- Each of Lair Watch's frames: its label, frame, whether it's on, where its place is kept, how it's
-- placed again, its size setting and, for a window, how it's resized.
function ED.Elements()
	local cfg = Cfg();
	local db = Db() or {};
	local out = {};
	local function Add(e)
		if e.frame then
			table.insert(out, e);
		end
	end
	Add({ key = "panel", label = "Timers box", frame = LW.panel, on = cfg.panel ~= false,
		save = Pos("panelPos"), place = LW.PlacePanel, w0 = 250, h0 = 44,
		size = { key = "panelScale", lo = 0.5, hi = 2, step = 0.05, pct = true },
		width = { key = "boxWidth", lo = 160, hi = 500 } });
	-- the next guardian, elites and cursed chest: one, or each its own when they're split
	local split = cfg.nextTimerLook == "split";
	local more = not split and (cfg.nextTimerElite or cfg.nextTimerCursed);
	Add({ key = "nextTimer", label = more and "Movable timers" or "Next guardian timer", frame = LW.nextTimer,
		on = cfg.nextTimer ~= false or more and true or false,
		save = Pos("timerPos"), place = LW.PlaceTimer, w0 = 160, h0 = 60,
		size = cfg.nextTimer ~= false and { key = "nextTimerSize", lo = 12, hi = 64, step = 1 } or nil });
	Add({ key = "nextElite", label = "Next elites timer", frame = LW.nextElite, on = split and cfg.nextTimerElite or false,
		save = Pos("nextElitePos"), place = LW.PlaceTimer, w0 = 100, h0 = 50,
		size = { key = "nextEliteSize", lo = 10, hi = 64, step = 1 } });
	Add({ key = "nextCursed", label = "Next cursed chest timer", frame = LW.nextCursed, on = split and cfg.nextTimerCursed or false,
		save = Pos("nextCursedPos"), place = LW.PlaceTimer, w0 = 100, h0 = 50,
		size = { key = "nextCursedSize", lo = 10, hi = 64, step = 1 } });
	Add({ key = "pointer", label = "Guardian pointer", frame = LW.pointer, on = cfg.pointer ~= false,
		save = Pos("pointerPos"), place = LW.PlacePointer, w0 = 72, h0 = 72,
		size = { key = "pointerSize", lo = 32, hi = 200, step = 4 } });
	if LW.portals then
		Add({ key = "portal", label = "Goblin portal timer", frame = LW.portals.frame, on = cfg.portalTimer ~= false,
			save = Pos("portalPos"), place = LW.portals.Place, w0 = 72, h0 = 72,
			size = { key = "portalSize", lo = 24, hi = 200, step = 4 } });
	end
	if LW.chests and LW.chests.frames then
		local CH = LW.chests;
		local ON = {
			cache = cfg.chestCacheArrow,
			boss = cfg.chestBossTimer ~= false or cfg.chestBossArrow,
			cursed = cfg.chestCursedTimer ~= false or cfg.chestCursedArrow,
		};
		for _, kind in ipairs(CH.KINDS) do
			local k = kind;
			Add({ key = "chest_" .. k, label = (CH.NAME and CH.NAME[k] or k) .. " timer", frame = CH.frames[k], on = ON[k] and true or false,
				save = function(p)
					local d = Db();
					if d then
						d.chestPos = d.chestPos or {};
						d.chestPos[k] = p;
					end
				end, place = CH.Place, w0 = 64, h0 = 64,
				size = { key = "chestSize", lo = 24, hi = 200, step = 4, note = "all three chests" } });
		end
	end
	if LW.meter then
		local ME = LW.meter;
		Add({ key = "meter", label = "Damage meter", frame = ME.frame, on = cfg.meterShow and true or false,
			save = function(p)
				LairWatchDB = LairWatchDB or {};
				LairWatchDB.meterPos = p;
			end, place = ME.Place, w0 = 270, h0 = 172,
			size = { key = "meterScale", lo = 0.5, hi = 2, step = 0.05, pct = true },
			width = { key = "meterWidth", lo = ME.WIDTH_LO or 270, hi = ME.WIDTH_HI or 600 },
			height = { key = "meterRows", lo = 3, hi = 20, rows = true },
			resize = ME.Resize });
	end
	if LW.splits then
		local SP = LW.splits;
		Add({ key = "splits", label = "Splits", frame = SP.frame, on = cfg.splitsShow and true or false,
			save = function(p)
				LairWatchDB = LairWatchDB or {};
				LairWatchDB.splitsPos = p;
			end, place = SP.Place, w0 = 230, h0 = 172,
			size = { key = "splitsScale", lo = 0.5, hi = 2, step = 0.05, pct = true },
			width = { key = "splitsWidth", lo = SP.WIDTH_LO or 160, hi = SP.WIDTH_HI or 500 },
			height = { key = "splitsRows", lo = 3, hi = 20, rows = true },
			resize = SP.Resize });
	end
	if LW.reach then
		local RC = LW.reach;
		Add({ key = "reach", label = "Out-of-reach countdown", frame = RC.frame, on = cfg.reachTimer ~= false,
			save = Pos("reachPos"), place = RC.Place, w0 = 320, h0 = 40,
			size = { key = "reachSize", lo = 12, hi = 48, step = 1 } });
	end
	if LW.heroBar and LW.heroBar.S() then
		local HB = LW.heroBar;
		local hs = HB.S();
		-- (only where you put it: over or under your hero it goes with you)
		Add({ key = "herobar", label = "Hero bar", frame = HB.Make(), on = hs.on and hs.anchor == "screen" or false,
			save = HB.SavePlace, place = HB.PlaceNow, w0 = tonumber(hs.width) or 230, h0 = tonumber(hs.height) or 16 });
		-- (1.36) the experience bar, when it's on its own
		Add({ key = "xpbar", label = "Experience bar", frame = HB.MakeXP(), on = hs.xp and hs.xpDetach or false,
			save = HB.SaveXPPlace, place = HB.PlaceXPNow, w0 = tonumber(hs.xpBarWidth) or 300, h0 = tonumber(hs.xpHeight) or 5 });
	end
	if LW.targetBar and LW.targetBar.S() then
		local TB = LW.targetBar;
		local ts = TB.S();
		-- (only where you put it: beside the hero bar it goes with the bar)
		Add({ key = "targetbar", label = "Target bar", frame = TB.Make(), on = ts.on and ts.anchor == "screen" or false,
			save = TB.SavePlace, place = TB.PlaceNow, w0 = tonumber(ts.width) or 200, h0 = tonumber(ts.height) or 14 });
	end
	if LW.icons and LW.icons.List then
		local IC = LW.icons;
		local list = IC.List() or {};
		for i = 1, getn(list) do
			local ic = list[i];
			local n = i;
			if not (IC.frames and IC.frames[n]) and IC.Place then
				IC.Place(n); -- makes its frame
			end
			local f = IC.frames and IC.frames[n];
			if f and ic then
				Add({ key = "icon" .. n, label = "Icon: " .. tostring(ic.name or ic.key or n), frame = f, on = cfg.icons ~= false,
					save = function(p)
						local c = IC.List()[n];
						if c then
							c.pos = p;
						end
					end, place = function() IC.Place(n); end, w0 = tonumber(ic.size) or 40, h0 = tonumber(ic.size) or 40,
					icon = n });
			end
		end
	end
	for _, e in ipairs(out) do
		out[e.key] = e;
	end
	return out;
end

-- ─── snapping ─────────────────────────────────────────────────────────────────────────────────

function ED.GridSize()
	local g = tonumber(Cfg().editGridSize) or 32;
	return max(ED.GRID_LO, min(ED.GRID_HI, g));
end

-- The grid's lines across the screen: from its middle out, every GridSize units.
function ED.GridLines(len, g)
	local out = {};
	local mid = len / 2;
	local k = 0;
	while mid - k * g >= 0 do
		table.insert(out, mid - k * g);
		if k > 0 and mid + k * g <= len then
			table.insert(out, mid + k * g);
		end
		k = k + 1;
	end
	return out;
end

-- Where a box at `l`, `b` (size `w`, `h`) snaps to: the nearest line within reach of its left,
-- middle or right (bottom, middle or top), each way on its own.
function ED.Snap(key, l, b, w, h, others)
	local cfg = Cfg();
	if cfg.editSnap == false or (IsShiftKeyDown and IsShiftKeyDown()) then
		return l, b;
	end
	local W, H = Screen();
	local xs, ys = { 0, W / 2, W }, { 0, H / 2, H };
	if cfg.editGrid ~= false then
		local g = ED.GridSize();
		for _, x in ipairs(ED.GridLines(W, g)) do
			table.insert(xs, x);
		end
		for _, y in ipairs(ED.GridLines(H, g)) do
			table.insert(ys, y);
		end
	end
	for _, o in ipairs(others or {}) do
		if o.key ~= key then
			table.insert(xs, o.l);
			table.insert(xs, o.l + o.w / 2);
			table.insert(xs, o.l + o.w);
			table.insert(ys, o.b);
			table.insert(ys, o.b + o.h / 2);
			table.insert(ys, o.b + o.h);
		end
	end
	local function Best(at, edges, lines)
		local best;
		for _, e in ipairs(edges) do
			for _, t in ipairs(lines) do
				local d = t - e;
				if abs(d) <= ED.SNAP and (not best or abs(d) < abs(best)) then
					best = d;
				end
			end
		end
		return at + (best or 0);
	end
	l = Best(l, { l, l + w / 2, l + w }, xs);
	b = Best(b, { b, b + h / 2, b + h }, ys);
	return l, b;
end

-- On the screen, as far as it can be.
local function Clamp(l, b, w, h)
	local W, H = Screen();
	if w < W then
		l = max(0, min(W - w, l));
	end
	if h < H then
		b = max(0, min(H - h, b));
	end
	return l, b;
end
ED.Clamp = Clamp;

-- ─── the grid ─────────────────────────────────────────────────────────────────────────────────

local grid = CreateFrame("Frame", "LairWatchEditGrid", UIParent);
grid:SetFrameStrata("BACKGROUND");
grid:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0);
grid:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", 0, 0);
grid:EnableMouse(false);
grid:Hide();
grid.lines = {};
ED.grid = grid;

local function Line(i)
	local t = grid.lines[i];
	if not t then
		t = grid:CreateTexture(nil, "BACKGROUND");
		t:SetTexture(WHITE);
		grid.lines[i] = t;
	end
	return t;
end

-- Lays the grid's lines out again (its size, or the screen's, changed).
function ED.LayGrid()
	local W, H = Screen();
	local g = ED.GridSize();
	local n = 0;
	local function Put(vertical, at, mid)
		n = n + 1;
		local t = Line(n);
		t:ClearAllPoints();
		if vertical then
			t:SetPoint("BOTTOMLEFT", grid, "BOTTOMLEFT", floor(at + 0.5), 0);
			t:SetWidth(mid and 2 or 1);
			t:SetHeight(H);
		else
			t:SetPoint("BOTTOMLEFT", grid, "BOTTOMLEFT", 0, floor(at + 0.5));
			t:SetWidth(W);
			t:SetHeight(mid and 2 or 1);
		end
		if mid then
			t:SetVertexColor(1, 0.82, 0.2, 0.55);
		else
			t:SetVertexColor(1, 1, 1, 0.13);
		end
		t:Show();
	end
	for i, x in ipairs(ED.GridLines(W, g)) do
		Put(true, x, i == 1);
	end
	for i, y in ipairs(ED.GridLines(H, g)) do
		Put(false, y, i == 1);
	end
	for i = n + 1, getn(grid.lines) do
		grid.lines[i]:Hide();
	end
	grid.laid = W .. "x" .. H .. ":" .. g;
	grid.count = n;
end

-- ─── the boxes ────────────────────────────────────────────────────────────────────────────────

ED.on = false;
ED.boxes = {};
ED.list = {};
ED.selected = nil;
local drag = nil;  -- { mode = "move" | "size", e, box, cx, cy, l, b, w, h }

local function Cursor()
	local x, y = GetCursorPosition();
	local s = UIParent:GetEffectiveScale() or 1;
	if s <= 0 then
		s = 1;
	end
	return (x or 0) / s, (y or 0) / s;
end

local function Paint(box)
	local sel = ED.selected == box.key;
	if sel then
		box:SetBackdropColor(1, 0.82, 0.2, 0.22);
		box:SetBackdropBorderColor(1, 0.82, 0.2, 1);
		box.label:SetTextColor(1, 0.9, 0.4);
	else
		box:SetBackdropColor(0.25, 0.55, 1, 0.22);
		box:SetBackdropBorderColor(0.45, 0.72, 1, 0.95);
		box.label:SetTextColor(0.85, 0.92, 1);
	end
end

local function Box(i)
	local box = ED.boxes[i];
	if box then
		return box;
	end
	box = CreateFrame("Button", "LairWatchEditBox" .. i, UIParent);
	box:SetFrameStrata("DIALOG");
	box:EnableMouse(true);
	box:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1, insets = { left = 0, right = 0, top = 0, bottom = 0 } });
	box.label = box:CreateFontString(nil, "OVERLAY");
	box.label:SetFont(FONT, 10, "OUTLINE");
	box.label:SetPoint("CENTER", box, "CENTER", 0, 0);
	box:SetScript("OnMouseDown", function(self, button)
		if button and button ~= "LeftButton" then
			return;
		end
		ED.Select(self.key);
		ED.BeginMove(self.key);
	end);
	box:SetScript("OnMouseUp", function()
		ED.EndDrag();
	end);
	box:SetScript("OnEnter", function(self)
		if GameTooltip then
			GameTooltip:SetOwner(self, "ANCHOR_TOP");
			GameTooltip:AddLine(self.labelText or "", 1, 0.82, 0);
			GameTooltip:AddLine("Drag to move it. Hold Shift not to snap.", 1, 1, 1);
			if self.grip:IsShown() then
				GameTooltip:AddLine("Drag its corner to resize it.", 1, 1, 1);
			end
			GameTooltip:Show();
		end
	end);
	box:SetScript("OnLeave", function()
		if GameTooltip then
			GameTooltip:Hide();
		end
	end);
	local grip = CreateFrame("Button", nil, box);
	grip:SetWidth(16);
	grip:SetHeight(16);
	grip:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 0, 0);
	grip:SetNormalTexture(GRIP);
	grip:SetPushedTexture(GRIP_DOWN);
	grip:SetHighlightTexture(GRIP_HL);
	grip:EnableMouse(true);
	grip:SetScript("OnMouseDown", function(self, button)
		if button and button ~= "LeftButton" then
			return;
		end
		ED.Select(box.key);
		ED.BeginResize(box.key);
	end);
	grip:SetScript("OnMouseUp", function()
		ED.EndDrag();
	end);
	box.grip = grip;
	ED.boxes[i] = box;
	return box;
end

-- Each box over its frame, as the frame stands now.
local function Sync()
	for _, box in ipairs(ED.boxes) do
		local e = box.key and ED.list[box.key];
		if ED.on and e and box.inUse then
			local l, b, w, h = ElemRect(e);
			box:ClearAllPoints();
			box:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, b);
			box:SetWidth(max(8, w));
			box:SetHeight(max(8, h));
			box.l, box.b, box.w, box.h = l, b, w, h;
		end
	end
end
ED.Sync = Sync;

-- The other boxes' rectangles, to snap to.
local function Others()
	local out = {};
	for _, box in ipairs(ED.boxes) do
		if box.inUse and box.key and ED.list[box.key] then
			local l, b, w, h = ElemRect(ED.list[box.key]);
			table.insert(out, { key = box.key, l = l, b = b, w = w, h = h });
		end
	end
	return out;
end

-- (Re)builds the boxes: one for each frame that is on.
function ED.Build()
	ED.list = ED.Elements();
	local i = 0;
	for _, e in ipairs(ED.list) do
		if e.on then
			i = i + 1;
			local box = Box(i);
			box.key, box.inUse, box.labelText = e.key, true, e.label;
			box.label:SetText(e.label);
			if e.width or e.resize then
				box.grip:Show();
			else
				box.grip:Hide();
			end
			Paint(box);
			box:Show();
		end
	end
	for j = i + 1, getn(ED.boxes) do
		ED.boxes[j].inUse, ED.boxes[j].key = false, nil;
		ED.boxes[j]:Hide();
	end
	if ED.selected and not (ED.list[ED.selected] and ED.list[ED.selected].on) then
		ED.selected = nil;
	end
	Sync();
	if ED.UpdatePanel then
		ED.UpdatePanel();
	end
end

function ED.Select(key)
	ED.selected = key;
	for _, box in ipairs(ED.boxes) do
		if box.inUse then
			Paint(box);
		end
	end
	if ED.UpdatePanel then
		ED.UpdatePanel();
	end
end

-- ─── moving and resizing ──────────────────────────────────────────────────────────────────────

local function FindBox(key)
	for _, box in ipairs(ED.boxes) do
		if box.inUse and box.key == key then
			return box;
		end
	end
end

function ED.BeginMove(key)
	local e = ED.list[key];
	if not e then
		return;
	end
	local l, b, w, h = ElemRect(e);
	local cx, cy = Cursor();
	drag = { mode = "move", e = e, cx = cx, cy = cy, l = l, b = b, w = w, h = h, others = Others() };
end

-- Resizes a window from its corner, its top left kept where it is. `key`: its element (its own
-- grip calls this outside edit mode too).
function ED.BeginResize(key)
	local list = ED.on and ED.list or ED.Elements();
	local e = list[key];
	if not (e and (e.width or e.resize)) then
		return;
	end
	if not ED.on then
		ED.list = list;
	end
	local l, b, w, h = ElemRect(e);
	Keep(e, l, b, "TOPLEFT"); -- so a new size grows right and down
	local cx, cy = Cursor();
	drag = { mode = "size", e = e, cx = cx, cy = cy, l = l, b = b, w = w, h = h };
end

-- A window's new size, `w` by `h` in UIParent's units, into its settings.
function ED.ApplySize(e, w, h)
	local cfg = Cfg();
	local s = e.frame:GetScale() or 1;
	if s <= 0 then
		s = 1;
	end
	if e.resize then
		e.resize(w / s, h / s);
	elseif e.width then
		cfg[e.width.key] = max(e.width.lo, min(e.width.hi, floor(w / s + 0.5)));
		if e.key == "panel" and LW.ApplyPanel then
			LW.ApplyPanel();
		end
	end
end

local function Step()
	if not drag then
		return;
	end
	local cx, cy = Cursor();
	local dx, dy = cx - drag.cx, cy - drag.cy;
	local e = drag.e;
	if drag.mode == "move" then
		local l, b = ED.Snap(e.key, drag.l + dx, drag.b + dy, drag.w, drag.h, drag.others);
		l, b = Clamp(l, b, drag.w, drag.h);
		Keep(e, l, b);
	else
		-- the top left stays; the corner follows the mouse (down makes it taller)
		ED.ApplySize(e, max(8, drag.w + dx), max(8, drag.h - dy));
		local top = drag.b + drag.h;
		local _, _, _, nh = ElemRect(e);
		Keep(e, drag.l, top - nh, "TOPLEFT");
	end
	Sync();
end
ED.Step = Step;

function ED.EndDrag()
	if not drag then
		return;
	end
	Step();
	drag = nil;
	Sync();
	if ED.UpdatePanel then
		ED.UpdatePanel();
	end
end
function ED.Dragging()
	return drag;
end

-- ─── the panel ────────────────────────────────────────────────────────────────────────────────

local panel = CreateFrame("Frame", "LairWatchEditPanel", UIParent);
panel:SetFrameStrata("FULLSCREEN_DIALOG");
panel:SetWidth(300);
panel:SetHeight(190);
panel:SetPoint("TOP", UIParent, "TOP", 0, -90);
panel:SetMovable(true);
panel:SetClampedToScreen(true);
panel:EnableMouse(true);
panel:RegisterForDrag("LeftButton");
panel:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
	edgeSize = 12, tile = true, tileSize = 16, insets = { left = 3, right = 3, top = 3, bottom = 3 } });
panel:SetBackdropColor(0.05, 0.04, 0.03, 0.92);
panel:SetBackdropBorderColor(1, 0.66, 0.2, 1);
panel:SetScript("OnDragStart", function(self) self:StartMoving(); end);
panel:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); end);
panel:Hide();
ED.panel = panel;
table.insert(UISpecialFrames, "LairWatchEditPanel"); -- Esc closes it, and so leaves edit mode

local function Text(size, r, g, b)
	local t = panel:CreateFontString(nil, "OVERLAY");
	t:SetFont(FONT, size or 11);
	t:SetTextColor(r or 1, g or 1, b or 1);
	t:SetJustifyH("LEFT");
	return t;
end

local function Btn(label, w, fn)
	local b = CreateFrame("Button", nil, panel);
	b:SetWidth(w);
	b:SetHeight(18);
	b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1, insets = { left = 0, right = 0, top = 0, bottom = 0 } });
	b:SetBackdropColor(0.15, 0.12, 0.08, 0.95);
	b:SetBackdropBorderColor(0.8, 0.55, 0.2, 1);
	b.text = b:CreateFontString(nil, "OVERLAY");
	b.text:SetFont(FONT, 10);
	b.text:SetPoint("CENTER", b, "CENTER", 0, 0);
	b.text:SetText(label);
	b.text:SetTextColor(1, 0.85, 0.5);
	b:SetScript("OnClick", fn);
	b:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(1, 0.82, 0.3, 1); end);
	b:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(0.8, 0.55, 0.2, 1); end);
	return b;
end

panel.title = Text(13, 1, 0.82, 0);
panel.title:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -9);
panel.title:SetText("Lair Watch: edit mode");
panel.hint = Text(10, 0.75, 0.75, 0.75);
panel.hint:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -27);
panel.hint:SetWidth(280);
panel.hint:SetText("Drag a box to move it, its corner to resize it. Shift: no snapping.");

-- the grid and snapping
panel.grid = Btn("", 80, function()
	local cfg = Cfg();
	cfg.editGrid = cfg.editGrid == false;
	ED.ShowGrid();
	ED.UpdatePanel();
end);
panel.grid:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -46);
panel.snap = Btn("", 80, function()
	local cfg = Cfg();
	cfg.editSnap = cfg.editSnap == false;
	ED.UpdatePanel();
end);
panel.snap:SetPoint("LEFT", panel.grid, "RIGHT", 6, 0);
local function GridStep(n)
	local cfg = Cfg();
	cfg.editGridSize = max(ED.GRID_LO, min(ED.GRID_HI, ED.GridSize() + n * 8));
	ED.ShowGrid();
	ED.UpdatePanel();
end
panel.gridLess = Btn("-", 18, function() GridStep(-1); end);
panel.gridLess:SetPoint("LEFT", panel.snap, "RIGHT", 10, 0);
panel.gridText = Text(10);
panel.gridText:SetPoint("LEFT", panel.gridLess, "RIGHT", 4, 0);
panel.gridMore = Btn("+", 18, function() GridStep(1); end);
panel.gridMore:SetPoint("LEFT", panel.gridLess, "RIGHT", 44, 0);

-- the one picked
panel.sel = Text(11, 1, 0.9, 0.5);
panel.sel:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -74);
panel.sel:SetWidth(280);

local function SizeStep(n)
	local e = ED.selected and ED.list[ED.selected];
	if not (e and e.size) then
		return;
	end
	local cfg = Cfg();
	local z = e.size;
	local v = tonumber(cfg[z.key]) or z.lo;
	if IsShiftKeyDown and IsShiftKeyDown() then
		n = n * 5;
	end
	v = floor((v + n * z.step) / z.step + 0.5) * z.step;
	cfg[z.key] = max(z.lo, min(z.hi, Round(v, 2)));
	ED.Refresh(e);
	ED.UpdatePanel();
end
panel.sizeLabel = Text(10, 0.85, 0.85, 0.85);
panel.sizeLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -98);
panel.sizeLabel:SetText("Size");
panel.sizeLess = Btn("-", 18, function() SizeStep(-1); end);
panel.sizeLess:SetPoint("TOPLEFT", panel, "TOPLEFT", 60, -95);
panel.sizeText = Text(10);
panel.sizeText:SetPoint("LEFT", panel.sizeLess, "RIGHT", 4, 0);
panel.sizeMore = Btn("+", 18, function() SizeStep(1); end);
panel.sizeMore:SetPoint("LEFT", panel.sizeLess, "RIGHT", 64, 0);
panel.sizeNote = Text(10, 0.7, 0.7, 0.7);
panel.sizeNote:SetPoint("LEFT", panel.sizeMore, "RIGHT", 8, 0);

-- a nudge of one unit (Shift: ten)
function ED.Nudge(dx, dy)
	local e = ED.selected and ED.list[ED.selected];
	if not e then
		return;
	end
	if IsShiftKeyDown and IsShiftKeyDown() then
		dx, dy = dx * 10, dy * 10;
	end
	local l, b, w, h = ElemRect(e);
	l, b = Clamp(l + dx, b + dy, w, h);
	Keep(e, l, b);
	Sync();
end
panel.nudgeLabel = Text(10, 0.85, 0.85, 0.85);
panel.nudgeLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -122);
panel.nudgeLabel:SetText("Nudge");
panel.left = Btn("<", 22, function() ED.Nudge(-1, 0); end);
panel.left:SetPoint("TOPLEFT", panel, "TOPLEFT", 60, -119);
panel.right = Btn(">", 22, function() ED.Nudge(1, 0); end);
panel.right:SetPoint("LEFT", panel.left, "RIGHT", 4, 0);
panel.up = Btn("^", 22, function() ED.Nudge(0, 1); end);
panel.up:SetPoint("LEFT", panel.right, "RIGHT", 4, 0);
panel.down = Btn("v", 22, function() ED.Nudge(0, -1); end);
panel.down:SetPoint("LEFT", panel.up, "RIGHT", 4, 0);
panel.reset = Btn("Its own place", 92, function() ED.ResetSelected(); end);
panel.reset:SetPoint("LEFT", panel.down, "RIGHT", 10, 0);

panel.done = Btn("Done", 70, function() ED.Stop(); end);
panel.done:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -10, 10);
panel.count = Text(10, 0.75, 0.75, 0.75);
panel.count:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 10, 14);

panel:SetScript("OnHide", function()
	if ED.on then
		ED.Stop();
	end
end);

local function SizeText(z, v)
	if z.pct then
		return string.format("%d%%", floor(v * 100 + 0.5));
	end
	return string.format("%g", v);
end

function ED.UpdatePanel()
	local cfg = Cfg();
	panel.grid.text:SetText(cfg.editGrid ~= false and "Grid: on" or "Grid: off");
	panel.snap.text:SetText(cfg.editSnap ~= false and "Snap: on" or "Snap: off");
	panel.gridText:SetText(string.format("%d", ED.GridSize()));
	local e = ED.selected and ED.list[ED.selected];
	local n = 0;
	for _, box in ipairs(ED.boxes) do
		if box.inUse then
			n = n + 1;
		end
	end
	panel.count:SetText(n == 1 and "1 frame" or string.format("%d frames", n));
	local rows = { panel.sizeLabel, panel.sizeLess, panel.sizeText, panel.sizeMore, panel.sizeNote, panel.nudgeLabel, panel.left, panel.right,
		panel.up, panel.down, panel.reset };
	if not e then
		panel.sel:SetText("Click a box to pick it.");
		for _, r in ipairs(rows) do
			r:Hide();
		end
		return;
	end
	for _, r in ipairs(rows) do
		r:Show();
	end
	local extra = "";
	if e.width then
		local w = tonumber(cfg[e.width.key]) or e.width.lo;
		extra = string.format(" · %d wide", w);
		if e.height and e.height.rows then
			extra = extra .. string.format(", %d lines", tonumber(cfg[e.height.key]) or 8);
		end
	end
	panel.sel:SetText(e.label .. extra);
	if e.size then
		local v = tonumber(cfg[e.size.key]) or e.size.lo;
		panel.sizeText:SetText(SizeText(e.size, v));
		panel.sizeLabel:SetText("Size");
		panel.sizeNote:SetText(e.size.note and ("(" .. e.size.note .. ")") or "");
	else
		panel.sizeLess:Hide();
		panel.sizeMore:Hide();
		panel.sizeText:Hide();
		panel.sizeLabel:SetText("Size");
		panel.sizeNote:SetText("on the Icons page");
	end
end

-- After a size setting changed: the frame takes it now.
function ED.Refresh(e)
	if e and e.key == "panel" and LW.ApplyPanel then
		LW.ApplyPanel();
	elseif e and e.key == "meter" and LW.meter then
		LW.meter.Place();
		LW.meter.Update();
	elseif e and e.key == "splits" and LW.splits then
		LW.splits.Place();
		LW.splits.Update();
	end
	Sync();
end

-- The one picked back in its own place (where it stood before it was ever moved).
function ED.ResetSelected()
	local e = ED.selected and ED.list[ED.selected];
	if not e then
		return;
	end
	e.save(nil);
	if e.place then
		e.place();
	end
	Sync();
end

-- ─── on and off ───────────────────────────────────────────────────────────────────────────────

function ED.ShowGrid()
	if ED.on and Cfg().editGrid ~= false then
		ED.LayGrid();
		grid:Show();
	else
		grid:Hide();
	end
end

function ED.Start()
	if ED.on then
		return;
	end
	ED.on = true;
	ED.selected = nil;
	-- the settings window out of the way while you move things; back when you're done
	local opt = _G.LairWatchSettings;
	ED.hidOptions = false;
	if opt and opt.IsShown and opt:IsShown() then
		opt:Hide();
		ED.hidOptions = true;
	end
	ED.Build();
	ED.ShowGrid();
	panel:Show();
	ED.UpdatePanel();
end

function ED.Stop()
	if not ED.on then
		return;
	end
	drag = nil;
	ED.on = false;
	ED.selected = nil;
	for _, box in ipairs(ED.boxes) do
		box.inUse = false;
		box:Hide();
	end
	grid:Hide();
	if panel:IsShown() then
		panel:Hide();
	end
	if ED.hidOptions and _G.LairWatchSettings then
		_G.LairWatchSettings:Show();
	end
	ED.hidOptions = false;
end

function ED.Toggle()
	if ED.on then
		ED.Stop();
	else
		ED.Start();
	end
end

-- /lairs edit
function ED.Slash(arg, print)
	ED.Toggle();
	if print then
		print(ED.on and "edit mode on: drag the boxes, Done or Esc to leave." or "edit mode off.");
	end
end

-- the key (Bindings.xml)
BINDING_NAME_LAIRWATCH_EDIT = "Edit mode (move and resize Lair Watch's frames)";
function LairWatch_EditMode()
	ED.Toggle();
end

-- ─── each frame ───────────────────────────────────────────────────────────────────────────────

local acc = 0;
local driver = CreateFrame("Frame");
driver:SetScript("OnUpdate", function(_, elapsed)
	if drag then
		-- the button let go away from the box (no OnMouseUp came)
		if type(IsMouseButtonDown) == "function" and not IsMouseButtonDown("LeftButton") then
			ED.EndDrag();
			return;
		end
		Step();
		return;
	end
	if not ED.on then
		return;
	end
	acc = acc + (elapsed or 0);
	if acc < 0.1 then
		return;
	end
	acc = 0;
	-- frames turned on or off, icons added, the screen resized
	local want = 0;
	for _, e in ipairs(ED.Elements()) do
		if e.on then
			want = want + 1;
		end
	end
	local have = 0;
	for _, box in ipairs(ED.boxes) do
		if box.inUse then
			have = have + 1;
		end
	end
	if want ~= have then
		ED.Build();
	end
	if grid:IsShown() then
		local W, H = Screen();
		if grid.laid ~= W .. "x" .. H .. ":" .. ED.GridSize() then
			ED.LayGrid();
		end
	end
	Sync();
end);
ED.driver = driver;
