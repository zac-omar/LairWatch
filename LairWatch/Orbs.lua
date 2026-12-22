-- LairWatch (1.28.03): a mark over each purple rift orb, the orbs elites and guardians drop that fill
-- the rift bar: a raid icon of your choice over it, a ring under it, or both, each on or off.
--
-- What the game tells an addon: the orbs are the run's own creatures, named "Rift Orb" (the game's
-- content strings, base/i18n, in its 12 languages), so AZS_WorldUnits(0) lists them with their guid,
-- place and, where this client gives it, their name. Where no name comes, an orb is told by its
-- creature entry: an entry first seen in twos or more (an elite drops 3, a guardian 5) within a few
-- yards of where an elite or guardian (rank 1 or more in the same list) has just died is the orb's,
-- learned once and kept (LairWatchDB.orbEntries). Until then nothing is marked.

LairWatch = LairWatch or {};
local LW = LairWatch;
local OB = {};
LW.orbs = OB;

local sqrt, max, min = math.sqrt, math.max, math.min;
local getn = table.getn;

OB.ICONS = { "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" };
local function IconPath(i)
	return "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. tostring(i);
end
OB.IconPath = IconPath;
OB.HEAD = 1.2;          -- yd over an orb's feet when the list gives no height
OB.MAX_RINGS = 40;
OB.NEAR = 8;            -- yd from where the elite died
OB.SOON = 3;            -- seconds after it died
OB.LEARN_AT = 2;        -- that many of one entry

local NAMES = {
	["Rift Orb"] = true, ["Risskugel"] = true, ["Orbe de grieta"] = true, ["Orbe de faille"] = true,
	["Sfera della frattura"] = true, ["リフト・オーブ"] = true, ["균열 구슬"] = true, ["Kula szczeliny"] = true,
	["Orbe da Fenda"] = true, ["Сфера разлома"] = true, ["Yarık Küresi"] = true, ["裂隙宝珠"] = true,
};
OB.NAMES = NAMES;

local function Known()
	LairWatchDB = LairWatchDB or {};
	LairWatchDB.orbEntries = LairWatchDB.orbEntries or {};
	return LairWatchDB.orbEntries;
end
OB.Known = Known;

local function GuidInfo(g)
	if LW.goblins and LW.goblins.GuidInfo then
		return LW.goblins.GuidInfo(g);
	end
	return nil;
end

-- What the last read saw, to tell what's new and who just died.
local seen = {};        -- guid -> true
local elites = {};      -- guid -> { x, y, z } (rank 1 or more, alive)
local deaths = {};      -- { x, y, z, at }
local tally = {};       -- entry -> count of new ones near a death
local firstSeen = {};   -- entry -> "death" when its first sighting this session was by a fresh death, else "elsewhere"
local readAt = nil;
local list = {};        -- the orbs now: { x, y, z, h }
OB.list = list;

local function Dist2(a, x, y)
	local dx, dy = a.x - x, a.y - y;
	return dx * dx + dy * dy;
end

