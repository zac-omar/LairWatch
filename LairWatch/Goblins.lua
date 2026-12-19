-- LairWatch: the goblin treasury's goblins: a skull raid mark over each treasure goblin (or a ring
-- under it, or both), the treasury's goblins caught and how many it had, and a tally of each
-- treasury in the run.
--
-- What the game tells an addon:
--   * AZSVAULT (AZS_VAULT, AzerothSurvivors' Vault.lua): st ("enter" while stepping in, "open" while
--     the treasury stands), left, secs, got (goblins caught), of (how many it had).
--   * AZS_WorldUnits(0): every creature the client knows near you, with its place (and its name and
--     entry where the client gives them). In the treasury the horde is held in the rift, so the
--     creatures there are its treasure goblins and their bodyguards.
-- The server's [vault] settings (0.8.15): 24 goblins (6 more for each other hero), 8 bodyguards,
-- then 2 packs of 12 more (2 more for each other hero), one every 6 seconds; 48 alone.
--
-- A raid mark (SetRaidTarget) needs a unit the game can target, which these creatures aren't, and
-- there are only 8 marks; so the skull is drawn by this addon over each goblin, as many as there are.

LairWatch = LairWatch or {};
local LW = LairWatch;
local GB = {};
LW.goblins = GB;

local max, min, sqrt = math.max, math.min, math.sqrt;

GB.SKULL = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8";
GB.CROSS = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_7";
GB.MAX_RINGS = 64;
GB.HEAD = 2.2; -- yards above a goblin's feet for its mark, when the game gives no height

-- Their names in the game's 12 languages (the server's i18n: treasure_goblin, goblin_bodyguard).
local GOBLIN = {};
for _, n in ipairs({ "Treasure Goblin", "Schatzgoblin", "Goblin del tesoro", "Gobelin au trésor", "トレジャー・ゴブリン",
	"보물 고블린", "Goblin skarbów", "Goblin do Tesouro", "Гоблин-кладоискатель", "Hazine Goblini", "宝藏地精" }) do
	GOBLIN[n] = true;
end
local GUARD = {};
for _, n in ipairs({ "Goblin Bodyguard", "Goblinleibwächter", "Guardaespaldas goblin", "Garde du corps gobelin",
	"Guardia del corpo goblin", "ゴブリンの用心棒", "고블린 경호원", "Goblin ochroniarz", "Guarda-costas Goblin",
	"Гоблин-телохранитель", "Goblin Koruma", "地精保镖" }) do
	GUARD[n] = true;
end
GB.GOBLIN, GB.GUARD = GOBLIN, GUARD;

-- ─── the treasuries this run ──────────────────────────────────────────────────────────────────

local runKey = nil;
local list = {};   -- each treasury this run: { got, of }
local cur = nil;   -- the one standing
GB.list = function() return list; end

function GB.NewRun()
	list, cur = {}, nil;
end

local function Read()
	local rk = AZS_ZONE and AZS_ZONE.run;
	if rk ~= runKey then
		runKey = rk;
		GB.NewRun();
	end
	local v = AZS_VAULT;
	if type(v) == "table" and v.st == "open" then
		if not cur then
			cur = { got = 0, of = 0 };
			table.insert(list, cur);
		end
		cur.got = tonumber(v.got) or cur.got;
		cur.of = tonumber(v.of) or cur.of;
	else
		cur = nil;
	end
end
GB.Read = Read;

-- How many goblins are left in the treasury standing (nil: none stands): its own count when the
-- game gives one, else the goblins seen.
function GB.Left(seen)
	Read();
	if not cur then
		return nil;
	end
	if cur.of > 0 then
		return max(0, cur.of - cur.got);
	end
	return seen;
end

-- ─── the goblins ──────────────────────────────────────────────────────────────────────────────

local kinds = {}; -- a creature entry -> "goblin" or "guard", learned from a name

-- The goblins (and bodyguards) of the treasury standing: { x, y, z, h, kind, name, entry } each;
-- nil when no treasury stands.
function GB.Units()
	Read();
	if not cur then
		return nil;
	end
	local units = type(AZS_WorldUnits) == "function" and AZS_WorldUnits(0);
	local out = {};
	if type(units) ~= "table" then
		return out;
	end
	local where = AZS_UnitWorldPosition;
	for i = 1, table.getn(units) do
		local u = units[i];
		if type(u) == "table" and not u.player and u.alive ~= false then
			local x, y, z = tonumber(u.x), tonumber(u.y), tonumber(u.z);
			if x and y and z then
				local entry, h = u.entry, u.h;
				if (not entry or not h) and u.guid and type(where) == "function" then
					local _, _, _, uh, _, _, _, ue = where(u.guid);
					entry, h = entry or ue, h or uh;
				end
				local name = u.name;
				local kind;
				if name and GUARD[name] then
					kind = "guard";
				elseif name and GOBLIN[name] then
					kind = "goblin";
				elseif entry and kinds[entry] then
					kind = kinds[entry];
				end
				if kind and entry and name then
					kinds[entry] = kind;
				end
				-- in the treasury every creature not a bodyguard is a goblin (another kind of goblin
				-- the game may send in its packs too)
				table.insert(out, { x = x, y = y, z = z, h = tonumber(h), kind = kind or "goblin", name = name, entry = entry });
			end
		end
	end
	return out;
