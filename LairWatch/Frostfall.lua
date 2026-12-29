-- LairWatch (1.28.13, 1.28.14): the Lich King's Frostfall on the Frozen Throne, marked where each
-- meteor lands so you see it from anywhere on the platform: a raid icon over the spot, a shaft of
-- light from the spot up into the sky, the time to its impact, and an arrow at the screen's edge
-- while the spot is off it. The game draws its own telegraph on the ground; this is for seeing it from afar.
--
-- What the game's data says (0.8.28, wotlk/zones/icc.toml, the Lich King's expansion_finale):
--   * at 71% and 36% of his health, Frostfall: one meteor on the platform's middle (5641.5, 2002.5),
--     6 s of warning and a 2.5 s fall;
--   * Heroic V (tier 5) instead, Double Frostfall: two meteors in turn on the platform's east and west
--     (5594.5, 2002.5) and (5688.5, 2002.5), west first at 71% and east first at 36%, each with 9 s
--     of warning and a 2.5 s fall; radius 8, from spell 69845 (cast and burst) and 69846 (missile).
-- Each step starts with its banner ("Double Frostfall! Hide behind a pillar...", in English or
-- German, the only two the data has); the spots are marked from then, in the data's order, the first
-- with its time from the data (its warning and fall from the banner).
--
-- The exact place and time of each meteor then come from the game itself: it tells the client of
-- each telegraph it draws on the ground in an AZSHAZ line ("id=;k=danger;f=circle;r=;x=;y=;z=;a=;
-- ms=;tot=", the exe's own format, survivors_markers.rs), with the milliseconds left (ms) and the
-- whole warning (tot). An 8 yd danger circle on the Frozen Throne during a Frostfall is a meteor:
-- its spot and time are taken from it (the 2.5 s fall added when its warning is the meteor's warning
-- alone). How far apart the two meteors fall isn't in the data, so the second meteor's time comes
-- from its own line. Every banner, line and meteor cast is kept with its time in
-- LairWatchDB.frostfall.log (/lairs frostfall). The times run only while the game plays.

LairWatch = LairWatch or {};
local LW = LairWatch;
local FF = {};
LW.frostfall = FF;

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt;
local getn = table.getn;

FF.CENTER = { 5641.5, 2002.5 };
FF.FLOOR = 1544.0;      -- the platform's height (the zone file's `floor`)
FF.REACH = 120;         -- yd from the platform's middle within which it draws
FF.WEST, FF.EAST = { 5594.5, 2002.5 }, { 5688.5, 2002.5 };
FF.SINGLE = { warn = 6.0, fall = 2.5 };
FF.DOUBLE = { warn = 9.0, fall = 2.5 };
FF.RADIUS = 8.0;
FF.SPELL_CAST, FF.SPELL_MISSILE = 69845, 69846;
FF.BEAM = 40;           -- yd the beam rises (drawn as far as it's on the screen)
FF.ICON_UP = 5;         -- yd over the spot the icon stands (low enough to be on the screen with the spot,
                        -- under the game's camera looking down)
FF.AFTER = 1.0;         -- seconds a spot stays marked after its impact
FF.MATCH = 6;           -- yd from a spot within which a telegraph is that spot's meteor
FF.HAZ_R = { 7, 9.5 };  -- a meteor's telegraph radius (the data's 8)
FF.LAST = 40;           -- seconds after its banner a step is over, whatever came
FF.BLAST_GAP = 1.0;     -- seconds between two of the game's blasts (one blast's hits come together)
FF.AFTER_GAME = 0.5;    -- a spot the game's line gave: gone this long after its time if no del came
FF.IDLE = 3.0;          -- an attack is over this long after its last meteor landed

