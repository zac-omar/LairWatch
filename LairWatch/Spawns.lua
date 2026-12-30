-- LairWatch (1.35.06): when the next cursed chest and the next elites come, for the timers box.
--
-- What the game does (read from the game's own code and data, AZ Reborn 0.8.30, 2026-12-30), all of it
-- on the run clock, which stands still in pauses, card picks and the goblin treasury:
--   * Cursed chests: the first at 150 s; each next one 120 s after the last one CAME (opened or not).
--     Due while one of the zone's bosses is up, it looks again every 10 s until none is. Not in Boss
--     Rush, Scripted Encounters or a hub.
--   * Elites: the first at 60 s; each next at the last one's time + 55 s less 2.5 s for every minute
--     run, never under 25 s (15 s in endless play). No spot for them: it looks again within a second.
--     Two together from Heroic up, one on Normal. In the Endless mode a growing pack comes at every
--     fifth minute besides.
-- What it tells an addon: no timer for either. But the chests' list (AZS_CHESTS) shows a cursed chest
-- as it comes, and the run's line (AZS_RUN) counts the elites alive (`ela`) and slain (`ek`), so both
-- countdowns are set right by what really came:
--   * a cursed chest seen coming sets the next one exactly;
--   * the elites' count going up as they're due: on time; later than that: counted on from there.
--     Going up too early, it's others (a cursed chest's ambush, a demon portal) and changes nothing.
-- Joined late, with nothing seen yet: the elites' time is worked out from the run clock and shown with
-- a "~" until they've come when they should; the chest's stays blank until one is seen.
-- What it knows is kept with the settings (LairWatchDB.spawns), so a /reload loses nothing.

LairWatch = LairWatch or {};
local LW = LairWatch;
local SW = {};
LW.spawns = SW;

local floor, max, abs = math.floor, math.max, math.abs;

SW.CHEST_FIRST, SW.CHEST_EVERY, SW.CHEST_RETRY = 150, 120, 10;
SW.ELITE_FIRST = 60;
SW.PACK_EVERY = 300;
SW.SLACK = 0.3;       -- the run line's clock is rounded to a tenth
SW.LATE = 12;         -- elites this late with nothing holding them back came unseen (the field was full)
SW.CHEST_LATE = 15;   -- a cursed chest this late isn't coming: its time isn't known any more
SW.NONE = 30;         -- this long after the first elites were due, none seen: a mode without them

-- Seconds from elites that came at `clock` to the next ones. `base`: the clock the minutes count from
-- (0; a dungeon's floors count their own).
function SW.EliteGap(clock, base, endless)
	return max(55 - 2.5 * max(0, clock - (base or 0)) / 60, endless and 15 or 25);
end

local Num = tonumber;

local function RunLine()
	return type(AZS_RUN) == "table" and AZS_RUN or nil;
end

local function Endless()
	local r = RunLine();
	return r and (Num(r.endless) or 0) > 0 or false;
end

-- The run's id: the server's own ("r" and hex digits), the same after a /reload.
local function RunId()
	local id = type(AZS_ZONE) == "table" and AZS_ZONE.run or nil;
	if id == nil then
		return nil;
	end
	id = tostring(id);
	return string.match(id, "r%x+$") or id;
end

-- One of the zone's bosses up (the schedule's rows: the ones that hold a cursed chest back).
local function BossUp()
	if type(AZS_SCHEDULE) == "table" then
		for _, b in ipairs(AZS_SCHEDULE) do
			if type(b) == "table" and b.state == "up" then
				return true;
			end
		end
	end
	return false;
end

-- A portal to the next arena standing: the game sends nothing new until you're through.
local function GateUp()
	return LW.portals and LW.portals.Teleports and table.getn(LW.portals.Teleports()) > 0 or false;
end