end

-- The nearest goblin to you and how many are left (for the movable timer and its arrow).
function GB.Nearest()
	local us = GB.Units();
	if not us then
		return nil;
	end
	local h = LW.state and LW.state.hero;
	local best, bd, n = nil, nil, 0;
	for _, u in ipairs(us) do
		if u.kind == "goblin" then
			n = n + 1;
			local d = (h and h.x) and ((u.x - h.x) ^ 2 + (u.y - h.y) ^ 2) or 0;
			if not bd or d < bd then
				best, bd = u, d;
			end
		end
	end
	if not best then
		return nil;
	end
	return best, GB.Left(n) or n;
end

-- Whether the marks show now: on, in the treasury, and (if set) only once few enough are left.
local function Showing(cfg, n)
	if not (cfg and cfg.enabled and cfg.goblinMark) then
		return false;
	end
	local left = GB.Left(n);
	if left == nil then
		return false;
	end
	local at = cfg.goblinMarkLeft or 0;
	return at <= 0 or left <= at;
end
GB.Showing = Showing;

-- ─── drawing: a skull over each, a ring under each, or both ───────────────────────────────────

local RH = {};
function GB.Frame()
	local cfg = LW.Settings();
	if not (cfg and cfg.enabled and cfg.goblinMark and LW.Active and LW.Active()) then
		return;
	end
	local us = GB.Units();
	if not us then
		return;
	end
	local n = 0;
	for _, u in ipairs(us) do
		if u.kind == "goblin" then
			n = n + 1;
		end
	end
	if not Showing(cfg, n) then
		return;
	end
	local D = LW.draw;
	local how = cfg.goblinMarkHow or "skull";
	local size = cfg.goblinMarkSize or 24;
	local alpha = cfg.goblinMarkAlpha or 1;
	local c = LW.COLOR.goblin or LW.COLOR.portal;
	local rings = 0;
	for _, u in ipairs(us) do
		local guard = u.kind == "guard";
		if not guard or cfg.goblinGuards then
			if how ~= "ring" then
				local sx, sy = D.Screen(u.x, u.y, u.z + (u.h and u.h > 0 and u.h or GB.HEAD) + 0.3);
				if sx then
					D.Icon(sx, sy, guard and GB.CROSS or GB.SKULL, size, alpha);
				end
			end
			if how ~= "skull" and rings < GB.MAX_RINGS and LW.portals and LW.portals.Ring then
				rings = rings + 1;
				RH[rings] = RH[rings] or {};
				LW.portals.Ring("lairwatch-gob" .. rings, RH[rings], u.x, u.y, u.z, cfg.goblinRingYd or 1.5,
					guard and (LW.COLOR.goblinGuard or c) or c, 0, nil, false, nil, cfg);
			end
		end
	end
end

-- ─── the timers box: each treasury's goblins caught this run ──────────────────────────────────

function GB.Rows(cfg, out)
	out = out or {};
	if not (cfg and cfg.enabled and cfg.boxGoblins) then
		return out;
	end
	Read();
	local done = {};
	for _, t in ipairs(list) do
		if t ~= cur and t.of > 0 then
			table.insert(done, t);
		end
	end
	local n = table.getn(done);
	if n == 0 then
		return out;
	end
	local parts, from = {}, max(1, n - 3);
	for i = from, n do
		table.insert(parts, string.format("%d/%d", done[i].got, done[i].of));
	end
	local status = table.concat(parts, " · ");
	if from > 1 then
		local got, of = 0, 0;
		for _, t in ipairs(done) do
			got, of = got + t.got, of + t.of;
		end
		status = string.format("%d/%d in %d · ", got, of, n) .. status;
	end
	table.insert(out, { "Goblins caught", status, "goblin" });
	return out;
end

-- /lairs goblins: this run's treasuries, and what the client tells of the creatures in one.
function GB.Status(print)
	Read();
	if table.getn(list) == 0 then
		print("no goblin treasury yet this run.");
	end
	for i, t in ipairs(list) do
		print(string.format("treasury %d: %d of %d goblins caught%s", i, t.got, t.of, t == cur and " (standing)" or ""));
	end
	local us = GB.Units();
	if us then
		local by = {};
		for _, u in ipairs(us) do
			local k = (u.name or "no name") .. " (" .. tostring(u.entry or "no entry") .. ", " .. u.kind .. ")";
			by[k] = (by[k] or 0) + 1;
		end
		for k, v in pairs(by) do
			print(string.format("  %d x %s", v, k));
		end
	end
end
