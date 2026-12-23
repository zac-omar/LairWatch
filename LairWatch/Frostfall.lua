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
local doubles = 0;     -- Double Frostfalls seen this run (the first is the 71% one)
local runId = nil;
FF.Current = function() return step; end
FF.BOSS_NAMES = { ["The Lich King"] = true, ["Der Lichkönig"] = true };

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

local function Note(what, extra)
	local d = Log();
	local e = step and step.log;
	if e then
		local t = Clock() - step.at;
		table.insert(e.events, { t = floor(t * 100 + 0.5) / 100, what = what, spell = extra });
	end
	return d;
end

-- A banner: a step starts (a repeat of the same banner while one stands doesn't start it over).
function FF.OnBanner(b)
	local text = type(b) == "table" and b.text or b;
	local kind = FF.Kind(text);
	if not kind then
		return;
	end
	local now = Clock();
	if RunId() ~= runId then
		runId, doubles = RunId(), 0;
	end
	if step and step.kind == kind and now - step.at < 3 then
		return;
	end
	local t = kind == "double" and FF.DOUBLE or FF.SINGLE;
	step = { kind = kind, at = now, meteors = {}, run = RunId(), boss = BossUp() == true };
	if kind == "double" then
		doubles = doubles + 1;
		local first, second = FF.WEST, FF.EAST;
		if doubles % 2 == 0 then
			first, second = FF.EAST, FF.WEST; -- the 36% step: east first
		end
		step.meteors[1] = { x = first[1], y = first[2], impact = now + t.warn + t.fall };
		step.meteors[2] = { x = second[1], y = second[2] }; -- its time comes from its own cast
	else
		step.meteors[1] = { x = FF.CENTER[1], y = FF.CENTER[2], impact = now + t.warn + t.fall };
	end
	local d = Log();
	step.log = { kind = kind, which = kind == "double" and doubles or nil, when = time and time() or nil, events = {} };
	table.insert(d.log, step.log);
	while getn(d.log) > 10 do
		table.remove(d.log, 1);
	end
end

-- The game's own casts of a meteor (the combat log): kept in the log with their time, to check the
-- timing by (the Lich King's own meteor on a hero has the same spells, so they don't set the time).
function FF.OnCombatLog(sub, spellId)
	if not step then
		return;
	end
	spellId = tonumber(spellId);
	if spellId == FF.SPELL_CAST or spellId == FF.SPELL_MISSILE then
		Note(sub, spellId);
		-- a meteor's burst after one has landed: the one still waiting for its time has landed too
		if (sub == "SPELL_DAMAGE" or sub == "SPELL_MISSED") and spellId == FF.SPELL_CAST then
			local now = Clock();
			local landed;
			for _, m in ipairs(step.meteors) do
				if m.done and m.landed and now - m.landed > 1 then
					landed = true;
				end
			end
			if landed then
				for _, m in ipairs(step.meteors) do
					if not m.done and not m.impact then
						m.done, m.landed = true, now;
						break;
					end
				end
			end
		end
	end
end

-- An AZSHAZ line: "k=v;k=v;..." into a table.
function FF.Fields(msg)
	local t = {};
	for k, v in string.gmatch(tostring(msg or ""), "([%w_]+)=([^;]*)") do
		t[k] = v;
	end
	return t;
end

local function Near(m, x, y)
	local dx, dy = m.x - x, m.y - y;
	return dx * dx + dy * dy <= FF.MATCH * FF.MATCH;
end

-- The game's telegraph on the ground (AZSHAZ): a meteor's spot and its time, exactly.
function FF.OnHaz(msg)
	local f = FF.Fields(msg);
	local now = Clock();
	if f.clear == "1" then
		if step then
			Note("hazard clear", f.id);
		end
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
	if not step then
		-- the banner didn't come (or came another way): the telegraph starts it
		step = { kind = "double", at = now, meteors = {}, log = { kind = "telegraph", events = {} } };
		table.insert(Log().log, step.log);
	end
	Note("hazard", string.format("%s r=%s x=%s y=%s ms=%s tot=%s", tostring(f.id), tostring(f.r), tostring(f.x), tostring(f.y), tostring(f.ms), tostring(f.tot)));
	local t = step.kind == "single" and FF.SINGLE or FF.DOUBLE;
	-- its milliseconds run to the end of its warning; a meteor's fall comes after that when its whole
	-- warning is the meteor's warning alone (and not its warning and fall)
	local left = ms / 1000;
	if tot and math.abs(tot / 1000 - t.warn) < 0.4 then
		left = left + t.fall;
	end
	local m;
	for _, x0 in ipairs(step.meteors) do
		if Near(x0, x, y) and not x0.done then
			m = x0;
			break;
		end
	end
	if not m then
		m = { x = x, y = y };
		table.insert(step.meteors, m);
	end
	m.x, m.y, m.z = x, y, tonumber(f.z);
	m.impact, m.fromGame, m.hazId = now + left, true, f.id;
end

-- Each meteor's state now: done once its impact (and a moment) passed; a step over when all are.
local function Tick(now)
	if not step then
		return;
	end
	if now - step.at > FF.LAST then
		step = nil;
		return;
	end
	-- the boss died (or the run is over or another began): no meteor is coming any more
	if step.boss and BossUp() == false then
		FF.End("boss gone");
		return;
	end
	if step.run and RunId() ~= step.run then
		FF.End("new run");
		return;
	end
	local open = false;
	local t = step.kind == "double" and FF.DOUBLE or FF.SINGLE;
	local lastLanded;
	for _, m in ipairs(step.meteors) do
		if not m.done and m.impact and now > m.impact + FF.AFTER then
			m.done, m.landed = true, m.impact;
		end
		if m.done and m.landed and (not lastLanded or m.landed > lastLanded) then
			lastLanded = m.landed;
		end
	end
	for _, m in ipairs(step.meteors) do
		-- a meteor whose time never came: gone once a whole warning and fall have passed since the one
		-- before it landed (it has landed by then), so its mark doesn't stay up after the attack
		if not m.done and not m.impact and lastLanded and now > lastLanded + t.warn + t.fall + FF.AFTER then
			m.done, m.landed = true, now;
		end
		if not m.done then
			open = true;
		end
	end
	if not open then
		step = nil;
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
	return head .. "  next";
end

-- A shaft of light standing on (x, y, z), `half` yd to each side: a soft glow the whole width and
-- streaks of light down it, brightest at the foot and fading out toward the sky, the streaks
-- shimmering a little. In pieces up its height, each drawn where it's on the screen, each as wide as
-- the shaft is there (the game's projection tells how many units a yard is at each height).
FF.STREAKS = { -0.78, -0.5, -0.22, 0.05, 0.3, 0.55, 0.82 };
FF.PIECES = 8;
local function Proj(x, y, z)
	if type(AZS_ProjectWorldPoint) ~= "function" then
		return nil;
	end
	local sx, sy, _, scale, on = AZS_ProjectWorldPoint(x, y, z);
	if sx and on ~= false then
		return sx, sy, tonumber(scale) or 1;
	end
	return nil;
end
function FF.Shaft(D, x, y, z, half, c, alpha, now)
	local pts = {};
	for k = 0, FF.PIECES do
		local f = k / FF.PIECES;
		-- higher pieces closer together near the foot, where it's brightest
		local h = FF.BEAM * f * f * 0.6 + FF.BEAM * f * 0.4;
		local sx, sy, scale = Proj(x, y, z + h);
		pts[k] = sx and { sx, sy, scale, f } or false;
	end
	local glow = { c[1] * 0.6 + 0.4, c[2] * 0.6 + 0.4, c[3] * 0.6 + 0.4 };
	for k = 0, FF.PIECES - 1 do
		local p0, p1 = pts[k], pts[k + 1];
		if p0 and p1 then
			local dx, dy = p1[1] - p0[1], p1[2] - p0[2];
			local len = sqrt(dx * dx + dy * dy);
			if len > 0.5 then
				local nx, ny = -dy / len, dx / len;     -- across the shaft on the screen
				local fm = (p0[4] + p1[4]) / 2;
				local fade = (1 - fm) * (1 - fm) * min(1, 0.55 + fm * 4); -- soft at the very foot, gone at the top
				local w0, w1 = half * p0[3], half * p1[3];  -- units to each side at each end
				local wm = (w0 + w1) / 2;
				-- the glow: the shaft's whole width, faint
				D.TexSegment(p0[1], p0[2], p1[1], p1[2], max(2, wm * 2), glow, alpha * 0.22 * fade);
				-- the streaks
				for i, o in ipairs(FF.STREAKS) do
					local shimmer = 0.65 + 0.35 * math.sin(now * (1.3 + i * 0.37) + i * 1.9);
					local bw = max(1, wm * (0.16 + 0.06 * ((i % 3))));
					D.TexSegment(p0[1] + nx * w0 * o, p0[2] + ny * w0 * o, p1[1] + nx * w1 * o, p1[2] + ny * w1 * o,
						bw, glow, alpha * 0.5 * fade * shimmer * (1 - math.abs(o) * 0.45));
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
	local soonest;
	for _, m in ipairs(step.meteors) do
		if not m.done and (not soonest or (m.impact or 1e9) < (soonest.impact or 1e9)) then
			soonest = m;
		end
	end
	local icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. tostring(max(1, min(8, floor(tonumber(cfg.frostfallIconWhich) or 8))));
	local size = tonumber(cfg.frostfallIconSize) or 32;
	for i, m in ipairs(step.meteors) do
		if not m.done then
			local a = (m == soonest) and 1 or 0.45;
			local mz = m.z or z0;
			local text = FF.Text(m, i, n, now);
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
				LW.EdgeArrow(hx, hy, hz or mz, m.x, m.y, mz, cfg.frostfallTimer ~= false and text or (n > 1 and tostring(i) or "Frostfall"), c, a);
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
		pcall(FF.OnHaz, msg);
	end);
	AZS.On("AZSBOSSES", function()
		if step and step.boss and BossUp() == false then
			FF.End("boss gone");
		end
	end);
	AZS.On("AZSEND", function()
		FF.End("run over");
	end);
	return true;
end
FF.Hook();

local ev = CreateFrame("Frame");
ev:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED");
ev:RegisterEvent("PLAYER_LOGIN");
ev:SetScript("OnEvent", function(_, event, _, sub, _, _, _, _, dstName, _, spellId)
	if event == "PLAYER_LOGIN" then
		FF.Hook();
	elseif step then
		if sub == "UNIT_DIED" and FF.BOSS_NAMES[tostring(dstName)] then
			FF.End("boss died");
			return;
		end
		pcall(FF.OnCombatLog, sub, spellId);
	end
end);
-- the play clock kept going between frames (the drawing may stop while nothing's on the screen)
ev:SetScript("OnUpdate", function()
	Clock();
end);

-- /lairs frostfall: the last Frostfalls seen, with the times of their banner and the game's casts.
function FF.Status(print)
	local d = Log();
	local n = getn(d.log);
	if n == 0 then
		print("frostfall: none seen yet. Each one's banner and the game's meteor casts are kept here with their times.");
		return;
	end
	for i = max(1, n - 2), n do
		local e = d.log[i];
		local parts = {};
		for _, x in ipairs(e.events or {}) do
			table.insert(parts, string.format("%s %s at %.2f s", tostring(x.what), tostring(x.spell or ""), x.t or 0));
		end
		print(string.format("%s Frostfall%s: %s", e.kind == "double" and "Double" or "single", e.which and (" #" .. e.which) or "",
			getn(parts) > 0 and table.concat(parts, "; ") or "no meteor cast came in the combat log"));
	end
end