-- the banners (the data's cue and cue_de), by their first words
local CUES = {
	{ "Double Frostfall!", "double" },
	{ "Doppelter Froststurz!", "double" },
	{ "Frostfall!", "single" },
	{ "Froststurz!", "single" },
};

local function Cfg()
	return LW.Settings and LW.Settings() or {};
end
local function Log()
	LairWatchDB = LairWatchDB or {};
	LairWatchDB.frostfall = LairWatchDB.frostfall or {};
	local d = LairWatchDB.frostfall;
	d.log = d.log or {};
	return d;
end

-- the play clock: GetTime that stands still while the game is paused or a card waits
local playT, lastT = 0, nil;
local function Playing()
	local ph = AZS_RUN and AZS_RUN.ph;
	return not ph or ph == "playing";
end
local function Clock()
	local now = GetTime();
	if lastT and Playing() then
		playT = playT + max(0, now - lastT);
	end
	lastT = now;
	return playT;
end
FF.Clock = Clock;

local step = nil;      -- { kind, at (play clock), meteors = { { x, y, impact, done, synced } } }
local endedAt = nil;   -- when the last step ended (the play clock)
FF.before = {};        -- the game's telegraph lines just before a banner (for the log)
local doubles = 0;     -- Double Frostfalls seen this run (the first is the 71% one)
local runId = nil;
FF.Current = function() return step; end
function FF.ResetCount()
	doubles, runId = 0, nil;
end
FF.BOSS_NAMES = { ["The Lich King"] = true, ["Der Lichkönig"] = true };

-- The bosses up now, by name (from the game's boss list, AZS_SCHEDULE), or nil when it gives none.
local function BossesUp()
	if type(AZS_SCHEDULE) ~= "table" or getn(AZS_SCHEDULE) == 0 then
		return nil;
	end
	local up = {};
	for _, b in ipairs(AZS_SCHEDULE) do
		if type(b) == "table" and b.state == "up" and b.name then
			up[tostring(b.name)] = true;
		end
	end
	return up;
end
-- Did a boss that was up at the step's banner die? Only its own "dead" counts (1.28.18: a boss
-- that's only not "up" for a moment mid-fight doesn't end the marks).
local function BossDied()
	if not (step and step.bosses) or type(AZS_SCHEDULE) ~= "table" then
		return false;
	end
	for _, b in ipairs(AZS_SCHEDULE) do
		if type(b) == "table" and b.name and step.bosses[tostring(b.name)] and b.state == "dead" then
			return true;
		end
	end
	return false;
end
FF.BossDied = BossDied;

-- Is a boss up? true or false from the game's boss list (AZS_SCHEDULE), nil when it gives none.
local function BossUp()
	if type(AZS_SCHEDULE) ~= "table" or getn(AZS_SCHEDULE) == 0 then
		return nil;
	end
	for _, b in ipairs(AZS_SCHEDULE) do
		if type(b) == "table" and b.state == "up" then
			return true;
		end
	end
	return false;
end
FF.BossUp = BossUp;

-- The step ends now, whatever is left of it (the boss died, the run ended, another run began).
function FF.End(why)
	if not step then
		return;
	end
	local e = step.log;
	if e then
		table.insert(e.events, { t = floor((Clock() - step.at) * 100 + 0.5) / 100, what = "ended", spell = why });
	end
	step = nil;
	endedAt = Clock();
end

local function RunId()
	return AZS_ZONE and AZS_ZONE.run or nil;
end

-- Which banner: "double", "single" or nil.
function FF.Kind(text)
	if type(text) ~= "string" then
		return nil;
	end
	text = string.gsub(string.gsub(text, "|c%x%x%x%x%x%x%x%x", ""), "|r", "");
	text = string.gsub(text, "^%s+", "");
	for _, c in ipairs(CUES) do
		if string.sub(text, 1, string.len(c[1])) == c[1] then
			return c[2];
		end
	end
	return nil;
end

FF.MAX_EVENTS = 250;    -- events kept for one Frostfall
local function Note(what, extra)
	local d = Log();
	local e = step and step.log;
	if e and getn(e.events) < FF.MAX_EVENTS then
		local t = Clock() - step.at;
		table.insert(e.events, { t = floor(t * 100 + 0.5) / 100, what = what, spell = extra });
	end
	return d;
end

-- The Lich King's health in percent now (AZS_UNITS: a boss or final row of that name, else the
-- only final boss up), or nil when the game gives none.
FF.STEP_SPLIT = 53.5; -- between the two Double Frostfalls (71% and 36%)
function FF.BossPct()
	local units = AZS_UNITS;
	if type(units) ~= "table" then
		return nil;
	end
	local best;
	for _, u in ipairs(units) do
		local hpm = type(u) == "table" and tonumber(u.hpm) or 0;
		if hpm > 0 and (u.kind == "final" or u.kind == "boss") then
			local pct = 100 * (tonumber(u.hp) or 0) / hpm;
			if FF.BOSS_NAMES[tostring(u.name)] then
				return pct;
			end
			if u.kind == "final" and (tonumber(u.hp) or 0) > 0 then
				best = pct;
			end
		end
	end
	return best;
