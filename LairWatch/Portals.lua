-- LairWatch: the goblin portal's time left, and the rift's crystals.
--
-- What the game tells an addon (AzerothSurvivors' Rift.lua and Vault.lua, the server's lines):
--   * AZSRIFT (AZS_RIFT): st, got, need and m, the minimap's marks as `kind:mx:my` split by "/":
--     `v` the goblin treasury's portal, `p` the rift's sealed portal, `o` the rift's open one. The
--     map place is the zone map's (0 to 1, as GetPlayerMapPosition gives it).
--   * AZSVAULT (AZS_VAULT): st "enter" (the countdown once a hero steps in) or "open" (the
--     treasury), with `left` seconds at the line's arrival.
--   * AZSGATE (Passage.lua): `id,x,y,z,wing,bosses[,floor]` for each teleport portal standing, the
--     arena portals that carry the heroes on to the next arena (a wing, a tower's next floor). The
--     server also marks these on the minimap as `v`, the goblin portal's letter, so a `v` mark standing
--     on one (within GATE_YD) is a teleport portal, not the goblin portal.
--   * AZSPASSAGE (Passage.lua): st "enter" with `left` and `secs` once the move to the next arena
--     starts (the heroes stepped in, or the portal's wait ran out), "arrive" once there.
-- The goblin portal stays open 25 seconds (campaign.toml, [vault] open_seconds), on the run clock.
-- Its time left is counted from the moment its mark first comes, so it is only given when this
-- addon saw the mark come (not after a /reload with the portal already open).
--
-- Left out, and why:
--   * A next goblin portal timer: the game rolls it. Each stretch between two bosses brings a portal
--     only 60% of the time, at a random 30% to 70% of the stretch (campaign.toml, [vault] chance and
--     stretch_share), so no timer for it could be exact.
--   * The rift crystals' places: the server marks none (Rift.lua: "the crystals are to be found,
--     the server marks none"), and no addon call lists them. Only how many are gathered (got of
--     need) is told, and that is shown.

LairWatch = LairWatch or {};
local LW = LairWatch;
local Say, Tint, Shade, SeenOn = LW.Say, LW.Tint, LW.Shade, LW.Seen; -- (Draw.lua: only what changed is sent)
local PR = {};
LW.portals = PR;

local floor, max, min, abs, sqrt, sin = math.floor, math.max, math.min, math.abs, math.sqrt, math.sin;
local PI = math.pi;
local FONT = "Fonts\\FRIZQT__.TTF";

PR.OPEN_SECONDS = 25;   -- [vault] open_seconds
PR.SOON = 5;            -- its last seconds, in the "soon" colour
PR.STALE_AFTER = 10;    -- a `v` mark still there this long after 25 seconds is no goblin portal
PR.TELE_SECONDS = 42;   -- a teleport portal moves the heroes 42 to 43 seconds after it opens (counted in game)

local vault = nil;      -- the goblin portal standing: { mx, my, run, at, timed }
local rift = { got = 0, need = 0, open = false, sealed = false, boss = false, done = false };
local lastLine, lastM;
local seenLine = false; -- a line came this run without the goblin portal (so its next mark is new)
PR.rift = rift;

-- Teleport portals: the game's AZSGATE rows (exact places), the `v` marks found to be teleport
-- portals, and the move to the next arena once it starts.
PR.GATE_YD = 12;        -- a `v` mark this near a teleport portal is that portal (the map place is rounded)
local gates, gatesVer, lastGV = {}, 0, -1;
local tele = {};        -- the `v` marks that are teleport portals, this line
local stale = {};       -- `v` marks that stood well past the goblin portal's 25 seconds: not it
local passage = nil;    -- { left, secs, at, name } while the move runs
local seenT = {};       -- when each teleport portal first stood: "g:" its gate row, "m:" its mark
local firstRead = nil;  -- when this addon first read the lines (a portal there already isn't timed)
PR.gates = function() return gates; end
-- (1.41) the goblin portal's own mark standing (not a teleport portal's, nor /lairs test's made-up
-- one): { mx, my, run, at, timed }, the same table while it stands
PR.VaultMark = function()
	if PR.Read then
		PR.Read();
	end
	return vault;
end

local function RunNow()
	return (LW.RunClock and LW.RunClock()) or nil;
end

-- (a row's key never changes: made once, kept on it)
local function GateKey(g)
	local k = g.key;
	if not k then
		k = (g.id and g.id ~= "") and ("g:" .. g.id) or string.format("g:%.0f:%.0f", g.x or 0, g.y or 0);
		g.key = k;
	end
	return k;
end
-- Timed only when it came while this addon watched (not when found standing after a /reload).
local function Watching()
	return firstRead ~= nil and GetTime() - firstRead >= 2;
end
local function Seen(key, timed)
	local s = seenT[key];
	if not s then
		s = { run = RunNow(), at = GetTime(), timed = timed and true or false };
		seenT[key] = s;
	end
	return s;
end
local function DropSeen(prefix, keep)
	for k in pairs(seenT) do
		if string.sub(k, 1, 2) == prefix and not keep[k] then
			seenT[k] = nil;
		end
	end
end

local function Fields(msg)
	if type(AZS_Fields) == "function" then
		local ok, f = pcall(AZS_Fields, msg);
		if ok and type(f) == "table" then
			return f;
		end
	end
	local f = {};
	for k, v in string.gmatch(tostring(msg or ""), "([^;=]+)=([^;]*)") do
		f[k] = v;
	end
	return f;
end

-- The rows as Passage.lua reads them: `id,x,y,z,wing,entry:boss|…[,floor]` split by ";".
local function ReadGates(msg)
	local list = {};
	for row in string.gmatch(tostring(msg or ""), "[^;]+") do
		local id, x, y, z, wing, rest = string.match(row, "^([^,]*),([^,]*),([^,]*),([^,]*),([^,]*),?(.*)$");
		x, y, z = tonumber(x), tonumber(y), tonumber(z);
		if id and x and y and z then
			local floor = tonumber(string.match(rest or "", ",(%d+)$") or "");
			table.insert(list, { id = id, x = x, y = y, z = z, wing = wing ~= "" and wing or nil, floor = floor });
		end
	end
	return list;
end
PR.ReadGates = ReadGates;

local hooked = false;
local function Hook()
	if hooked or type(AZS) ~= "table" or type(AZS.On) ~= "function" then
		return hooked;
	end
	hooked = true;
	AZS.On("AZSGATE", function(msg)
		gates, gatesVer = ReadGates(msg), gatesVer + 1;
		local keep = {};
		for _, g in ipairs(gates) do
			local k = GateKey(g);
			keep[k] = true;
			Seen(k, Watching());
		end
		DropSeen("g:", keep);
	end);
	AZS.On("AZSPASSAGE", function(msg)
		local f = Fields(msg);
		if f.st == "enter" then
			passage = { left = tonumber(f.left) or 0, secs = tonumber(f.secs), at = GetTime(), name = f.name };
		else
			passage = nil;
		end
	end);
	AZS.On("AZSEND", function()
		gates, gatesVer, passage, seenT = {}, gatesVer + 1, nil, {};
	end);
	return true;
end
PR.Hook = Hook;

-- Whether a `v` mark is a teleport portal: one of the game's AZSGATE rows stands on it, or it stood
-- well past the goblin portal's time.
local function MarkKey(mk)
	return string.format("%.3f:%.3f", mk.mx or 0, mk.my or 0);
end
local function IsGate(mk)
	if stale[MarkKey(mk)] then
		return true;
	end
	if table.getn(gates) == 0 then
		return false;
	end
	local x, y = PR.MapToWorld(mk.mx, mk.my);
	if not x then
		return false;
	end
	for _, g in ipairs(gates) do
		local dx, dy = g.x - x, g.y - y;
		if dx * dx + dy * dy <= PR.GATE_YD * PR.GATE_YD then
			mk.gate = g;
			return true;
		end
	end
	return false;
end

local function Parse(m)
	local out = {};
	for entry in string.gmatch(tostring(m or ""), "[^/]+") do
		local kind, mx, my = string.match(entry, "^(%a):([%d%.%-]+):([%d%.%-]+)$");
		if kind then
			table.insert(out, { kind = kind, mx = tonumber(mx), my = tonumber(my) });
		end
	end
	return out;
end

-- A map place (0 to 1) in world yards, from the arena's centre or your own map place.
function PR.MapToWorld(mx, my)
	local z = AZS_ZONE;
	if type(z) ~= "table" or not (mx and my) then
		return nil;
	end
	local mw, mh = tonumber(z.mw), tonumber(z.mh);
	if not (mw and mh and mw > 0 and mh > 0) then
		return nil;
	end
	local acx, acy = tonumber(z.acx), tonumber(z.acy);
	if acx and acy and LW.ArenaCentre then
		local cx, cy = LW.ArenaCentre();
		if cx and cy then
			return cx + (acy - my) * mh, cy + (acx - mx) * mw;
		end
	end
	local h = LW.state and LW.state.hero;
	if type(GetPlayerMapPosition) == "function" and h and h.x then
		local px, py = GetPlayerMapPosition("player");
		px, py = tonumber(px), tonumber(py);
		if px and py and (px ~= 0 or py ~= 0) then
			return h.x + (py - my) * mh, h.y + (px - mx) * mw;
		end
	end
	return nil;
end

-- The lines: called on each update; cheap when nothing came.
local function Read()
	local r = AZS_RIFT;
	if type(r) ~= "table" then
		return;
	end
	Hook();
	firstRead = firstRead or GetTime();
	local m = tostring(r.m or "");
	if r == lastLine and m == lastM and gatesVer == lastGV then
		return;
	end
	local first = lastLine == nil;
	local sameLine = r == lastLine and m == lastM;
	lastLine, lastM, lastGV = r, m, gatesVer;
	rift.got, rift.need = tonumber(r.got) or 0, tonumber(r.need) or 0;
	rift.open, rift.sealed, rift.mark = false, false, nil;
	local v, vs = nil, {};
	tele = {};
	for _, mk in ipairs(Parse(m)) do
		if mk.kind == "v" then
			table.insert(vs, mk);
		elseif mk.kind == "o" then
			rift.open, rift.mark = true, mk;
		elseif mk.kind == "p" then
			rift.sealed = true;
			rift.mark = rift.mark or mk;
		end
	end
	-- a new rift sealed again after the last one was done: that one counts afresh
	if rift.done and rift.sealed and not rift.open and rift.got < rift.need then
		rift.done, rift.boss = false, false;
	end
	-- the goblin portal comes alone: two `v` marks with no AZSGATE rows to tell them apart are both
	-- teleport portals
	local alone = table.getn(vs) < 2 or table.getn(gates) > 0;
	local keep = {};
	for _, mk in ipairs(vs) do
		if not alone or IsGate(mk) then
			table.insert(tele, mk);
			local k = "m:" .. MarkKey(mk);
			keep[k] = true;
			local s = Seen(k, seenLine and not first);
			-- its gate row came later than its mark: the mark's time is the portal's
			local gs = mk.gate and seenT[GateKey(mk.gate)];
			if gs and s.timed and (not gs.timed or (s.run and gs.run and s.run < gs.run)) then
				gs.run, gs.at, gs.timed = s.run, s.at, true;
			end
		elseif not v then
			v = mk;
		end
	end
	DropSeen("m:", keep);
	if v and vault and sameLine and (vault.mx ~= v.mx or vault.my ~= v.my) then
		vault = nil;
	end
	if v then
		if not vault then
			-- timed only when it came while this addon watched (a line without it came before)
			vault = { mx = v.mx, my = v.my, run = RunNow(), at = GetTime(), timed = seenLine and not first };
		else
			vault.mx, vault.my = v.mx, v.my;
		end
	else
		vault = nil;
		-- a line from the server (the game's own empty table from its load is none)
		if next(r) ~= nil then
			seenLine = true;
		end
	end
end
PR.Read = Read;

-- A new run: what was seen is old.
function PR.NewRun()
	vault, lastLine, lastM, seenLine = nil, nil, nil, false;
	tele, stale, passage, seenT = {}, {}, nil, {};
	rift.got, rift.need, rift.open, rift.sealed, rift.mark = 0, 0, false, false, nil;
	rift.boss, rift.done = false, false;
end

-- The rift's boss (AZS_UNITS' rows of kind "rift", the boss the open portal brings): seen alive,
-- then gone (or at 0 health), the rift is done.
local function RiftBoss()
	local units = AZS_UNITS;
	if type(units) ~= "table" then
		return;
	end
	local alive = false;
	for i = 1, table.getn(units) do
		local u = units[i];
		if type(u) == "table" and u.kind == "rift" and (tonumber(u.hp) or 1) > 0 then
			alive = true;
		end
	end
	if alive then
		rift.boss, rift.done = true, false;
	elseif rift.boss then
		rift.boss, rift.done = false, true;
	end
end
PR.RiftBoss = RiftBoss;

-- The ground round a spot, from the creatures standing near it: AZS_WorldUnits(0) lists every
-- creature the client knows, with the height of its feet. The middle height of the 5 nearest within
-- 15 yd (a flyer or one on a ledge doesn't pull it), and how many there were.
local NEAR_YD, NEAR_MOST = 15, 5;
local function NearZ(x, y)
	local units = LW.WorldUnits();
	if type(units) ~= "table" then
		return nil;
	end
	local near = {};
	for i = 1, table.getn(units) do
		local u = units[i];
		if type(u) == "table" and not u.player then
			local ux, uy, uz = tonumber(u.x), tonumber(u.y), tonumber(u.z);
			if ux and uy and uz then
				local d = (ux - x) * (ux - x) + (uy - y) * (uy - y);
				if d < NEAR_YD * NEAR_YD then
					table.insert(near, { d = d, z = uz });
				end
			end
		end
	end
	local n = table.getn(near);
	if n == 0 then
		return nil;
	end
	table.sort(near, function(a, b) return a.d < b.d; end);
	n = math.min(n, NEAR_MOST);
	local zs = {};
	for i = 1, n do
		zs[i] = near[i].z;
	end
	table.sort(zs);
	return zs[math.floor((n + 1) / 2)], n;
end
PR.NearZ = NearZ;

-- The ground's own heights round the arena (Heights.lua v 2, 1.38, from Blizzard's own map files):
-- the game's own terrain points for each map chunk, so the ground between them comes out exactly as
-- the game works it out, and every other walkable surface (buildings, bridges, rocks) on a 1 yd
-- grid. Only for this map (AZS_ZONE.map); only the chunks and rows asked for are unpacked, a few kept.
local hDig;
local function HDigits()
	if not hDig then
		hDig = {};
		local s = LW.HEIGHTS and LW.HEIGHTS.digits or "";
		for i = 1, string.len(s) do
			hDig[string.byte(s, i)] = i - 1;
		end
	end
	return hDig;
end
local function Memo(g, which)
	local m = g[which];
	if not m or m.n >= 48 then
		m = { n = 0 };
		g[which] = m;
	end
	return m;
end
-- A chunk's 145 heights (yd), or nil.
local function Chunk(g, key)
	local m = g._t;
	if m and m[key] then
		return m[key];
	end
	local s = g.t and g.t[key];
	if not s then
		return nil;
	end
	local dig, B, w, base = HDigits(), string.len(LW.HEIGHTS.digits), g.tw or 2, g.tb or 0;
	local hs, p = {}, 1;
	for k = 1, 145 do
		local v = 0;
		for _ = 1, w do
			v = v * B + (dig[string.byte(s, p)] or 0);
			p = p + 1;
		end
		hs[k] = (v + base) / 10;
	end
	m = Memo(g, "_t");
	m[key], m.n = hs, m.n + 1;
	return hs;
end
-- The height at (a, b) on the plane through three points (a, b, z).
local function Bary(a1, b1, z1, a2, b2, z2, a3, b3, z3, a, b)
	local det = (b2 - b3) * (a1 - a3) + (a3 - a2) * (b1 - b3);
	local l1 = ((b2 - b3) * (a - a3) + (a3 - a2) * (b - b3)) / det;
	local l2 = ((b3 - b1) * (a - a3) + (a1 - a3) * (b - b3)) / det;
	return l1 * z1 + l2 * z2 + (1 - l1 - l2) * z3;
end
-- The terrain's height at (x, y), as the game makes it (four triangles round each cell's middle
-- point), or nil (no chunk there, or a hole).
local function TerrainAt(g, x, y)
	local H = LW.HEIGHTS;
	local O, CH = H.origin, H.chunk;
	local kx, ky = floor((O - x) / CH), floor((O - y) / CH);
	local key = kx * 4096 + ky;
	local h = Chunk(g, key);
	if not h then
		return nil;
	end
	local u, v = (O - kx * CH - x) / (CH / 8), (O - ky * CH - y) / (CH / 8);
	local r, c = min(7, floor(u)), min(7, floor(v));
	local holes = g.th and g.th[key];
	if holes and floor(holes / 2 ^ (floor(r / 2) * 4 + floor(c / 2))) % 2 == 1 then
		return nil;
	end
	local fr, fc = u - r, v - c;
	local TL, TR = h[r * 17 + c + 1], h[r * 17 + c + 2];
	local BL, BR = h[(r + 1) * 17 + c + 1], h[(r + 1) * 17 + c + 2];
	local M = h[r * 17 + 9 + c + 1];
	local dy, dx = fr - 0.5, fc - 0.5;
	if abs(dy) >= abs(dx) then
		if dy < 0 then
			return Bary(0, 0, TL, 0, 1, TR, 0.5, 0.5, M, fr, fc);
		end
		return Bary(1, 0, BL, 1, 1, BR, 0.5, 0.5, M, fr, fc);
	elseif dx < 0 then
		return Bary(0, 0, TL, 1, 0, BL, 0.5, 0.5, M, fr, fc);
	end
	return Bary(0, 1, TR, 1, 1, BR, 0.5, 0.5, M, fr, fc);
end
-- The other surfaces at grid point (i, j): a list of heights, or nil.
local function FloorsAt(g, i, j)
	if i < 0 or j < 0 or i >= (g.nx or 0) or j >= (g.ny or 0) then
		return nil;
	end
	local m = g._f;
	local row = m and m[i];
	if not row then
		local s = g.f and g.f[i + 1] or "";
		local dig, B, w, base = HDigits(), string.len(LW.HEIGHTS.digits), g.fw or 2, g.fb or 0;
		row = {};
		local p, jj, n = 1, 0, string.len(s);
		while p <= n do
			local k = dig[string.byte(s, p)] or 0;
			p = p + 1;
			if k == 0 then
				jj = jj + (dig[string.byte(s, p)] or 1);
				p = p + 1;
			else
				local hs = {};
				for t = 1, k do
					local v = 0;
					for _ = 1, w do
						v = v * B + (dig[string.byte(s, p)] or 0);
						p = p + 1;
					end
					hs[t] = (v + base) / 10;
				end
				row[jj] = hs;
				jj = jj + 1;
			end
		end
		m = Memo(g, "_f");
		m[i], m.n = row, m.n + 1;
	end
	return row[j];
end
-- This map's arena grid holding (x, y), or nil.
local function GridAt(x, y)
	local H, zn = LW.HEIGHTS, AZS_ZONE;
	local map = type(zn) == "table" and tonumber(zn.map);
	if not (H and H.v == 2 and map and x and y) then
		return nil;
	end
	-- (boxes of one map's arenas can overlap, as Torghast's floors do: the one whose middle is nearest)
	local best, bestD;
	for _, g in ipairs(H.list or {}) do
		if g.map == map and x >= g.x0 and x <= g.x1 and y >= g.y0 and y <= g.y1 then
			local dx, dy = x - (g.x0 + g.x1) / 2, y - (g.y0 + g.y1) / 2;
			local d = dx * dx + dy * dy;
			if not bestD or d < bestD then
				best, bestD = g, d;
			end
		end
	end
	return best;
end
-- Every surface at one grid point (i, j) of g: its floors and the terrain there.
local function PointSurfaces(g, i, j)
	local out = {};
	local t = TerrainAt(g, g.fx0 + i, g.fy0 + j);
	if t then
		table.insert(out, t);
	end
	for _, h in ipairs(FloorsAt(g, i, j) or {}) do
		table.insert(out, h);
	end
	return out;
end
-- Every surface at x, y (lowest first), or nil off the grids: the terrain there, exact, and the other
-- surfaces at the nearest 1 yd point.
local function MapSurfaces(x, y)
	local g = GridAt(x, y);
	if not g then
		return nil;
	end
	local out = {};
	local t = TerrainAt(g, x, y);
	if t then
		table.insert(out, t);
	end
	for _, h in ipairs(FloorsAt(g, floor(x - g.fx0 + 0.5), floor(y - g.fy0 + 0.5)) or {}) do
		if not t or abs(h - t) >= 0.1 then
			table.insert(out, h);
		end
	end
	if not out[1] then
		return nil;
	end
	table.sort(out);
	return out;
end
PR.MapSurfaces = MapSurfaces;
-- The surface at x, y nearest a height (the creatures' round it, else yours), or nil. A map
-- surface more than MAP_TRUST yd from the creatures standing there is not taken: the server may
-- have changed that ground from the base game's.
PR.MAP_TRUST = 4;
local function MapZ(x, y, near, you)
	local surf = MapSurfaces(x, y);
	local n = surf and table.getn(surf) or 0;
	if n == 0 then
		return nil;
	end
	local ref, best = near or you, surf[1];
	if ref then
		for i = 2, n do
			if abs(surf[i] - ref) < abs(best - ref) then
				best = surf[i];
			end
		end
	end
	if near and abs(best - near) > PR.MAP_TRUST then
		return nil;
	end
	return best;
end
PR.MapZ = MapZ;
-- A portal's height on the ground (1.37.01: settled, never back and forth). The game tells only its
-- place on the map, so its height comes from what stands there, best first:
--   4 "on":   feet seen right on it: yours (on the ground) or a creature's within ON_YD of its centre
--             (the portal's own object, if the client lists one, counts the same way);
--   3 "map":  the map's own ground there (Heights.lua), the floor nearest the best height known;
--   2 "near": the ground the creatures round it stand on (a slope fitted through them where it can);
--   1 "you":  the ground under you when it was first seen.
-- It takes the best there is at first sight, then changes only for a better kind ("you" gives way to
-- "near", anything to "on"), never for the same kind or a worse one, so creatures walking past can't
-- move it. "on" itself is refined only by feet seen nearer its centre (each change half as far
-- out as the last), so it settles in a step or two. Its place is kept too (the first one known): a
-- place that wavers by a fraction of a yard can't pick another grid point. `rec.z` keeps the height,
-- `rec.zFrom` its kind, `rec.zRank` its rank.
PR.ON_YD = 1.5;
local RANK = { you = 1, near = 2, map = 3, on = 4 };
PR.RANK = RANK;

-- The creatures round (x, y) within NEAR_YD: their median height, how many, and a plane fitted
-- through them evaluated at (x, y) (nil unless 4 or more spread round it agree within 3 yd).
local function NearFit(x, y)
	local units = LW.WorldUnits();
	if type(units) ~= "table" then
		return nil;
	end
	local pts = {};
	for i = 1, table.getn(units) do
		local u = units[i];
		if type(u) == "table" and not u.player then
			local ux, uy, uz = tonumber(u.x), tonumber(u.y), tonumber(u.z);
			if ux and uy and uz then
				local dx, dy = ux - x, uy - y;
				if dx * dx + dy * dy < NEAR_YD * NEAR_YD then
					table.insert(pts, { dx, dy, uz });
				end
			end
		end
	end
	local med, n = NearZ(x, y);
	if table.getn(pts) < 4 then
		return med, n, nil;
	end
	-- least squares z = a + b*dx + c*dy, twice: the second time without points 3 yd off the first
	local function Fit(list)
		local n0, sx, sy, sz, sxx, syy, sxy, sxz, syz = 0, 0, 0, 0, 0, 0, 0, 0, 0;
		for _, q in ipairs(list) do
			local a, b, c = q[1], q[2], q[3];
			n0, sx, sy, sz = n0 + 1, sx + a, sy + b, sz + c;
			sxx, syy, sxy, sxz, syz = sxx + a * a, syy + b * b, sxy + a * b, sxz + a * c, syz + b * c;
		end
		if n0 < 4 then
			return nil;
		end
		-- normal equations, solved by Cramer's rule
		local m11, m12, m13, m22, m23, m33 = n0, sx, sy, sxx, sxy, syy;
		local det = m11 * (m22 * m33 - m23 * m23) - m12 * (m12 * m33 - m23 * m13) + m13 * (m12 * m23 - m22 * m13);
		if abs(det) < 1e-3 * n0 * n0 * n0 then
			return nil; -- all in a line: no slope to tell
		end
		local a = (sz * (m22 * m33 - m23 * m23) - m12 * (sxz * m33 - m23 * syz) + m13 * (sxz * m23 - m22 * syz)) / det;
		local b = (m11 * (sxz * m33 - syz * m23) - sz * (m12 * m33 - m23 * m13) + m13 * (m12 * syz - sxz * m13)) / det;
		local c = (m11 * (m22 * syz - m23 * sxz) - m12 * (m12 * syz - sxz * m13) + sz * (m12 * m23 - m22 * m13)) / det;
		return a, b, c;
	end
	-- the slope most of them stand on: of the planes through any three (the 12 nearest), the one with
	-- the most within 1 yd of it, then fitted through those (a ledge, a flyer, one on a step left out)
	table.sort(pts, function(p, q) return p[1] * p[1] + p[2] * p[2] < q[1] * q[1] + q[2] * q[2]; end);
	while table.getn(pts) > 12 do
		table.remove(pts);
	end
	local np = table.getn(pts);
	local bestIn, bestErr;
	for i = 1, np - 2 do
		for j = i + 1, np - 1 do
			for k = j + 1, np do
				local p1, p2, p3 = pts[i], pts[j], pts[k];
				local ux, uy, uz = p2[1] - p1[1], p2[2] - p1[2], p2[3] - p1[3];
				local vx, vy, vz = p3[1] - p1[1], p3[2] - p1[2], p3[3] - p1[3];
				local nz = ux * vy - uy * vx;
				if abs(nz) > 2 then -- not three in a line (twice their triangle's area, in square yards)
					local nx, ny = uy * vz - uz * vy, uz * vx - ux * vz;
					local b, c = -nx / nz, -ny / nz;
					if b * b + c * c <= 1 then
						local a = p1[3] - b * p1[1] - c * p1[2];
						local list, err = {}, 0;
						for m = 1, np do
							local r = abs(a + b * pts[m][1] + c * pts[m][2] - pts[m][3]);
							if r <= 1 then
								table.insert(list, pts[m]);
								err = err + r;
							end
						end
						local cnt = table.getn(list);
						if not bestIn or cnt > table.getn(bestIn) or (cnt == table.getn(bestIn) and err < bestErr) then
							bestIn, bestErr = list, err;
						end
					end
				end
			end
		end
	end
	if bestIn and table.getn(bestIn) >= 4 and table.getn(bestIn) * 2 > np then
		local a, b, c = Fit(bestIn);
		if a and b * b + c * c <= 1 then
			return med, n, a;
		end
	end
	return med, n, nil;
end
PR.NearFit = NearFit;

-- Feet right on the spot: yours on the ground, or the nearest creature's within ON_YD; the height
-- and how far from the centre, or nil.
local function OnSpot(x, y)
	local best, bestD;
	local h = LW.state and LW.state.hero;
	local g = h and (h.gz or h.z);
	if g and h.x and h.y and (not LW.Grounded or LW.Grounded()) then
		local d = math.sqrt((h.x - x) * (h.x - x) + (h.y - y) * (h.y - y));
		if d <= PR.ON_YD then
			best, bestD = g, d;
		end
	end
	local units = LW.WorldUnits();
	if type(units) == "table" then
		for i = 1, table.getn(units) do
			local u = units[i];
			if type(u) == "table" and not u.player then
				local ux, uy, uz = tonumber(u.x), tonumber(u.y), tonumber(u.z);
				if ux and uy and uz then
					local d = math.sqrt((ux - x) * (ux - x) + (uy - y) * (uy - y));
					if d <= PR.ON_YD and (not bestD or d < bestD) then
						best, bestD = uz, d;
					end
				end
			end
		end
	end
	return best, bestD;
end
PR.OnSpot = OnSpot;

-- The height in a list nearest h.
local function Nearest(list, h)
	local best = list and list[1];
	if not best then
		return nil;
	end
	for i = 2, table.getn(list) do
		if abs(list[i] - h) < abs(best - h) then
			best = list[i];
		end
	end
	return best;
end

-- The surface nearest h at (x, y), blended (1.37.02; 1.38): the terrain's own height where that's
-- the one, else the same surface at the four 1 yd points round it, blended (a ramp, a stair, a
-- floor's edge); nil if those spread over 6 yd (a wall, a ledge: then the nearest point's stands).
local function Blend(x, y, h)
	local g = GridAt(x, y);
	if not g then
		return nil;
	end
	local t = TerrainAt(g, x, y);
	if t and abs(t - h) < 0.1 then
		return t;
	end
	local fi, fj = x - g.fx0, y - g.fy0;
	local i0, j0 = floor(fi), floor(fj);
	local a = Nearest(PointSurfaces(g, i0, j0), h);
	local b = Nearest(PointSurfaces(g, i0, j0 + 1), h);
	local c = Nearest(PointSurfaces(g, i0 + 1, j0), h);
	local d = Nearest(PointSurfaces(g, i0 + 1, j0 + 1), h);
	if not (a and b and c and d) or max(a, b, c, d) - min(a, b, c, d) > 6 then
		return nil;
	end
	local u, v = fi - i0, fj - j0;
	return (a * (1 - v) + b * v) * (1 - u) + (c * (1 - v) + d * v) * u;
end
PR.Blend = Blend;

-- The map's floor at (x, y) nearest a height, or nil (no map there, or none within `within` yd);
-- blended between the grid points round it where they agree.
local function Floor(x, y, ref, within)
	local surf = MapSurfaces(x, y);
	if not (surf and surf[1]) then
		return nil;
	end
	local best = ref and Nearest(surf, ref) or surf[1];
	if ref and within and abs(best - ref) > within then
		return nil;
	end
	return Blend(x, y, best) or best;
end

local function Take(rec, z, from)
	rec.z, rec.zFrom, rec.zRank = z, from, RANK[from];
end

local function Height(rec, x, y)
	if not (x and y) then
		return rec.z or 0;
	end
	-- its place for the height: the first one known, unless the place itself moved (2 yd or more)
	if rec.hx and ((rec.hx - x) * (rec.hx - x) + (rec.hy - y) * (rec.hy - y) >= 4) then
		rec.z, rec.zFrom, rec.zRank, rec.onD, rec.hx, rec.hy, rec.nearAt = nil, nil, nil, nil, nil, nil, nil;
	end
	if not rec.hx then
		rec.hx, rec.hy = x, y;
	end
	x, y = rec.hx, rec.hy;
	local rank = rec.zRank or 0;
	-- feet on the spot: the best there is (each later one only if it stood half as far from the centre)
	local oz, od = OnSpot(x, y);
	if oz and (rank < RANK.on or od < (rec.onD or 99) / 2) then
		-- on a known map the floor there nearest those feet (the exact spot), if one is that near
		Take(rec, Floor(x, y, oz, 1.5) or oz, "on");
		rec.onD = max(od, 0.05);
		return rec.z;
	end
	if rank >= RANK.map then
		return rec.z; -- settled: nothing below "on" moves it
	end
	local now = GetTime();
	if rec.nearAt and now - rec.nearAt < 0.5 and now >= rec.nearAt then
		return rec.z or 0;
	end
	rec.nearAt = now;
	local h = LW.state and LW.state.hero;
	local g = h and (h.gz or h.z);
	local med, n, fit = NearFit(x, y);
	local nearZ = fit or med;
	-- the map's ground: the floor nearest the creatures' height, else yours; not one well off the
	-- creatures' (the server may have changed that ground)
	local mz = Floor(x, y, nearZ or rec.z or g);
	if mz and nearZ and abs(mz - nearZ) > PR.MAP_TRUST then
		mz = nil;
	end
	if mz then
		Take(rec, mz, "map");
	elseif nearZ and (n or 0) >= 1 and rank < RANK.near then
		Take(rec, nearZ, "near");
		rec.nearN = n;
	elseif nearZ and rec.zFrom == "near" and (rec.nearN or 0) < 4 and (n or 0) >= 4 then
		-- a first guess from one to three creatures gives way, once, to one from four or more
		Take(rec, nearZ, "near");
		rec.nearN = n;
	elseif not rec.z and g then
		Take(rec, g, "you");
	end
	return rec.z or 0;
end
PR.Height = Height;

-- /lairs portal: where the goblin portal is and how its height was found.
function PR.Status(print)
	local v = PR.Vault();
	if not v then
		print("No goblin portal standing.");
		return;
	end
	print(string.format("Goblin portal at map %.5f, %.5f: world %.1f, %.1f, height %.1f (%s).", v.mx or 0, v.my or 0,
		v.x or 0, v.y or 0, v.z or 0, tostring(vault and vault.zFrom or "?")));
	local surf = MapSurfaces(v.x, v.y);
	if surf then
		local t = {};
		for i = 1, table.getn(surf) do
			t[i] = string.format("%.1f", surf[i]);
		end
		print("  The map's ground there: " .. table.concat(t, ", "));
	else
		print("  No map ground for this arena (the creatures' and yours are used).");
	end
	local units = type(AZS_WorldUnits) == "function" and AZS_WorldUnits(0) or {};
	local shown = 0;
	for _, u in ipairs(units) do
		local ux, uy, uz = tonumber(u.x), tonumber(u.y), tonumber(u.z);
		if ux and uy and uz and not u.player then
			local d = math.sqrt((ux - v.x) * (ux - v.x) + (uy - v.y) * (uy - v.y));
			if d <= 4 and shown < 8 then
				shown = shown + 1;
				print(string.format("  Within 4 yd: entry %s at %.1f yd, height %.1f", tostring(u.entry or "?"), d, uz));
			end
		end
	end
	if shown == 0 then
		print("  Nothing listed within 4 yd of it.");
	end
end

-- The goblin portal: its world place (x, y, z), its seconds left (nil: not known) and whether a
-- hero has stepped in (the treasury's countdown or the treasury itself).
function PR.Vault()
	Read();
	local test = LW.state and LW.state.test;
	if not vault and test and test.cx then
		-- /lairs test: a made-up portal near you, its 25 seconds over and over
		local h = LW.state.hero;
		local left = PR.OPEN_SECONDS - ((GetTime() - (test.start or 0)) % PR.OPEN_SECONDS);
		return { x = test.cx + 18, y = test.cy - 14, z = h and (h.gz or h.z) or 0, left = left, test = true };
	end
	if not vault then
		return nil;
	end
	local x, y = PR.MapToWorld(vault.mx, vault.my);
	-- its height: the ground's is not told (Height says how it's found)
	local z = Height(vault, x, y);
	x, y = vault.hx or x, vault.hy or y; -- drawn at the place its height was found for
	local left;
	if vault.timed then
		local now = RunNow();
		local spent = (now and vault.run) and (now - vault.run) or (GetTime() - vault.at);
		if spent > PR.OPEN_SECONDS + PR.STALE_AFTER then
			-- still standing well after the goblin portal closes: a teleport portal the gate rows missed
			stale[MarkKey(vault)] = true;
			seenT["m:" .. MarkKey(vault)] = { run = vault.run, at = vault.at, timed = true };
			vault, lastGV = nil, -1;
			return nil;
		end
		left = max(0, PR.OPEN_SECONDS - spent);
	end
	return { x = x, y = y, z = z, left = left, mx = vault.mx, my = vault.my };
end

-- A teleport portal's seconds left (nil: not known), from when it first stood.
local function TeleLeft(t)
	if not (t and t.timed) then
		return nil;
	end
	local now = RunNow();
	local spent = (now and t.run) and (now - t.run) or (GetTime() - t.at);
	return max(0, PR.TELE_SECONDS - spent);
end

-- The teleport portals standing (each { x, y, z, wing, floor, left }: the game's own place and
-- height when its AZSGATE row is known; left is its seconds until it moves the heroes, nil when it
-- was already there when this addon started watching).
function PR.Teleports()
	Read();
	local out = {};
	if table.getn(gates) > 0 then
		for _, g in ipairs(gates) do
			table.insert(out, { x = g.x, y = g.y, z = g.z, wing = g.wing, floor = g.floor, left = TeleLeft(seenT[GateKey(g)]) });
		end
	else
		for _, mk in ipairs(tele) do
			local x, y = PR.MapToWorld(mk.mx, mk.my);
			local k = mk.key; -- (a mark read from the line keeps its place: its key is made once)
			if not k then
				k = "m:" .. MarkKey(mk);
				mk.key = k;
			end
			local t = seenT[k];
			local z = t and x and Height(t, x, y) or nil;
			table.insert(out, { x = t and t.hx or x, y = t and t.hy or y, z = z, mx = mk.mx, my = mk.my, left = TeleLeft(t) });
		end
	end
	return out;
end
function PR.Passage()
	if not passage then
		return nil;
	end
	-- its seconds run only while the game plays (a pause or a card to choose holds them)
	local now = GetTime();
	local ph = AZS_RUN and AZS_RUN.ph;
	passage.last = passage.last or passage.at;
	if not ph or ph == "playing" then
		passage.spent = (passage.spent or 0) + max(0, now - passage.last);
	end
	passage.last = now;
	local spent = passage.spent or 0;
	local left = max(0, passage.left - spent);
	if left <= 0 and spent > passage.left + 6 then
		passage = nil; -- no "arrive" came: the line was lost
		return nil;
	end
	return left, passage.name;
end

-- The treasury's seconds left (the game's own line), while it stands.
function PR.Treasury()
	local v = AZS_VAULT;
	if type(v) ~= "table" or not (v.st == "enter" or v.st == "open") then
		return nil;
	end
	local left = tonumber(v.left) or 0;
	local at = tonumber(v.at);
	local ph = AZS_RUN and AZS_RUN.ph;
	if at and ph == "playing" then
		left = left - (GetTime() - at);
	end
	return v.st, max(0, left);
end

-- The rift portal's world place, when it stands (and its rift isn't done).
function PR.RiftPortal()
	Read();
	local mk = not rift.done and rift.mark;
	if not mk then
		return nil;
	end
	local x, y = PR.MapToWorld(mk.mx, mk.my);
	-- (Height keeps its first place and finds the height again only if it moved 2 yd or more)
	local z = Height(mk, x, y);
	return { x = mk.hx or x, y = mk.hy or y, z = z, open = rift.open };
end

-- Rows for the timers box: { name, status, colour key } each, as its settings say.
function PR.Rows(cfg)
	local out = {};
	if not (cfg and cfg.enabled) then
		return out;
	end
	Read();
	local Clock = LW.Clock;
	if cfg.boxPortal then
		local st, tl = PR.Treasury();
		if st then
			local got, of = tonumber(AZS_VAULT.got), tonumber(AZS_VAULT.of);
			local caught = (st == "open" and got and of and of > 0) and string.format("%d / %d · ", got, of) or "";
			table.insert(out, { "Goblin treasury", st == "enter" and "stepping in" or caught .. Clock(tl) .. " left", "portal" });
		else
			local v = PR.Vault();
			if v then
				local soon = v.left and v.left <= PR.SOON;
				table.insert(out, { "Goblin portal", v.left and (Clock(v.left) .. " left") or "open", soon and "portalSoon" or "portal",
					v.left and v.left / PR.OPEN_SECONDS or nil });
			end
		end
	end
	if cfg.boxPortal then
		local pl = PR.Passage();
		if pl then
			table.insert(out, { "Teleporting", Clock(pl), "portal" });
		else
			-- one row for each, with where it leads and its time left
			for _, t in ipairs(PR.Teleports()) do
				local where = t.floor and string.format("to floor %d", t.floor) or t.wing;
				local time = t.left and (Clock(t.left) .. " left") or nil;
				local status = (where and time) and (where .. " · " .. time) or where or time or "open";
				local soon = t.left and t.left <= PR.SOON;
				table.insert(out, { "Teleport portal", status, soon and "portalSoon" or "teleport", t.left and t.left / PR.TELE_SECONDS or nil });
			end
		end
	end
	RiftBoss();
	if cfg.boxRift and rift.need > 0 and not (rift.done and cfg.boxRiftHide) then
		local status;
		if rift.boss then
			status = "boss up";
		elseif rift.open then
			status = "portal open";
		elseif rift.got >= rift.need then
			status = string.format("%d / %d crystals", rift.got, rift.need);
		else
			status = string.format("%d / %d crystals", rift.got, rift.need);
		end
		table.insert(out, { "Rift", status, "rift", rift.need > 0 and min(1, rift.got / rift.need) or nil });
	end
	return out;
end

-- ─── the ground telegraph: a ring round the goblin portal, its fill draining, the time over it ──

local FH, TH = {}, {};
local function Ring(key, H, x, y, z, R, c, fill, p, soon, text, cfg)
	local D = LW.draw;
	local st = PR.styles and PR.styles[key];
	if not st then
		st = { line = {}, fill = {}, width = 2.5, glow = false, pulseOn = false, frontOn = true, fillOn = true, areaOn = true };
		PR.styles = PR.styles or {};
		PR.styles[key] = st;
	end
	st.line[1], st.line[2], st.line[3], st.line[4] = c[1], c[2], c[3], 1;
	st.fill[1], st.fill[2], st.fill[3], st.fill[4] = c[1], c[2], c[3], fill or 0.25;
	st.width = cfg.width or 2.5;
	local pp = fill and fill > 0 and p or nil;
	if D.KeepRing(key, nil, x, y, z, R, cfg.alpha or 1, st, pp, nil, soon and 1 or 0) == false then
		if D.Frame(H, x, y, z, 6) then
			D.TelCircle(H, 0, 0, R, st, 1, pp, nil);
		end
		D.Done();
	end
	if text then
		local sx, sy = D.Screen(x, y, z + 3);
		if sx then
			D.Label(sx, sy, text, c[1], c[2], c[3], 1, cfg.portalTextSize or 16);
		end
	end
end

PR.Ring = Ring;
PR.MAX_TELE_RINGS = 8;
function PR.Frame()
	local cfg = LW.Settings();
	if not (cfg and cfg.enabled and LW.Active and LW.Active()) then
		return;
	end
	local v = cfg.portalRing and PR.Vault();
	if v and v.x then
		local soon = v.left and v.left <= PR.SOON;
		Ring("lairwatch-portal", FH, v.x, v.y, v.z, cfg.portalRingYd or 4, soon and LW.COLOR.portalSoon or LW.COLOR.portal,
			cfg.portalRingFill or 0.25, v.left and v.left / PR.OPEN_SECONDS or nil, soon,
			cfg.portalRingText and (v.left and LW.Clock(v.left) or "Goblin portal") or nil, cfg);
	end
	-- a ring round each teleport portal, its fill draining to the move
	if cfg.teleRing then
		local i = 0;
		for _, t in ipairs(PR.Teleports()) do
			if t.x and t.z and i < PR.MAX_TELE_RINGS then
				i = i + 1;
				TH[i] = TH[i] or {};
				local soon = t.left and t.left <= PR.SOON;
				Ring("lairwatch-tele" .. i, TH[i], t.x, t.y, t.z, cfg.teleRingYd or 4,
					soon and LW.COLOR.portalSoon or (LW.COLOR.teleport or LW.COLOR.portal), cfg.teleRingFill or 0.25,
					t.left and t.left / PR.TELE_SECONDS or nil, soon,
					cfg.teleRingText and (t.left and LW.Clock(t.left) or "Teleport") or nil, cfg);
			end
		end
	end
end

-- ─── the arrow and timer: movable, the arrow optional ─────────────────────────────────────────

local F = CreateFrame("Frame", "LairWatchPortal", UIParent);
PR.frame = F;
F:SetWidth(72);
F:SetHeight(72);
F:SetPoint("TOP", UIParent, "TOP", 0, -260);
F:SetFrameStrata("MEDIUM");
F:SetMovable(true);
F:SetClampedToScreen(true);
F:RegisterForDrag("LeftButton");
F:Hide();
F.arrow = F:CreateTexture(nil, "ARTWORK");
F.arrow:SetAllPoints(F);
F.label = F:CreateFontString(nil, "OVERLAY");
F.label:SetFont(FONT, 12, "OUTLINE");
F.time = F:CreateFontString(nil, "OVERLAY");
F.dist = F:CreateFontString(nil, "OVERLAY");
F.dist:SetFont(FONT, 11, "OUTLINE");
F.dist:SetTextColor(1, 1, 1, 1);

local function Wrap(a)
	return a - 2 * PI * floor((a + PI) / (2 * PI));
end

local function ShowFrame(k)
	if F.k == k then
		return;
	end
	F.k = k;
	local grid = LW.POINTER_GRID or 8;
	local col, row = k % grid, floor(k / grid);
	F.arrow:SetTexCoord(col / grid, (col + 1) / grid, row / grid, (row + 1) / grid);
end

-- What it points at: in the treasury the nearest goblin left (with the treasury's time), else the
-- goblin portal, else a teleport portal, else (if set) the rift's open portal.
local function Target(cfg)
	local GB = LW.goblins;
	if cfg.goblinArrow and GB then
		local g, n = GB.Nearest();
		if g then
			local _, tl = PR.Treasury();
			return g, string.format(n == 1 and "%d goblin left" or "%d goblins left", n), tl;
		end
	end
	local v = PR.Vault();
	if v and v.x then
		return v, "Goblin portal", v.left;
	end
	-- else the teleport portal that moves the heroes soonest (the nearest when no time is known)
	if cfg.teleTimer then
		local best, bk;
		local h = LW.state and LW.state.hero;
		for _, t in ipairs(PR.Teleports()) do
			if t.x then
				local d = h and h.x and ((t.x - h.x) ^ 2 + (t.y - h.y) ^ 2) or 0;
				local k = (t.left or 1e6) * 1e6 + d;
				if not bk or k < bk then
					best, bk = t, k;
				end
			end
		end
		if best then
			return best, "Teleport portal", best.left;
		end
	end
	if cfg.portalArrowRift then
		local rp = PR.RiftPortal();
		if rp and rp.x and rp.open then
			return rp, "Rift portal", nil;
		end
	end
	return nil;
end

local laidArrow, laidSize, laidText;
local function Lay(cfg, arrowOn)
	local size = cfg.portalSize or 64;
	local ts = cfg.portalTextSize or 16;
	if arrowOn == laidArrow and size == laidSize and ts == laidText then
		return;
	end
	laidArrow, laidSize, laidText = arrowOn, size, ts;
	F.time:SetFont(FONT, ts * (arrowOn and 1 or 1.4), "OUTLINE");
	F.label:ClearAllPoints();
	F.time:ClearAllPoints();
	F.dist:ClearAllPoints();
	if arrowOn then
		F:SetWidth(size);
		F:SetHeight(size);
		F.arrow:Show();
		F.label:SetPoint("BOTTOM", F, "TOP", 0, -2);
		F.time:SetPoint("TOP", F, "BOTTOM", 0, 4);
	else
		F:SetWidth(max(120, ts * 6));
		F:SetHeight(ts * 1.4 + 26);
		F.arrow:Hide();
		F.time:SetPoint("CENTER", F, "CENTER", 0, -4);
		F.label:SetPoint("BOTTOM", F.time, "TOP", 0, 1);
	end
	F.dist:SetPoint("TOP", F.time, "BOTTOM", 0, -1);
end

local function Update(elapsed)
	local cfg = LW.Settings();
	local on = cfg and cfg.enabled and (cfg.portalArrow or cfg.portalTimer) and LW.Active and LW.Active();
	local t, name, left;
	if on then
		t, name, left = Target(cfg);
	end
	if not t then
		if F:IsShown() then
			F:Hide();
		end
		return;
	end
	local hero = LW.ReadHero and LW.ReadHero() and LW.state.hero;
	local arrowOn = cfg.portalArrow and hero and t.x and true or false;
	if not arrowOn and not (cfg.portalTimer and left) then
		if F:IsShown() then
			F:Hide();
		end
		return;
	end
	Lay(cfg, arrowOn);
	if arrowOn then
		local tex = (LW.POINTER_TEXTURES and LW.POINTER_TEXTURES[cfg.portalStyle or "gold"]) or (LW.POINTER_TEXTURES and LW.POINTER_TEXTURES.gold);
		if tex and F.tex ~= tex then
			F.arrow:SetTexture(tex);
			F.arrow.vr = nil; -- (its colour sent again on a new image)
			F.tex, F.k = tex, nil;
		end
		local want = LW.ScreenAngle and LW.ScreenAngle(hero.x, hero.y, hero.z, t.x, t.y, t.z);
		if want then
			if not F.phi then
				F.phi = want;
			else
				F.phi = Wrap(F.phi + Wrap(want - F.phi) * min(1, (elapsed or 0.016) * 12));
			end
		end
		if F.phi then
			local frames = LW.POINTER_FRAMES or 64;
			ShowFrame(floor((F.phi % (2 * PI)) / (2 * PI) * frames + 0.5) % frames);
		end
	end
	local soon = left and left <= PR.SOON;
	local c = soon and LW.COLOR.portalSoon or (name == "Teleport portal" and LW.COLOR.teleport)
		or (name and string.find(name, "goblin") and LW.COLOR.goblin) or LW.COLOR.portal;
	Shade(F.arrow, c[1], c[2], c[3], 1);
	if cfg.portalLabel then
		Say(F.label, name);
		Tint(F.label, c[1], c[2], c[3], 1);
		SeenOn(F.label, true);
	else
		SeenOn(F.label, false);
	end
	if cfg.portalTimer and left then
		Say(F.time, LW.Clock(left));
		Tint(F.time, c[1], c[2], c[3], 1);
		SeenOn(F.time, true);
	else
		Say(F.time, "");
		SeenOn(F.time, false);
	end
	if cfg.portalDist and hero and t.x then
		local dx, dy = hero.x - t.x, hero.y - t.y;
		LW.SayYards(F.dist, floor(sqrt(dx * dx + dy * dy) + 0.5));
		SeenOn(F.dist, true);
	else
		SeenOn(F.dist, false);
	end
	LW.Look(F, cfg.portalAlpha or 1, not cfg.portalLocked);
	if not F:IsShown() then
		F:Show();
	end
end
PR.Update = Update;

function PR.Place()
	local _, db = LW.Settings();
	F:ClearAllPoints();
	local p = db and db.portalPos;
	if p and p[1] then
		F:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0);
	else
		F:SetPoint("TOP", UIParent, "TOP", 0, -260);
	end
end

F:SetScript("OnDragStart", function(self)
	local cfg = LW.Settings();
	if cfg and not cfg.portalLocked then
		self:StartMoving();
	end
end);
F:SetScript("OnDragStop", function(self)
	self:StopMovingOrSizing();
	local _, db = LW.Settings();
	if db then
		local point, _, rel, x, y = self:GetPoint(1);
		db.portalPos = { point, rel, x, y };
	end
end);
F:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOM");
	GameTooltip:AddLine("Goblin portal");
	GameTooltip:AddLine("Points to the goblin treasury's portal while it stands, with the time left before it closes (25 seconds on the run clock). Drag to move it (lock it in the settings).", 1, 1, 1, true);
	GameTooltip:Show();
end);
F:SetScript("OnLeave", function()
	GameTooltip:Hide();
end);

local driver = CreateFrame("Frame");
driver:SetScript("OnUpdate", function(_, elapsed)
	Update(elapsed);
end);

-- the game lines the teleport portals come in (again from Read, should the game load after this)
Hook();