-- What's known of this run (saved):
--   run, zone, t (the last run line's clock), n (its elites, alive and slain), horde (enemies came);
--   e (the next elites' clock), es (sure of it), eg (the wait's length), eb (the clock its minutes
--   count from), ea (this arena's start), floors (its minutes do count from there), e2 (the next ones'
--   clock if they do), ec (a guess from elites seen), seenE, eoff (none here), opened (a cursed chest
--   just went);
--   c (the next cursed chest's clock), cs (false: a guess), cg (the wait's length), cw (held back by a
--   boss), cid (the last one's id), cup (one stands), seenC, coff (none here)
local M = {};
local line, run, stale;   -- the run line read last; the run followed; the old run's last line

function SW.State()
	return M;
end

local zoneKey, zMap, zX, zY;
local function ZoneKey()
	local z = AZS_ZONE;
	if not zoneKey or zMap ~= z.map or zX ~= z.acx or zY ~= z.acy then
		zMap, zX, zY = z.map, z.acx, z.acy;
		zoneKey = tostring(zMap) .. ":" .. tostring(zX) .. ":" .. tostring(zY);
	end
	return zoneKey;
end

local function Begin(id, t)
	M = { run = id, eb = 0, zone = ZoneKey() };
	if t < SW.ELITE_FIRST then
		M.e, M.eg, M.es = SW.ELITE_FIRST, SW.ELITE_FIRST, true;
	else
		-- joined late: where the elites' times fall if nothing held them up
		local e, g = SW.ELITE_FIRST, SW.ELITE_FIRST;
		while e <= t do
			g = SW.EliteGap(e, 0, Endless());
			e = e + g;
		end
		M.e, M.eg, M.es = e, g, false;
	end
	-- (no lairs: Boss Rush and Scripted Encounters, which have no cursed chests; a tower's floors do,
	-- and the first one seen starts the count there)
	if t < SW.CHEST_FIRST and Num(AZS_RUN.lairs) ~= 0 then
		M.c, M.cg = SW.CHEST_FIRST, SW.CHEST_FIRST;
	end
	local _, db = LW.Settings();
	if db then
		db.spawns = M;
	end
end

-- Elites came at clock `at`: the next ones.
local function Came(at, sure, now)
	local g = SW.EliteGap(at, M.eb, Endless());
	local e = at + g;
	-- (the other count of the minutes, after an arena's change, until one of the two is seen right)
	M.e2 = M.ea and not M.floors and at + SW.EliteGap(at, M.ea, Endless()) or nil;
	while e <= now - SW.SLACK do
		g = SW.EliteGap(e, M.eb, Endless());
		e = e + g;
		M.e2 = nil;
	end
	M.e, M.eg, M.es = e, g, sure;
end

-- A new run line: the elites it counts against the last one's.
local function EliteLine(r, t)
	local ela, ek = Num(r.ela), Num(r.ek);
	local n = ela and ek and ela + ek or nil;
	if (Num(r.kills) or 0) > 0 or (Num(r.en) or 0) > 0 then
		M.horde = true;
	end
	local from = M.t or t;
	local rise = n and M.n and n - M.n or 0;
	local mid = (from + t) / 2;
	if rise > 0 then
		M.seenE = true;
	end
	if rise > 0 and M.eoff then
		M.eoff = nil;
		Came(mid, false, t);
	elseif rise > 0 and t >= M.e - SW.SLACK then
		if from <= M.e + SW.SLACK then
			Came(M.e, true, t);                 -- on time
		else
			if M.e2 and abs(mid - M.e2) <= 1.5 then
				M.eb, M.floors = M.ea, true;    -- the minutes count from this floor's start
			end
			Came(max(M.e, mid), true, t);       -- late: held up, or no spot at first
		end
		M.ec = nil;
	elseif rise > 0 and not M.es and not M.ec and not M.opened then
		-- not sure of the time, and elites come: most likely these are the ones
		Came(mid, false, t);
		M.ec = true;
	elseif t > max(M.e, M.e2 or 0) + SW.LATE and not ((BossUp() or GateUp()) and t < M.e + 60) then
		-- (they came unseen, or this mode has none)
		if n and not M.seenE and t > SW.ELITE_FIRST + SW.NONE then
			M.eoff = true;
		end
		Came(M.e, false, t);
		M.ec = nil;
	end
	M.opened = nil;
	M.t, M.n = t, n;
end

-- The next cursed chest, by the run clock.
local lookedAt;   -- the run clock at the last look at the chests
local function Chest(now)
	local watched = lookedAt and now - lookedAt >= 0 and now - lookedAt < 1.5;
	lookedAt = now;
	local CH = LW.chests;
	local up;
	for _, e in ipairs(CH.List()) do
		if e.kind == "cursed" then
			up = true;
			if M.cid ~= e.id then
				M.cid, M.seenC, M.coff, M.cw = e.id, true, nil, nil;
				if watched then
					-- it came just now
					M.c, M.cs = now + SW.CHEST_EVERY, true;
				else
					-- already standing: it came in the last 40 seconds
					M.c, M.cs = now + SW.CHEST_EVERY - CH.CURSED_SECONDS / 2, false;
				end
				M.cg = SW.CHEST_EVERY;
			end
		end
	end
	-- one gone was perhaps opened, and may have set elites on you
	if M.cup and not up then
		M.opened = true;
	end
	M.cup = up;
	if not M.c or up then
		return;
	end
	if now >= M.c and BossUp() then
		M.c = M.c + SW.CHEST_RETRY * (floor((now - M.c) / SW.CHEST_RETRY) + 1);
		M.cg, M.cw = SW.CHEST_RETRY, true;
	elseif now > M.c + SW.CHEST_LATE and not GateUp() then
		M.c, M.cw = nil, nil;
		M.coff = not M.seenC or nil;
	end
end

-- Reads what's new: the run clock while there's a run to time, else nil.
function SW.Read()
	local r = RunLine();
	local t = r and Num(r.t);
	local id = RunId();
	if not (t and id) then
		return nil;
	end
	if id ~= run then
		-- a new run: its zone's line may come before its first run line, the old run's last still standing
		stale = run and t >= SW.ELITE_FIRST and r or nil;
		run, line, lookedAt = id, nil, nil;
		local _, db = LW.Settings();
		local kept = db and db.spawns;
		M = type(kept) == "table" and kept.run == id and Num(kept.t) and Num(kept.e) and kept or {};
	end
	if stale then
		if r == stale then
			return nil;
		end
		stale = nil;
	end
	if not M.run or t < (M.t or t) - 1.5 then
		Begin(id, t);
	end
	local z = ZoneKey();
	if M.zone ~= z then
		-- the next arena, or a dungeon's next floor
		M.zone, M.ea = z, t;
		if M.floors then
			M.eb = t;
		end
	end
	local now = LW.RunClock() or t;
	Chest(now);
	if r ~= line then
		line = r;
		EliteLine(r, t);
	end
	return now;
end

-- ─── the countdowns, for the timers box and the movable timers ───────────────────────────────

-- The countdowns to show, added to `out`: { label, text, colour key, share of its bar, soon (its last
-- seconds), dim (not sure, or no time) } each. `o`, whose they are: { elite, cursed (which of the two),
-- stands (a cursed chest that stands), dist, soon (seconds), Time (writes one), its own cells }.
local function Cell(o, out, i, label, text, c, frac, soon, dim)
	local e = o[i];
	e.label, e.text, e.c, e.frac, e.soon, e.dim = label, text, c, frac, soon or false, dim or false;
	table.insert(out, e);
end

-- One with `left` seconds to go of `gap`.
local function Count(o, out, i, label, c, left, gap, sure)
	local soon = left <= (o.soon or 10);
	Cell(o, out, i, label, left <= 0 and "now" or (sure and "" or "~") .. o.Time(left), soon and "timerSoon" or c,
		1 - left / max(1, gap), soon, not sure);
end

-- A run with a horde in it: enemies came, or it's just starting and has lairs.
local function Fights()
	return M.horde or ((M.t or 0) < 5 and (Num(AZS_RUN.lairs) or 0) > 0);
end

local function EliteCell(o, out, now)
	if not (M.e and Fights()) or M.eoff then
		return;
	end
	local at, gap, label, sure = M.e, M.eg, "Elites", M.es;
	if Endless() and (Num(AZS_RUN.won) or 0) == 0 then
		-- the Endless mode's pack, when it's the next to come
		local pack = SW.PACK_EVERY * (floor(now / SW.PACK_EVERY) + 1);
		if pack < at then
			at, sure, label = pack, true, "Elite pack";
		end
	end
	if at <= now and GateUp() then
		return Cell(o, out, 1, label, "–", "elite", nil, false, true);
	end
	Count(o, out, 1, label, "elite", at - now, gap, sure);
end

local function ChestCell(o, out, now)
	local CH = LW.chests;
	if o.stands then
		local e, d = CH.Nearest("cursed");
		if e then
			-- one stands: the time before it crumbles
			local left = e.left;
			if not left and now and M.cid == e.id and M.c and M.cs then
				left = max(0, M.c - SW.CHEST_EVERY + CH.CURSED_SECONDS - now); -- (seen coming before a /reload)
			end
			local soon = left and left <= CH.SOON;
			return Cell(o, out, 2, o.dist and d and string.format("Cursed · %d yd", floor(d + 0.5)) or "Cursed chest",
				left and o.Time(left) or "up", soon and "chestSoon" or "chestCursed", left and left / CH.CURSED_SECONDS, soon);
		end
	end
	if not (now and Fights()) or M.coff then
		return;
	end
	if not M.c then
		if M.seenC or (now >= SW.CHEST_FIRST and Num(AZS_RUN.lairs) ~= 0) then
			Cell(o, out, 2, "Cursed chest", "–", "chestCursed", nil, false, true);
		end
	elseif M.cw and BossUp() then
		Cell(o, out, 2, "Cursed chest", "after boss", "chestCursed", nil, false, true);
	elseif now >= M.c and GateUp() then
		Cell(o, out, 2, "Cursed chest", "–", "chestCursed", nil, false, true);
	else
		Count(o, out, 2, "Cursed chest", "chestCursed", M.c - now, M.cg or SW.CHEST_EVERY, M.cs ~= false);
	end
end

function SW.List(o, out)
	if not (o.elite or o.cursed) then
		return out;
	end
	local test = LW.state.test;
	if test then
		if o.elite then
			local left = 26 - (GetTime() - test.start) % 26;
			Count(o, out, 1, "Elites", "elite", left, 26, true);
		end
		if o.cursed then
			ChestCell(o, out, nil);
		end
		return out;
	end
	local now = SW.Read();
	local ph = type(AZS_GetPhase) == "function" and AZS_GetPhase();
	if ph == "victory" or ph == "dead" then
		now = nil; -- (nothing more to come; a chest still standing shows)
	end
	if o.elite and now then
		EliteCell(o, out, now);
	end
	if o.cursed then
		ChestCell(o, out, now);
	end
	return out;
end

-- The timers box's.
local box = { {}, {}, Time = LW.Clock };
function SW.Cells(cfg, out)
	if not (cfg and cfg.enabled) then
		return out;
	end
	box.elite, box.cursed, box.stands = cfg.boxNextElite, cfg.boxNextCursed, cfg.boxCursed;
	box.dist, box.soon = cfg.boxDist ~= false, cfg.boxSoon;
	return SW.List(box, out);
end

-- The movable timers' (Pointer.lua), by their own switches: the elites' cell and the chest's, nil when it
-- has no time to show. (Whole seconds under a minute, as the next guardian's there.)
local out = {};
local float = { {}, {}, dist = true, Time = function(left)
	return left > 59 and LW.Clock(left) or string.format("%d", math.ceil(max(0, left)));
end };
function SW.Float(cfg)
	float.elite, float.cursed, float.stands = cfg.nextTimerElite, cfg.nextTimerCursed, cfg.nextTimerStands;
	float.soon = cfg.nextTimerSoon;
	for i = #out, 1, -1 do
		out[i] = nil;
	end
	SW.List(float, out);
	local e, c;
	for i = 1, #out do
		if out[i].text ~= "–" then
			if out[i] == float[1] then
				e = out[i];
			else
				c = out[i];
			end
		end
	end
	return e, c;
end

-- /lairs spawns: what it knows of this run.
function SW.Status(print)
	local now = SW.Read();
	if not now then
		print("spawns: no run to time.");
		return;
	end
	local r = AZS_RUN;
	print(string.format("run clock %.1f: the next elites at %.1f%s (the game counts %s alive, %s slain).", now, M.e,
		M.eoff and ", though none come here" or M.es and "" or ", not sure yet", tostring(r.ela), tostring(r.ek)));
	print(string.format("the next cursed chest at %s%s%s.", M.c and string.format("%.1f", M.c) or "a time not known yet",
		M.cw and ", held back by a boss" or "", M.coff and " (none seen when it was due)" or ""));
end