end

-- A banner: a step starts (a repeat of the same banner while one stands doesn't start it over).
function FF.OnBanner(b)
	local text = type(b) == "table" and b.text or b;
	local kind = FF.Kind(text);
	if not kind then
		if step and type(text) == "string" then
			Note("other banner", string.sub(string.gsub(string.gsub(text, "|c%x%x%x%x%x%x%x%x", ""), "|r", ""), 1, 60));
		end
		return;
	end
	local now = Clock();
	if RunId() ~= runId then
		runId, doubles = RunId(), 0;
	end
	-- the same banner again while its attack goes on (or just after it) isn't a new attack: it
	-- would start it over, and count one Double Frostfall too many (the next one's spots turned round)
	if step then
		-- a banner while an attack goes on (the game shows it again with each meteor): not a new one.
		-- The first banner after the game's own line tells which kind it is.
		if step.fromLine and not step.banner then
			step.kind, step.banner = kind, true;
			if step.log then
				step.log.kind = kind;
			end
			Note("banner", string.sub(string.gsub(string.gsub(text, "|c%x%x%x%x%x%x%x%x", ""), "|r", ""), 1, 60));
		else
			Note("banner again", kind);
		end
		return;
	end
	local t = kind == "double" and FF.DOUBLE or FF.SINGLE;
	step = { kind = kind, at = now, meteors = {}, run = RunId(), bosses = BossesUp() };
	if kind == "double" then
		doubles = doubles + 1;
		-- which of the two: by the boss's health when the game gives it (71%: west first; 36%: east
		-- first), else by how many came this run (1.28.20: the count alone went wrong after a reload or
		-- a banner missed, and the other spot was marked)
		local pct = FF.BossPct();
		local second36 = doubles % 2 == 0;
		if pct then
			second36 = pct < FF.STEP_SPLIT;
		end
		local first, second = FF.WEST, FF.EAST;
		if second36 then
			first, second = FF.EAST, FF.WEST; -- the 36% step: east first
		end
		step.pct = pct;
		step.meteors[1] = { x = first[1], y = first[2], impact = now + t.warn + t.fall };
		step.meteors[2] = { x = second[1], y = second[2] }; -- its time comes from its own cast
	else
		step.meteors[1] = { x = FF.CENTER[1], y = FF.CENTER[2], impact = now + t.warn + t.fall };
	end
	local d = Log();
	step.log = { kind = kind, which = kind == "double" and doubles or nil, when = time and time() or nil, events = {} };
	local names = {};
	for _, m in ipairs(step.meteors) do
		table.insert(names, FF.SpotName(m));
	end
	Note("banner", string.sub(string.gsub(string.gsub(text, "|c%x%x%x%x%x%x%x%x", ""), "|r", ""), 1, 60));
	for _, b in ipairs(FF.before) do
		if now - b.t < 30 then
			table.insert(step.log.events, { t = floor((b.t - now) * 100 + 0.5) / 100, what = "game line before the banner", spell = b.msg });
		end
	end
	FF.before = {};
	step.log.run = RunId() and tostring(RunId()) or nil;
	step.log.order = table.concat(names, " then ") .. (step.pct and string.format(", boss at %d%%", floor(step.pct + 0.5)) or ", boss health unknown");
	table.insert(d.log, step.log);
	while getn(d.log) > 10 do
		table.remove(d.log, 1);
	end
end

-- The game's own casts of a meteor (the combat log): kept in the log with their time, to check the
-- timing by (the Lich King's own meteor on a hero has the same spells, so they don't set the time).
function FF.OnCombatLog(sub, spellId, srcName, dstName)
	if not step then
		return;
	end
	spellId = tonumber(spellId);
	if spellId == FF.SPELL_CAST or spellId == FF.SPELL_MISSILE then
		local me = type(UnitName) == "function" and UnitName("player") or nil;
		local who = (dstName and me and dstName == me) and "you" or (dstName and "another" or "?");
		Note(sub, string.format("%s %s > %s", tostring(spellId), tostring(srcName or "?"), who));
		if (sub == "SPELL_DAMAGE" or sub == "SPELL_MISSED") and spellId == FF.SPELL_CAST then
			FF.OnBlast(Clock());
		end
	end
end

local function Near(m, x, y)
	local dx, dy = m.x - x, m.y - y;
	return dx * dx + dy * dy <= FF.MATCH * FF.MATCH;
end

-- The meteor marked now: of those not landed, the one landing soonest (one with no time yet, the
-- banner's guess for a later spot, comes last). One mark at a time.
local function Current()
	if not step then
		return nil;
	end
	local best;
	for _, m in ipairs(step.meteors) do
		if not m.done and (not best or (m.impact or 1e9) < (best.impact or 1e9)) then
			best = m;
		end
	end
	return best;
end
FF.Marked = Current;

-- A meteor landed: the next one's telegraph starts now, so its time is a whole warning and fall from
-- now (the data's), unless the game has sent its own.
local function SpotName(m)
	if Near(m, FF.WEST[1], FF.WEST[2]) then return "west"; end
	if Near(m, FF.EAST[1], FF.EAST[2]) then return "east"; end
	if Near(m, FF.CENTER[1], FF.CENTER[2]) then return "centre"; end
	return string.format("%.0f,%.0f", m.x or 0, m.y or 0);
end
FF.SpotName = SpotName;
local function Landed(m, at)
	m.done, m.landed = true, at;
	if step.log then
		table.insert(step.log.events, { t = floor((Clock() - step.at) * 100 + 0.5) / 100, what = "landed", spell = SpotName(m) });
	end
	local t = step.kind == "single" and FF.SINGLE or FF.DOUBLE;
	local n = Current();
	if n and not n.fromGame then
		n.impact, n.est = at + t.warn + t.fall, true;
	end
end

function FF.OnBlast(now)
	if not step then
		return;
	end
	if step.lastBlast and now - step.lastBlast <= FF.BLAST_GAP then
		step.lastBlast = now; -- the same blast's other hits
		return;
	end
	step.lastBlast = now;
	step.blasts = (step.blasts or 0) + 1;
	Note("blast", tostring(step.blasts)); -- kept for the log only (1.28.21: the game's lines are exact)
end

-- An AZSHAZ line: "k=v;k=v;..." into a table.
function FF.Fields(msg)
	local t = {};
	for k, v in string.gmatch(tostring(msg or ""), "([%w_]+)=([^;]*)") do
		t[k] = v;
	end
	return t;
end


-- The game's telegraph on the ground (AZSHAZ): a meteor's spot and its time, exactly.
function FF.OnHaz(msg)
	local f = FF.Fields(msg);
	local now = Clock();
	if f.clear == "1" then
		if step then
			Note("hazard clear", f.id);
			for _, m in ipairs(step.meteors) do
				if not m.done and m.fromGame then
					Landed(m, now);
				end
			end
		end
		return;
	end
	if f.del then
		FF.OnDel(f.del);
		return;
	end
	if f.k ~= "danger" or f.f ~= "circle" then
		return;
	end
	local r, x, y = tonumber(f.r), tonumber(f.x), tonumber(f.y);
	local ms, tot = tonumber(f.ms), tonumber(f.tot);
	if not (r and x and y and ms) or r < FF.HAZ_R[1] or r > FF.HAZ_R[2] then
		return;
	end
	-- on the Frozen Throne only
	local dx, dy = x - FF.CENTER[1], y - FF.CENTER[2];
	if dx * dx + dy * dy > 70 * 70 then
		return;
	end
	-- 1.28.21, from your log: the game sends one line for each meteor as its telegraph starts (8 yd,
	-- its whole 11.5 s warning and fall in ms/tot), with the banner each time, and del=<id> as it
	-- lands; the second meteor's comes as the first lands. So the marks follow the lines: each spot
	-- from its line until its del, and the banner's guess only until the game's first line comes.
	if not step then
		step = { kind = "double", at = now, meteors = {}, run = RunId(), bosses = BossesUp(), fromLine = true, log = { kind = "telegraph", events = {} } };
		table.insert(Log().log, step.log);
		while getn(Log().log) > 10 do
			table.remove(Log().log, 1);
		end
	end
	Note("hazard", string.format("%s r=%s x=%s y=%s ms=%s tot=%s", tostring(f.id), tostring(f.r), tostring(f.x), tostring(f.y), tostring(f.ms), tostring(f.tot)));
	local t = step.kind == "single" and FF.SINGLE or FF.DOUBLE;
	-- its milliseconds run to its impact; only a line whose whole time is the warning alone gets the
	-- fall added
	local left = ms / 1000;
	if tot and math.abs(tot / 1000 - t.warn) < 0.4 then
		left = left + t.fall;
	end
	-- the banner's guesses go: the game says where
	for k = getn(step.meteors), 1, -1 do
		local x0 = step.meteors[k];
		if not x0.fromGame and not x0.done then
			table.remove(step.meteors, k);
		end
	end
	local m;
	for _, x0 in ipairs(step.meteors) do
		if x0.hazId == f.id and not x0.done then
			m = x0;
			break;
		end
	end
	if not m then
		step.count = (step.count or 0) + 1;
		m = { n = step.count };
		table.insert(step.meteors, m);
	end
	m.x, m.y, m.z = x, y, tonumber(f.z);
	m.impact, m.fromGame, m.hazId = now + left, true, f.id;
	step.idleAt = nil;
end

-- The game's line that a telegraph is gone (del=<id>): its meteor has landed.
function FF.OnDel(id)
	if not step or not id then
		return;
	end
	for _, m in ipairs(step.meteors) do
		if m.hazId == id and not m.done then
			Landed(m, Clock());
			return;
		end
	end
end

-- Each meteor's state now: done once its impact (and a moment) passed; a step over when all are.
local function Tick(now)
	if not step then
		return;
	end
	if now - step.at > FF.LAST and not (step.count and step.count > 0) then
		step = nil;
		return;
	end
	-- the boss died (or the run is over or another began): no meteor is coming any more
	if BossDied() then
		FF.End("boss died");
		return;
	end
	if step.run and RunId() ~= step.run then
		FF.End("new run");
		return;
	end
	-- the marked meteor lands at its time (with the blasts seen, it waits a little for its second);
	-- then the next is marked, its time from now
	local m = Current();
	while m and m.impact and now > m.impact + (m.fromGame and FF.AFTER_GAME or FF.AFTER) do
		Landed(m, m.impact);
		m = Current();
	end
	if m and step.markedNow ~= m then
		step.markedNow = m;
		Note("marked", FF.SpotName(m) .. (m.impact and string.format(", lands in %.1f s", m.impact - now) or ""));
	end
	if not m then
		-- all landed: the attack is over unless the game's next line comes within a moment (the
		-- second meteor's comes as the first lands)
		step.idleAt = step.idleAt or now;
		if now - step.idleAt >= FF.IDLE then
			local e = step.log;
			if e then
				table.insert(e.events, { t = floor((now - step.at) * 100 + 0.5) / 100, what = "ended", spell = "all landed" });
			end
			step = nil;
			endedAt = now;
		end
	end
end
FF.Tick = Tick;

-- ─── drawing ─────────────────────────────────────────────────────────────────────────────────

local function Hero()
	if type(AZS_UnitWorldPosition) == "function" then
		local x, y, z = AZS_UnitWorldPosition("player");
		if tonumber(x) and tonumber(y) then
			return tonumber(x), tonumber(y), tonumber(z);
		end
	end
	return nil;
end

local function Project(x, y, z)
	if type(AZS_ProjectWorldPoint) ~= "function" then
		return nil;
	end
	local sx, sy, _, _, on = AZS_ProjectWorldPoint(x, y, z);
	if sx and on ~= false then
		return sx, sy;
	end
	return nil;
end

-- What a meteor's label says: its number (of two) and the seconds to its impact.
function FF.Text(m, i, n, now)
	local head = n > 1 and tostring(i) or "Frostfall";
	if m.impact then
		return string.format("%s  %.1f", head, max(0, m.impact - now));
	end
	return head; -- up, its time not known yet
end

-- A shaft of light standing on (x, y, z), `half` yd to each side: a soft glow the whole width and
-- streaks of light down it, brightest at the foot and fading out toward the sky, the streaks
-- shimmering a little. In pieces up its height, each drawn where it's on the screen, each as wide as
-- the shaft is there (worked out from where a point a yard to its side lands on the screen; the
-- projection's own fourth value isn't units per yard in the game: 1.28.15 drew the shaft a pixel wide).
FF.STREAKS = { -0.78, -0.5, -0.22, 0.05, 0.3, 0.55, 0.82 };
FF.PIECES = 8;
local function Proj(x, y, z)
	if type(AZS_ProjectWorldPoint) ~= "function" then
		return nil;
	end
	local sx, sy, _, _, on = AZS_ProjectWorldPoint(x, y, z);
	if not (sx and on ~= false) then
		return nil;
	end
	-- units per yard here: the farther of a yard along x and a yard along y
	local per = 0;
	local ax, ay = AZS_ProjectWorldPoint(x + 1, y, z);
	if ax and ay then
		per = max(per, sqrt((ax - sx) * (ax - sx) + (ay - sy) * (ay - sy)));
	end
	ax, ay = AZS_ProjectWorldPoint(x, y + 1, z);
	if ax and ay then
		per = max(per, sqrt((ax - sx) * (ax - sx) + (ay - sy) * (ay - sy)));
	end
	return sx, sy, max(per, 2);
end
FF.Proj = Proj;
-- (its points and its colour, kept from one shaft to the next)
local pts, ptRows, glow = {}, {}, {};
function FF.Shaft(D, x, y, z, half, c, alpha, now)
	for k = 0, FF.PIECES do
		local f = k / FF.PIECES;
		-- higher pieces closer together near the foot, where it's brightest
		local h = FF.BEAM * f * f * 0.6 + FF.BEAM * f * 0.4;
		local sx, sy, scale = Proj(x, y, z + h);
		local p = false;
		if sx then
			p = ptRows[k];
			if not p then
				p = {};
				ptRows[k] = p;
			end
			p[1], p[2], p[3], p[4] = sx, sy, scale, f;
		end
		pts[k] = p;
	end
	glow[1], glow[2], glow[3] = c[1] * 0.6 + 0.4, c[2] * 0.6 + 0.4, c[3] * 0.6 + 0.4;
	for k = 0, FF.PIECES - 1 do
		local p0, p1 = pts[k], pts[k + 1];
		if p0 and p1 then
			local dx, dy = p1[1] - p0[1], p1[2] - p0[2];
			local len = sqrt(dx * dx + dy * dy);
			if len > 0.5 then
				local nx, ny = -dy / len, dx / len;     -- across the shaft on the screen
				local fm = (p0[4] + p1[4]) / 2;
				local fade = (1 - fm) * min(1, 0.7 + fm * 3); -- soft at the very foot, gone at the top
				local w0, w1 = half * p0[3], half * p1[3];  -- units to each side at each end
				local wm = (w0 + w1) / 2;
				-- the glow: the shaft's whole width, faint
				D.TexSegment(p0[1], p0[2], p1[1], p1[2], max(8, wm * 2), glow, alpha * 0.4 * fade);
				-- the streaks
				for i, o in ipairs(FF.STREAKS) do
					local shimmer = 0.65 + 0.35 * math.sin(now * (1.3 + i * 0.37) + i * 1.9);
					local bw = max(2, wm * (0.16 + 0.06 * ((i % 3))));
					D.TexSegment(p0[1] + nx * w0 * o, p0[2] + ny * w0 * o, p1[1] + nx * w1 * o, p1[2] + ny * w1 * o,
						bw, glow, alpha * 0.8 * fade * shimmer * (1 - math.abs(o) * 0.45));
				end
			end
		end
	end
end

function FF.Frame()
	local cfg = Cfg();
	if not (cfg.enabled and cfg.frostfall ~= false) then
		return;
	end
	local now = Clock();
	Tick(now);
	if not step then
		return;
	end
	local hx, hy, hz = Hero();
	if not hx then
		return;
	end
	local dx, dy = hx - FF.CENTER[1], hy - FF.CENTER[2];
	if dx * dx + dy * dy > FF.REACH * FF.REACH then
		return; -- not on the Frozen Throne
	end
	local D = LW.draw;
	if not D then
		return;
	end
	local z0 = FF.FLOOR;
	if hz and math.abs(hz - z0) > 30 then
		z0 = hz; -- the platform isn't where the data says: go by your own height
	end
	local c = LW.COLOR.frostfall or { 1, 0.2, 0.15 };
	local n = getn(step.meteors);
	-- the next to land is the brightest; the one after it fainter
	-- one mark at a time (1.28.18): the first meteor in order that hasn't landed; the next is
	-- marked once it has
	local soonest;
	for _, m in ipairs(step.meteors) do
		if not m.done then
			soonest = m;
			break;
		end
	end
	local icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. tostring(max(1, min(8, floor(tonumber(cfg.frostfallIconWhich) or 8))));
	local size = tonumber(cfg.frostfallIconSize) or 32;
	for i, m in ipairs(step.meteors) do
		-- only a meteor that's up: the next to land, or one the game has already sent a time for
		-- (1.28.17: Double Frostfall's second spot isn't marked until its meteor is coming)
		if m == soonest then
			local a = (m == soonest) and 1 or 0.45;
			local mz = m.z or z0;
			local text = FF.Text(m, m.n or i, step.kind == "single" and 1 or 2, now);
			local soon = m.impact and m.impact - now <= 3;
			-- the light shaft: from the spot up into the sky
			if cfg.frostfallBeam ~= false and D.TexSegment then
				FF.Shaft(D, m.x, m.y, mz, (tonumber(cfg.frostfallBeamWidth) or 6) / 2, c, a * (soon and 1 or 0.85), now);
			end
			-- the icon high over it, and its time under the icon
			local ix, iy = Project(m.x, m.y, mz + FF.ICON_UP);
			if ix then
				if cfg.frostfallIcon ~= false then
					D.Icon(ix, iy, icon, size, a);
				end
				if cfg.frostfallTimer ~= false then
					D.Label(ix, iy - 16, text, soon and 1 or c[1], soon and 0.25 or c[2], soon and 0.2 or c[3], a, tonumber(cfg.frostfallTextSize) or 16);
				end
			end
			-- off the screen: an arrow at its edge toward it
			if cfg.frostfallArrow ~= false and LW.EdgeArrow and not Project(m.x, m.y, mz) and not ix then
				LW.EdgeArrow(hx, hy, hz or mz, m.x, m.y, mz, cfg.frostfallTimer ~= false and text or (step.kind ~= "single" and tostring(m.n or i) or "Frostfall"), c, a);
			end
		end
	end
end

-- ─── the game's banner and the combat log ─────────────────────────────────────────────────────

if type(AZS_RegisterBannerHandler) == "function" then
	AZS_RegisterBannerHandler(function(b)
		pcall(FF.OnBanner, b);
	end);
end
if type(hooksecurefunc) == "function" and type(RaidNotice_AddMessage) == "function" then
	hooksecurefunc("RaidNotice_AddMessage", function(_, text)
		pcall(FF.OnBanner, text);
	end);
end

-- the game's telegraph lines (the API's own dispatch; it may come after this file, so once more on login)
local hooked = false;
function FF.Hook()
	if hooked or type(AZS) ~= "table" or type(AZS.On) ~= "function" then
		return hooked;
	end
	hooked = true;
	AZS.On("AZSHAZ", function(msg)
		-- every line kept for the log while a Frostfall goes on (and a few just before one)
		pcall(FF.OnHaz, msg);
		local raw = string.sub(tostring(msg or ""), 1, 140);
		-- each telegraph once (its first line), and every clear: a telegraph may be sent again and again
		local id = string.match(raw, "id=([^;]*)") or raw;
		if step then
			step.seen = step.seen or {};
			if not step.seen[id] or string.find(raw, "clear=1", 1, true) then
				step.seen[id] = true;
				Note("game line", raw);
			end
		else
			table.insert(FF.before, { t = Clock(), msg = raw });
			while getn(FF.before) > 6 do
				table.remove(FF.before, 1);
			end
		end
	end);
	AZS.On("AZSBOSSES", function()
		if step and BossDied() then
			FF.End("boss died");
		end
	end);
	AZS.On("AZSEND", function()
		FF.End("run over");
		-- a restarted fight starts its count over (1.28.20: a restart kept counting, and the next
		-- Double Frostfall took the other spot first)
		FF.ResetCount();
	end);
	return true;
end
FF.Hook();

local ev = CreateFrame("Frame");
ev:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED");
ev:RegisterEvent("PLAYER_LOGIN");
ev:SetScript("OnEvent", function(_, event, _, sub, _, srcName, _, _, dstName, _, spellId)
	if event == "PLAYER_LOGIN" then
		FF.Hook();
	elseif step then
		if sub == "UNIT_DIED" and FF.BOSS_NAMES[tostring(dstName)] then
			FF.End("boss died");
			return;
		end
		pcall(FF.OnCombatLog, sub, spellId, srcName, dstName);
	end
end);
-- the play clock kept going between frames (the drawing may stop while nothing's on the screen)
ev:SetScript("OnUpdate", function()
	Clock();
end);

-- /lairs frostfall: the last Frostfalls seen, with the times of their banner and the game's casts.
function FF.Status(print, arg)
	local d = Log();
	local n = getn(d.log);
	if n == 0 then
		print("frostfall: none seen yet. Each one is kept here with the game's banner, telegraph lines, blasts and casts, and where it was marked.");
		return;
	end
	local function Head(e, i)
		return string.format("#%d %s Frostfall%s%s", i, e.kind == "double" and "Double" or "single", e.which and (" (the " .. e.which .. ". this run)") or "",
			(e.order and (": " .. e.order) or "") .. (e.run and (", run " .. e.run) or ""));
	end
	if arg == "list" then
		for i = max(1, n - 4), n do
			local e = d.log[i];
			print(Head(e, i) .. string.format(", %d events", getn(e.events or {})));
		end
		return;
	end
	local i = tonumber(arg) or n;
	local e = d.log[i];
	if not e then
		print("frostfall: no #" .. tostring(arg) .. ". /lairs frostfall list shows the last ones.");
		return;
	end
	print(Head(e, i) .. ". Times are seconds from its banner:");
	for _, x in ipairs(e.events or {}) do
		print(string.format("  %.2f  %s  %s", x.t or 0, tostring(x.what), tostring(x.spell or "")));
	end
	if getn(e.events or {}) == 0 then
		print("  nothing came: no blast, cast or telegraph line in the game's log");
	end
	print("Saved with your settings too (LairWatchDB.frostfall in SavedVariables/LairWatch.lua, written at /reload or logout).");
end
