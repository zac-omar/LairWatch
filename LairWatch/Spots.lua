-- LairWatch (1.36): map spots. Places on a map that you (or someone who shared theirs) found good to
-- stand on: where the horde funnels or bunches up. Each is a point in the world (x, y, z) kept per map
-- (AZS_ZONE.zone), marked where you stand (a key in Key Bindings, /lairs spot add, the settings), by
-- an Alt-click on the minimap, or on the settings page's map from scratch. Each shows, as you choose,
-- as a ring on the ground, an icon and its name over it, a beam of light, a pin on the minimap and an
-- arrow at the screen's edge; each can be turned off on its own.
--
-- Shared as text (export / import on the settings page): JSON, so a page outside the game (a codex of
-- spots) can read and write the same thing. The format, version 1:
--   { "format": "lairwatch-spots", "version": 1, "exported": <unix time>,
--     "maps": [ { "key": "gilneas", "name": "Gilneas",
--       "spots": [ { "id": "s1a2b3c4", "name": "North funnel", "x": 1234.5, "y": -567.25, "z": 12.5,
--         "icon": "skull", "color": "#ff4d40", "radius": 3, "on": true,
--         "show": { "name": true, "icon": true, "ring": true, "beam": false, "dist": true }, "note": "", "tags": [ "solo" ],
--         "made": <unix time> } ],
--       "frame": { "file": "Gilneas", "level": 0, "left": 2500, "top": 3000, "width": 1500, "height": 1000 } } ] }
-- x, y, z are the game's world coordinates in yards (x north, y west, z up), as the API gives them.
-- Everything but x, y and z may be left out (the defaults come in); unknown fields are kept out.
-- "show" holds only what differs from your own settings. "frame" (where known) places the game's world map:
-- its texture folder (Interface\WorldMap\<file>), floor, and the world y (left edge) and x (top edge) of
-- its corner with its size in yards, so a page can draw the spots over the same map.
-- Icons: the game's eight raid marks (star, circle, diamond, triangle, moon, square, cross, skull).

LairWatch = LairWatch or {};
local LW = LairWatch;
local SP = {};
LW.spots = SP;

local floor, max, min, abs, sqrt, cos, sin, atan2 = math.floor, math.max, math.min, math.abs, math.sqrt, math.cos,
	math.sin, math.atan2;
local PI = math.pi;

SP.FORMAT, SP.VERSION = "lairwatch-spots", 1;
SP.MAX_PER_MAP, SP.MAX_ALL = 500, 5000;
SP.NAME_LEN, SP.NOTE_LEN, SP.TAG_LEN, SP.TAGS = 48, 300, 24, 8;
SP.ICONS = { "star", "circle", "diamond", "triangle", "moon", "square", "cross", "skull" };
SP.ICON_NAMES = { star = "Star", circle = "Circle", diamond = "Diamond", triangle = "Triangle", moon = "Moon",
	square = "Square", cross = "Cross", skull = "Skull" };
-- a spot's colour with none of its own
SP.COLOR = { 1, 0.3, 0.25 };
SP.PARTS = { "name", "icon", "ring", "beam", "dist" };

local function IconPath(key)
	for i, k in ipairs(SP.ICONS) do
		if k == key then
			return "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. i;
		end
	end
	return nil;
end
SP.IconPath = IconPath;

-- ─── what's kept ──────────────────────────────────────────────────────────────────────────────

