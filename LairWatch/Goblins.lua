-- LairWatch: the goblin treasury's goblins: a skull raid mark over each treasure goblin (or a ring
-- under it, or both), the treasury's goblins caught and how many it had, and a tally of each
-- treasury in the run.
--
-- What the game tells an addon:
--   * AZSVAULT (AZS_VAULT, AzerothSurvivors' Vault.lua): st ("enter" while stepping in, "open" while
--     the treasury stands), left, secs, got (goblins caught), of (how many it had).
--   * AZS_WorldUnits(0): every creature the client knows near you, with its place and guid (its
--     creature entry), heroes' pets and summons and creature-like objects among them.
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
		if rk and GB.WatchOutside then
			GB.WatchOutside();
		end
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
--
-- The game's list of creatures near you holds the heroes' pets and summons and creature-like
-- objects too, and (on this client) no names. So a goblin is told by its creature entry:
--   * only creatures count (a guid of type F130 or F150; pets, F140, and objects are left out),
--   * a name, where the client gives one, settles it (Treasure Goblin or Goblin Bodyguard),
--   * else the treasury's goblins come in crowds of one entry (24 at the start, 12 in each pack),
--     so an entry seen GB.LEARN_AT or more at once in a treasury, and never outside one this
--     session, is a treasure goblin's; learned entries are kept (LairWatchDB.goblinEntries).
-- Until an entry is learned nothing is marked (a wrong mark is worse than a late one).

GB.LEARN_AT = 10;   -- the bodyguards are 8: never this many of theirs
local named = {};   -- a creature entry -> "goblin" or "guard", from a name
local outside = {}; -- entries seen outside a treasury this session: not goblins
local outsideN, outsideAt = 0, nil;
GB.outside = outside;

local function Known()
	LairWatchDB = LairWatchDB or {};
	if type(LairWatchDB.goblinEntries) ~= "table" then
		LairWatchDB.goblinEntries = {};
	end
	return LairWatchDB.goblinEntries;
end
GB.Known = Known;

-- A guid's type (its first 4 hex digits) and creature entry (the next 6), on this client's 64-bit
-- 16-hex-digit guids (type, then 6 digits of entry, then 6 of its number); nil for anything else.
-- Each guid is worked out once and kept (every creature near you is asked for several times a
-- second); past GUIDS of them, a long run's, the kept ones are dropped and it starts over.
local GUIDS = 3000;
local guidType, guidEntry, guidN = {}, {}, 0;
local function GuidInfo(g)
	local typ = guidType[g or false];
	if typ then
		return typ, guidEntry[g];
	elseif typ == false then
		return nil;
	end
	if type(g) ~= "string" then
		return nil;
	end
	if guidN >= GUIDS then
		guidType, guidEntry, guidN = {}, {}, 0;
	end
	guidN = guidN + 1;
	local h = string.match(g, "^0[xX](%x+)$");
	if not h or string.len(h) ~= 16 then
		guidType[g] = false;
		return nil;
	end
	typ = string.upper(string.sub(h, 1, 4));
	guidType[g], guidEntry[g] = typ, tonumber(string.sub(h, 5, 10), 16);
	return typ, guidEntry[g];
end
GB.GuidInfo = GuidInfo;

-- One creature as the list gives it: its entry and height, and whether it's a creature at all.
local function Look(u)
	local typ, entry = GuidInfo(u.guid);
	if typ and typ ~= "F130" and typ ~= "F150" then
		return false; -- a pet, an object, a player
	end
	entry = tonumber(u.entry) or entry;
	local h = tonumber(u.h);
	local where = AZS_UnitWorldPosition;
	if (not entry or not h) and u.guid and type(where) == "function" then
		local _, _, _, uh, _, _, _, ue = where(u.guid);
		entry, h = entry or tonumber(ue), h or tonumber(uh);
	end
	return true, entry, h;
end

