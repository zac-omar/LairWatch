-- LairWatch: the damage log's collector. It records everything the game tells an addon about each
-- run, and keeps it in a saved file of its own (the character's, LairWatchLogsDB.runs: Save.lua) for
-- the damage log page and for the meters to come.
--
-- What it reads (all of it what the game hands every addon; nothing is asked of the server):
--   * The meter lines, once a second (AzerothSurvivorsAPI's Meter.lua): AZSMETER (the run's damage
--     by skill: name,dmg,dps,share,proc,spell), AZSHEAL (healing), AZSBOSSDMG (the boss fight's
--     damage), and in co-op AZSGROUP, AZSGROUPHEAL and AZSGROUPBOSS (every hero's rows as
--     "Hero: spell", the class id last). These totals are exact.
--   * Every hit (AZS_GetCombatTextEvents, the combat log's damage and heals by you and yours):
--     target, amount, overkill, crit, over time, spell and school. The server sends a share of the
--     hits each second, the biggest first, and the rest as one sum per skill (a "summary"), so the
--     per-hit figures (crits, biggest hit, by target) are worked out from the hits that came.
--   * The run: AZS_ZONE (zone, map, difficulty, affixes), AZS_RUN (clock, level, kills, gold and the
--     rest, sampled every few seconds), AZS_SCHEDULE (bosses up and down), AZS_END (the result),
--     AZS_RUNSTATS (your stats), AZS_SPELLS, AZS_GEAR and AZS_POWERS (your build), and the
--     treasuries' goblins (Goblins.lua).
--   * The journal: the game's own lines for the run (deaths' blow by blow, level-up hands, buffs,
--     chests, bosses and more), word for word with their run time, for anything not worked out
--     here yet. Lines that come many times a second are kept only when they change, at most every
--     few seconds; cosmetic and menu lines are left out.
--
-- The record of a run (LairWatchLogsDB.runs[i]), as the damage log page reads it:
--   id, when (time()), zone, map, diff, class, secs (run seconds), result, level, dmg, heal,
--   skills = { { name, spell, school, dmg, hits, crits, critDmg, max, min, over, dot, dots, seen,
--     skipped, proc } }, heals = { { name, spell, amt } }, tl (damage per second, every 5 s),
--   tlh (healing per second, every 5 s), tls = { [skill] = per-5 s damage per second },
--   bosses = { { name, at, secs, dmg, skills = { { name, spell, school, dmg } } } },
--   targets = { { name, dmg, hits, kills } }, kills, treasuries = { { got, of } },
--   group = { { name, class, dmg, heal } }, start / last (AZS_RUN copies), endInfo (AZS_END),
--   stats (AZS_RUNSTATS at the end), build = { spells, gear, powers }, lines = { "t|PREFIX|line" },
--   done (the run ended), v (the record's version), slim (rounded once finished: Save.lua, which also
--   joins the hit log's lists into texts, takes them from the older runs and keeps the file small enough
--   to load).
-- Since 1.31 (record v 2), with how the ASR Logs addon records a run as the model, written anew:
--   skills[i].icon (the meter line's icon spell) and .hitName (the spell its hits came under, as
--   a Treant's under Force of Nature), .pet (the pet or summon whose hits these are); bosses[i]
--   .killed, .rift (a rift's boss, known only by its banners); hands = { { t, kind, src, lvl, cards,
--   act (pick, banish, reroll, skip, close), pick } }; gains = { { t, kind, id, act (new, up), rank,
--   from, rarity, ilvl, text, fromText, card } }; kit = { gear, armor } (the last worn: the end
--   screen clears them); tlv (every 5 s: "hp,hpm,shield,taken,level,kills,gold,bell shield,
--   enemies alive,the horde's most,elites alive,the most enemies alive in those 5 s" (the last four from 1.34),
--   then the experience gained so far in the run (1.36; run.xp is the run's whole)
--   death (the game's death recap), talents, mode, party.

LairWatch = LairWatch or {};
local LW = LairWatch;
local CO = {};
LW.collect = CO;

-- An update put in while the game runs, then a /reload: a client that keeps the old list of files doesn't
-- load Save.lua. Nothing is recorded then, and what's saved stays as it is, until the game is restarted.
if not LW.saved then
	LW.saved = setmetatable({
		off = true, MAX_RUNS = 20, MAX_DETAIL = 20,
		RunsKept = function(v) return v; end, DetailKept = function(v) return v; end,
		Logs = function()
			local d = type(LairWatchDB) == "table" and LairWatchDB.dps;
			return { runs = type(d) == "table" and type(d.runs) == "table" and d.runs or {}, plates = {}, creatures = {} };
		end,
		Status = function(print) print("nothing is recorded until you restart the game (Lair Watch was updated while it ran)."); end,
	}, { __index = function() return function() end; end }); -- anything else asked of it does nothing
end

local floor, max, min = math.floor, math.max, math.min;
local getn = table.getn;

CO.V = 2;            -- 2 (1.31): icons, pets folded, hands, gains, kit, vitals, death, talents, party
CO.MIN_RUN = 30;     -- an unfinished run shorter than this (a /reload, a run left at once) isn't kept
CO.BOSS_GRACE = 3;   -- the boss meter read this long after a fight, for its last line
CO.MAX_HANDS = 300;  -- card hands kept in a run
CO.MAX_GAINS = 400;  -- build gains kept in a run
CO.STEP = 5;          -- the timeline's step, run seconds
CO.MAX_LINES = 40000; -- the journal's lines in one run, at most
CO.MAX_TARGETS = 60;  -- targets kept by name (the rest summed as "Others")
-- A run of many hours: these lists stop growing here (its totals, timeline and bosses go on).
CO.MAX_AURAS = 30000;
CO.MAX_UNITS = 60000; -- the hit log's targets
CO.MAX_CHANGES = 5000; -- the stats' and the build's changes, each
-- Lines that come often: kept only when changed, at most once in this many run seconds.
CO.EVERY = {
	AZSRUN = 5, AZSMETER = 5, AZSHEAL = 5, AZSBOSSDMG = 5, AZSGROUP = 5, AZSGROUPHEAL = 5, AZSGROUPBOSS = 5,
	AZSSTATS = 10, AZSUNITS = 2, AZSBUFFS = 5, AZSPLAYERBUFFS = 5, AZSDEBUFFS = 5, AZSCHESTS = 2, AZSRIFT = 2,
	AZSLAIRS = 5, AZSPOWER = 5, AZSWATCH = 10, AZSWATCHCOMBAT = 10, AZSARMOR = 10, AZSPEER = 10, AZSHEX = 2,
	AZSTAKEN = 5, AZSSHIELDS = 5, AZSMETERAMP = 5, AZSPETS = 5,
};
-- Lines kept every time they come (one the same as the last of its kind is left out).
CO.EVENTS = {
	"AZSZONE", "AZSBOSSES", "AZSBOSSFALL", "AZSBANNER", "AZSDEATH", "AZSREVIVE", "AZSCARDS", "AZSSPELLS", "AZSGEAR",
	"AZSPOWERS", "AZSSET", "AZSTRINKET", "AZSCRITS", "AZSVAULT", "AZSPASSAGE", "AZSGATE", "AZSVICTORY", "AZSEND",
	"AZSENDHEROES", "AZSENDLOOT", "AZSENDITEM", "AZSLOOT", "AZSTROPHY", "AZSCHESTBURST", "AZSDODGE", "AZSDASH",
	"AZSEVENT", "AZSTOMBS", "AZSACHV",
};

-- ─── small helpers ────────────────────────────────────────────────────────────────────────────

local function Fields(msg)
	local t = {};
	for k, v in string.gmatch(tostring(msg or ""), "(%w+)=([^;]*)") do
		t[k] = tonumber(v) or v;
	end
	return t;
end

local function List(msg, names)
	local out = {};
	for entry in string.gmatch(tostring(msg or ""), "[^;]+") do
		local row, i = {}, 1;
		for v in string.gmatch(entry .. ",", "([^,]*),") do
			if not names[i] then
				break;
			end
			row[names[i]] = tonumber(v) or v;
			i = i + 1;
		end
		table.insert(out, row);
	end
	return out;
end

-- A plain copy of a table of values (no functions, frames or loops), at most `depth` deep.
local function Copy(v, depth)
	if type(v) ~= "table" then
		local t = type(v);
		return (t == "string" or t == "number" or t == "boolean") and v or nil;
	end
	if (depth or 3) <= 0 or v[0] ~= nil then
		return nil;
	end
	local out = {};
	for k, x in pairs(v) do
		if type(k) == "string" or type(k) == "number" then
			out[k] = Copy(x, (depth or 3) - 1);
		end
	end
	return out;
end
CO.Copy = Copy;

local function RunNow()
	if type(AZS_GetRunTime) == "function" then
		local ok, t = pcall(AZS_GetRunTime);
		if ok and tonumber(t) then
			return tonumber(t);
		end
	end
	return tonumber(AZS_RUN and AZS_RUN.t) or 0;
end

-- The play clock: the run's own clock (above) stops in the goblin treasury (the game says
-- "playing" there, but the server's run time stands still) as it does while paused or choosing a
-- card. The play clock is the run clock plus the time spent playing while the server's run time
-- stood still (the treasury; not a pause, a card or a loading screen), and it never runs back (the
-- run clock jumps back a little each time a line comes in the treasury). Everything in the record is
-- timed by it, so a treasury's damage spreads over its real 30 seconds; the run's own clock is kept
-- for its length and the bosses (splits). Outside a treasury the two are the same.
local bonus, lastPlay, serverT, serverAt, loading = 0, 0, nil, nil, false;
local function PlayNow()
	local v = RunNow() + bonus;
	if v < lastPlay then
		v = lastPlay;
	end
	lastPlay = v;
	return v;
end
local function TickPlay(dt)
	local now = GetTime();
	local st = AZS_RUN and tonumber(AZS_RUN.t);
	if st ~= serverT then
		serverT, serverAt = st, now;
	end
	if dt and not loading and AZS_RUN and AZS_RUN.ph == "playing" and serverAt and now - serverAt > 1.5 then
		bonus = bonus + dt;
	end
end
-- A hit's time on the play clock: its run time plus the treasury time so far.
local function HitT(rs)
	rs = tonumber(rs);
	if not rs then
		return PlayNow();
	end
	return rs + bonus;
end
CO.PlayNow = PlayNow;

local function Cfg()
	return LW.Settings and LW.Settings() or {};
end

local function Store()
	LairWatchDB = LairWatchDB or {};
	local d = LairWatchDB.dps;
	if type(d) ~= "table" then
		d = { v = CO.V };
		LairWatchDB.dps = d;
	end
	-- before 1.33.01 a run's length took the treasury's time too (the play clock): put right once,
	-- from the end screen's time, else less the treasury time the run kept
	if not d.secsFix then
		d.secsFix = 1;
		for _, r in ipairs(type(d.runs) == "table" and d.runs or {}) do
			if type(r) == "table" then
				r.secs = CO.FixSecs(r);
			end
		end
	end
	return d;
end
CO.Store = Store;
-- The recorded runs and what's learned on the way, in their own file: { runs, plates, creatures }.
local function Log()
	Store();
	return LW.saved.Logs();
end
CO.Log = Log;

-- A run's length on the game's own clock: the end screen's time, else the length kept less any
-- treasury time it took in (a record from before 1.33.01 kept the play clock's length).
function CO.FixSecs(r)
	local e = type(r.endInfo) == "table" and tonumber(r.endInfo.t);
	if e then
		return e;
	end
	local secs, play, bonus = tonumber(r.secs) or 0, tonumber(r.play), tonumber(r.playBonus) or 0;
	if play and bonus > 0 and secs >= play - 1 then
		return max(0, secs - bonus);
	end
	return secs;
end

-- ─── the run being recorded ───────────────────────────────────────────────────────────────────

local run = nil;      -- the record (in LairWatchLogsDB.runs, so it is saved as it grows)
local runKey = nil;   -- AZS_ZONE.run it belongs to
local skillBy = {};   -- "name|spell" -> skill row
local iconRow = {};   -- a meter line's icon spell -> its row: a summon's or an item's hits come under it
local healIcon = {};  -- the same for healing
local petRow = {};    -- a pet's or summon's name -> the meter line its hits belong to
local lastEnc, lastEncEnd, encNames = nil, nil, nil; -- the fight just ended (its last boss meter line), and who is in the one standing
local riftUp = {};    -- a rift boss's name -> when its banner said it came
local healBy = {};
local targetBy = {};
local lastCum = {};   -- "name|spell" -> the meter's last damage (the timeline's deltas)
local lastHeal = 0;
local lastLine, lastAt = {}, {};
local enc = nil;      -- the boss fight standing
local cursor = nil;   -- the combat text feed's
CO.current = function() return run; end
local hand, handSign, chosen, had, HandAct; -- the hands of cards and the build's gains (below)
local portalCur, markSeen, markGone; -- the goblin portal's treasury standing, its mark seen (below)
local quiet = {};     -- kinds whose next line only says where the build stands (after a /reload)
local DeepReset, DeepFinish, LogHit, SIdx, GIdx, BossHp, Journal, UnitHp, PlateHp, PlateGuidHp, PlatePlace, MatchPlates, DotTick, DotClose; -- below

local function Bucket(t)
	return floor((t or 0) / CO.STEP) + 1;
end

-- Fill a timeline with 0 up to `n` (a saved list must have no holes).
local function Fill(tl, n)
	for i = 1, n do
		tl[i] = tl[i] or 0;
	end
end

local function Trim()
	local d = Log();
	local keep = LW.saved.RunsKept(Cfg().dpsRuns);
	if getn(d.runs) > keep then
		LW.saved.Bests();
	end
	while getn(d.runs) > keep do
		table.remove(d.runs, 1);
	end
	-- the journal only for the newest runs
	local lines = LW.saved.DetailKept(Cfg().dpsJournalRuns);
	local n = getn(d.runs);
	for i = 1, n - lines do
		LW.saved.DropDetail(d.runs[i]);
	end
end
CO.Trim = Trim;

local unfitted = false; -- a run was finished and the saved file not measured since (Save.lua)
local function Finish(why)
	if not run then
		return;
	end
	unfitted = true;
	run.secs = max(run.secs or 0, RunNow());
	run.play, run.playBonus = PlayNow(), bonus;
	local nb = Bucket(max(run.secs, run.play));
	Fill(run.tl, nb);
	Fill(run.tlh, nb);
	for _, tl in pairs(run.tls) do
		Fill(tl, nb);
	end
	if enc then
		enc.secs = max(0, RunNow() - enc.at);
		enc = nil;
	end
	DeepFinish();
	if LW.goblins and LW.goblins.list then
		run.treasuries = Copy(LW.goblins.list(), 3) or run.treasuries;
	end
	run.stats = Copy(AZS_RUNSTATS, 2);
	-- the jewelry and armor as last worn (the end screen clears the game's lines)
	local kit = run.kit or {};
	local function Worn(now, kept)
		return (type(now) == "table" and getn(now) > 0) and Copy(now, 3) or kept;
	end
	run.build = { spells = Copy(AZS_SPELLS, 3), gear = Worn(AZS_GEAR, kit.gear), armor = Worn(AZS_ARMOR, kit.armor), powers = Copy(AZS_POWERS, 3) };
	if type(AZS_PARTY) == "table" and getn(AZS_PARTY) > 0 then
		run.party = Copy(AZS_PARTY, 2);
	end
	run.last = Copy(AZS_RUN, 1);
	-- the targets past the first ones by damage, as one row
	if getn(run.targets) > CO.MAX_TARGETS then
		table.sort(run.targets, function(a, b) return (a.dmg or 0) > (b.dmg or 0); end);
		local rest = { name = "Others", dmg = 0, hits = 0, kills = 0 };
		for i = getn(run.targets), CO.MAX_TARGETS, -1 do
			local t = table.remove(run.targets, i);
			rest.dmg, rest.hits, rest.kills = rest.dmg + (t.dmg or 0), rest.hits + (t.hits or 0), rest.kills + (t.kills or 0);
		end
		table.insert(run.targets, rest);
	end
	if why ~= "logout" then
		run.done, run.cut = true, nil;
	elseif not run.done then
		run.done, run.cut = false, true; -- saved mid-run: picked up again if the same run goes on
	end
	-- a record with nothing in it (a run left at once), or an unfinished run under half a minute
	-- (a /reload's or a run left at once), isn't kept
	local empty = (run.dmg or 0) == 0 and getn(run.skills) == 0 and (run.secs or 0) < 5;
	local scrap = not run.endInfo and (run.secs or 0) < CO.MIN_RUN;
	if why ~= "logout" and (empty or scrap) then
		local d = Log();
		for i = getn(d.runs), 1, -1 do
			if d.runs[i] == run then
				table.remove(d.runs, i);
			end
		end
	end
end
CO.Finish = Finish;

-- Records an older build left: a run named "azs:r…" and "r…" (1.27.01) as one id, the same run's
-- records as one (the biggest kept), and records with nothing in them gone, but the newest when it's
-- the run going on (a /reload's).
local function Clean(key)
	local d = Log();
	local best = {};
	for _, r in ipairs(d.runs) do
		if type(r.id) == "string" then
			r.id = string.gsub(r.id, "^azs:", "");
		end
		local b = best[r.id or ""];
		if not b or (r.dmg or 0) > (b.dmg or 0) then
			best[r.id or ""] = r;
		end
	end
	local n = getn(d.runs);
	for i = n, 1, -1 do
		local r = d.runs[i];
		local empty = (r.dmg or 0) == 0 and getn(r.skills or {}) == 0;
		local going = i == n and r.id == key and not r.done;
		if (best[r.id or ""] ~= r or empty) and not going then
			table.remove(d.runs, i);
		end
	end
end
CO.Clean = Clean;

local function Start(key)
	local d = Log();
	pcall(Clean, key);
	-- the same run after a /reload: carry on its record
	local last = d.runs[getn(d.runs)];
	quiet = {};
	if last and last.id == key and not last.done then
		run = last;
		LW.saved.Unpack(run);
		quiet = { spell = true, gear = true, armor = true };
	else
		local class = type(UnitClass) == "function" and select(2, UnitClass("player")) or nil;
		run = {
			v = CO.V, id = key, when = time(), zone = AZS_ZONE and (AZS_ZONE.zname or AZS_ZONE.zone), map = AZS_ZONE and AZS_ZONE.map,
			diff = AZS_ZONE and AZS_ZONE.diff, class = class, secs = 0, dmg = 0, heal = 0, kills = 0,
			skills = {}, heals = {}, tl = {}, tlh = {}, tls = {}, bosses = {}, targets = {}, treasuries = {},
			group = {}, lines = {}, zoneInfo = Copy(AZS_ZONE, 2), start = Copy(AZS_RUN, 1),
		};
		-- the talents the hero menu spent for this class (the game keeps them in a setting)
		if class and type(GetCVar) == "function" then
			local ok, tal = pcall(GetCVar, "azsTalents" .. class);
			if ok and tal and tal ~= "" then
				run.talents = tal;
			end
		end
		table.insert(d.runs, run);
		Trim();
	end
	-- (its long lists may have been let go to keep the saved file small: Save.lua)
	for _, k in ipairs({ "lines", "tl", "tlh", "tls", "skills", "heals", "bosses", "targets", "group" }) do
		run[k] = run[k] or {};
	end
	run.cut = nil;
	runKey = key;
	portalCur, markSeen, markGone = nil, nil, nil;
	bonus, lastPlay, serverT, serverAt = tonumber(run.playBonus) or 0, 0, nil, nil;
	run.clock = "play";
	skillBy, healBy, targetBy, lastCum, lastHeal, lastLine, lastAt, enc = {}, {}, {}, {}, 0, {}, {}, nil;
	iconRow, healIcon, petRow, lastEnc, lastEncEnd, encNames, riftUp = {}, {}, {}, nil, nil, nil, {};
	for _, s in ipairs(run.skills) do
		skillBy[tostring(s.name) .. "|" .. tostring(s.spell)] = s;
		lastCum[tostring(s.name) .. "|" .. tostring(s.spell)] = s.dmg or 0;
		if not s.fromHits and tonumber(s.icon) and tonumber(s.icon) ~= tonumber(s.spell) then
			iconRow[tonumber(s.icon)] = s;
		end
	end
	for _, h in ipairs(run.heals) do
		healBy[tostring(h.name) .. "|" .. tostring(h.spell)] = h;
		lastHeal = lastHeal + (h.amt or 0);
		if not h.fromHits and tonumber(h.icon) and tonumber(h.icon) ~= tonumber(h.spell) then
			healIcon[tonumber(h.icon)] = h;
		end
	end
	for _, t in ipairs(run.targets) do
		targetBy[t.name] = t;
	end
	DeepReset();
end
CO.Start = Start;

-- Whether a run is under way, and starting or ending the record to match.
local closedKey = nil; -- a run recorded to its end, whose lines came again
local rawKey, cutKey;  -- the run's name as it came last, and without its "azs:"
local function Check()
	if not Cfg().dpsCollect or LW.saved.off then
		return false;
	end
	-- the same run is named "r…" in one line and "azs:r…" in another: one key for both
	local key = AZS_ZONE and AZS_ZONE.run;
	if type(key) == "string" then
		if key ~= rawKey then
			rawKey, cutKey = key, string.gsub(key, "^azs:", "");
		end
		key = cutKey;
	end
	local hub = AZS_ZONE and (AZS_ZONE.hub == 1 or AZS_ZONE.hub == "1");
	if not key or key == "" or hub then
		if run then
			Finish("left");
			run = nil;
		end
		return false;
	end
	-- a run name with no arena to it (after a death the game names the run "azs:<n>:1" for a moment,
	-- then the real name again): not a run, and the run going on isn't ended for it
	if not (AZS_ZONE.zone or AZS_ZONE.map or AZS_ZONE.zname) then
		return false;
	end
	if key == closedKey then
		return false;
	end
	if key ~= runKey then
		if run then
			Finish("new");
			run = nil;
		end
		-- a run already recorded to its end (the game sends its lines again after it): not again
		for _, r in ipairs(Log().runs) do
			if r.id == key and r.done and r.endInfo then
				closedKey, runKey = key, nil;
				return false;
			end
		end
		Start(key);
	end
	return run ~= nil;
end
CO.Check = Check;

-- ─── the meters ───────────────────────────────────────────────────────────────────────────────

local METER = { "name", "dmg", "dps", "share", "proc", "spell", "iconSpell" };
local GROUP = { "name", "dmg", "dps", "share", "proc", "spell", "class", "iconSpell" };

-- A meter line's icon spell: the spell the game's own meter draws it with (an item's, a summon's).
-- Where it isn't the line's spell, the hits come under it: the Treant's line has no spell, and its
-- hits come as Force of Nature, its icon.
local function IconOf(r)
	local icon = tonumber(r.iconSpell);
	if icon and icon > 0 then
		return icon;
	end
	return nil;
end

local function OnDamage(msg)
	local rows = List(msg, METER);
	local t = PlayNow();
	local b = Bucket(t);
	local total = 0;
	for _, r in ipairs(rows) do
		local key = tostring(r.name) .. "|" .. tostring(r.spell);
		local s = skillBy[key];
		local icon = IconOf(r);
		if not s then
			-- its hits may have come first, under the same name or under its icon's spell: that
			-- row is this one (the Treant's hits came as Force of Nature before its line did)
			for _, x in ipairs(run.skills) do
				if x.fromHits and (x.name == r.name or (icon and tonumber(x.spell) == icon and not x.pet)) then
					s = x;
					break;
				end
			end
			if s then
				if s.name ~= r.name then
					s.hitName = s.hitName or s.name;
				end
				s.fromHits, s.spell, s.name = nil, r.spell, r.name;
			else
				s = { name = r.name, spell = r.spell, dmg = 0, hits = 0, crits = 0, critDmg = 0, max = 0, over = 0, dots = 0, seen = 0, skipped = 0 };
				table.insert(run.skills, s);
			end
			skillBy[key] = s;
		end
		s.fromHits = nil; -- a meter row now: its total is the meter's
		if icon then
			s.icon = icon;
			if icon ~= tonumber(r.spell) then
				iconRow[icon] = s;
			end
		end
		local dmg = tonumber(r.dmg) or 0;
		local delta = dmg - (lastCum[key] or 0);
		if delta > 0 then
			run.tl[b] = (run.tl[b] or 0) + delta / CO.STEP;
			local tls = run.tls[tostring(r.name)];
			if not tls then
				tls = {};
				run.tls[tostring(r.name)] = tls;
			end
			tls[b] = (tls[b] or 0) + delta / CO.STEP;
		end
		lastCum[key] = dmg;
		s.dmg = dmg;
		s.proc = (r.proc == 1 or r.proc == "1") and 1 or nil;
		total = total + dmg;
	end
	Fill(run.tl, b);
	run.dmg = total;
	-- (the run's length is the run's own clock, as the game's: the play clock counts the treasury too)
	run.secs = max(run.secs or 0, RunNow());
end

local function OnHeal(msg)
	local rows = List(msg, METER);
	local b = Bucket(PlayNow());
	local total = 0;
	for _, r in ipairs(rows) do
		local key = tostring(r.name) .. "|" .. tostring(r.spell);
		local h = healBy[key];
		local icon = IconOf(r);
		if not h then
			for _, x in ipairs(run.heals) do
				if x.fromHits and (x.name == r.name or (icon and tonumber(x.spell) == icon)) then
					h = x;
					break;
				end
			end
			if h then
				if h.name ~= r.name then
					h.hitName = h.hitName or h.name;
				end
				h.fromHits, h.spell, h.name = nil, r.spell, r.name;
			else
				h = { name = r.name, spell = r.spell, amt = 0 };
				table.insert(run.heals, h);
			end
			healBy[key] = h;
		end
		h.fromHits = nil;
		if icon then
			h.icon = icon;
			if icon ~= tonumber(r.spell) then
				healIcon[icon] = h;
			end
		end
		h.amt = tonumber(r.dmg) or 0;
		total = total + h.amt;
	end
	if total > lastHeal then
		run.tlh[b] = (run.tlh[b] or 0) + (total - lastHeal) / CO.STEP;
	end
	Fill(run.tlh, b);
	lastHeal = total;
	run.heal = total;
end

-- The boss fight's damage: the fight standing takes it.
local function OnBossDamage(msg)
	-- the fight standing, or the one just ended for a moment (its last line can come after it)
	local e = enc;
	if not e and lastEnc and RunNow() - (lastEncEnd or 0) <= CO.BOSS_GRACE then
		e = lastEnc;
	end
	if not e then
		return;
	end
	local rows = List(msg, METER);
	local list, total = {}, 0;
	for _, r in ipairs(rows) do
		local s = skillBy[tostring(r.name) .. "|" .. tostring(r.spell)];
		table.insert(list, { name = r.name, spell = r.spell, school = s and s.school, dmg = tonumber(r.dmg) or 0, icon = IconOf(r) });
		total = total + (tonumber(r.dmg) or 0);
	end
	-- a fight's meter only grows: after it, a line that has started over isn't this fight's
	if e ~= enc and total < (e.dmg or 0) then
		return;
	end
	e.skills, e.dmg = list, total;
end

-- Co-op: every hero's damage and healing (their rows summed).
local function OnGroup(msg, heal)
	local by = {};
	for _, g in ipairs(run.group) do
		by[g.name] = g;
	end
	local sums = {};
	for _, r in ipairs(List(msg, GROUP)) do
		local hero = string.match(tostring(r.name or ""), "^(.-): ") or tostring(r.name);
		sums[hero] = (sums[hero] or 0) + (tonumber(r.dmg) or 0);
		local g = by[hero];
		if not g then
			g = { name = hero, dmg = 0, heal = 0 };
			by[hero] = g;
			table.insert(run.group, g);
		end
		g.class = g.class or r.class;
	end
	for hero, v in pairs(sums) do
		if heal then
			by[hero].heal = v;
		else
			by[hero].dmg = v;
		end
	end
end

-- The boss fights: one starts as a boss comes up, ends as none is (a council is one fight).
local function OnBosses()
	local up = {};
	for _, b in ipairs(AZS_SCHEDULE or {}) do
		if b.state == "up" then
			table.insert(up, tostring(b.name));
		end
	end
	local t = RunNow();
	if getn(up) > 0 and not enc then
		enc = { name = table.concat(up, " & "), at = t, pat = PlayNow(), secs = 0, dmg = 0, skills = {} };
		table.insert(run.bosses, enc);
		encNames, lastEnc = {}, nil;
		for _, n in ipairs(up) do
			encNames[n] = true;
		end
	elseif getn(up) > 0 and enc then
		local name = table.concat(up, " & ");
		if not string.find(enc.name, name, 1, true) then
			enc.name = enc.name .. " & " .. name;
		end
		encNames = encNames or {};
		for _, n in ipairs(up) do
			encNames[n] = true;
		end
	elseif getn(up) == 0 and enc then
		enc.secs = max(0, t - enc.at);
		-- killed: every boss in it is down in the schedule (not gone some other way)
		local all, any = true, false;
		for n in pairs(encNames or {}) do
			local dead = false;
			for _, b in ipairs(AZS_SCHEDULE or {}) do
				if tostring(b.name) == n and b.state == "dead" then
					dead = true;
				end
			end
			all, any = all and dead, true;
		end
		enc.killed = (any and all) and true or nil;
		lastEnc, lastEncEnd = enc, t;
		if LW.meter and LW.meter.OnKill then
			pcall(LW.meter.OnKill, run, enc);
		end
		enc = nil;
	end
end

local function OnEnd()
	run.endInfo = Copy(AZS_END, 1);
	local e = AZS_END or {};
	run.result = e.result or run.result;
	run.level = tonumber(e.lvl) or run.level;
	run.kills = tonumber(e.kills) or run.kills;
	-- the run's length as the end screen says it (the game's own clock: no pauses, cards or treasury)
	run.secs = tonumber(e.t) or max(run.secs or 0, RunNow());
	-- the death recap: the blows that killed you and who dealt the most (the game's DeathLog)
	if run.result == "dead" and type(AZS_DEATH) == "table" and type(AZS_DEATH.hits) == "table" and getn(AZS_DEATH.hits) > 0 then
		run.death = { hits = Copy(AZS_DEATH.hits, 2), sources = Copy(AZS_DEATH.sources, 2) };
	end
	-- a boss fight under way at the end: ended with the run (a kill only if the run was won)
	if enc then
		enc.secs = max(0, (tonumber(e.t) or RunNow()) - (enc.at or 0));
		if run.result == "victory" then
			if LW.meter and LW.meter.OnKill then
				pcall(LW.meter.OnKill, run, enc);
			end
		else
			enc.died = true;
		end
	end
	Finish("end");
	if LW.meter and LW.meter.OnEnd then
		pcall(LW.meter.OnEnd, run);
	end
end

-- ─── every hit ────────────────────────────────────────────────────────────────────────────────

local function Heal(ev)
	local name = ev.meterSource or ev.abilityName or "?";
	local key = tostring(name) .. "|heal";
	local h = (not ev.meterSource and healIcon[tonumber(ev.spellId) or -1]) or healBy[key];
	for _, x in ipairs(not h and run.heals or {}) do
		if x.name == name then
			h = x;
			break;
		end
	end
	if not h then
		h = { name = name, spell = ev.spellId, amt = 0, fromHits = 1 };
		table.insert(run.heals, h);
	end
	healBy[key] = h;
	local amt, over = tonumber(ev.amount) or 0, tonumber(ev.overheal) or 0;
	h.hits = (h.hits or 0) + 1;
	h.seen = (h.seen or 0) + amt;
	h.over = (h.over or 0) + over;
	h.eff = (h.eff or 0) + max(0, amt - over);
	if ev.critical then
		h.crits = (h.crits or 0) + 1;
	end
	if amt > (h.max or 0) then
		h.max = amt;
	end
	if ev.origin then
		h.origin = h.origin or {};
		h.origin[ev.origin] = (h.origin[ev.origin] or 0) + amt;
	end
	if h.fromHits then
		h.amt = h.seen;
	end
	local t = HitT(ev.runSeconds);
	LogHit(t, SIdx(name, ev.spellId, nil), amt, 8 + (ev.critical and 1 or 0) + (ev.periodic and 2 or 0), GIdx(ev.anchorId, ev.targetName), over);
end

local lastHitAt = {};
local spellState = {}; -- the cooldown line's spells (below)
-- The game's meter line a pet's or summon's hits belong to: the one named as the creature, else
-- the one for the spell that summons it (AZS_PETS gives its key, AZSSPELLS that key's spell).
local function PetRow(petName)
	local s = petRow[petName];
	if s then
		return s;
	end
	for _, x in ipairs(run.skills) do
		if not x.fromHits and x.name == petName then
			s = x;
			break;
		end
	end
	if not s then
		local key, spell;
		for _, p in ipairs(type(AZS_PETS) == "table" and AZS_PETS or {}) do
			if p.name == petName and p.key then
				key = tostring(p.key);
				break;
			end
		end
		for _, e in ipairs((key and type(AZS_SPELLS) == "table") and AZS_SPELLS or {}) do
			if tostring(e.key) == key then
				spell = tonumber(e.spell);
				break;
			end
		end
		for _, x in ipairs(spell and run.skills or {}) do
			if not x.fromHits and (tonumber(x.spell) == spell or tonumber(x.icon) == spell) then
				s = x;
				break;
			end
		end
	end
	petRow[petName] = s;
	return s;
end
CO.PetRow = function(n) return run and PetRow(n); end

-- A skill's name as the spell list's keys are written ("Thunder Clap": thunder_clap), kept by name.
local castKeys = {};
local function CastKey(name)
	local k = castKeys[name];
	if not k then
		k = string.gsub(string.gsub(string.lower(tostring(name)), "[^%w ]", ""), " ", "_");
		castKeys[name] = k;
	end
	return k;
end

local function Hit(ev)
	local name = ev.meterSource or ev.abilityName or "?";
	-- who dealt it: you, or your pet or summon
	local me = type(UnitGUID) == "function" and UnitGUID("player") or nil;
	local pet = ev.sourceGuid and me and ev.sourceGuid ~= me;
	local petName = pet and (ev.sourceName or "pet") or nil;
	local s;
	-- a summon's or an item's hits: its meter line's (the Treant's come as Force of Nature, the
	-- line's icon; a pet's under the line for it), not a line of their own beside it
	if not ev.meterSource then
		s = iconRow[tonumber(ev.spellId) or -1] or (petName and PetRow(petName)) or nil;
		if s and ev.abilityName and ev.abilityName ~= s.name then
			s.hitName = s.hitName or ev.abilityName;
		end
		if s and petName then
			s.pet = s.pet or petName;
		end
	end
	if not s then
		for _, x in ipairs(run.skills) do
			if x.name == name and x.pet == petName then
				s = x;
				break;
			end
		end
	end
	if not s then
		local key = tostring(name) .. "|" .. tostring(ev.spellId);
		s = { name = name, spell = ev.spellId, dmg = 0, hits = 0, crits = 0, critDmg = 0, max = 0, over = 0, dots = 0, seen = 0, skipped = 0, fromHits = 1, pet = petName };
		skillBy[key] = s;
		table.insert(run.skills, s);
	end
	if ev.kind == "summary" then
		-- a summed share that names the meter's line and the spell: that spell's hits are that line's
		-- (an item's line has no spell of its own: The Eye of Hakkar's hits come as Ignite)
		local sid = tonumber(ev.spellId);
		if ev.meterSource and sid and sid > 0 and not s.fromHits and sid ~= tonumber(s.spell) and not iconRow[sid] then
			iconRow[sid] = s;
		end
		s.skipped = (s.skipped or 0) + (tonumber(ev.count) or 0);
		s.skippedDmg = (s.skippedDmg or 0) + (tonumber(ev.amount) or 0);
		return;
	end
	local amt = tonumber(ev.amount) or 0;
	s.hits = (s.hits or 0) + 1;
	s.seen = (s.seen or 0) + amt;
	s.school = s.school or tonumber(ev.school);
	if ev.critical then
		s.crits = (s.crits or 0) + 1;
		s.critDmg = (s.critDmg or 0) + amt;
	end
	if ev.periodic then
		s.dots = (s.dots or 0) + 1;
	end
	if amt > (s.max or 0) then
		s.max = amt;
	end
	if amt > 0 and (not s.min or amt < s.min) then
		s.min = amt;
	end
	local over = tonumber(ev.overkill) or 0;
	if over > 0 then
		s.over = (s.over or 0) + over;
	end
	if s.fromHits then
		s.dmg = s.seen; -- no meter line for it: what its hits came to
	end
	s.dot = (s.dots > s.hits / 2) and 1 or nil;
	-- who dealt it, kept apart under the line
	local src = petName or "you";
	s.srcs = s.srcs or {};
	s.srcs[src] = (s.srcs[src] or 0) + amt;
	if pet then
		run.probe.petHits = (run.probe.petHits or 0) + 1;
	end
	local tn = ev.targetName or "?";
	local t = targetBy[tn];
	if not t then
		t = { name = tn, dmg = 0, hits = 0, kills = 0 };
		targetBy[tn] = t;
		table.insert(run.targets, t);
	end
	t.dmg, t.hits = t.dmg + amt, t.hits + 1;
	if over > 0 then
		t.kills = t.kills + 1;
		run.killBlows = (run.killBlows or 0) + 1;
	end
	local when = HitT(ev.runSeconds);
	-- where the hit came from: the cast itself, or an echo, a copy, a double, a talent, a set, a jewel
	local origin = ev.origin and tostring(ev.origin) or nil;
	if origin then
		s.origins = s.origins or {};
		s.origins[origin] = (s.origins[origin] or 0) + 1;
	end
	local gi = GIdx(ev.anchorId, tn);
	if ev.periodic then
		DotTick(name, gi, when);
	elseif not origin or origin == "cast" then
		-- casts as the telegraphs' hits count them: a first hit after a pause (0.6 of its cooldown)
		local st = spellState[CastKey(name)];
		local gap = max(0.25, 0.6 * (st and st.mx or 0));
		local last = lastHitAt[name];
		if not last or when - last >= gap then
			s.groups = (s.groups or 0) + 1;
		end
		lastHitAt[name] = when;
	end
	LogHit(when, SIdx(name, ev.spellId, pet and src or nil), amt, (ev.critical and 1 or 0) + (ev.periodic and 2 or 0) + (pet and 4 or 0)
		+ ((origin and origin ~= "cast") and 32 or 0),
		gi, over, BossHp(ev.anchorId) or UnitHp(ev.anchorId) or PlateGuidHp(ev.anchorId) or PlateHp(tn));
end

local function ReadHits()
	if type(AZS_GetCombatTextEvents) ~= "function" then
		return;
	end
	for _ = 1, 8 do
		local ok, page = pcall(AZS_GetCombatTextEvents, cursor, 256);
		if not ok or type(page) ~= "table" then
			return;
		end
		cursor = page.cursor or cursor;
		if page.gap then
			run.gaps = (run.gaps or 0) + 1;
		end
		for _, ev in ipairs(page.events or {}) do
			if ev.kind == "damage" or ev.kind == "summary" then
				Hit(ev);
			elseif ev.kind == "heal" then
				Heal(ev);
			end
		end
		if not page.hasMore then
			return;
		end
	end
end
CO.ReadHits = ReadHits;

-- ─── the deep record: every hit, auras, casts, levels, picks, stats, damage taken ─────────────
--
-- run.dict.s: the skills of the hit log, "name|spell|source" each; run.dict.g / run.dict.gn: its
-- targets, guid and name. run.hits[bucket of 5 s]: "t,skill,amount,flags,target,over[,hp%]" hits
-- joined by ";" (flags: 1 crit, 2 over time, 4 your pet or summon, 8 a heal (over = overheal),
-- 16 a blow you took (skill and target are the attacker's); hp% the boss's health as the hit came).
-- run.auras: "kind|key|target|on|off|stacks" each, kind buff (AZSBUFFS, by spell), pbuff
-- (AZSPLAYERBUFFS, by key), debuff (AZSDEBUFFS: bosses and guardians, "id:spell"), clog (the
-- combat log's aura events, any unit), and only these kinds were watched: a target with no
-- debuff interval was not seen either way unless its kind covers it.
-- (As saved, run.auras, run.foeCasts and run.dict's lists are joined into one text each: SV.Pack.)
CO.MAX_HITS = 150000;
local dictS, dictG = {}, {};
local hitBuf, hitB = {}, nil;
local open = {};
local lastLvl, lastStats = nil, nil;

local function Deep()
	run.dict = run.dict or { s = {}, g = {}, gn = {} };
	run.dict.gn = run.dict.gn or {};
	run.hits = run.hits or {};
	run.auras = run.auras or {};
	run.casts = run.casts or {};
	run.cdmax = run.cdmax or {};
	run.levels = run.levels or {};
	run.picks = run.picks or {};
	run.statlog = run.statlog or {};
	run.buildlog = run.buildlog or {};
	run.taken = run.taken or { dmg = 0, hits = 0, absorbed = 0, by = {}, spells = {} };
	run.bossHp = run.bossHp or {};
	run.clogCasts = run.clogCasts or {};
	run.probe = run.probe or { clog = {}, auraOn = {}, units = {}, petHits = 0, casts = 0, unitsN = 0 };
end

DeepReset = function()
	dictS, dictG, hitBuf, hitB, open, spellState, lastLvl, lastStats = {}, {}, {}, nil, {}, {}, nil, nil;
	lastHitAt = {};
	hand, handSign, chosen, had = nil, nil, {}, {};
	Deep();
	for i, k in ipairs(run.dict.s) do
		dictS[k] = i;
	end
	for i, k in ipairs(run.dict.g) do
		dictG[k] = i;
	end
	lastLvl = run.levels[getn(run.levels)] and tonumber(string.match(run.levels[getn(run.levels)], "^(%d+)")) or nil;
end

SIdx = function(name, spell, src)
	local k = tostring(name) .. "|" .. tostring(spell or "") .. "|" .. tostring(src or "");
	local i = dictS[k];
	if not i then
		table.insert(run.dict.s, k);
		i = getn(run.dict.s);
		dictS[k] = i;
	end
	return i;
end

GIdx = function(guid, name)
	local k = tostring(guid or name or "?");
	local i = dictG[k];
	if not i and getn(run.dict.g) >= CO.MAX_UNITS then
		return 0; -- not kept by name any more
	end
	if not i then
		table.insert(run.dict.g, k);
		i = getn(run.dict.g);
		run.dict.gn[i] = tostring(name or "?");
		dictG[k] = i;
	end
	return i;
end

-- The health in percent of the unit you target or point at, when a hit lands on it (the client
-- gives a unit's health only for those); its creature's full health is learned on the way
-- (LairWatchLogsDB.creatures, by entry, the most seen).
UnitHp = function(guid)
	if type(guid) ~= "string" or type(UnitGUID) ~= "function" or type(UnitHealthMax) ~= "function" then
		return nil;
	end
	for i = 1, 2 do
		local u = i == 1 and "target" or "mouseover";
		if UnitGUID(u) == guid then
			local hpm, hp = tonumber(UnitHealthMax(u)) or 0, tonumber(UnitHealth and UnitHealth(u)) or 0;
			if hpm > 0 then
				return floor(100 * hp / hpm + 0.5);
			end
		end
	end
	return nil;
end

-- A boss's health in percent as it stands (AZS_UNITS, by the low 24 bits of its guid).
local lowOf, lowN = {}, 0;
BossHp = function(guid)
	local units = AZS_UNITS;
	if type(guid) ~= "string" or type(units) ~= "table" or getn(units) == 0 then
		return nil;
	end
	-- (the guid's number, worked out once for each: every hit and aura asks)
	local low = lowOf[guid];
	if low == nil then
		if lowN >= 3000 then
			lowOf, lowN = {}, 0;
		end
		low = tonumber(string.sub(guid, -6), 16) or false;
		lowOf[guid], lowN = low, lowN + 1;
	end
	low = low or nil;
	for _, u in ipairs(units) do
		if tonumber(u.id) == low and (tonumber(u.hpm) or 0) > 0 then
			return floor(100 * (tonumber(u.hp) or 0) / tonumber(u.hpm) + 0.5);
		end
	end
	return nil;
end

local function FlushHits()
	if hitB and getn(hitBuf) > 0 then
		local old = run.hits[hitB];
		run.hits[hitB] = (old and (old .. ";") or "") .. table.concat(hitBuf, ";");
		hitBuf = {};
	end
end

LogHit = function(t, si, amt, flags, gi, over, hp)
	if not Cfg().dpsHits then
		return;
	end
	if (run.hitN or 0) >= CO.MAX_HITS then
		run.hitsCut = 1;
		return;
	end
	local b = Bucket(t);
	if b ~= hitB then
		FlushHits();
		hitB = b;
	end
	run.hitN = (run.hitN or 0) + 1;
	hitBuf[getn(hitBuf) + 1] = string.format("%.2f,%d,%d,%d,%d,%d", t, si, floor(amt + 0.5), flags, gi, floor((over or 0) + 0.5))
		.. (hp and ("," .. hp) or "");
end

local function CloseAura(ak, o, t)
	open[ak] = nil;
	if getn(run.auras) >= CO.MAX_AURAS then
		return;
	end
	table.insert(run.auras, string.format("%s|%s|%s|%.1f|%.1f|%s", o.kind, tostring(o.key), tostring(o.tgt or ""), o.on, t, tostring(o.st or 1)));
end

-- A damaging debuff on an enemy, from its ticks (the client sees no debuffs on regular enemies):
-- "dot|skill|target|first tick|last tick|1" once no tick has come for DOT_GAP seconds.
CO.DOT_GAP = 3.5;
local dotOpen, dotN = {}, 0;
DotTick = function(skill, gi, t)
	local k = tostring(skill) .. "|" .. tostring(gi);
	local o = dotOpen[k];
	if o then
		if t > o.last then
			o.last = t;
		end
		return;
	end
	if dotN >= 3000 then
		return;
	end
	dotOpen[k] = { skill = skill, gi = gi, on = t, last = t };
	dotN = dotN + 1;
end
DotClose = function(now)
	for k, o in pairs(dotOpen) do
		if not now or now - o.last > CO.DOT_GAP then
			-- one tick alone is more likely a ground spell passing over (Rain of Fire) than a debuff
			if o.last > o.on and getn(run.auras) < CO.MAX_AURAS then
				table.insert(run.auras, string.format("dot|%s|%s|%.1f|%.1f|1", tostring(o.skill), tostring(o.gi), o.on, o.last));
			end
			dotOpen[k] = nil;
			dotN = dotN - 1;
		end
	end
end

-- One kind's auras as they stand now: opened as they come, closed as they go.
local function AuraSet(kind, current)
	local t = PlayNow();
	for k, v in pairs(current) do
		local ak = kind .. "|" .. k;
		local o = open[ak];
		if not o then
			open[ak] = { kind = kind, k = k, key = v.key, tgt = v.tgt, on = t, st = v.st };
		elseif v.st and o.st and tonumber(v.st) and tonumber(v.st) > tonumber(o.st) then
			o.st = v.st; -- its most stacks
		end
	end
	for ak, o in pairs(open) do
		if o.kind == kind and not current[o.k] then
			CloseAura(ak, o, t);
		end
	end
end

DeepFinish = function()
	FlushHits();
	local t = PlayNow();
	for ak, o in pairs(open) do
		CloseAura(ak, o, t);
	end
	if run.auras then
		DotClose(nil);
	end
end

local SPELL = { "key", "spell", "rank", "cd", "cdmax" };
-- The cooldowns (AZSSPELLS): a cooldown that starts again is a cast; its length (cdmax) and rank as
-- they change. The line's cd runs down (time left) on most spells and up on some: told apart by two
-- lines inside a cooldown, as the telegraphs do.
local function OnSpells(msg)
	local now, t = GetTime(), PlayNow();
	for _, e in ipairs(List(msg, SPELL)) do
		local key = e.key and tostring(e.key);
		local cd, mx, rank = tonumber(e.cd), tonumber(e.cdmax) or 0, tonumber(e.rank) or 0;
		if key and cd then
			local st = spellState[key];
			if st then
				local el = now - st.at;
				local d = cd - st.cd;
				if el >= 0.2 and el < 1.5 and min(cd, st.cd) >= 0.5 then
					if d > 0.02 and math.abs(d - el) < 0.3 then
						st.up = st.up + 1;
					elseif d < -0.02 and math.abs(-d - el) < 0.3 then
						st.down = st.down + 1;
					end
				end
				local rising = st.up > st.down + 2;
				local cast;
				if mx > 0 then
					if rising then
						cast = cd < st.cd + el - 0.5 and cd <= 0.5 * mx;
					else
						cast = cd > max(0, st.cd - el) + 0.5 and cd >= 0.5 * mx;
					end
				end
				if cast and rank > 0 then
					local c = run.casts[key];
					if not c then
						c = { n = 0, at = "" };
						run.casts[key] = c;
					end
					c.n = c.n + 1;
					-- the clock's count: a restart the clock didn't already count is one more
					if not st.clockAt or now - st.clockAt > max(0.4, 0.5 * mx) then
						c.est = (c.est or 0) + 1;
					end
					st.armed = true;
					if string.len(c.at) < 60000 then
						c.at = c.at .. (c.at == "" and "" or ",") .. string.format("%.1f", t);
					end
				end
				if rank ~= st.rank then
					table.insert(run.buildlog, { t = t, kind = "rank", key = key, rank = rank });
				end
				if mx ~= st.mx then
					run.cdmax[key] = (run.cdmax[key] and (run.cdmax[key] .. ",") or "") .. string.format("%.1f:%.2f", t, mx);
				end
				-- the time left, for the clock; ready on two lines running: waiting for an enemy
				st.left = rising and max(0, mx - cd) or cd;
				st.cd, st.at, st.mx, st.rank = cd, now, mx, rank;
			else
				spellState[key] = { cd = cd, at = now, mx = mx, rank = rank, up = 0, down = 0 };
				if not run.cdmax[key] then
					run.cdmax[key] = string.format("%.1f:%.2f", t, mx);
				end
				if rank > 0 then
					table.insert(run.buildlog, { t = t, kind = "rank", key = key, rank = rank });
				end
			end
		end
	end
end

-- Casts as the telegraphs' clock counts them: a spell that has gone off goes off again as soon as
-- its cooldown runs out (most do, while enemies are near), until a line shows it ready but not gone off.
-- run.casts[key].est. Too high while a spell waits for an enemy between two lines.
local function ClockCasts(dt)
	local now = GetTime();
	for key, st in pairs(spellState) do
		if st.armed and st.left and (st.mx or 0) > 0.1 and (st.rank or 0) > 0 then
			local before = st.left;
			st.left = st.left - dt;
			if before <= 0 then
				-- the line shows it ready and not gone off: waiting for an enemy
				st.left, st.armed = 0, false;
			end
			local guard = 0;
			while st.armed and st.left <= 0 and guard < 20 do
				guard = guard + 1;
				local c = run.casts[key];
				if not c then
					c = { n = 0, at = "" };
					run.casts[key] = c;
				end
				c.est = (c.est or 0) + 1;
				st.clockAt = now;
				st.left = st.left + st.mx;
			end
		end
	end
end
CO.ClockCasts = ClockCasts;

-- The hero's stats (AZSSTATS): the first whole, then what changed and when.
local function OnStats(msg)
	local f = Fields(msg);
	local t = PlayNow();
	if not lastStats then
		table.insert(run.statlog, { t = t, all = f });
	else
		local ch, any = {}, false;
		for k, v in pairs(f) do
			if lastStats[k] ~= v then
				ch[k], any = v, true;
			end
		end
		for k in pairs(lastStats) do
			if f[k] == nil then
				ch[k], any = "", true;
			end
		end
		if any and getn(run.statlog) < CO.MAX_CHANGES then
			table.insert(run.statlog, { t = t, ch = ch });
		end
	end
	lastStats = f;
end

local function OnLevel()
	local lvl = tonumber(AZS_RUN and AZS_RUN.lvl);
	if lvl and lvl ~= lastLvl then
		table.insert(run.levels, string.format("%d@%.1f", lvl, PlayNow()));
		lastLvl = lvl;
	end
end

local function OnBuild(kind)
	return function(msg)
		if getn(run.buildlog) < CO.MAX_CHANGES then
			table.insert(run.buildlog, { t = PlayNow(), kind = kind, line = tostring(msg or "") });
		end
	end
end

local function OnBuffs(msg)
	local cur = {};
	for _, b in ipairs(List(msg, { "spell", "left", "stacks" })) do
		if b.spell then
			cur[tostring(b.spell)] = { key = b.spell, st = b.stacks };
		end
	end
	AuraSet("buff", cur);
end

local function OnPlayerBuffs(msg)
	local cur = {};
	for _, b in ipairs(List(msg, { "key", "stacks", "ends", "duration", "icon", "name" })) do
		if b.key then
			cur[tostring(b.key)] = { key = b.key, st = b.stacks };
		end
	end
	AuraSet("pbuff", cur);
end

local function OnDebuffs(msg)
	local cur = {};
	for _, b in ipairs(List(msg, { "id", "spell", "stacks", "secs", "name", "duration", "ends", "permanent", "dispel", "icon" })) do
		if b.id and b.spell then
			cur[tostring(b.id) .. ":" .. tostring(b.spell)] = { key = b.name and b.name ~= "" and b.name or b.spell, tgt = b.id, st = b.stacks };
		end
	end
	AuraSet("debuff", cur);
end

local function OnUnits(msg)
	for _, u in ipairs(List(msg, { "kind", "id", "name", "hp", "hpm", "state" })) do
		if u.id and (tonumber(u.hpm) or 0) > 0 then
			local b = run.bossHp[tostring(u.id)];
			if not b then
				run.bossHp[tostring(u.id)] = { name = u.name, kind = u.kind, hpm = tonumber(u.hpm), first = PlayNow() };
			elseif tonumber(u.hpm) > (b.hpm or 0) then
				b.hpm = tonumber(u.hpm);
			end
		end
	end
end

local function OnCrits(msg)
	run.bestCrits = List(msg, { "name", "best", "spell" });
end

local function OnDeath(msg)
	local name, dmg, hits, big = string.match(tostring(msg or ""), "^src=([^~]*)~(%d+)~(%d+)~(%d+)$");
	if name then
		run.takenBy = run.takenBy or {};
		table.insert(run.takenBy, { name = name, dmg = tonumber(dmg), hits = tonumber(hits), max = tonumber(big) });
	elseif msg == "clear" then
		run.takenBy = nil;
	end
end

-- Your own commands to the server (a card picked, a reroll): what you chose, with the hand it was in.
local function OnCommand(msg)
	if not run then
		return;
	end
	Journal("OUT", msg);
	HandAct(msg);
	local i = tonumber(string.match(tostring(msg or ""), "^pick (%d+)"));
	if i and getn(run.picks) < CO.MAX_CHANGES then
		local hand = type(AZS_CARDS) == "table" and AZS_CARDS.cards or {};
		local keys = {};
		for _, c in ipairs(hand) do
			table.insert(keys, tostring(c.key or c.name or "?"));
		end
		table.insert(run.picks, { t = PlayNow(), n = i, kind = AZS_CARDS and AZS_CARDS.kind, card = Copy(hand[i], 2), hand = table.concat(keys, ",") });
	end
end
CO.OnCommand = OnCommand;

-- The combat log: blows you take (and what absorbed them), casts, auras on any unit, kills, and a
-- count of every kind of event it carries (to see what this client lets an addon see).
local DMG = { SWING_DAMAGE = true, SPELL_DAMAGE = true, SPELL_PERIODIC_DAMAGE = true, RANGE_DAMAGE = true, DAMAGE_SHIELD = true, DAMAGE_SPLIT = true };
-- run.probe.by's rows found without writing out their long key each time: cast or damage, then the
-- source, the spell and its flags as they came (false: no row, the list being full).
local byOf, byCast, byDmg = nil, {}, {};
local MISS = { SWING_MISSED = true, SPELL_MISSED = true, SPELL_PERIODIC_MISSED = true, RANGE_MISSED = true };
local AURA = { SPELL_AURA_APPLIED = 1, SPELL_AURA_APPLIED_DOSE = 1, SPELL_AURA_REFRESH = 1, SPELL_AURA_REMOVED = 0, SPELL_AURA_REMOVED_DOSE = 1 };
local function OnCombatLog(stamp, ev, sg, sn, sf, dg, dn, df, ...)
	local _;
	local p = run.probe.clog;
	if p[ev] or getn(run.probe.clogKinds or {}) < 80 then
		if not p[ev] then
			run.probe.clogKinds = run.probe.clogKinds or {};
			table.insert(run.probe.clogKinds, ev);
		end
		p[ev] = (p[ev] or 0) + 1;
	end
	local me = type(UnitGUID) == "function" and UnitGUID("player") or nil;
	local t = PlayNow();
	-- casts and damage by every source and its flags (who is yours, who is a pet, as this client
	-- marks them), not only your own
	if ev == "SPELL_CAST_SUCCESS" or (DMG[ev] and dg ~= me) then
		local spell = ev == "SWING_DAMAGE" and "Melee" or select(2, ...);
		local amount = ev == "SWING_DAMAGE" and select(1, ...) or select(4, ...);
		local by = run.probe.by;
		if not by then
			by = {};
			run.probe.by = by;
			run.probe.byN = 0;
		end
		if byOf ~= by then
			byOf, byCast, byDmg = by, {}, {};
		end
		local m = ev == "SPELL_CAST_SUCCESS" and byCast or byDmg;
		local a, b, c = sn or "?", spell or "?", sf or "?";
		local m1 = m[a];
		if not m1 then
			m1 = {};
			m[a] = m1;
		end
		local m2 = m1[b];
		if not m2 then
			m2 = {};
			m1[b] = m2;
		end
		local e = m2[c];
		if e == nil then
			local k = string.format("%s|%s|%s|%s", ev == "SPELL_CAST_SUCCESS" and "cast" or "dmg", tostring(a),
				tostring(b), sf and string.format("%x", sf) or "?");
			e = by[k];
			if not e and (run.probe.byN or 0) < 400 then
				e = { n = 0, amt = 0 };
				by[k] = e;
				run.probe.byN = (run.probe.byN or 0) + 1;
			end
			m2[c] = e or false;
		end
		if e then
			e.n = e.n + 1;
			e.amt = e.amt + (tonumber(amount) or 0);
		end
	end
	-- the enemies' casts (bosses' and guardians' mostly): a timeline, "t|caster|spell"
	if ev == "SPELL_CAST_SUCCESS" and tonumber(sf) and floor(tonumber(sf) / 64) % 2 == 1 then -- hostile
		run.foeCasts = run.foeCasts or {};
		if getn(run.foeCasts) < 3000 then
			table.insert(run.foeCasts, string.format("%.1f|%s|%s", t, tostring(sn or "?"), tostring(select(2, ...) or "?")));
		end
	end
	if me and dg == me and (DMG[ev] or MISS[ev]) then
		local spellId, spellName, amount, over, absorbed, crit;
		if ev == "SWING_DAMAGE" then
			amount, over, _, _, _, absorbed, crit = ...;
			spellName = "Melee";
		elseif ev == "SWING_MISSED" then
			local miss, amt = ...;
			if miss ~= "ABSORB" then
				return;
			end
			amount, absorbed, spellName = 0, amt, "Melee";
		elseif MISS[ev] then
			local miss, amt;
			spellId, spellName, _, miss, amt = ...;
			if miss ~= "ABSORB" then
				return;
			end
			amount, absorbed = 0, amt;
		else
			spellId, spellName, _, amount, over, _, _, _, absorbed, crit = ...;
		end
		amount, absorbed = tonumber(amount) or 0, tonumber(absorbed) or 0;
		local tk = run.taken;
		tk.dmg, tk.hits, tk.absorbed = tk.dmg + amount, tk.hits + 1, tk.absorbed + absorbed;
		local src = tostring(sn or "?");
		local b = tk.by[src];
		if not b then
			b = { dmg = 0, hits = 0, max = 0, absorbed = 0 };
			tk.by[src] = b;
		end
		b.dmg, b.hits, b.absorbed = b.dmg + amount, b.hits + 1, b.absorbed + absorbed;
		if amount > b.max then
			b.max = amount;
		end
		local sp = tostring(spellName or "?");
		tk.spells[sp] = (tk.spells[sp] or 0) + amount;
		LogHit(t, SIdx(sp, spellId, src), amount, 16 + (crit and 1 or 0), GIdx(sg, sn), absorbed);
	elseif ev == "SPELL_CAST_SUCCESS" and sg and (sg == me or (sf and bit and bit.band(sf, 0x1) == 1)) then
		local _, spellName = ...;
		run.probe.casts = (run.probe.casts or 0) + 1;
		local k = tostring(spellName or "?") .. (sg ~= me and (" (" .. tostring(sn) .. ")") or "");
		run.clogCasts[k] = (run.clogCasts[k] or 0) + 1;
	elseif AURA[ev] then
		local spellId, spellName = ...;
		local who = (dg == me and "you") or (BossHp(dg) and "boss") or "other";
		if AURA[ev] == 1 then
			run.probe.auraOn[who] = (run.probe.auraOn[who] or 0) + 1;
		end
		local ak = "clog|" .. tostring(spellId) .. ":" .. tostring(dg);
		if AURA[ev] == 1 then
			if not open[ak] then
				open[ak] = { kind = "clog", key = spellName or spellId, tgt = GIdx(dg, dn), on = t, st = 1 };
			end
		elseif open[ak] then
			CloseAura(ak, open[ak], t);
		end
	elseif ev == "PARTY_KILL" and sg == me then
		run.partyKills = (run.partyKills or 0) + 1;
	end
end
CO.OnCombatLog = OnCombatLog;

-- What the game lets an addon read of a unit you target or point at: its health, its debuffs
-- (seen on regular enemies, bosses and summoned bosses or not), by creature entry.
local function ProbeUnit(u)
	if type(UnitExists) ~= "function" or not UnitExists(u) or type(UnitGUID) ~= "function" then
		return;
	end
	local guid = UnitGUID(u);
	local entry = LW.goblins and LW.goblins.GuidInfo and select(2, LW.goblins.GuidInfo(guid));
	local key = tostring(entry or (UnitName and UnitName(u)) or "?");
	local pu = run.probe.units;
	local rec = pu[key];
	if not rec then
		if (run.probe.unitsN or 0) >= 200 then
			return;
		end
		run.probe.unitsN = (run.probe.unitsN or 0) + 1;
		rec = { name = UnitName and UnitName(u), n = 0, debuffs = {}, buffs = {} };
		pu[key] = rec;
	end
	rec.n = rec.n + 1;
	rec.boss = BossHp(guid) and 1 or rec.boss;
	rec.class = type(UnitClassification) == "function" and UnitClassification(u) or rec.class;
	local hpm = type(UnitHealthMax) == "function" and tonumber(UnitHealthMax(u)) or nil;
	if hpm and hpm > (rec.hpm or 0) then
		rec.hpm = hpm;
	end
	-- each creature's full health, kept across runs, by zone difficulty (it grows over a run too:
	-- the time it was seen is kept with it)
	if hpm and hpm > 0 and entry then
		local d = Log();
		d.creatures = d.creatures or {};
		local c = d.creatures[tostring(entry)];
		if not c then
			c = { name = UnitName and UnitName(u), seen = {} };
			d.creatures[tostring(entry)] = c;
		end
		local k = tostring(run.diff or "") .. "@" .. tostring(floor((RunNow() or 0) / 60));
		if hpm > (c.seen[k] or 0) then
			c.seen[k] = hpm;
		end
		c.class = rec.class;
	end
	if type(UnitDebuff) == "function" then
		for i = 1, 40 do
			local name = UnitDebuff(u, i);
			if not name then
				break;
			end
			rec.debuffs[name] = (rec.debuffs[name] or 0) + 1;
		end
	end
	if type(UnitBuff) == "function" then
		for i = 1, 40 do
			local name = UnitBuff(u, i);
			if not name then
				break;
			end
			rec.buffs[name] = (rec.buffs[name] or 0) + 1;
		end
	end
end
CO.ProbeUnit = ProbeUnit;

-- The nameplates: the client's own plates (WorldFrame children with the Nameplate-Border art, as
-- the game's UI finds them) carry each visible enemy's health on their bar (raw health, its full
-- health the bar's top) and its name. Read twice a second: each enemy's full health by name is
-- learned (LairWatchLogsDB.plates), and a hit on an enemy whose name only one plate shows (or whose
-- plates all stand at the same health) takes its health then. Plates show no debuffs on this client.
local PLATE_BORDER = "Interface\\Tooltips\\Nameplate-Border";
local plateSet, plateN = {}, -1;
local plateNow = {};  -- name -> { count, pct } from the last read
local function IsPlate(f)
	if not f or f.GetName == nil or f:GetName() then
		return false;
	end
	local border = f.GetRegions and f:GetRegions();
	if not border or not border.GetTexture or border:GetTexture() ~= PLATE_BORDER then
		return false;
	end
	local bar = f.GetChildren and f:GetChildren();
	return bar and bar.IsObjectType and bar:IsObjectType("StatusBar") or false;
end
-- Which enemy each plate is: plates carry no guid, but the client sets each plate over its unit's
-- head, and the game's addon API puts any unit's head on the screen by its guid
-- (AZS_ProjectWorldAnchors, "overhead", in WorldFrame units). So each plate goes to the creature
-- (AZS_WorldUnits(0)) whose head is nearest under it: closest pairs first, a plate's height above
-- the head learned from the clear pairs (one candidate far nearer than the next), and a creature
-- whose name is known (the list's own name, or its entry's learned from plates) only taking a plate of that name. That gives each enemy's own health
-- (plateGuid[guid] = pct) for the hits on it. Checked against your target: the client shows the
-- target's plate at full opacity and the rest dimmer, so that plate's match is counted right or wrong.
local plateGuid = {};   -- guid -> pct, from the last read
local plateOff = nil;   -- a plate's centre above its unit's head, WorldFrame units (learned)
PlatePlace = function(f)
	if not (f.GetCenter and f.GetEffectiveScale and WorldFrame.GetEffectiveScale) then
		return nil;
	end
	local cx, cy = f:GetCenter();
	local ws = tonumber(WorldFrame:GetEffectiveScale()) or 1;
	local k = (tonumber(f:GetEffectiveScale()) or 1) / (ws > 0 and ws or 1);
	if not (tonumber(cx) and tonumber(cy)) then
		return nil;
	end
	return cx * k, cy * k;
end
local function EntryOf(guid)
	return LW.goblins and LW.goblins.GuidInfo and select(2, LW.goblins.GuidInfo(guid));
end
-- (its working rows are kept from read to read: it runs twice a second over every enemy near you)
local reqRows, req, guids, unitName = {}, {}, {}, {};
local headRows, pairRows, pairsL, best, second = {}, {}, {}, {}, {};
local function CloserPair(a, b)
	return a.c < b.c;
end
local function Empty(t)
	for k in pairs(t) do
		t[k] = nil;
	end
end
MatchPlates = function(seen)
	Empty(plateGuid);
	local n = getn(seen);
	if n == 0 or type(AZS_WorldUnits) ~= "function" or type(AZS_ProjectWorldAnchors) ~= "function" then
		return;
	end
	local units = LW.WorldUnits();
	if type(units) ~= "table" then
		return;
	end
	Empty(unitName);
	local nr = 0;
	local Info = LW.goblins and LW.goblins.GuidInfo;
	for _, u in ipairs(units) do
		if nr >= 256 then
			break;
		end
		local guid = u.guid;
		if not u.player and type(guid) == "string" then
			local typ = Info and Info(guid);
			if not typ or typ == "F130" or typ == "F150" then
				nr = nr + 1;
				local r = reqRows[nr];
				if not r then
					r = {};
					reqRows[nr] = r;
				end
				r.anchorId, r.attachment = guid, "overhead";
				req[nr], guids[nr] = r, guid;
				unitName[guid] = type(u.name) == "string" and u.name ~= "" and u.name or nil;
			end
		end
	end
	for i = getn(req), nr + 1, -1 do
		req[i], guids[i] = nil, nil;
	end
	if nr == 0 then
		return;
	end
	local d = Store();
	local names = d.plateNames;
	local res = AZS_ProjectWorldAnchors(req);
	local heads, nh = headRows, 0;
	for i, e in ipairs(res and res.entries or {}) do
		if e.state == "onScreen" and tonumber(e.x) and tonumber(e.y) then
			nh = nh + 1;
			local h = heads[nh];
			if not h then
				h = {};
				heads[nh] = h;
			end
			local guid, yd = guids[i], tonumber(e.uiUnitsPerYard) or 10;
			h.guid, h.x, h.y, h.depth = guid, e.x, e.y, tonumber(e.cameraDepth) or 0;
			-- how far a plate may stand from it, and the name its plate must show (when known)
			h.reachX, h.reachY = max(30, 1.5 * yd), max(60, 4 * yd);
			local entry = EntryOf(guid);
			h.known = unitName[guid] or (entry and names and names[tostring(entry)]) or nil;
		end
	end
	if not names then
		names = {};
		d.plateNames = names;
	end
	local off = plateOff or 0;
	local np = 0;
	Empty(best);
	Empty(second);
	for pi, p in ipairs(seen) do
		local px, py, pname = p.x, p.y, p.name;
		for hi = 1, nh do
			local h = heads[hi];
			local dx, dy = px - h.x, py - h.y;
			local reachX, reachY, known = h.reachX, h.reachY, h.known;
			if dx <= reachX and dx >= -reachX and dy > -reachY / 2 and dy < reachY and (not known or known == pname) then
				local c = dx * dx + (dy - off) * (dy - off) + h.depth * 0.001;
				np = np + 1;
				local r = pairRows[np];
				if not r then
					r = {};
					pairRows[np] = r;
				end
				r.c, r.p, r.h, r.dy = c, pi, hi, dy;
				pairsL[np] = r;
				if not best[pi] or c < best[pi] then
					second[pi] = best[pi];
					best[pi] = c;
				elseif not second[pi] or c < second[pi] then
					second[pi] = c;
				end
			end
		end
	end
	for i = getn(pairsL), np + 1, -1 do
		pairsL[i] = nil;
	end
	table.sort(pairsL, CloserPair);
	local takenP, takenH, sumDy, nClear, matched = {}, {}, 0, 0, 0;
	local pr = run.probe;
	pr.plateMatch = pr.plateMatch or { reads = 0, plates = 0, matched = 0, clear = 0 };
	local pm = pr.plateMatch;
	for _, c in ipairs(pairsL) do
		if not takenP[c.p] and not takenH[c.h] then
			takenP[c.p], takenH[c.h] = c.h, true;
			matched = matched + 1;
			local p, h = seen[c.p], heads[c.h];
			plateGuid[h.guid] = p.pct;
			p.guid = h.guid;
			if not second[c.p] or second[c.p] > 4 * c.c + 100 then
				nClear = nClear + 1;
				sumDy = sumDy + c.dy;
				local entry = EntryOf(h.guid);
				if entry and not names[tostring(entry)] then
					names[tostring(entry)] = p.name;
				end
			end
		end
	end
	if nClear > 0 then
		plateOff = plateOff and (plateOff + 0.3 * (sumDy / nClear - plateOff)) or (sumDy / nClear);
	end
	pm.reads, pm.plates, pm.matched, pm.clear = pm.reads + 1, pm.plates + n, pm.matched + matched, pm.clear + nClear;
	pm.off = plateOff and floor(plateOff + 0.5) or nil;
	-- The check: the one plate at full opacity while you have a target is your target's.
	local tg = type(UnitExists) == "function" and UnitExists("target") and type(UnitGUID) == "function" and UnitGUID("target");
	if tg and n > 1 then
		local full, fp = 0, nil;
		for _, p in ipairs(seen) do
			if p.alpha and p.alpha >= 0.99 then
				full, fp = full + 1, p;
			end
		end
		if full == 1 and fp.guid then
			pr.plateCheck = pr.plateCheck or { ok = 0, bad = 0 };
			if fp.guid == tg then
				pr.plateCheck.ok = pr.plateCheck.ok + 1;
			else
				pr.plateCheck.bad = pr.plateCheck.bad + 1;
			end
		end
	end
end
PlateGuidHp = function(guid)
	return guid and plateGuid[guid] or nil;
end

local function ReadPlates()
	if type(WorldFrame) ~= "table" or type(WorldFrame.GetNumChildren) ~= "function" then
		return;
	end
	local count = WorldFrame:GetNumChildren();
	if count ~= plateN then
		plateN = count;
		local children = { WorldFrame:GetChildren() };
		for i = 1, count do
			local f = children[i];
			if f and not plateSet[f] and IsPlate(f) then
				plateSet[f] = true;
			end
		end
	end
	local now, shown, seen = {}, 0, {};
	local d = Log();
	d.plates = d.plates or {};
	local k = tostring(run.diff or "") .. "@" .. tostring(floor((RunNow() or 0) / 60));
	for f in pairs(plateSet) do
		if f:IsShown() then
			local _, _, nameR = f:GetRegions();
			local bar = f:GetChildren();
			local name = nameR and nameR.GetText and nameR:GetText();
			local hp = bar and tonumber(bar:GetValue());
			local mx = bar and select(2, bar:GetMinMaxValues());
			mx = tonumber(mx);
			if name and hp and mx and mx > 0 then
				shown = shown + 1;
				local e = now[name];
				local pct = floor(100 * hp / mx + 0.5);
				local px, py = PlatePlace(f);
				if px then
					seen[getn(seen) + 1] = { f = f, name = name, pct = pct, x = px, y = py,
						alpha = f.GetAlpha and tonumber(f:GetAlpha()) or nil };
				end
				if not e then
					now[name] = { count = 1, pct = pct, same = true };
				else
					e.count = e.count + 1;
					e.same = e.same and e.pct == pct;
				end
				local c = d.plates[name];
				if not c then
					c = {};
					d.plates[name] = c;
				end
				if mx > (c[k] or 0) then
					c[k] = mx;
				end
			end
		end
	end
	plateNow = now;
	if shown > (run.probe.plates or 0) then
		run.probe.plates = shown;
	end
	MatchPlates(seen);
end
CO.ReadPlates = ReadPlates;

PlateHp = function(name)
	local e = name and plateNow[name];
	return e and (e.count == 1 or e.same) and e.pct or nil;
end

-- The unit you target: its debuffs read twice a second while you keep it targeted ("tdebuff", by
-- its guid; an interval also ends when you stop targeting it, so its end can be the target's change),
-- and the probe's look at it and at what you point at.
local function ReadTarget()
	local cur = {};
	if type(UnitExists) == "function" and UnitExists("target") and type(UnitDebuff) == "function" and type(UnitGUID) == "function" then
		local guid = UnitGUID("target");
		local name = UnitName and UnitName("target");
		for i = 1, 40 do
			local dn, _, _, count = UnitDebuff("target", i);
			if not dn then
				break;
			end
			cur[tostring(guid) .. ":" .. dn] = { key = dn, tgt = GIdx(guid, name), st = count };
		end
		ProbeUnit("target");
	end
	if type(UnitExists) == "function" and UnitExists("mouseover") then
		ProbeUnit("mouseover");
	end
	AuraSet("tdebuff", cur);
end
CO.ReadTarget = ReadTarget;

-- ─── the hands of cards, what the build gained, the kit, the vitals (1.31) ───────────────────
-- After the ASR Logs addon's way of recording a run (written anew here: it has no licence).

-- hand, handSign: the hand up now, until something is done with it; chosen: a spell's key or a
-- jewel's name -> the card you picked, until the build shows it; had: kind -> id -> what it was
hand, handSign, chosen, had = nil, nil, {}, {};

-- A hand dealt (AZSCARDS, which the game reads into AZS_CARDS first): its cards, and what you do
-- with it comes from your own command (OnCommand).
local function OnCards()
	local f = type(AZS_CARDS) == "table" and AZS_CARDS or {};
	local list = type(f.cards) == "table" and f.cards or {};
	if getn(list) == 0 then
		return;
	end
	local parts, cards = { tostring(f.kind) }, {};
	for i, c in ipairs(list) do
		cards[i] = Copy(c, 2);
		parts[i + 1] = tostring(c.key or c.name) .. ":" .. tostring(c.rarity) .. ":" .. tostring(c.rank);
	end
	local sign = table.concat(parts, "/");
	-- the same hand once more (put away with Escape and opened again, or sent twice)
	if hand and handSign == sign and (hand.act == nil or hand.act == "close") then
		hand.act = nil;
		return;
	end
	run.hands = run.hands or {};
	if getn(run.hands) >= CO.MAX_HANDS then
		hand = nil;
		return;
	end
	hand, handSign = { t = PlayNow(), kind = f.kind or "spell", src = f.src, lvl = tonumber(f.lvl), cards = cards }, sign;
	table.insert(run.hands, hand);
end
CO.OnCards = OnCards;

-- What your command did with the hand up: "pick 2", "banish 1", "reroll", "skip", "close".
HandAct = function(msg)
	local act, n = string.match(tostring(msg or ""), "^(%a+)%s*(%d*)$");
	if not (hand and act) then
		return;
	end
	if act == "pick" or act == "banish" then
		local i = tonumber(n);
		local c = i and hand.cards[i];
		if c then
			hand.act, hand.pick = act, i;
			if act == "pick" then
				chosen[tostring(c.key or c.name or "")] = { r = tonumber(c.rarity), lines = c.lines, detail = c.detail, mode = c.mode, hand = getn(run.hands or {}) };
			end
		end
	elseif act == "reroll" or act == "skip" or act == "close" then
		hand.act = act;
	end
end

-- The jewelry and armor worn, as last seen (the end screen clears the game's lines).
local function KeepKit()
	run.kit = run.kit or {};
	if type(AZS_GEAR) == "table" and getn(AZS_GEAR) > 0 then
		run.kit.gear = Copy(AZS_GEAR, 3);
	end
	if type(AZS_ARMOR) == "table" and getn(AZS_ARMOR) > 0 then
		run.kit.armor = Copy(AZS_ARMOR, 3);
	end
end

-- Each kind's entries by id, with a level that rises as it goes up, its rank and the card's id.
local BUILD = {
	spell = function()
		local out = {};
		for _, e in ipairs(type(AZS_SPELLS) == "table" and AZS_SPELLS or {}) do
			local rank = tonumber(e.rank) or 0;
			if e.key and e.key ~= "" and rank > 0 then
				out[tostring(e.key)] = { lv = rank, rank = rank, card = tostring(e.key) };
			end
		end
		return out;
	end,
	gear = function()
		local out = {};
		for _, g in ipairs(type(AZS_GEAR) == "table" and AZS_GEAR or {}) do
			if g.name and g.name ~= "" then
				local amt, rar = tonumber(g.amount) or 0, tonumber(g.rarity) or 0;
				out[tostring(g.slot or "") .. "|" .. tostring(g.name)] = { lv = amt * 10 + rar, rank = amt, rarity = rar, text = g.text, card = tostring(g.name) };
			end
		end
		return out;
	end,
	armor = function()
		local out = {};
		for _, a in ipairs(type(AZS_ARMOR) == "table" and AZS_ARMOR or {}) do
			if a.name and a.name ~= "" then
				local stars, ilvl, rar = tonumber(a.stars) or 0, tonumber(a.ilvl) or 0, tonumber(a.rarity) or 0;
				out[tostring(a.slot or "") .. "|" .. tostring(a.name)] = { lv = rar * 100000 + stars * 1000 + ilvl, rank = stars, ilvl = ilvl, rarity = rar, card = tostring(a.name) };
			end
		end
		return out;
	end,
};

-- A spell, jewel or armor piece new in your build, or gone up, with the card it came from.
local function Gains(kind)
	local now = BUILD[kind]();
	if not next(now) then
		return; -- an empty line is the end screen clearing it, not the build lost
	end
	if kind ~= "spell" then
		KeepKit();
	end
	local before = had[kind];
	had[kind] = now;
	run.gains = run.gains or {};
	-- the first line after a /reload in a run: where the build stands, not gains
	if not before and quiet[kind] then
		quiet[kind] = nil;
		return;
	end
	for id, e in pairs(now) do
		local o = before and before[id];
		if (not o or e.lv > o.lv) and getn(run.gains) < CO.MAX_GAINS then
			local g = { t = PlayNow(), kind = kind, id = id, act = o and "up" or "new", rank = e.rank, from = o and o.rank or nil,
				rarity = e.rarity, ilvl = e.ilvl };
			if o and o.text and e.text and o.text ~= e.text then
				g.fromText, g.text = o.text, e.text;
			end
			local c = chosen[e.card];
			if c then
				chosen[e.card], g.card = nil, c;
			end
			table.insert(run.gains, g);
		end
	end
end
CO.Gains = Gains;

-- Experience gained this run (1.36): run.xp, from the game's experience toward the next level (LW.XPTracker),
-- on the run clock; kept through a /reload (the record's own number is where it goes on from).
local xpT = LW.XPTracker and LW.XPTracker();
local function XPFeed()
	local r = AZS_RUN;
	if not (xpT and r and run) then
		return;
	end
	if xpT.key ~= run then
		xpT:Reset(run);
		xpT.total = tonumber(run.xp) or 0;
	end
	run.xp = floor(xpT:Feed(r.xp, r.xpn, r.lvl, RunNow(), run) + 0.5);
end
CO.XPFeed = XPFeed;
-- Experience a minute: over the whole run, or the last `over` seconds.
function CO.XPRate(over)
	return xpT and xpT:Rate(RunNow(), over);
end

-- Health, shield, damage taken, level, kills and gold, every 5 s of the run.
local peakAt, peakRun, peak = nil, nil, 0; -- the 5 s step whose most enemies alive is kept, and that most
local function Whole(v)
	return floor((tonumber(v) or 0) + 0.5);
end
local function Vitals()
	local r = AZS_RUN or {};
	run.tlv = run.tlv or {};
	local b = Bucket(PlayNow());
	for i = getn(run.tlv) + 1, b - 1 do
		run.tlv[i] = run.tlv[i - 1] or "";
	end
	-- the horde: enemies alive now (the game's own count, AZS_RUN.en), the most it holds, elites alive,
	-- and the most alive at any line in this step
	if peakAt ~= b or peakRun ~= run then
		peakAt, peakRun, peak = b, run, 0;
	end
	peak = max(peak, Whole(r.en));
	run.tlv[b] = string.format("%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d", Whole(r.hp), Whole(r.hpm), Whole(r.sh), Whole(r.taken), Whole(r.lvl),
		Whole(r.kills), Whole(r.gold), Whole(r.bsh), Whole(r.en), Whole(r.enm), Whole(r.el), peak, tonumber(run.xp) or 0);
	if (tonumber(r.endless) or 0) > 0 then
		run.mode = "endless";
	elseif (tonumber(r.hunt) or 0) > 0 then
		run.mode = "hunt";
	end
end
CO.Vitals = Vitals;

-- A rift's bosses aren't in the schedule: only their banners tell of them ("boss" as one comes,
-- "bossdead" as it falls). Its fight is kept once it falls, its damage worked out from the timeline.
local function OnBanner(b)
	if type(b) ~= "table" or not b.name or b.name == "" then
		return;
	end
	for _, s in ipairs(AZS_SCHEDULE or {}) do
		if tostring(s.name) == b.name then
			return;
		end
	end
	if b.kind == "boss" and not riftUp[b.name] then
		riftUp[b.name] = { at = RunNow(), pat = PlayNow() };
	elseif b.kind == "bossdead" and riftUp[b.name] then
		local u = riftUp[b.name];
		riftUp[b.name] = nil;
		local dmg = 0;
		for i = Bucket(u.pat), Bucket(PlayNow()) do
			dmg = dmg + (run.tl[i] or 0) * CO.STEP;
		end
		table.insert(run.bosses, { name = b.name, at = u.at, pat = u.pat, secs = max(0, RunNow() - u.at), dmg = floor(dmg + 0.5),
			skills = {}, rift = true, killed = true });
	end
end
CO.OnBanner = OnBanner;

-- ─── the journal ──────────────────────────────────────────────────────────────────────────────

Journal = function(prefix, msg)
	if not (run and Cfg().dpsJournal) then
		return;
	end
	msg = tostring(msg or "");
	if lastLine[prefix] == msg then
		return;
	end
	local t = PlayNow();
	local every = CO.EVERY[prefix];
	if every and lastAt[prefix] and t - lastAt[prefix] < every and t >= lastAt[prefix] then
		return;
	end
	if getn(run.lines) >= CO.MAX_LINES then
		run.linesCut = 1;
		return;
	end
	lastLine[prefix], lastAt[prefix] = msg, t;
	table.insert(run.lines, string.format("%.1f|%s|%s", t, prefix, msg));
end
CO.Journal = Journal;

local GearLine, ArmorLine = OnBuild("gear"), OnBuild("armor");
local HANDLE = {
	AZSSPELLS = function(m) OnSpells(m); Gains("spell"); end, AZSSTATS = OnStats, AZSCARDS = OnCards, AZSCRITS = OnCrits, AZSDEATH = OnDeath, AZSUNITS = OnUnits,
	AZSBUFFS = OnBuffs, AZSPLAYERBUFFS = OnPlayerBuffs, AZSDEBUFFS = OnDebuffs,
	AZSGEAR = function(m) GearLine(m); Gains("gear"); end, AZSARMOR = function(m) ArmorLine(m); Gains("armor"); end, AZSPOWERS = OnBuild("powers"), AZSSET = OnBuild("set"),
	AZSTRINKET = OnBuild("trinket"),
	AZSMETER = OnDamage, AZSHEAL = OnHeal, AZSBOSSDMG = OnBossDamage,
	AZSGROUP = function(m) OnGroup(m, false); end, AZSGROUPHEAL = function(m) OnGroup(m, true); end,
	AZSBOSSES = OnBosses, AZSEND = OnEnd,
	-- damage taken by source, shields, the amplifier meter (the game's own lines; kept as they stand)
	AZSTAKEN = function(m) run.takenSrc = List(m, { "source", "dmg" }); end,
	AZSSHIELDS = function(m) run.shields = List(m, { "name", "shield" }); end,
	AZSMETERAMP = function(m) run.amp = List(m, { "name", "dmg", "dps", "share", "proc", "spell" }); end,
	AZSRUN = function() run.last = Copy(AZS_RUN, 1); run.secs = max(run.secs or 0, RunNow()); run.level = tonumber(AZS_RUN and AZS_RUN.lvl) or run.level; OnLevel(); XPFeed(); Vitals(); end,
};

-- One line from the game: recorded, then worked into the record.
local function OnLine(prefix, msg)
	if not Check() then
		return;
	end
	Journal(prefix, msg);
	local fn = HANDLE[prefix];
	if fn then
		local ok = pcall(fn, msg);
		if not ok then
			run.errors = (run.errors or 0) + 1;
		end
	end
end
CO.OnLine = OnLine;

-- The projectiles the game shows (AZSEFFECT, up to 40 a second: too many to keep each): counted by
-- effect and source, those with no parent (a cast's own, not an echo or a copy) apart, so a
-- projectile skill's casts can be counted where its cooldown is too short to.
local effOf, effN = nil, 0; -- how many kinds are kept, counted once for each run's list
local function OnEffect(msg)
	local e = Fields(msg);
	if not e.id then
		return;
	end
	run.effects = run.effects or {};
	local k = tostring(e.effect or "?") .. "|" .. tostring(e.source or "");
	local c = run.effects[k];
	if not c then
		if effOf ~= run.effects then
			effOf, effN = run.effects, 0;
			for _ in pairs(effOf) do
				effN = effN + 1;
			end
		end
		if effN >= 200 then
			return;
		end
		effN = effN + 1;
		c = { n = 0, root = 0 };
		run.effects[k] = c;
	end
	c.n = c.n + 1;
	if e.parent == nil or e.parent == "" or e.parent == 0 then
		c.root = c.root + 1;
	end
end
CO.OnEffect = OnEffect;

local hooked = false;
function CO.Hook()
	if hooked or type(AZS) ~= "table" or type(AZS.On) ~= "function" then
		return hooked;
	end
	hooked = true;
	local seen = {};
	local function On(p)
		if not seen[p] then
			seen[p] = true;
			AZS.On(p, function(msg) OnLine(p, msg); end);
		end
	end
	for p in pairs(CO.EVERY) do
		On(p);
	end
	for _, p in ipairs(CO.EVENTS) do
		On(p);
	end
	AZS.On("AZSEFFECT", function(msg)
		if Check() then
			pcall(OnEffect, msg);
		end
	end);
	-- the banners (a rift's bosses are known only by them)
	if type(AZS_RegisterBannerHandler) == "function" then
		AZS_RegisterBannerHandler(function(b)
			if Check() then
				pcall(OnBanner, b);
			end
		end);
	end
	-- your own commands (a card picked): read as they go out, never changed
	if type(hooksecurefunc) == "function" and type(SendAddonMessage) == "function" then
		hooksecurefunc("SendAddonMessage", function(prefix, msg)
			if prefix == "AZSCMD" and Check() then
				pcall(OnCommand, msg);
			end
		end);
	end
	return true;
end

-- ─── the clock: hits read, the run checked ────────────────────────────────────────────────────

-- The client's own word that you or your pet finished a cast (UNIT_SPELLCAST_SUCCEEDED, a channel's
-- start), apart from the combat log: run.ucasts["player|Shadow Bolt"] = { n, first, last }.
local function OnUnitCast(channel, unit, spell)
	if unit ~= "player" and unit ~= "pet" then
		return;
	end
	run.ucasts = run.ucasts or {};
	local k = unit .. "|" .. tostring(spell or "?") .. (channel and "|channel" or "");
	local c = run.ucasts[k];
	local t = PlayNow();
	if not c then
		c = { n = 0, first = t };
		run.ucasts[k] = c;
	end
	c.n, c.last = c.n + 1, t;
end
CO.OnUnitCast = OnUnitCast;

-- ─── goblin portals (1.41) ────────────────────────────────────────────────────────────────────
-- Each goblin portal of the run, in run.portals: { t, pt, got, of } for one you went through (the
-- treasury's countdown or the treasury itself came, AZS_VAULT st "enter" or "open"; t is the run
-- clock as it opened, which stands still inside, pt the play clock), or { t, missed = true } for one
-- that came and closed untaken: its mark (Portals.lua's, never a teleport portal's) stood its full
-- time (CO.PORTAL_MISSED_LO to _HI seconds of run clock, the portal's 25) and went with no treasury
-- after it. An entry is open while its treasury stands, so a /reload inside carries it on.
CO.PORTAL_MISSED_LO, CO.PORTAL_MISSED_HI, CO.PORTAL_GRACE = 22, 35, 3;
local function PortalTick()
	run.portals = run.portals or {};
	local list = run.portals;
	local v = AZS_VAULT;
	local st = type(v) == "table" and v.st;
	local inside = st == "enter" or st == "open";
	local now = GetTime();
	if inside then
		if not portalCur then
			local last = list[getn(list)];
			if last and last.open then
				portalCur = last; -- the same treasury after a /reload
			else
				portalCur = { t = RunNow(), pt = PlayNow(), open = true };
				table.insert(list, portalCur);
			end
			markSeen, markGone = nil, nil; -- the mark it came from was taken
		end
		if st == "open" then
			portalCur.got = tonumber(v.got) or portalCur.got;
			portalCur.of = tonumber(v.of) or portalCur.of;
		end
		return;
	end
	if portalCur then
		portalCur.open = nil;
		portalCur = nil;
	else
		local last = list[getn(list)];
		if last and last.open then
			last.open = nil; -- left while LairWatch wasn't watching (a /reload)
		end
	end
	local mark = LW.portals and LW.portals.VaultMark and LW.portals.VaultMark();
	if mark and mark.timed and mark.run then
		if not markSeen or markSeen.mark ~= mark then
			markSeen, markGone = { mark = mark, run = mark.run }, nil;
		end
		markSeen.last = RunNow();
	elseif markSeen then
		markGone = markGone or now;
		if now - markGone >= CO.PORTAL_GRACE then
			local stood = (markSeen.last or markSeen.run) - markSeen.run;
			if stood >= CO.PORTAL_MISSED_LO and stood <= CO.PORTAL_MISSED_HI then
				table.insert(list, { t = markSeen.run, missed = true });
			end
			markSeen, markGone = nil, nil;
		end
	end
end
CO.PortalTick = PortalTick;
function CO.PortalReset()
	portalCur, markSeen, markGone = nil, nil, nil;
end

local F = CreateFrame("Frame");
CO.frame = F;
local acc, half = 0, false;
F:SetScript("OnUpdate", function(_, elapsed)
	acc = acc + (elapsed or 0);
	if acc < 0.25 then
		return;
	end
	local dt = acc;
	acc = 0;
	CO.Hook();
	if Check() then
		TickPlay(dt);
		run.play, run.playBonus = PlayNow(), bonus;
		ReadHits();
		run.secs = max(run.secs or 0, RunNow());
		pcall(PortalTick);
		if not loading and not (AZS_RUN and AZS_RUN.ph and AZS_RUN.ph ~= "playing") then
			pcall(ClockCasts, dt);
		end
		half = not half;
		if half then
			pcall(ReadPlates);
			pcall(ReadTarget);
			pcall(DotClose, PlayNow());
		end
	end
end);
F:RegisterEvent("PLAYER_LOGOUT");
F:RegisterEvent("PLAYER_ENTERING_WORLD");
F:RegisterEvent("PLAYER_LEAVING_WORLD");
F:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED");
F:RegisterEvent("PLAYER_TARGET_CHANGED");
F:RegisterEvent("UPDATE_MOUSEOVER_UNIT");
F:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED");
F:RegisterEvent("UNIT_SPELLCAST_CHANNEL_START");
F:SetScript("OnEvent", function(_, event, ...)
	if event == "COMBAT_LOG_EVENT_UNFILTERED" then
		if run and Check() then
			local ok = pcall(OnCombatLog, ...);
			if not ok then
				run.errors = (run.errors or 0) + 1;
			end
		end
	elseif event == "UNIT_SPELLCAST_SUCCEEDED" or event == "UNIT_SPELLCAST_CHANNEL_START" then
		if run and Check() then
			pcall(OnUnitCast, event == "UNIT_SPELLCAST_CHANNEL_START", ...);
		end
	elseif event == "PLAYER_TARGET_CHANGED" or event == "UPDATE_MOUSEOVER_UNIT" then
		if run and Check() then
			pcall(ProbeUnit, event == "PLAYER_TARGET_CHANGED" and "target" or "mouseover");
		end
	elseif event == "PLAYER_ENTERING_WORLD" then
		loading = false;
	elseif event == "PLAYER_LEAVING_WORLD" then
		-- a loading screen (a portal, the treasury, the rift's arena) or the first step of a
		-- /reload or logout: the record saved as it stands, but a boss fight and the buffs on stay
		-- open, so a fight through a portal isn't cut in two
		loading = true;
		if run then
			run.secs = max(run.secs or 0, RunNow());
			run.play, run.playBonus = PlayNow(), bonus;
			pcall(FlushHits);
		end
		-- the runs finished since the last look, made small and measured while the screen loads
		if unfitted then
			unfitted = false;
			LW.saved.Fit(run);
		end
	elseif event == "PLAYER_LOGOUT" then
		-- logging out or a /reload: the run kept as it stands (carried on after), then the whole file
		-- made one the game can load, last of all and whatever went before
		LW.saved.Final(run and function() Finish("logout"); end);
		run, runKey = nil, nil;
	end
end);
CO.Hook();

-- /lairs dps: what is being recorded.
function CO.Status(print)
	local d = Log();
	print(string.format("damage log: %s, %d runs kept (newest last).", Cfg().dpsCollect and "on" or "off", getn(d.runs)));
	LW.saved.Status(print);
	if run then
		print(string.format("this run: %d damage, %d healing, %d skills, %d targets, %d bosses, %d journal lines, %s.",
			floor(run.dmg or 0), floor(run.heal or 0), getn(run.skills), getn(run.targets), getn(run.bosses), getn(run.lines or {}),
			LW.Clock and LW.Clock(run.secs or 0) or tostring(run.secs)));
	end
	print("Load LairWatch.lua (your character's: WTF\\Account\\(account)\\(realm)\\(character)\\SavedVariables) into the damage log page after a /reload or logout.");
end

-- /lairs dps probe: what this client has let an addon see so far this run (the feasibility checks).
function CO.Probe(print)
	if not run then
		print("no run being recorded.");
		return;
	end
	local p = run.probe;
	local kinds = {};
	for _, k in ipairs(p.clogKinds or {}) do
		table.insert(kinds, k .. " " .. (p.clog[k] or 0));
	end
	print("combat log events seen: " .. (getn(kinds) > 0 and table.concat(kinds, ", ") or "none"));
	print(string.format("aura events in it: on you %d, on bosses %d, on others %d. Casts in it: %d. Pet or summon hits: %d.",
		p.auraOn.you or 0, p.auraOn.boss or 0, p.auraOn.other or 0, p.casts or 0, p.petHits or 0));
	local n, withHp, withDebuffs = 0, 0, 0;
	for _, u in pairs(p.units) do
		n = n + 1;
		if (u.hpm or 0) > 0 then
			withHp = withHp + 1;
		end
		if next(u.debuffs) then
			withDebuffs = withDebuffs + 1;
		end
	end
	print(string.format("units you targeted or pointed at: %d kinds, %d with health, %d with debuffs seen.", n, withHp, withDebuffs));
	print(string.format("nameplates: at most %d at once.", p.plates or 0));
	local pm, pc = p.plateMatch, p.plateCheck;
	if pm and pm.plates > 0 then
		print(string.format("plates matched to their enemy: %d of %d (%d clear), plate %s above the head.", pm.matched, pm.plates, pm.clear,
			tostring(pm.off or "?")));
	end
	if pc then
		print(string.format("your target's plate matched to your target: %d right, %d wrong.", pc.ok, pc.bad));
	end
	if run and run.ucasts then
		local o = {};
		for k, c in pairs(run.ucasts) do
			o[getn(o) + 1] = k .. " " .. c.n;
		end
		table.sort(o);
		print("the client's cast events: " .. table.concat(o, ", "));
	elseif run then
		print("the client's cast events: none yet.");
	end
	if run and run.casts then
		local o = {};
		for key, c in pairs(run.casts) do
			local hits;
			for _, x in ipairs(run.skills) do
				if CastKey(x.name or "nil") == key then
					hits = x.groups;
				end
			end
			o[getn(o) + 1] = string.format("%s %d by the line, %d by the clock, %s by hits", key, c.n or 0, c.est or 0, tostring(hits or "?"));
		end
		table.sort(o);
		print("casts: " .. table.concat(o, "; "));
	end
	local list = {};
	for k, e in pairs(p.by or {}) do
		if string.sub(k, 1, 5) == "cast|" then
			table.insert(list, { k = string.sub(k, 6), n = e.n });
		end
	end
	table.sort(list, function(a, b) return a.n > b.n; end);
	local top = {};
	for i = 1, min(8, getn(list)) do
		table.insert(top, list[i].k .. " " .. list[i].n);
	end
	print("casts in the combat log by source|spell|flags: " .. (getn(top) > 0 and table.concat(top, ", ") or "none"));
	local casts = 0;
	for _, c in pairs(run.casts) do
		casts = casts + c.n;
	end
	print(string.format("casts from cooldowns: %d. Blows taken: %d (%d absorbed). Hits kept: %d.", casts, run.taken.hits, floor(run.taken.absorbed), run.hitN or 0));
end

-- Forget every recorded run.
function CO.Clear()
	local d = Log();
	d.runs = {};
	Store().runs = nil; -- (an earlier version's, while they're still there)
	run, runKey = nil, nil;
end