-- LairWatchDB.mapSpots: { v, seq, maps = { [key] = { name, list = { spot, ... } } } }. (LairWatchDB.spots is
-- another thing: where guardians have come in each arena, LairWatch.lua's.)
function SP.DB()
	if type(LairWatchDB) ~= "table" then
		return nil;
	end
	local d = LairWatchDB.mapSpots;
	if type(d) ~= "table" then
		d = { v = 1, seq = 0, maps = {} };
		LairWatchDB.mapSpots = d;
	end
	if type(d.maps) ~= "table" then
		d.maps = {};
	end
	d.seq = tonumber(d.seq) or 0;
	return d;
end

local function Cfg()
	local cfg = LW.Settings and LW.Settings();
	return cfg or {};
end

-- The map you're on: its key and name (nil with none).
function SP.Here()
	local z = AZS_ZONE;
	if type(z) ~= "table" or not z.zone or z.zone == "" then
		return nil;
	end
	return tostring(z.zone), z.zname;
end

-- A map's name: the list's, the game's, the one kept with its spots, else its key.
function SP.MapName(key)
	if not key then
		return "";
	end
	for _, m in ipairs(LW.MAP_DATA or {}) do
		if m.key == key then
			return m.name;
		end
	end
	local here, zname = SP.Here();
	if here == key and zname and zname ~= "" then
		return zname;
	end
	local d = SP.DB();
	local m = d and d.maps[key];
	return (m and m.name) or key;
end

-- Has that map anything kept? (Asked before SP.List, which makes a new empty list where there's nothing.)
local function Kept(key)
	local d = key and SP.DB();
	return d and d.maps[key] and true or false;
end

-- A map's spots (made when `make`).
function SP.List(key, make)
	local d = SP.DB();
	if not (d and key) then
		return {};
	end
	local m = d.maps[key];
	if not m then
		if not make then
			return {};
		end
		m = { name = SP.MapName(key), list = {} };
		d.maps[key] = m;
	end
	if type(m.list) ~= "table" then
		m.list = {};
	end
	return m.list;
end

-- Every map with spots, sorted by name: { { key, name, n } }.
function SP.Maps()
	local out = {};
	local d = SP.DB();
	for key, m in pairs(d and d.maps or {}) do
		if type(m) == "table" and type(m.list) == "table" and table.getn(m.list) > 0 then
			table.insert(out, { key = key, name = SP.MapName(key), n = table.getn(m.list) });
		end
	end
	table.sort(out, function(a, b) return a.name < b.name; end);
	return out;
end

function SP.Count()
	local n = 0;
	for _, m in ipairs(SP.Maps()) do
		n = n + m.n;
	end
	return n;
end

-- A spot by its id: the spot, its map's key and its place in the list.
function SP.Find(id)
	local d = SP.DB();
	for key, m in pairs(d and d.maps or {}) do
		for i, s in ipairs(type(m) == "table" and type(m.list) == "table" and m.list or {}) do
			if s.id == id then
				return s, key, i;
			end
		end
	end
	return nil;
end

local function NewId()
	local d = SP.DB();
	d.seq = d.seq + 1;
	local t = floor(tonumber(time and time() or 0) or 0);
	-- (and a random part: ids stay apart from spots someone else marked, shared with you)
	local id;
	repeat
		id = string.format("s%x%x%04x", t % 16777216, d.seq, math.random(0, 65535));
	until not SP.Find(id);
	return id;
end

-- Words a player wrote, made safe for the screen: no colour, link or texture codes (the "|" goes),
-- no line breaks, cut to `len`.
local function Clean(s, len)
	s = tostring(s or "");
	s = string.gsub(s, "|", "");
	s = string.gsub(s, "[%c]", " ");
	s = string.gsub(s, "^%s+", "");
	s = string.gsub(s, "%s+$", "");
	if string.len(s) > len then
		s = string.sub(s, 1, len);
	end
	return s;
end
SP.Clean = Clean;

local function Finite(v)
	v = tonumber(v);
	if not v or v ~= v or abs(v) > 100000 then
		return nil;
	end
	return v;
end

-- A new spot on map `key` at x, y, z: its fields filled in (`o` may hold name, icon...).
function SP.Add(key, x, y, z, o)
	x, y, z = Finite(x), Finite(y), Finite(z) or 0;
	if not (key and x and y) then
		return nil, "no place";
	end
	local list = SP.List(key, true);
	if table.getn(list) >= SP.MAX_PER_MAP then
		return nil, "full";
	end
	o = o or {};
	local s = { id = NewId(), x = x, y = y, z = z, on = true, made = floor(tonumber(time and time() or 0) or 0) };
	s.name = Clean(o.name, SP.NAME_LEN);
	if s.name == "" then
		s.name = "Spot " .. (table.getn(list) + 1);
	end
	s.icon = IconPath(o.icon) and o.icon or (Cfg().spotsIcon or "skull");
	table.insert(list, s);
	local d = SP.DB();
	d.maps[key].name = SP.MapName(key);
	SP.changed = (SP.changed or 0) + 1;
	return s;
end

function SP.Remove(id)
	local s, key, i = SP.Find(id);
	if not s then
		return false;
	end
	table.remove(SP.List(key), i);
	if SP.selected == id then
		SP.selected = nil;
	end
	SP.changed = (SP.changed or 0) + 1;
	return true;
end

-- The nearest spot to x, y on map `key` within `reach` yd: the spot and its distance.
function SP.Nearest(key, x, y, reach)
	local best, bd;
	for _, s in ipairs(SP.List(key)) do
		local dx, dy = s.x - x, s.y - y;
		local d = sqrt(dx * dx + dy * dy);
		if (not reach or d <= reach) and (not bd or d < bd) then
			best, bd = s, d;
		end
	end
	return best, bd;
end

-- What a spot shows: its own choice for a part, else your setting.
local PART_KEY = { name = "spotsNames", icon = "spotsIcons", ring = "spotsRings", beam = "spotsBeams", dist = "spotsDist" };
function SP.Shows(s, part)
	if type(s.show) == "table" and s.show[part] ~= nil then
		return s.show[part] and true or false;
	end
	local cfg = Cfg();
	return cfg[PART_KEY[part]] and true or false;
end

function SP.Color(s)
	if type(s.color) == "table" and s.color[1] then
		return s.color;
	end
	local c = LW.COLOR and LW.COLOR.spot;
	return c or SP.COLOR;
end

function SP.Radius(s)
	local r = tonumber(s.radius);
	if r and r > 0 then
		return r;
	end
	return tonumber(Cfg().spotsRingYd) or 3;
end

-- ─── where you are ────────────────────────────────────────────────────────────────────────────

local hero = {};
function SP.Hero()
	if type(AZS_UnitWorldPosition) ~= "function" then
		return nil;
	end
	local x, y, z = AZS_UnitWorldPosition("player");
	x, y, z = tonumber(x), tonumber(y), tonumber(z);
	if not (x and y) then
		return nil;
	end
	hero.x, hero.y = x, y;
	local gz = LW.GroundZ and LW.GroundZ(hero, z) or z;
	return x, y, gz or z or 0;
end

-- Mark a spot where you stand (a key, /lairs spot add, the settings): the spot, or nil and why.
function SP.MarkHere(name)
	local key = SP.Here();
	if not key then
		return nil, "not on a map";
	end
	local x, y, z = SP.Hero();
	if not x then
		return nil, "your place isn't known";
	end
	local s, why = SP.Add(key, x, y, z, { name = name });
	if s then
		SP.selected = s.id;
	end
	return s, why;
end

-- ─── the drawing: in the world ───────────────────────────────────────────────────────────────

-- The Spots settings page is open (it says so four times a second): the spot picked there pulses, and
-- shows even when it's off or far.
local function Editing()
	return SP.editingAt and GetTime() - SP.editingAt < 1.5;
end
SP.Editing = Editing;

local styles = {};
local FH = {};
SP.VIEW = 150;

local function Project(x, y, z)
	if type(AZS_ProjectWorldPoint) ~= "function" then
		return nil;
	end
	local sx, sy = AZS_ProjectWorldPoint(x, y, z);
	return tonumber(sx), tonumber(sy);
end

-- The spots drawn this frame (what the tests read): { { id, ring, icon, name, beam, arrow } }.
SP.drawn = {};
local drawnRows = {};
-- Each spot's words, made again only when one of them changes: its key for the ring, "12 yd", its name with that.
local words = {};
local function Words(s)
	local id = s.id or "";
	local w = words[id];
	if not w then
		w = { key = "lairwatch-spot-" .. id };
		words[id] = w;
	end
	return w;
end
local function Yards(w, yd)
	if w.yd ~= yd then
		w.yd, w.ydText = yd, string.format("%d yd", yd);
		w.both, w.arrow = nil, nil;
	end
	return w.ydText;
end

function SP.Frame()
	local cfg = Cfg();
	local drawn = SP.drawn;
	for i = table.getn(drawn), 1, -1 do
		drawn[i] = nil;
	end
	if not (cfg.enabled and cfg.spots ~= false) then
		return;
	end
	local key = SP.Here();
	local list = Kept(key) and SP.List(key);
	if not list or table.getn(list) == 0 then
		return;
	end
	local hx, hy, hz = SP.Hero();
	if not hx then
		return;
	end
	local D = LW.draw;
	if not D then
		return;
	end
	local now = GetTime();
	local view = tonumber(cfg.spotsView) or SP.VIEW;
	local alpha = tonumber(cfg.spotsAlpha) or 1;
	local iconSize = tonumber(cfg.spotsIconSize) or 26;
	local nameSize = tonumber(cfg.spotsNameSize) or 14;
	for _, s in ipairs(list) do
		local dx, dy = s.x - hx, s.y - hy;
		local dist = sqrt(dx * dx + dy * dy);
		local editing = SP.selected == s.id and Editing();
		if (s.on ~= false or editing) and (dist <= view or editing) then
			local c = SP.Color(s);
			-- (the one picked in the settings shows even when it's off: faded, steady)
			local a = alpha * ((s.on == false) and 0.45 or 1);
			local z = tonumber(s.z) or hz;
			local w = Words(s);
			local nd = table.getn(drawn) + 1;
			local d = drawnRows[nd];
			if not d then
				d = {};
				drawnRows[nd] = d;
			end
			d.id, d.alpha, d.ring, d.beam, d.icon, d.name, d.arrow = s.id, a, nil, nil, nil, nil, nil;
			drawn[nd] = d;
			if SP.Shows(s, "ring") then
				local R = SP.Radius(s);
				local st = styles[s.id];
				if not st then
					st = { line = {}, fill = {}, width = 2.5, glow = false, pulseOn = false, frontOn = true, fillOn = true, areaOn = true };
					styles[s.id] = st;
				end
				st.line[1], st.line[2], st.line[3], st.line[4] = c[1], c[2], c[3], 1;
				st.fill[1], st.fill[2], st.fill[3], st.fill[4] = c[1], c[2], c[3], tonumber(cfg.spotsFill) or 0.18;
				st.width = cfg.width or 2.5;
				if not D.KeepRing or D.KeepRing(w.key, nil, s.x, s.y, z, R, a, st, 1, nil, editing and 1 or 0) == false then
					if D.Frame and D.Frame(FH, s.x, s.y, z, 6) then
						D.TelCircle(FH, 0, 0, R, st, a, 1, nil);
					end
					if D.Done then
						D.Done();
					end
				end
				d.ring = R;
			end
			if SP.Shows(s, "beam") and D.TexSegment and LW.frostfall and LW.frostfall.Shaft then
				LW.frostfall.Shaft(D, s.x, s.y, z, (tonumber(cfg.spotsBeamWidth) or 2) / 2, c, a * 0.8, now);
				d.beam = true;
			end
			local up = tonumber(cfg.spotsIconUp) or 3;
			local ix, iy = Project(s.x, s.y, z + up);
			if ix then
				local path = IconPath(s.icon or "skull");
				if SP.Shows(s, "icon") and path then
					D.Icon(ix, iy, path, iconSize, a);
					d.icon = path;
				end
				local text;
				if SP.Shows(s, "name") then
					text = s.name;
				end
				if SP.Shows(s, "dist") then
					local yd = Yards(w, floor(dist + 0.5));
					if text then
						if not w.both or w.bothName ~= text then
							w.both, w.bothName = text .. "  " .. yd, text;
						end
						text = w.both;
					else
						text = yd;
					end
				end
				if text then
					local off = SP.Shows(s, "icon") and (iconSize / 2 + nameSize * 0.6 + 2) or 0;
					D.Label(ix, iy + off, text, c[1] * 0.4 + 0.6, c[2] * 0.4 + 0.6, c[3] * 0.4 + 0.6, a, nameSize);
					d.name = text;
				end
			elseif cfg.spotsArrow and LW.EdgeArrow and dist > SP.Radius(s) then
				-- off the screen: an arrow at its edge
				local yd = Yards(w, floor(dist + 0.5));
				if not w.arrow or w.arrowName ~= s.name then
					w.arrow, w.arrowName = (s.name or "Spot") .. " " .. yd, s.name;
				end
				LW.EdgeArrow(hx, hy, hz, s.x, s.y, z, w.arrow, c, a);
				d.arrow = true;
			end
		end
	end
end

-- ─── the minimap: a pin for each ──────────────────────────────────────────────────────────────

local OUTDOOR_YARDS = { [0] = 466.6667, 400, 333.3333, 266.6667, 200, 133.3333 };
local pins = {};
SP.pins = pins;

-- The minimap's scale and turn: units a yard, cos and sin of its turn, its radius.
function SP.MinimapView()
	if not Minimap then
		return nil;
	end
	local width = Minimap:GetWidth() or 140;
	local perYard;
	local v = type(AZS_MinimapView) == "function" and AZS_MinimapView();
	if type(v) == "table" and tonumber(v.perYard) then
		perYard = v.perYard;
	else
		local zoom = Minimap.GetZoom and Minimap:GetZoom() or 0;
		perYard = width / (OUTDOOR_YARDS[zoom] or OUTDOOR_YARDS[0]);
	end
	local facing = (GetCVar and GetCVar("rotateMinimap") == "1" and GetPlayerFacing and GetPlayerFacing()) or 0;
	return { perYard = perYard, cos = cos(facing), sin = sin(facing), radius = width / 2 };
end

-- World x, y to the minimap: its offset from the minimap's middle (x east, y north, turned).
function SP.ToMinimap(view, hx, hy, x, y)
	local east, north = -(y - hy) * view.perYard, (x - hx) * view.perYard;
	return east * view.cos - north * view.sin, east * view.sin + north * view.cos;
end

-- And back: a minimap offset (from its middle) to world x, y.
function SP.FromMinimap(view, hx, hy, px, py)
	-- undo the turn
	local east = px * view.cos + py * view.sin;
	local north = -px * view.sin + py * view.cos;
	return hx + north / view.perYard, hy - east / view.perYard;
end

local function Pin(i)
	local p = pins[i];
	if p then
		return p;
	end
	p = CreateFrame("Frame", nil, Minimap);
	p:SetFrameStrata("MEDIUM");
	if p.SetFrameLevel and Minimap.GetFrameLevel then
		p:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 6);
	end
	p:SetWidth(12);
	p:SetHeight(12);
	p.glow = p:CreateTexture(nil, "BACKGROUND");
	p.glow:SetTexture("Interface\\Buttons\\WHITE8X8");
	p.glow:SetAllPoints(p);
	p.tex = p:CreateTexture(nil, "ARTWORK");
	p.tex:SetAllPoints(p);
	p:EnableMouse(true);
	p:SetScript("OnEnter", function(self)
		if GameTooltip and self.spot then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
			GameTooltip:SetText(self.spot.name or "Spot");
			if self.spot.note and self.spot.note ~= "" then
				GameTooltip:AddLine(self.spot.note, 1, 1, 1, true);
			end
			GameTooltip:Show();
		end
	end);
	p:SetScript("OnLeave", function()
		if GameTooltip then
			GameTooltip:Hide();
		end
	end);
	p:Hide();
	pins[i] = p;
	return p;
end

local NONE = {};
function SP.Pins()
	local cfg = Cfg();
	local n = 0;
	local key = SP.Here();
	local list = key and cfg.enabled and cfg.spots ~= false and cfg.spotsMinimap ~= false and Kept(key) and SP.List(key) or NONE;
	local view = table.getn(list) > 0 and SP.MinimapView();
	local hx, hy = nil, nil;
	if view then
		hx, hy = SP.Hero();
	end
	if hx then
		local size = tonumber(cfg.spotsPinSize) or 12;
		for _, s in ipairs(list) do
			local editing = Editing() and SP.selected == s.id;
			if s.on ~= false or editing then
				local x, y = SP.ToMinimap(view, hx, hy, s.x, s.y);
				local r = view.radius - size / 2;
				local far = sqrt(x * x + y * y);
				if far <= r or (editing or cfg.spotsPinEdge) then
					if far > r and far > 0 then
						x, y = x * r / far, y * r / far;
					end
					n = n + 1;
					local p = Pin(n);
					local sz = editing and size * 1.5 or size;
					if p.sz ~= sz then
						p:SetWidth(sz);
						p:SetHeight(sz);
						p.sz = sz;
					end
					LW.Pin(p, "CENTER", Minimap, "CENTER", x, y);
					local path = IconPath(s.icon or "skull") or "Interface\\Buttons\\WHITE8X8";
					if p.path ~= path then
						p.tex:SetTexture(path);
						p.path = path;
					end
					local c = SP.Color(s);
					LW.Shade(p.glow, c[1], c[2], c[3], editing and 0.55 or 0);
					p.spot = s;
					LW.Look(p, far > r and 0.6 or 1, true);
					LW.Seen(p, true);
				end
			end
		end
	end
	for i = n + 1, table.getn(pins) do
		LW.Seen(pins[i], false);
		pins[i].spot = nil;
	end
	SP.pinsShown = n;
	return n;
end

-- An Alt-click on the minimap: a new spot where the click was (its height yours).
function SP.MinimapClick(px, py)
	local cfg = Cfg();
	if not (cfg.spots ~= false and cfg.spotsAltClick ~= false) then
		return nil;
	end
	local key = SP.Here();
	local view = SP.MinimapView();
	local hx, hy, hz = SP.Hero();
	if not (key and view and hx) then
		return nil;
	end
	local x, y = SP.FromMinimap(view, hx, hy, px, py);
	local s = SP.Add(key, x, y, hz);
	if s then
		SP.selected = s.id;
		if LW.Print then
			LW.Print(string.format("marked %s on the minimap (%d yd away). Alt-click it again elsewhere to add more; /lairs spot to edit.",
				s.name, floor(sqrt((x - hx) ^ 2 + (y - hy) ^ 2) + 0.5)));
		end
		if LW.options and LW.options.Refresh then
			LW.options.Refresh();
		end
	end
	return s;
end

if Minimap and Minimap.HookScript then
	Minimap:HookScript("OnMouseUp", function(self, button)
		if button == "LeftButton" and IsAltKeyDown and IsAltKeyDown() and GetCursorPosition then
			local cx, cy = GetCursorPosition();
			local sc = (self.GetEffectiveScale and self:GetEffectiveScale()) or 1;
			local mx, my = self:GetCenter();
			if cx and mx then
				SP.MinimapClick(cx / sc - mx, cy / sc - my);
			end
		end
	end);
end

-- ─── the game's world map under the spots (the settings page's map) ──────────────────────────

-- Where the map you're on lies in the world, learnt from your place on it and in the world: its
-- texture folder and floor, and the world y of its left edge and x of its top edge, with its size
-- (AZS_ZONE.mw, .mh). Kept with the map's spots (maps[key].frame), so its map shows when you're
-- elsewhere too.
function SP.LearnFrame()
	local key = SP.Here();
	local z = AZS_ZONE;
	local mw, mh = tonumber(z and z.mw), tonumber(z and z.mh);
	if not (key and mw and mh and mw > 0 and mh > 0) or type(GetPlayerMapPosition) ~= "function" or type(GetMapInfo) ~= "function" then
		return nil;
	end
	-- (not while the world map is open: it may show another map)
	if WorldMapFrame and WorldMapFrame.IsShown and WorldMapFrame:IsShown() then
		return nil;
	end
	if type(AZS_MinimapView) == "function" then
		AZS_MinimapView(); -- the game's own: puts the map on the zone you're in first
	end
	local px, py = GetPlayerMapPosition("player");
	px, py = tonumber(px), tonumber(py);
	local file = GetMapInfo();
	local hx, hy = SP.Hero();
	if not (px and py and (px ~= 0 or py ~= 0) and file and file ~= "" and hx) then
		return nil;
	end
	local level = type(GetCurrentMapDungeonLevel) == "function" and tonumber(GetCurrentMapDungeonLevel()) or 0;
	local d = SP.DB();
	local m = d.maps[key];
	if not m then
		m = { name = SP.MapName(key), list = {} };
		d.maps[key] = m;
	end
	local f = m.frame or {};
	f.file, f.level = tostring(file), level or 0;
	f.left, f.top = hy + px * mw, hx + py * mh;
	f.width, f.height = mw, mh;
	m.frame = f;
	return f;
end

function SP.Frame0(key)
	local d = SP.DB();
	local m = d and key and d.maps[key];
	return m and type(m.frame) == "table" and m.frame.file and m.frame or nil;
end

-- The map's 12 pieces (4 across, 3 down; the map fills 1002 x 668 of their 1024 x 768): each one's
-- texture and its corners in the world { path, y0 (left), y1 (right), x0 (top), x1 (bottom) }.
function SP.Tiles(f)
	local out = {};
	if not f then
		return out;
	end
	local base = "Interface\\WorldMap\\" .. f.file .. "\\" .. f.file .. ((tonumber(f.level) or 0) > 0 and (f.level .. "_") or "");
	for i = 1, 12 do
		local c, r = (i - 1) % 4, floor((i - 1) / 4);
		local u0, u1 = c * 256 / 1002, (c + 1) * 256 / 1002;
		local v0, v1 = r * 256 / 668, (r + 1) * 256 / 668;
		table.insert(out, { path = base .. i, y0 = f.left - u0 * f.width, y1 = f.left - u1 * f.width,
			x0 = f.top - v0 * f.height, x1 = f.top - v1 * f.height });
	end
	return out;
end

local pinner = CreateFrame("Frame");
local pinAcc, learnAcc = 0, 1.5;
pinner:SetScript("OnUpdate", function(_, el)
	pinAcc = pinAcc + (el or 0);
	learnAcc = learnAcc + (el or 0);
	if pinAcc >= 0.05 then
		pinAcc = 0;
		SP.Pins();
	end
	if learnAcc >= 2 then
		learnAcc = 0;
		SP.LearnFrame();
	end
end);

-- ─── JSON: what export writes and import reads ────────────────────────────────────────────────

local J = {};
SP.JSON = J;

local function Esc(s)
	s = string.gsub(s, "[%c\"\\]", function(ch)
		if ch == "\"" then
			return "\\\"";
		elseif ch == "\\" then
			return "\\\\";
		elseif ch == "\n" then
			return "\\n";
		elseif ch == "\t" then
			return "\\t";
		end
		return string.format("\\u%04x", string.byte(ch));
	end);
	return "\"" .. s .. "\"";
end

local function Num(v)
	if v == floor(v) and abs(v) < 1e12 then
		return string.format("%d", v);
	end
	local s = string.format("%.2f", v);
	s = string.gsub(s, "0+$", "");
	s = string.gsub(s, "%.$", "");
	return s;
end

-- `v` as JSON: an array when `v` has a list's keys (or is marked { __array = true }), keys in order
-- when `order` lists them.
function J.Encode(v, order, indent, depth)
	depth = depth or 0;
	local t = type(v);
	if t == "nil" then
		return "null";
	elseif t == "boolean" then
		return v and "true" or "false";
	elseif t == "number" then
		return Num(v);
	elseif t == "string" then
		return Esc(v);
	elseif t ~= "table" then
		return "null";
	end
	local pad = indent and ("\n" .. string.rep(indent, depth + 1)) or "";
	local close = indent and ("\n" .. string.rep(indent, depth)) or "";
	local n = table.getn(v);
	if n > 0 or v.__array then
		local parts = {};
		for i = 1, n do
			table.insert(parts, pad .. J.Encode(v[i], order, indent, depth + 1));
		end
		if n == 0 then
			return "[]";
		end
		return "[" .. table.concat(parts, ",") .. close .. "]";
	end
	local keys = {};
	local seen = {};
	for _, k in ipairs(order or {}) do
		if v[k] ~= nil then
			table.insert(keys, k);
			seen[k] = true;
		end
	end
	local rest = {};
	for k in pairs(v) do
		if type(k) == "string" and not seen[k] and k ~= "__array" then
			table.insert(rest, k);
		end
	end
	table.sort(rest);
	for _, k in ipairs(rest) do
		table.insert(keys, k);
	end
	local parts = {};
	for _, k in ipairs(keys) do
		table.insert(parts, pad .. Esc(k) .. (indent and ": " or ":") .. J.Encode(v[k], order, indent, depth + 1));
	end
	if table.getn(parts) == 0 then
		return "{}";
	end
	return "{" .. table.concat(parts, ",") .. close .. "}";
end

-- JSON text to a Lua value; nil and why when it isn't JSON (or is too deep or too long).
function J.Decode(text)
	if type(text) ~= "string" then
		return nil, "no text";
	end
	if string.len(text) > 2000000 then
		return nil, "too long";
	end
	local pos, len = 1, string.len(text);
	local Value;
	local function Skip()
		pos = string.find(text, "[^ \t\r\n]", pos) or (len + 1);
	end
	local function Fail(why)
		error({ why = why .. " at character " .. pos }, 0);
	end
	local function Str()
		pos = pos + 1;
		local out = {};
		while true do
			local c = string.sub(text, pos, pos);
			if c == "" then
				Fail("unfinished text");
			elseif c == "\"" then
				pos = pos + 1;
				return table.concat(out);
			elseif c == "\\" then
				local e = string.sub(text, pos + 1, pos + 1);
				local map = { ["\""] = "\"", ["\\"] = "\\", ["/"] = "/", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" };
				if map[e] then
					table.insert(out, map[e]);
					pos = pos + 2;
				elseif e == "u" then
					local hex = string.sub(text, pos + 2, pos + 5);
					local cp = tonumber(hex, 16);
					if not cp then
						Fail("bad \\u");
					end
					if cp < 0x80 then
						table.insert(out, string.char(cp));
					elseif cp < 0x800 then
						table.insert(out, string.char(0xC0 + floor(cp / 64), 0x80 + cp % 64));
					else
						table.insert(out, string.char(0xE0 + floor(cp / 4096), 0x80 + floor(cp / 64) % 64, 0x80 + cp % 64));
					end
					pos = pos + 6;
				else
					Fail("bad escape");
				end
			else
				local nxt = string.find(text, "[\"\\]", pos) or (len + 1);
				table.insert(out, string.sub(text, pos, nxt - 1));
				pos = nxt;
			end
		end
	end
	function Value(depth)
		if depth > 12 then
			Fail("too deep");
		end
		Skip();
		local c = string.sub(text, pos, pos);
		if c == "{" then
			pos = pos + 1;
			local obj = {};
			Skip();
			if string.sub(text, pos, pos) == "}" then
				pos = pos + 1;
				return obj;
			end
			while true do
				Skip();
				if string.sub(text, pos, pos) ~= "\"" then
					Fail("expected a name");
				end
				local k = Str();
				Skip();
				if string.sub(text, pos, pos) ~= ":" then
					Fail("expected :");
				end
				pos = pos + 1;
				obj[k] = Value(depth + 1);
				Skip();
				local d = string.sub(text, pos, pos);
				pos = pos + 1;
				if d == "}" then
					return obj;
				elseif d ~= "," then
					Fail("expected , or }");
				end
			end
		elseif c == "[" then
			pos = pos + 1;
			local arr = { __array = true };
			Skip();
			if string.sub(text, pos, pos) == "]" then
				pos = pos + 1;
				return arr;
			end
			local n = 0;
			while true do
				n = n + 1;
				if n > 20000 then
					Fail("too many items");
				end
				arr[n] = Value(depth + 1);
				Skip();
				local d = string.sub(text, pos, pos);
				pos = pos + 1;
				if d == "]" then
					return arr;
				elseif d ~= "," then
					Fail("expected , or ]");
				end
			end
		elseif c == "\"" then
			return Str();
		elseif string.find(c, "[%-%d]") then
			local s, e = string.find(text, "^-?%d+%.?%d*[eE]?[%+%-]?%d*", pos);
			if not s then
				Fail("bad number");
			end
			local v = tonumber(string.sub(text, s, e));
			if not v then
				Fail("bad number");
			end
			pos = e + 1;
			return v;
		elseif string.sub(text, pos, pos + 3) == "true" then
			pos = pos + 4;
			return true;
		elseif string.sub(text, pos, pos + 4) == "false" then
			pos = pos + 5;
			return false;
		elseif string.sub(text, pos, pos + 3) == "null" then
			pos = pos + 4;
			return nil;
		end
		Fail("unexpected " .. (c == "" and "end" or c));
	end
	local ok, v = pcall(function()
		local out = Value(0);
		Skip();
		if pos <= len then
			Fail("more after the end");
		end
		return out;
	end);
	if not ok then
		return nil, type(v) == "table" and v.why or tostring(v);
	end
	return v;
end

-- ─── export and import ────────────────────────────────────────────────────────────────────────

local function Hex(c)
	return string.format("#%02x%02x%02x", floor(c[1] * 255 + 0.5), floor(c[2] * 255 + 0.5), floor(c[3] * 255 + 0.5));
end
local function FromHex(s)
	if type(s) ~= "string" then
		return nil;
	end
	local r, g, b = string.match(s, "^#?(%x%x)(%x%x)(%x%x)$");
	if not r then
		return nil;
	end
	return { tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255 };
end
SP.Hex, SP.FromHex = Hex, FromHex;

local SPOT_ORDER = { "format", "version", "exported", "maps", "key", "name", "spots", "frame", "file", "level", "left", "top",
	"width", "height", "id", "x", "y", "z", "icon",
	"color", "radius", "on", "show", "note", "tags", "made" };

-- A spot as the shared format has it.
local function Out(s)
	local o = { id = s.id, name = s.name, x = floor(s.x * 100 + 0.5) / 100, y = floor(s.y * 100 + 0.5) / 100,
		z = floor((tonumber(s.z) or 0) * 100 + 0.5) / 100, icon = s.icon or "skull",
		on = s.on ~= false, made = s.made };
	if type(s.color) == "table" and s.color[1] then
		o.color = Hex(s.color);
	end
	if tonumber(s.radius) and s.radius > 0 then
		o.radius = s.radius;
	end
	if type(s.show) == "table" and next(s.show) then
		o.show = {};
		for _, p in ipairs(SP.PARTS) do
			if s.show[p] ~= nil then
				o.show[p] = s.show[p] and true or false;
			end
		end
	end
	if s.note and s.note ~= "" then
		o.note = s.note;
	end
	if type(s.tags) == "table" and table.getn(s.tags) > 0 then
		o.tags = {};
		for i, t in ipairs(s.tags) do
			o.tags[i] = t;
		end
	end
	return o;
end

-- Your spots as text: one map's (`key`) or all of them.
function SP.Export(key, pretty)
	local doc = { format = SP.FORMAT, version = SP.VERSION, exported = floor(tonumber(time and time() or 0) or 0), maps = { __array = true } };
	local keys = {};
	if key then
		keys = { key };
	else
		for _, m in ipairs(SP.Maps()) do
			table.insert(keys, m.key);
		end
	end
	for _, k in ipairs(keys) do
		local spots = { __array = true };
		for _, s in ipairs(SP.List(k)) do
			table.insert(spots, Out(s));
		end
		if table.getn(spots) > 0 then
			local mo = { key = k, name = SP.MapName(k), spots = spots };
			local f = SP.Frame0(k);
			if f then
				mo.frame = { file = f.file, level = f.level or 0, left = floor(f.left * 100 + 0.5) / 100, top = floor(f.top * 100 + 0.5) / 100,
					width = f.width, height = f.height };
			end
			table.insert(doc.maps, mo);
		end
	end
	return J.Encode(doc, SPOT_ORDER, pretty and "  " or nil), table.getn(doc.maps);
end

-- A spot from the shared format, checked: nil when it has no place.
local function In(o)
	if type(o) ~= "table" then
		return nil;
	end
	local x, y, z = Finite(o.x), Finite(o.y), Finite(o.z);
	if not (x and y) then
		return nil;
	end
	local s = { x = x, y = y, z = z or 0, on = o.on ~= false };
	s.name = Clean(o.name, SP.NAME_LEN);
	s.icon = IconPath(tostring(o.icon or "")) and o.icon or "skull";
	s.color = FromHex(o.color);
	local r = Finite(o.radius);
	if r and r > 0 and r <= 60 then
		s.radius = r;
	end
	if type(o.show) == "table" then
		for _, p in ipairs(SP.PARTS) do
			if type(o.show[p]) == "boolean" then
				s.show = s.show or {};
				s.show[p] = o.show[p];
			end
		end
	end
	local note = Clean(o.note, SP.NOTE_LEN);
	if note ~= "" then
		s.note = note;
	end
	if type(o.tags) == "table" then
		for _, t in ipairs(o.tags) do
			local c = Clean(t, SP.TAG_LEN);
			if c ~= "" and (not s.tags or table.getn(s.tags) < SP.TAGS) then
				s.tags = s.tags or {};
				table.insert(s.tags, c);
			end
		end
	end
	local id = type(o.id) == "string" and string.match(o.id, "^[%w%-_]+$") and string.len(o.id) <= 40 and o.id or nil;
	s.id = id;
	s.made = Finite(o.made) and floor(o.made) or nil;
	return s;
end

-- Spots from text. how: "add" (yours kept: what's already there, by its id or within a yard of one,
-- is passed over), "maps" (the maps in the text replace yours of the same map) or "all" (every spot of
-- yours goes first). Returns a summary { added, skipped, bad, maps } or nil and why.
function SP.Import(text, how)
	text = tostring(text or "");
	text = string.gsub(text, "^%s+", "");
	if text == "" then
		return nil, "nothing to import: paste the text first";
	end
	local doc, why = J.Decode(text);
	if not doc then
		return nil, "not spots text (" .. tostring(why) .. ")";
	end
	if type(doc) ~= "table" or doc.format ~= SP.FORMAT then
		return nil, "not spots text (no \"format\": \"" .. SP.FORMAT .. "\")";
	end
	if (tonumber(doc.version) or 0) > SP.VERSION then
		return nil, "made by a newer Lair Watch (version " .. tostring(doc.version) .. "): update to import it";
	end
	if type(doc.maps) ~= "table" then
		return nil, "no maps in it";
	end
	local d = SP.DB();
	local sum = { added = 0, skipped = 0, bad = 0, maps = 0 };
	-- check it all first: nothing changes if the text is bad throughout
	local plan = {};
	for _, m in ipairs(doc.maps) do
		local key = type(m) == "table" and type(m.key) == "string" and string.match(m.key, "^[%w_%-]+$") and string.len(m.key) <= 40 and m.key;
		if key and type(m.spots) == "table" then
			local spots = {};
			for _, o in ipairs(m.spots) do
				local s = In(o);
				if s then
					table.insert(spots, s);
				else
					sum.bad = sum.bad + 1;
				end
			end
			local fr;
			local mf = m.frame;
			if type(mf) == "table" and type(mf.file) == "string" and string.match(mf.file, "^[%w_%-]+$") and string.len(mf.file) <= 60
					and Finite(mf.left) and Finite(mf.top) and Finite(mf.width) and Finite(mf.height) and mf.width > 0 and mf.height > 0 then
				fr = { file = mf.file, level = floor(Finite(mf.level) or 0), left = mf.left, top = mf.top, width = mf.width, height = mf.height };
			end
			table.insert(plan, { key = key, name = Clean(m.name, 60), spots = spots, frame = fr });
		else
			sum.bad = sum.bad + 1;
		end
	end
	if table.getn(plan) == 0 then
		return nil, "no maps in it that could be read";
	end
	if how == "all" then
		-- (each map's place on the world map is kept: it isn't a spot)
		for _, m in pairs(d.maps) do
			if type(m) == "table" then
				m.list = {};
			end
		end
	end
	local total = SP.Count();
	for _, p in ipairs(plan) do
		if how == "maps" and d.maps[p.key] then
			total = total - table.getn(SP.List(p.key));
			d.maps[p.key].list = {};
		end
		local list = SP.List(p.key, true);
		if (d.maps[p.key].name == p.key or not d.maps[p.key].name) and p.name ~= "" then
			d.maps[p.key].name = p.name;
		end
		-- its map's place, when yours isn't known yet (yours, seen in the game, comes first)
		if p.frame and not SP.Frame0(p.key) then
			d.maps[p.key].frame = p.frame;
		end
		local any = false;
		for _, s in ipairs(p.spots) do
			local dup = s.id and SP.Find(s.id);
			if not dup then
				local near = SP.Nearest(p.key, s.x, s.y, 1);
				dup = near and abs((tonumber(near.z) or 0) - s.z) < 3 and near or nil;
			end
			if dup or table.getn(list) >= SP.MAX_PER_MAP or total >= SP.MAX_ALL then
				sum.skipped = sum.skipped + 1;
			else
				if not s.id then
					s.id = NewId();
				end
				if s.name == "" then
					s.name = "Spot " .. (table.getn(list) + 1);
				end
				table.insert(list, s);
				total = total + 1;
				sum.added = sum.added + 1;
				any = true;
			end
		end
		if any then
			sum.maps = sum.maps + 1;
		end
	end
	SP.changed = (SP.changed or 0) + 1;
	return sum;
end

-- ─── commands and keys ────────────────────────────────────────────────────────────────────────

-- /lairs spot [add [name] | remove | list | on | off | maps]
function SP.Slash(rest, print)
	rest = rest or "";
	local cmd, arg = string.match(rest, "^(%S*)%s*(.-)%s*$");
	local cfg = Cfg();
	if cmd == "add" or cmd == "mark" then
		local s, why = SP.MarkHere(arg ~= "" and arg or nil);
		if s then
			print(string.format("marked %s on %s (%.1f, %.1f, %.1f).", s.name, SP.MapName(SP.Here()), s.x, s.y, s.z));
		else
			print("can't mark a spot: " .. tostring(why) .. ".");
		end
	elseif cmd == "remove" or cmd == "delete" or cmd == "del" then
		local key = SP.Here();
		local hx, hy = SP.Hero();
		local s = key and hx and SP.Nearest(key, hx, hy, 10);
		if s then
			SP.Remove(s.id);
			print("removed " .. s.name .. ".");
		else
			print("no spot within 10 yd of you.");
		end
	elseif cmd == "list" then
		local key = SP.Here();
		local list = key and SP.List(key) or {};
		if table.getn(list) == 0 then
			print("no spots on this map." .. (key and "" or " (not on a map)"));
		else
			local hx, hy = SP.Hero();
			print(string.format("%d spots on %s:", table.getn(list), SP.MapName(key)));
			for i, s in ipairs(list) do
				local d = hx and floor(sqrt((s.x - hx) ^ 2 + (s.y - hy) ^ 2) + 0.5);
				print(string.format("  %d. %s%s%s", i, s.name, s.on == false and " (off)" or "", d and string.format(" · %d yd", d) or ""));
			end
		end
	elseif cmd == "maps" then
		local maps = SP.Maps();
		print(string.format("%d spots on %d maps.", SP.Count(), table.getn(maps)));
		for _, m in ipairs(maps) do
			print(string.format("  %s: %d", m.name, m.n));
		end
	elseif cmd == "on" or cmd == "off" then
		cfg.spots = cmd == "on";
		print("map spots " .. (cfg.spots and "shown" or "hidden") .. ".");
	elseif LW.options and LW.options.Show then
		LW.options.Show("speedrun");
	end
	if LW.options and LW.options.Refresh then
		LW.options.Refresh();
	end
end

-- the keys (Key Bindings > Lair Watch)
function LairWatch_SpotAdd()
	SP.Slash("add", LW.Print or print);
end
function LairWatch_SpotRemove()
	SP.Slash("remove", LW.Print or print);
end
function LairWatch_SpotToggle()
	local cfg = Cfg();
	SP.Slash(cfg.spots == false and "on" or "off", LW.Print or print);
end
BINDING_NAME_LAIRWATCH_SPOT_ADD = "Mark a map spot where you stand";
BINDING_NAME_LAIRWATCH_SPOT_REMOVE = "Remove the map spot nearest you";
BINDING_NAME_LAIRWATCH_SPOT_TOGGLE = "Show or hide map spots";
