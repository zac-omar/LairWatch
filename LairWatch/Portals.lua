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

local function RunNow()
	return (LW.RunClock and LW.RunClock()) or nil;
end

local function GateKey(g)
	if g.id and g.id ~= "" then
		return "g:" .. g.id;
	end
	return string.format("g:%.0f:%.0f", g.x or 0, g.y or 0);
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
	local units = type(AZS_WorldUnits) == "function" and AZS_WorldUnits(0);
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

-- The ground's own heights round the arena (Heights.lua, from the base game's map files): every
-- walkable surface on a 2 yd grid, terrain and building floors. Only for this map (AZS_ZONE.map), and
-- only rows that are asked for are unpacked (a few kept per arena).
local hDig, hRows = nil, {};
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
local function HRow(g, i)
	local memo = hRows[g];
	if not memo then
		memo = { n = 0 };
		hRows[g] = memo;
	end
	if memo[i] then
		return memo[i];
	end
	local s, dig, B = g.rows and g.rows[i + 1], HDigits(), string.len(LW.HEIGHTS.digits);
	local cells, p, w, base = {}, 1, g.w or 2, g.base or 0;
	for c = 1, g.ny do
		local hs = {};
		local k = s and dig[string.byte(s, p)] or 0;
		p = p + 1;
		for t = 1, k do
			local v = 0;
			for q = 1, w do
				v = v * B + (dig[string.byte(s, p)] or 0);
				p = p + 1;
			end
			hs[t] = (v + base) / 10;
		end
		cells[c] = hs;
	end
	if memo.n >= 6 then
		memo = { n = 0 };
		hRows[g] = memo;
	end
	memo[i], memo.n = cells, memo.n + 1;
	return cells;
end
-- Every surface at x, y (lowest first), or nil off the grids. On open ground (one surface at each of
-- the four grid points round it, within 3 yd of each other) the height between them; else the nearest
-- grid point's.
local function MapSurfaces(x, y)
	local H, zn = LW.HEIGHTS, AZS_ZONE;
	local map = type(zn) == "table" and tonumber(zn.map);
	if not (H and map and x and y) then
		return nil;
	end
	local st = H.step or 2;
	for _, g in ipairs(H.list or {}) do
		if g.map == map then
			local fi, fj = (x - g.x0) / st, (y - g.y0) / st;
			if fi >= 0 and fj >= 0 and fi <= g.nx - 1 and fj <= g.ny - 1 then
				local i0, j0 = floor(fi), floor(fj);
				local i1, j1 = min(i0 + 1, g.nx - 1), min(j0 + 1, g.ny - 1);
				local r0, r1 = HRow(g, i0), HRow(g, i1);
				local a, b, c, d = r0[j0 + 1], r0[j1 + 1], r1[j0 + 1], r1[j1 + 1];
				if table.getn(a) == 1 and table.getn(b) == 1 and table.getn(c) == 1 and table.getn(d) == 1
					and max(a[1], b[1], c[1], d[1]) - min(a[1], b[1], c[1], d[1]) <= 3 then
					local u, v = fi - i0, fj - j0;
					return { (a[1] * (1 - v) + b[1] * v) * (1 - u) + (c[1] * (1 - v) + d[1] * v) * u };
				end
				local ni, nj = floor(fi + 0.5), floor(fj + 0.5);
				return HRow(g, ni)[nj + 1];
			end
		end
	end
	return nil;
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
-- A portal's height on the ground. The game tells only its place on the map, so its height is, best
-- first: the ground under you while you stand within 3 yd of it (LW.GroundZ: kept through a jump),
-- kept from then on; else the map's own surface there (MapZ, nearest the creatures' height or yours,
-- and not one far from the creatures'); else the ground the creatures round it stand on (looked at
-- twice a second; a small wobble leaves it, a bigger change moves it halfway); else, until a creature
-- is near it, the ground under you when it was first seen. `rec.z` keeps it, `rec.zFrom` says which.
local function Height(rec, x, y)
	local h = LW.state and LW.state.hero;
	local g = h and (h.gz or h.z);
	if x and y then
		local dx, dy = h and (h.x or x) - x or 99, h and (h.y or y) - y or 99;
		local grounded = not LW.Grounded or LW.Grounded();
		if g and grounded and dx * dx + dy * dy < 9 then
			rec.z, rec.zFrom = g, "stood";
		elseif rec.zFrom ~= "stood" then
			local now = GetTime();
			if not rec.nearAt or now - rec.nearAt >= 0.5 or now < rec.nearAt then
				rec.nearAt = now;
				local z = NearZ(x, y);
				local mz = MapZ(x, y, z, g);
				if mz then
					rec.z, rec.zFrom = mz, "map";
				elseif z then
					if rec.zFrom ~= "near" or not rec.z then
						rec.z = z;
					elseif math.abs(z - rec.z) > 1 then
						rec.z = rec.z + (z - rec.z) / 2;
					end
					rec.zFrom = "near";
				end
			end
			if not rec.z and g then
				rec.z, rec.zFrom = g, "you";
			end
		end
	end
	return rec.z or 0;
end
PR.Height = Height;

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
			local t = seenT["m:" .. MarkKey(mk)];
			table.insert(out, { x = x, y = y, z = t and x and Height(t, x, y) or nil, mx = mk.mx, my = mk.my, left = TeleLeft(t) });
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
	if mk.wx ~= x or mk.wy ~= y then
		mk.wx, mk.wy, mk.z, mk.zFrom, mk.nearAt = x, y, nil, nil, nil; -- moved: its height again
	end
	return { x = x, y = y, z = Height(mk, x, y), open = rift.open };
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

local lastKey;
local function Lay(cfg, arrowOn)
	local size = cfg.portalSize or 64;
	local ts = cfg.portalTextSize or 16;
	local key = (arrowOn and 1 or 0) .. ":" .. size .. ":" .. ts .. ":" .. tostring(cfg.portalLabel) .. ":" .. tostring(cfg.portalDist);
	if key == lastKey then
		return;
	end
	lastKey = key;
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
	F.arrow:SetVertexColor(c[1], c[2], c[3], 1);
	if cfg.portalLabel then
		F.label:SetText(name);
		F.label:SetTextColor(c[1], c[2], c[3], 1);
		F.label:Show();
	else
		F.label:Hide();
	end
	if cfg.portalTimer and left then
		F.time:SetText(LW.Clock(left));
		F.time:SetTextColor(c[1], c[2], c[3], 1);
		F.time:Show();
	else
		F.time:SetText("");
		F.time:Hide();
	end
	if cfg.portalDist and hero and t.x then
		local dx, dy = hero.x - t.x, hero.y - t.y;
		F.dist:SetText(string.format("%d yd", floor(sqrt(dx * dx + dy * dy) + 0.5)));
		F.dist:Show();
	else
		F.dist:Hide();
	end
	F:SetAlpha(cfg.portalAlpha or 1);
	F:EnableMouse(not cfg.portalLocked);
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