-- Outside a treasury, every couple of seconds: which entries live in the world (the horde, the
-- heroes' summons), so none of them is ever taken for a goblin.
local function WatchOutside()
	local now = GetTime();
	if outsideAt and now - outsideAt < 2 and now >= outsideAt then
		return;
	end
	outsideAt = now;
	local units = LW.WorldUnits();
	if type(units) ~= "table" or outsideN > 4000 then
		return;
	end
	for i = 1, table.getn(units) do
		local u = units[i];
		if type(u) == "table" and not u.player then
			local ok, entry = Look(u);
			if ok and entry and not outside[entry] then
				outside[entry] = true;
				outsideN = outsideN + 1;
			end
		end
	end
end
GB.WatchOutside = WatchOutside;

-- The goblins (and bodyguards) of the treasury standing: { x, y, z, h, kind, name, entry } each;
-- nil when no treasury stands. (fresh: read again this frame, for the marks over them)
function GB.Units(fresh)
	Read();
	if not cur then
		return nil;
	end
	local units = LW.WorldUnits(fresh);
	local out = {};
	if type(units) ~= "table" then
		return out;
	end
	local known = Known();
	local crowd, all = {}, {};
	for i = 1, table.getn(units) do
		local u = units[i];
		if type(u) == "table" and not u.player and u.alive ~= false then
			local x, y, z = tonumber(u.x), tonumber(u.y), tonumber(u.z);
			local ok, entry, h = Look(u);
			if ok and x and y and z then
				local name = u.name;
				local kind = (name and GUARD[name] and "guard") or (name and GOBLIN[name] and "goblin") or (entry and named[entry]);
				if kind and entry and name then
					named[entry] = kind;
					if kind == "goblin" then
						known[entry] = true;
					end
				end
				if entry then
					crowd[entry] = (crowd[entry] or 0) + 1;
				end
				table.insert(all, { x = x, y = y, z = z, h = h, kind = kind, name = name, entry = entry });
			end
		end
	end
	-- a crowd of one entry only the treasury has: treasure goblins
	for entry, n in pairs(crowd) do
		if n >= GB.LEARN_AT and not outside[entry] and not named[entry] then
			known[entry] = true;
		end
	end
	for _, u in ipairs(all) do
		if not u.kind and u.entry and known[u.entry] and not outside[u.entry] then
			u.kind = "goblin";
		end
		if u.kind then
			table.insert(out, u);
		end
	end
	return out, all;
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

-- ─── the game's entry overlay and its loading bar ─────────────────────────────────────────────
--
-- As you step into the portal the game covers the screen (AzerothSurvivors' Vault.lua, the frame
-- AZSVaultVeil: dark gold, a coin, the title) with a loading bar on it. Each has its own setting,
-- put in place as the frame shows, before it's drawn. The frame drives the bar and fades it, so for
-- the bar alone the frame stays up with every other piece of it hidden; with both off the frame is
-- hidden. The game's code never shows a hidden piece again, only touches the frame while it's
-- shown, and its treasury timer is another frame, left alone.

GB.VEIL = "AZSVaultVeil";
GB.VEIL_COIN = "AZSVaultCoin"; -- the coin's picture: the frame it's in is the overlay's, not the bar's
local veilHooked = nil;
local veilParts, veilBar = nil, nil;        -- the overlay's own pieces, and the frame the bar is in
local veilOver, veilBarOn = true, true;     -- how they stand now
local veilHid = {};                         -- the overlay's pieces hidden here

-- The pieces: the frame's own textures and texts and the coin's frame are the overlay's; its one
-- other frame holds the bar. Told apart no other way (they have no names), so with anything else
-- there the bar isn't known (veilBar nil).
local function VeilParts(veil)
	veilParts, veilBar = {}, nil;
	local coin = _G[GB.VEIL_COIN];
	local coinFrame = type(coin) == "table" and coin.GetParent and coin:GetParent();
	if not (coinFrame and veil.GetRegions and veil.GetChildren) then
		return;
	end
	local others, coinIn = {}, false;
	for _, f in ipairs({ veil:GetChildren() }) do
		if f == coinFrame then
			coinIn = true;
		else
			table.insert(others, f);
		end
	end
	if coinIn and table.getn(others) == 1 then
		veilParts = { veil:GetRegions() };
		table.insert(veilParts, coinFrame);
		veilBar = others[1];
	end
end

local function ApplyVeil(veil)
	local cfg = LW.Settings();
	if not cfg or not veil:IsShown() then
		return;
	end
	local over = not cfg.enabled or cfg.goblinVeil ~= false;
	local bar = not cfg.enabled or cfg.goblinVeilBar ~= false;
	if not over and not bar then
		veil:Hide();
		return;
	end
	if over == veilOver and bar == veilBarOn then
		return;
	end
	if not veilParts then
		VeilParts(veil);
	end
	if not veilBar then
		-- the bar can't be told from the rest: the overlay off takes it along, the bar off does nothing
		if not over then
			veil:Hide();
		end
		return;
	end
	if over ~= veilOver then
		veilOver = over;
		if over then
			for i = 1, table.getn(veilHid) do
				veilHid[i]:Show();
			end
			veilHid = {};
		else
			for _, p in ipairs(veilParts) do
				if p:IsShown() then
					p:Hide();
					table.insert(veilHid, p);
				end
			end
		end
	end
	if bar ~= veilBarOn then
		veilBarOn = bar;
		if bar then
			veilBar:Show();
		else
			veilBar:Hide();
		end
	end
end

-- Every frame: hooks the overlay once the game has made it, and follows a setting changed while
-- it's up.
function GB.Veil()
	local veil = _G[GB.VEIL];
	if type(veil) ~= "table" or not (veil.IsShown and veil.Hide and veil.HookScript) then
		return;
	end
	if veilHooked ~= veil then
		veilHooked = veil;
		veil:HookScript("OnShow", ApplyVeil);
	end
	ApplyVeil(veil);
end
GB.Veil();

-- ─── drawing: a skull over each, a ring under each, or both ───────────────────────────────────

local RH = {};
function GB.Frame()
	GB.Veil();
	local cfg = LW.Settings();
	if not (cfg and cfg.enabled and cfg.goblinMark and LW.Active and LW.Active()) then
		return;
	end
	local us = GB.Units(true);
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
	local us, all = GB.Units();
	if us then
		local by = {};
		for _, u in ipairs(all or us) do
			local k = (u.name or "no name") .. " (" .. tostring(u.entry or "no entry") .. ", " .. (u.kind or "not marked") .. ")";
			by[k] = (by[k] or 0) + 1;
		end
		for k, v in pairs(by) do
			print(string.format("  %d x %s", v, k));
		end
	end
end