-- One read of the list (five times a second at most).
function OB.Read()
	local now = GetTime();
	if readAt and now - readAt < 0.2 and now >= readAt then
		return list;
	end
	readAt = now;
	for i = getn(list), 1, -1 do
		list[i] = nil;
	end
	local units = type(AZS_WorldUnits) == "function" and AZS_WorldUnits(0);
	if type(units) ~= "table" then
		return list;
	end
	local known = Known();
	local nowSeen, nowElites = {}, {};
	-- deaths older than a few seconds no longer teach anything
	for i = getn(deaths), 1, -1 do
		if now - deaths[i].at > OB.SOON then
			table.remove(deaths, i);
		end
	end
	-- the creatures now, and the elites gone since the last read (died there, or out of the list's
	-- reach): first, so orbs that came in the same read as their elite's death are by it
	local creatures = {};
	for i = 1, getn(units) do
		local u = units[i];
		local x, y, z = type(u) == "table" and tonumber(u.x), type(u) == "table" and tonumber(u.y), type(u) == "table" and tonumber(u.z);
		if x and y and z and not u.player and type(u.guid) == "string" then
			local typ, gEntry = GuidInfo(u.guid);
			if not typ or typ == "F130" or typ == "F150" then
				local rank = tonumber(u.rank) or 0;
				nowSeen[u.guid] = true;
				if rank >= 1 and u.alive ~= false then
					nowElites[u.guid] = { x = x, y = y, z = z };
				elseif rank >= 1 and u.alive == false and elites[u.guid] then
					table.insert(deaths, { x = x, y = y, z = z, at = now });
				end
				table.insert(creatures, { u = u, x = x, y = y, z = z, rank = rank, entry = tonumber(u.entry) or gEntry });
			end
		end
	end
	for guid, e in pairs(elites) do
		if not nowElites[guid] and not nowSeen[guid] then
			table.insert(deaths, { x = e.x, y = e.y, z = e.z, at = now });
		end
	end
	for _, c in ipairs(creatures) do
		local u, x, y, z, rank, entry = c.u, c.x, c.y, c.z, c.rank, c.entry;
		local name = u.name;
		local orb = (name and NAMES[name]) or (entry and known[entry]);
		if name and NAMES[name] and entry then
			known[entry] = true;
		end
		-- a new creature of rank 0 near a fresh death: one more for its entry, if that entry was
		-- first seen this session by a death (never a creature of the horde, which shows long
		-- before) and has never had an enemy's nameplate
		if not orb and entry and rank == 0 and not seen[u.guid] and seen.ready then
			local near = false;
			for _, d in ipairs(deaths) do
				if Dist2(d, x, y) <= OB.NEAR * OB.NEAR then
					near = true;
					break;
				end
			end
			firstSeen[entry] = firstSeen[entry] or (near and "death" or "elsewhere");
			local plates = LairWatchDB and LairWatchDB.dps and LairWatchDB.dps.plateNames;
			local plated = plates and plates[tostring(entry)] and not NAMES[plates[tostring(entry)]];
			if near and firstSeen[entry] == "death" and not plated then
				tally[entry] = (tally[entry] or 0) + 1;
				if tally[entry] >= OB.LEARN_AT then
					known[entry] = true;
					orb = true;
				end
			end
		elseif entry and not firstSeen[entry] then
			firstSeen[entry] = "elsewhere";
		end
		if orb and u.alive ~= false then
			table.insert(list, { x = x, y = y, z = z, h = tonumber(u.height) or tonumber(u.h) });
		end
	end
	seen, elites = nowSeen, nowElites;
	seen.ready = true;
	return list;
end

function OB.NewRun()
	seen, elites, deaths, tally = {}, {}, {}, {};
end
OB.firstSeen = function() return firstSeen; end

-- ─── drawing: the icon over each, a ring under each ───────────────────────────────────────────

local RH = {};
function OB.Frame()
	local cfg = LW.Settings();
	if not (cfg and cfg.enabled and (cfg.orbIcon or cfg.orbRing) and LW.Active and LW.Active()) then
		return;
	end
	local orbs = OB.Read();
	if getn(orbs) == 0 then
		return;
	end
	local D = LW.draw;
	local icon = IconPath(max(1, min(8, math.floor(tonumber(cfg.orbIconWhich) or 3))));
	local size, alpha = cfg.orbIconSize or 22, cfg.orbIconAlpha or 1;
	local c = LW.COLOR.orb or { 0.7, 0.4, 1 };
	local rings = 0;
	for _, o in ipairs(orbs) do
		if cfg.orbIcon then
			local sx, sy = D.Screen(o.x, o.y, o.z + (o.h and o.h > 0 and o.h or OB.HEAD) + 0.3);
			if sx then
				D.Icon(sx, sy, icon, size, alpha);
			end
		end
		if cfg.orbRing and rings < OB.MAX_RINGS and LW.portals and LW.portals.Ring then
			rings = rings + 1;
			RH[rings] = RH[rings] or {};
			LW.portals.Ring("lairwatch-orb" .. rings, RH[rings], o.x, o.y, o.z, cfg.orbRingYd or 1, c, 0, nil, false, nil, cfg);
		end
	end
end

-- /lairs orbs: what it knows.
function OB.Status(print)
	local n = 0;
	for _ in pairs(Known()) do
		n = n + 1;
	end
	print(string.format("rift orbs: %d now, %d creature %s learned.", getn(OB.Read()), n, n == 1 and "kind" or "kinds"));
	if n == 0 then
		print("none learned yet: kill an elite or a guardian with its orbs in view.");
	end
end
