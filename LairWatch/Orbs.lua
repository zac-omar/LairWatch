-- LairWatch (1.28.03): a mark over each purple rift orb, the orbs elites and guardians drop that fill
-- the rift bar: a raid icon of your choice over it, a ring under it, or both, each on or off.
--
-- What the game tells an addon: the orbs are the run's own creatures, named "Rift Orb" (the game's
-- content strings, base/i18n, in its 12 languages), so AZS_WorldUnits(0) lists them with their guid,
-- place and, where this client gives it, their name. Where no name comes, an orb is told by its
-- creature entry: an entry first seen in twos or more (an elite drops 3, a guardian 5) within a few
-- yards of where an elite or guardian (rank 1 or more in the same list) has just died is the orb's,
-- learned once and kept (LairWatchDB.orbEntries). Until then nothing is marked.
--
-- 1.30.05: a sound as you pick orbs up. The game sends no line for a pickup, so it's told from the
-- list: an orb that's gone from it while you stood within a few yards of where it last was (an orb
-- flies to you and goes as it reaches you), in a run being played. One sound for every orb picked up
-- within the same moment (an elite's 3 at once), or (1.30.06, if you want) one for every orb, a
-- moment apart. Its settings are on the Sounds page.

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
OB.PICK = 6;            -- yd from you to where an orb last was, for its going to be your pickup
-- the sounds to choose from: the game's own (PlaySound), or your own file
OB.SOUNDS = {
	{ "coin", "Coins", "LOOTWINDOWCOINSOUND" },
	{ "ping", "Ping", "MapPing" },
	{ "ready", "Ready check", "ReadyCheck" },
	{ "warning", "Raid warning", "RaidWarning" },
	{ "own", "Your own", nil },
};
OB.EACH_GAP = 0.09;     -- sec between an orb's sound and the next's (every orb)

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
local creatures = {};   -- Read's working rows, one per creature, used again each read
local oldSeen = {};     -- the read before last's `seen`, emptied and used for the next
local orbsAt = {};      -- guid -> { x, y } of each orb at the last read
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
	local units = LW.WorldUnits();
	if type(units) ~= "table" then
		return list;
	end
	local known = Known();
	local nowSeen, nowElites = oldSeen, {};
	for k in pairs(nowSeen) do
		nowSeen[k] = nil;
	end
	-- deaths older than a few seconds no longer teach anything
	for i = getn(deaths), 1, -1 do
		if now - deaths[i].at > OB.SOON then
			table.remove(deaths, i);
		end
	end
	-- the creatures now, and the elites gone since the last read (died there, or out of the list's
	-- reach): first, so orbs that came in the same read as their elite's death are by it
	local nc = 0;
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
				nc = nc + 1;
				local c = creatures[nc];
				if not c then
					c = {};
					creatures[nc] = c;
				end
				c.u, c.x, c.y, c.z, c.rank, c.entry = u, x, y, z, rank, tonumber(u.entry) or gEntry;
			end
		end
	end
	for guid, e in pairs(elites) do
		if not nowElites[guid] and not nowSeen[guid] then
			table.insert(deaths, { x = e.x, y = e.y, z = e.z, at = now });
		end
	end
	for i = 1, nc do
		local c = creatures[i];
		local u, x, y, z, rank, entry = c.u, c.x, c.y, c.z, c.rank, c.entry;
		c.u = nil; -- (not kept past this read)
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
			local plates = near and LairWatchDB and LairWatchDB.dps and LairWatchDB.dps.plateNames;
			local plate = plates and plates[tostring(entry)];
			if near and firstSeen[entry] == "death" and not (plate and not NAMES[plate]) then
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
			table.insert(list, { x = x, y = y, z = z, h = tonumber(u.height) or tonumber(u.h), guid = u.guid });
		end
	end
	-- the orbs gone since the last read: yours where you stood by where it was, in a run being played
	local nowOrbs = {};
	for _, o in ipairs(list) do
		nowOrbs[o.guid] = { x = o.x, y = o.y };
	end
	local phase = type(AZS_GetPhase) == "function" and AZS_GetPhase() or (AZS_RUN and AZS_RUN.ph);
	local hx, hy;
	if type(AZS_UnitWorldPosition) == "function" then
		local px, py = AZS_UnitWorldPosition("player");
		hx, hy = tonumber(px), tonumber(py);
	end
	local picked = 0;
	if phase == "playing" and hx and hy then
		for guid, o in pairs(orbsAt) do
			if not nowOrbs[guid] and Dist2(o, hx, hy) <= OB.PICK * OB.PICK then
				picked = picked + 1;
			end
		end
	end
	if picked > 0 then
		OB.picked = (OB.picked or 0) + picked;
		OB.pickedAt = now;
	end
	orbsAt = nowOrbs;
	oldSeen = seen;
	seen, elites = nowSeen, nowElites;
	seen.ready = true;
	return list;
end

function OB.NewRun()
	seen, elites, deaths, tally, orbsAt = {}, {}, {}, {}, {};
	OB.heard = OB.picked;
end

-- Plays the pickup sound chosen (on the channel the Sounds page uses); true if the game took it.
function OB.PlayPickup(which)
	local cfg = LW.Settings();
	which = which or (cfg and cfg.orbSoundWhich) or "coin";
	local channel = LW.Sounds and LW.Sounds.DB and LW.Sounds.DB().channel or "Master";
	for _, s in ipairs(OB.SOUNDS) do
		if s[1] == which then
			if s[3] and type(PlaySound) == "function" then
				local ok = pcall(PlaySound, s[3], channel);
				OB.lastSound = { which = which, ok = ok };
				return ok;
			elseif not s[3] and type(PlaySoundFile) == "function" and LW.Sounds then
				-- your own: typed as a skill's (one or several file names, or a game sound's path)
				local path = LW.Sounds.Path(LW.Sounds.Pick("rift_orb", cfg and cfg.orbSoundFile or "orb.ogg"));
				if not path then
					return false;
				end
				local ok, played = pcall(PlaySoundFile, path, channel);
				OB.lastSound = { which = which, ok = ok and played ~= false };
				return ok and played ~= false;
			end
		end
	end
	return false;
end
OB.firstSeen = function() return firstSeen; end

-- ─── drawing: the icon over each, a ring under each ───────────────────────────────────────────

local RH = {};
function OB.Frame()
	local cfg = LW.Settings();
	if not (cfg and cfg.enabled and (cfg.orbIcon or cfg.orbRing or cfg.orbSound) and LW.Active and LW.Active()) then
		return;
	end
	local orbs = OB.Read();
	-- orbs picked up since the last sound: one sound for them all, or one for each, a moment apart
	local now = GetTime();
	if (OB.picked or 0) > (OB.heard or 0) then
		local n = OB.picked - (OB.heard or 0);
		OB.heard = OB.picked;
		if cfg.orbSound then
			OB.queue = (OB.queue or 0) + (cfg.orbSoundEach and n or 1);
			if not cfg.orbSoundEach then
				OB.queue = min(OB.queue, 1);
			end
		end
	elseif (OB.picked or 0) < (OB.heard or 0) then
		OB.heard = OB.picked;
	end
	if (OB.queue or 0) > 0 and (not OB.playedAt or now - OB.playedAt >= OB.EACH_GAP or now < OB.playedAt) then
		OB.queue = OB.queue - 1;
		OB.playedAt = now;
		if cfg.orbSound then
			OB.PlayPickup(cfg.orbSoundWhich);
		else
			OB.queue = 0;
		end
	end
	if not (cfg.orbIcon or cfg.orbRing) then
		return;
	end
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
