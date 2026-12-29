-- LairWatch: telegraphs for your own skills, set bonuses and jewelry (the effects in TeleData.lua).
--
-- A port of the first game's telegraph addon to AZ Reborn: the same shapes, modes and settings, drawn
-- with LairWatch's own frames (Draw.lua: D.TelCircle, D.TelCone, D.TelSpot, D.TelBurst). What it reads,
-- all through the official addon API, nothing else:
--   * AZS_SPELLS (+ AZS_SPELLS_AT / AZS_SPELLS_UPDATED): your spells, their ranks and cooldowns. A
--     cooldown that starts over is a cast (the first addon's tracker, ported as it was).
--   * the talent build CVar (azsTalents<CLASS>, AZS_TALENT_BUILD / AZS_TALENT_TREES), AZS_ARMOR (set
--     bonuses), AZS_GEAR (legendary jewelry), AZS_RUNSTATS.area (the area stat).
--   * AZS_BUFFS: a shield that goes before its time broke.
--   * COMBAT_LOG_EVENT_UNFILTERED: your hits, ticks, heals and kills (where an enemy burst goes off),
--     placed with AZS_ApiWorld.UnitPlace / AZS_UnitWorldPosition.
--   * AZS_UnitWorldPosition("player"): where you stand and face; AZS_WorldUnits(0): the nearest enemy.
-- It reads no memory, patches nothing and sends nothing to the server.

LairWatch = LairWatch or {};
local LW = LairWatch;
local D = LW.draw;
local TL = {};
LW.tele = TL;

local sqrt, cos, sin, abs, min, max, floor = math.sqrt, math.cos, math.sin, math.abs, math.min, math.max, math.floor;
local PI = math.pi;
local getn = table.getn;

-- ─── the effects ──────────────────────────────────────────────────────────────────────────────

local DATA = LW.TELE_DATA or { defs = {} };
TL.defs = DATA.defs or {};
-- Range rings (not the game's effects): a plain ring round you, any size you like, to judge your
-- reach by. 1.37: each spell with a range of its own has one too (TeleData's "r:" rings, the
-- game's range in yards), shown while the spell is in your spells (a set's, while you wear it). Each class's melee ring, one ring for every class, then one for each class: on a class's
-- page its melee ring, the every-class ring and its own ring, first; all off by default.
TL.RANGE_CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT", "SHAMAN", "MAGE",
	"WARLOCK", "MONK", "DRUID", "DEMONHUNTER" };
do
	-- the melee ring: the game's melee reach (every melee strike reaches 10 yd), its own for each
	-- class (so turning it on for one leaves the others), off by default
	TL.MELEE_YD = 10;
	local list = {};
	for i = 1, getn(TL.RANGE_CLASSES) do
		local c = TL.RANGE_CLASSES[i];
		table.insert(list, { id = "melee_" .. string.lower(c), class = c, melee = true, group = "Range", name = "Melee range",
			shape = "circle", size = TL.MELEE_YD, range = true,
			text = "Your melee reach round you while you play this class: 10 yd, as far as every melee strike reaches. Set your own radius if something stretches it." });
	end
	table.insert(list, { id = "range_all", anyClass = true, group = "Range", name = "Range ring (every class)",
		shape = "circle", size = 30, range = true, text = "A plain ring round you at the radius you set, whatever class you play." });
	for i = 1, getn(TL.RANGE_CLASSES) do
		local c = TL.RANGE_CLASSES[i];
		table.insert(list, { id = "range_" .. string.lower(c), class = c, group = "Range", name = "Range ring",
			shape = "circle", size = 30, range = true, text = "A plain ring round you at the radius you set, while you play this class." });
	end
	-- (first: the spells' own range rings from the game's data come after them, 1.37)
	for i = 1, getn(list) do
		table.insert(TL.defs, i, list[i]);
	end
end
TL.byId = {};
for i = 1, getn(TL.defs) do
	TL.byId[TL.defs[i].id] = TL.defs[i];
end

-- Every telegraph's settings, as the first addon had them (its COMMON). length: a size of your own
-- (0: the effect's own, grown by your talents, sets, jewelry and area stat); angle: a cone's width.
local COMMON = {
	enabled = true, mode = "cooldown", flash = 0.6, line = { 1, 1, 1, 0.8 }, fill = { 1, 1, 1, 0.15 },
	width = 2, glow = false, strip = 3, length = 0, most = 0, angle = 90,
	cdFill = false, durFill = false, uptime = false,
	lineOn = true, fillOn = false, areaOn = false, frontOn = false, pulseOn = false,
};
TL.COMMON = COMMON;
-- The look: what Copy look hands to every other telegraph.
local LOOK = { "line", "fill", "width", "glow", "strip", "lineOn", "fillOn", "areaOn", "frontOn", "pulseOn" };
TL.LOOK = LOOK;

local function Copy(v)
	if type(v) ~= "table" then
		return v;
	end
	local t = {};
	for k, x in pairs(v) do
		t[k] = x;
	end
	return t;
end

-- A telegraph's own defaults: a plain ring or cone, its line only (no fill, glow, cast pulse,
-- cooldown or duration fill), coloured by what it is: its school where its name or text gives
-- one (fire, frost, shadow...), otherwise its class's colour. Casts and bursts flash; a burst
-- that goes off on every kill or tick shows at most 6 at once, so a big pull stays readable.
local CLASS_RGB = {
	WARRIOR = { 0.78, 0.61, 0.43 }, PALADIN = { 0.96, 0.55, 0.73 }, HUNTER = { 0.67, 0.83, 0.45 },
	ROGUE = { 1, 0.96, 0.41 }, PRIEST = { 1, 1, 1 }, SHAMAN = { 0.2, 0.55, 1 },
	MAGE = { 0.41, 0.8, 0.94 }, WARLOCK = { 0.58, 0.51, 0.79 }, DRUID = { 1, 0.49, 0.04 },
	MONK = { 0, 1, 0.6 }, DEATHKNIGHT = { 0.9, 0.2, 0.3 }, DEMONHUNTER = { 0.7, 0.3, 0.85 },
};
TL.CLASS_RGB = CLASS_RGB;
local SCHOOL_RGB = {
	fire = { 1, 0.55, 0.2 }, frost = { 0.55, 0.85, 1 }, shadow = { 0.7, 0.45, 1 }, holy = { 1, 0.88, 0.45 },
	nature = { 0.45, 1, 0.45 }, arcane = { 1, 0.5, 0.95 }, fel = { 0.6, 1, 0.2 }, blood = { 1, 0.3, 0.3 },
};
-- First match wins, on the name, then the description.
local SCHOOLS = {
	{ "shadow", { "pendant of the plague", "shadowflame" } },
	{ "arcane", { "moonfire", "starfire" } },
	{ "holy", { "hammer of the righteous" } },
	{ "fel", { "fel", "chaos", "eye beam", "immolation aura", "spirit bomb", "void ray" } },
	{ "fire", { "fire", "flame", "inferno", "pyro", "cinder", "immolat", "hellfire", "conflagrate",
		"dragon's breath", "blast wave", "explosive", "burn" } },
	{ "frost", { "frost", " ice", "ice ", "cold", "blizzard", "freez", "shatter" } },
	{ "shadow", { "shadow", "mind", "psychic", "plague", "corruption", "devouring", "void", "seed of", "soul" } },
	{ "holy", { "holy", "divine", "consecrat", "redemption", "judgement", "light", "aegis", "power word" } },
	{ "arcane", { "arcane", "polymorph", "starfire", "spectral" } },
	{ "blood", { "blood", "rupture", "rend", "bleed" } },
	{ "nature", { "nature", "typhoon", "tranquility", "serpent", "toxic", "poison", "jade", "chi ", "chi-ji", "windlord", "earth" } },
};
local function SchoolOf(def)
	local texts = { string.lower(def.name or ""), string.lower(def.text or "") };
	for t = 1, 2 do
		for i = 1, getn(SCHOOLS) do
			local words = SCHOOLS[i][2];
			for j = 1, getn(words) do
				if string.find(texts[t], words[j], 1, true) then
					return SCHOOLS[i][1];
				end
			end
		end
	end
	return nil;
end
TL.SchoolOf = SchoolOf;

local defaults = {};
local function Defaults(def)
	local d = defaults[def.id];
	if d then
		return d;
	end
	d = {};
	for k, v in pairs(COMMON) do
		d[k] = v;
	end
	if def.range then
		-- a range ring: off, always shown while on, a thin line in its class's colour (white for all,
		-- gold for the melee ring)
		local c = def.school and SCHOOL_RGB[def.school] or CLASS_RGB[def.class or ""] or { 1, 1, 1 };
		d.enabled, d.mode, d.pulseOn, d.length = false, "cooldown", false, def.size or 30;
		if def.melee then
			c = { 1, 0.82, 0 };
		end
		d.line = { c[1], c[2], c[3], 0.7 };
		d.fill = { c[1], c[2], c[3], 0.08 };
		defaults[def.id] = d;
		return d;
	end
	local school = SchoolOf(def);
	local c = school and SCHOOL_RGB[school] or CLASS_RGB[def.class or ""] or { 1, 1, 1 };
	d.line = { c[1], c[2], c[3], 0.85 };
	d.fill = { c[1], c[2], c[3], 0.15 };
	if def.shape == "circle" or def.shape == "cone" then
		d.mode = "cast";
	end
	if def.shape == "line" then
		-- (1.39.01) a wave: a little longer than it takes to go out; a path: its whole time
		d.flash = def.link and (tonumber(def.dur) or 5) or max(0.8, (tonumber(def.secs) or 0) + 0.3);
		d.wide = tonumber(def.width) or 1;
	end
	if def.shape == "burst" then
		d.flash = tonumber(def.secs) or 0.5; -- (1.39: rings that take their time to go out, as long as they take)
		if def.on == "kill" or def.on == "tick" or def.on == "hit" then
			d.most = 6;
		end
	end
	defaults[def.id] = d;
	return d;
end
TL.Defaults = Defaults;

-- ─── saved settings (LairWatchDB.tele) ────────────────────────────────────────────────────────

local SV;           -- LairWatchDB.tele: { hidden, aim, areaStat, t = { [id] = { overrides } } }
local ST = {};      -- id -> the settings table (its overrides, falling back to its defaults)

local function Saved()
	if not SV then
		LairWatchDB = LairWatchDB or {};
		TL.Load(LairWatchDB);
	end
	return SV;
end
TL.Saved = Saved;

function TL.Load(db)
	local t = type(db.tele) == "table" and db.tele or {};
	db.tele = t;
	t.t = type(t.t) == "table" and t.t or {};
	-- 1.13: cones read the wrong value for your facing before, so everyone starts on Auto once
	if t.aim ~= "facing" and t.aim ~= "nearest" and t.aim ~= "auto" or not t.aim13 then
		t.aim, t.aim13 = "auto", true;
	end
	if t.areaStat == nil then
		t.areaStat = true;
	end
	-- the 1.23 test build's one melee ring for every class: its radius and look go to each class's
	-- own melee ring, each off (turned on class by class)
	if type(t.t.range_melee) == "table" then
		for i = 1, getn(TL.RANGE_CLASSES) do
			local id = "melee_" .. string.lower(TL.RANGE_CLASSES[i]);
			if type(t.t[id]) ~= "table" then
				local own = {};
				for k, v in pairs(t.t.range_melee) do
					if k ~= "enabled" then
						own[k] = type(v) == "table" and { v[1], v[2], v[3], v[4] } or v;
					end
				end
				t.t[id] = own;
			end
		end
		t.t.range_melee = nil;
	end
	t.hidden = t.hidden and true or false;
	-- 1.12: every telegraph starts as a plain ring or cone; drop what 1.11 saved of the old look
	-- (fills, pulses, cooldown and duration fills) once, so the new defaults show.
	if (tonumber(t.v) or 1) < 2 then
		for _, own in pairs(t.t) do
			if type(own) == "table" then
				own.fillOn, own.glow, own.areaOn, own.frontOn, own.pulseOn = nil, nil, nil, nil, nil;
				own.cdFill, own.durFill, own.uptime, own.line, own.fill = nil, nil, nil, nil, nil;
			end
		end
		t.v = 2;
	end
	SV, ST = t, {};
	TL.sv = t;
end

-- The settings of one telegraph: change a key on it and it's saved.
function TL.Settings(def)
	local st = ST[def.id];
	if st then
		return st;
	end
	local sv = Saved().t;
	local own = type(sv[def.id]) == "table" and sv[def.id] or {};
	sv[def.id] = own;
	st = setmetatable(own, { __index = Defaults(def) });
	ST[def.id] = st;
	return st;
end
local Settings = TL.Settings;

-- A colour of its own to edit (a default colour is shared, so it's copied first).
function TL.Color(def, key)
	local st = Settings(def);
	local c = rawget(st, key);
	if type(c) ~= "table" then
		local d = Defaults(def)[key];
		c = { d[1], d[2], d[3], d[4] or 1 };
		st[key] = c;
	end
	return c;
end

-- Back to its defaults.
function TL.Reset(def)
	local st = Settings(def);
	for k in pairs(st) do
		st[k] = nil;
	end
end

function TL.ResetAll()
	for i = 1, getn(TL.defs) do
		TL.Reset(TL.defs[i]);
	end
	local sv = Saved();
	sv.hidden, sv.aim, sv.areaStat = false, "auto", true;
end

-- Its look (colours, width, parts) onto every other telegraph.
function TL.CopyLook(def)
	local from = Settings(def);
	for i = 1, getn(TL.defs) do
		local d = TL.defs[i];
		if d ~= def and not d.range then
			local st = Settings(d);
			for _, k in ipairs(LOOK) do
				st[k] = Copy(from[k]);
			end
		end
	end
end

-- ─── what your hero has ───────────────────────────────────────────────────────────────────────

local have = {          -- read again about once a second
	spells = {},         -- spell key -> its AZS_SPELLS row (rank above 0)
	talents = {},        -- talent key -> rank
	sets = {},           -- the set bonuses that are on (ReadSets)
	isets = {},          -- an item set's name -> its pieces worn (1.39.02)
	gear = {},           -- AZS_GEAR rows
	area = 1,            -- the area stat, as a factor
	at = -10,
};
TL.have = have;
local owned = {};       -- the defs your hero has
TL.owned = owned;
local ranges = {};      -- the range rings for your class (and every class's), kept apart from owned
TL.ranges = ranges;
local needLog = false;  -- an owned def reads the combat log

local function HeroClass()
	if type(UnitClass) ~= "function" then
		return nil;
	end
	local _, c = UnitClass("player");
	return c and string.upper(c);
end
TL.HeroClass = HeroClass;

local talentsOf = {};    -- the build read last: its class, text, and the game's trees and reader for it
local function ReadTalents(class)
	local t = have.talents;
	local build;
	if class and type(GetCVar) == "function" then
		if type(RegisterCVar) == "function" then
			pcall(RegisterCVar, "azsTalents" .. class, "");
		end
		local ok, text = pcall(GetCVar, "azsTalents" .. class);
		build = ok and type(text) == "string" and text or "";
	end
	local trees = type(AZS_TALENT_TREES) == "table" and AZS_TALENT_TREES[class or ""];
	local codec = type(AZS_TALENT_BUILD) == "table" and AZS_TALENT_BUILD.parse;
	-- (the same build as a second ago: its talents stand)
	local of = talentsOf;
	if build and of.build == build and of.class == class and of.trees == trees and of.codec == codec then
		return;
	end
	of.build, of.class, of.trees, of.codec = build, class, trees, codec;
	for k in pairs(t) do
		t[k] = nil;
	end
	if not build or build == "" then
		return;
	end
	if type(trees) == "table" and type(codec) == "function" then
		local okp, ranks = pcall(codec, class, build);
		if okp and type(ranks) == "table" then
			for i, tree in ipairs(trees) do
				local list = ranks[i] or {};
				for j, talent in ipairs(tree) do
					local key = type(talent) == "table" and talent.key or talent;
					if key and (tonumber(list[j]) or 0) > 0 then
						t[key] = tonumber(list[j]);
					end
				end
			end
			return;
		end
	end
	-- without the game's own reader: its two shapes, "v1.<hubs>.<rank><key>,..." and "123-456-789"
	if string.sub(build, 1, 3) == "v1." then
		local entries = string.match(build, "^v1%.[01]*%.(.*)$") or "";
		for entry in string.gmatch(entries .. ",", "([^,]*),") do
			local rank, key = string.match(entry, "^([1-9])([A-Za-z0-9_.:%-]+)$");
			if key then
				t[key] = tonumber(rank);
			end
		end
	elseif type(trees) == "table" then
		local i = 0;
		for part in string.gmatch(build, "[^%-]+") do
			i = i + 1;
			local tree = trees[i];
			for j = 1, (type(tree) == "table" and getn(tree) or 0) do
				local talent = tree[j];
				local key = type(talent) == "table" and talent.key or talent;
				local r = tonumber(string.sub(part, j, j)) or 0;
				if key and r > 0 then
					t[key] = r;
				end
			end
		end
	end
end

-- The set bonuses that are on: a set's text counts once you wear as many pieces as it asks.
-- The set bonuses your armor has woken (have.sets: { text, n, tier, class, pieces } each).
-- 1.39.02: the game's tier sets (Elementium and the rest, pieces with an item level and stars) send no
-- set lines in AZS_ARMOR: the game's own hero menu works them out from AZS_GEN.setRules and
-- AZS_GEN.setBonuses (the pieces of a set worn, at enough stars), and so does this, as that menu
-- does. Older pieces that send their set's lines (setCount, setTwo, setFour) are read as before.
local function ReadSets()
	local s = have.sets;
	for i = getn(s), 1, -1 do
		s[i] = nil;
	end
	local isets = have.isets;
	for k in pairs(isets) do
		isets[k] = nil;
	end
	local armor = AZS_ARMOR;
	if type(armor) ~= "table" then
		return;
	end
	local G = type(AZS_GEN) == "table" and AZS_GEN or nil;
	local R = G and type(G.setRules) == "table" and G.setRules or nil;
	local bonuses = G and type(G.setBonuses) == "table" and G.setBonuses or nil;
	local cls = string.lower(HeroClass() or "");
	local by, order = {}, {};
	for i = 1, getn(armor) do
		local a = armor[i];
		if type(a) == "table" then
			local n = tonumber(a.setCount) or 0;
			if n > 0 and a.set and a.set ~= "" then
				-- an item set's pieces worn (Nightsong Garb...), by its name
				isets[tostring(a.set)] = max(isets[tostring(a.set)] or 0, n);
			end
			if a.setTwo and a.setTwo ~= "" then
				table.insert(s, { text = tostring(a.setTwo), n = n });
			end
			if a.setFour and a.setFour ~= "" then
				table.insert(s, { text = tostring(a.setFour), n = n });
			end
			-- its set, as the hero menu groups them: by the set's rarity (setTier, or an old piece's own)
			local rarity;
			if a.setTier ~= nil then
				rarity = tonumber(a.setTier);
			elseif not a.ilvl then
				rarity = tonumber(a.rarity);
			end
			if rarity and a.set and a.set ~= "" then
				local t = by[rarity];
				if not t then
					t = { rarity = rarity, name = tostring(a.set), stars = {} };
					by[rarity] = t;
					table.insert(order, t);
				end
				table.insert(t.stars, tonumber(a.stars) or 0);
			end
		end
	end
	if not (R and bonuses and type(R.pieces) == "table") then
		return;
	end
	local stars = type(R.stars) == "table" and R.stars or {};
	for _, t in ipairs(order) do
		for i, need in ipairs(R.pieces) do
			local bonus;
			for _, b in ipairs(bonuses) do
				if type(b) == "table" and tonumber(b.rarity) == t.rarity and tonumber(b.pieces) == need
					and (b.class == "" or b.class == nil or string.lower(tostring(b.class)) == cls) then
					bonus = b;
					if b.class and string.lower(tostring(b.class)) == cls then
						break;
					end
				end
			end
			if bonus then
				local at = tonumber(stars[i]) or 0;
				local have = 0;
				for _, st in ipairs(t.stars) do
					if st >= at then
						have = have + 1;
					end
				end
				if have >= need then
					table.insert(s, { text = tostring(bonus.text or ""), n = need, pieces = need,
						tier = bonus.tier and string.lower(tostring(bonus.tier)) or nil,
						class = bonus.class and string.lower(tostring(bonus.class)) or nil, game = true });
				end
			end
		end
	end
end
TL.ReadSets = ReadSets;

-- A set bonus worn: by its tier, class and pieces where the game's set list names them, otherwise
-- by its line.
local function SetOn(pattern, pieces, tier, sclass)
	local s = have.sets;
	for i = 1, getn(s) do
		local e = s[i];
		if e.n >= (pieces or 0) then
			if e.tier and tier and e.tier == tier and e.pieces == (pieces or e.pieces)
				and (e.class == nil or e.class == "" or not sclass or e.class == sclass) then
				return true;
			end
			if pattern and string.find(e.text, pattern) then
				return true;
			end
		end
	end
	return false;
end

local function LegendOn(key, lname, spell)
	local g = have.gear;
	for i = 1, getn(g) do
		local e = g[i];
		if type(e) == "table" then
			if key and e.bonus == key then
				return true;
			end
			if lname and e.name == lname and (not spell or have.spells[spell]) then
				return true;
			end
		end
	end
	return false;
end

local function Owns(own)
	if type(own) ~= "table" then
		return false;
	end
	if own.talent then
		return (have.talents[own.talent] or 0) > 0;
	elseif own.set then
		return SetOn(own.set, own.pieces, own.tier, own.sclass);
	elseif own.legend then
		return LegendOn(own.legend, own.lname, own.spell);
	elseif own.spell then
		return have.spells[own.spell] ~= nil;
	end
	return false;
end

-- A legendary power you wear (AZS_POWERS lists them by name, in the game's language).
local function Plain(text)
	return (string.gsub(string.gsub(tostring(text or ""), "|c%x%x%x%x%x%x%x%x", ""), "|r", ""));
end

local function PowerOn(key, pnames)
	local list = AZS_POWERS;
	if type(list) == "table" then
		for i = 1, getn(list) do
			local e = list[i];
			if type(e) == "table" and e.name then
				local n = Plain(e.name);
				if n == key then
					return true;
				end
				if type(pnames) == "table" then
					for j = 1, getn(pnames) do
						if n == pnames[j] then
							return true;
						end
					end
				end
			end
		end
	end
	return LegendOn(key, nil, nil);
end
TL.PowerOn = PowerOn;

-- What each skill's own rank cards added to its area, in percent, by spell key. A spell card's area
-- line is "a25:30:55": what it adds, then the spell's area total before and after the pick. A hand
-- tells the total now; the pick shows up as the spell's next rank, which then has the total after.
-- A new run, or a spell gone from your bar, starts from nothing.
local cardArea, cardRank, cardPend, lastHand = {}, {}, {}, nil;
TL.cardArea = cardArea;
-- 1.38.01: a card you just picked, used at once ({ after, rank, at } by spell key), before the
-- spell bar shows its new rank (up to a second later); it gives way to that rank, or after 10 s.
local cardPick = {};
TL.cardPick = cardPick;

local function ReadCards()
	local sp = have.spells;
	for k in pairs(cardArea) do
		local s = sp[k];
		if (not s or (tonumber(s.rank) or 1) < (cardRank[k] or 0)) and not cardPick[k] then
			cardArea[k], cardRank[k] = nil, nil;
		end
	end
	local hand = AZS_CARDS;
	if type(hand) == "table" and hand ~= lastHand and hand.kind ~= "jewel" and type(hand.cards) == "table" then
		lastHand = hand;
		for i = 1, getn(hand.cards) do
			local c = hand.cards[i];
			if type(c) == "table" and c.key then
				local key = tostring(c.key);
				local r = tonumber(c.rank) or 1;
				local _, _, n, before, after = string.find(tostring(c.lines or ""), "a([%d%.]+):([%d%.]+):([%d%.]+)");
				if not n then
					-- a line with no totals: a new spell's starts from nothing
					_, _, n = string.find(tostring(c.lines or ""), "a([%d%.]+)");
					if n and tonumber(c.new) == 1 then
						before, after = "0", n;
					end
				end
				-- a newer hand's card for the same spell wins (the one not picked is forgotten)
				cardPend[key] = { rank = r, after = tonumber(after) };
				local s = sp[key];
				if before and s and (tonumber(s.rank) or 1) == r - 1 then
					cardArea[key], cardRank[key] = tonumber(before), r - 1;
				end
			end
		end
	end
	for key, p in pairs(cardPend) do
		local s = sp[key];
		if s and (tonumber(s.rank) or 1) >= p.rank then
			if p.after then
				cardArea[key], cardRank[key] = p.after, p.rank;
			end
			cardPend[key] = nil;
		end
	end
	local now = GetTime();
	for key, p in pairs(cardPick) do
		local s = sp[key];
		if (s and (tonumber(s.rank) or 1) >= p.rank) or now - p.at > 10 or now < p.at then
			cardPick[key] = nil;
		end
	end
end
TL.ReadCards = ReadCards;

-- A card picked ("pick 2" going out to the server): its spell's area total after the pick, at once.
function TL.Picked(i)
	local hand = lastHand;
	local c = type(hand) == "table" and type(hand.cards) == "table" and hand.cards[i];
	if type(c) ~= "table" or not c.key or hand.kind == "jewel" then
		return;
	end
	local key = tostring(c.key);
	local p = cardPend[key];
	if p and p.after then
		cardPick[key] = { after = p.after, rank = p.rank, at = GetTime() };
	end
	have.at = -1e9; -- read everything again on the next frame
end

-- How much bigger your talents, sets, jewelry, legendary powers and the skill's own rank cards make
-- it (1: as it comes). They add up, and so does the run's area stat (AreaFactor): 1.40 added it to the
-- sum as the game does (1 + cards + gear area + amulet + talents + sets), where it multiplied before.
local function Grow(def)
	local f = 1;
	if def.group == "Spells" and def.spell then
		local pk = cardPick[def.spell];
		f = f + ((pk and pk.after) or cardArea[def.spell] or 0) / 100;
	end
	local g = def.grow;
	if not g then
		return f;
	end
	for i = 1, getn(g) do
		local e = g[i];
		if e.talent then
			f = f + (e.per or 0) * (have.talents[e.talent] or 0);
		elseif e.set then
			if SetOn(e.set, e.pieces, e.tier, e.sclass) then
				f = f + (e.add or 0);
			end
		elseif e.iset then
			-- (1.39.02) an item set's two or four pieces, by its name in any language
			for _, nm in ipairs(e.iset) do
				if (have.isets[nm] or 0) >= (e.pieces or 99) then
					f = f + (e.add or 0);
					break;
				end
			end
		elseif e.legend then
			if LegendOn(e.legend, e.lname, e.spell) then
				f = f + (e.add or 0);
			end
		elseif e.power then
			if PowerOn(e.power, e.pnames) then
				f = f + (e.add or 0);
			end
		end
	end
	return f;
end

TL.Grow = Grow;

-- 1.38.01: the game's own word for a spell's size. The server sends each of your spells' tooltip
-- with the numbers it casts with now (AZS_SPELLTIPS by spell key; areas included, as the game's
-- Spells.lua says). The yard figure in it nearest the size worked out here, if it's within a
-- factor of 1.8 of it, is taken as the size: talents, cards, sets, jewelry and the area stat all
-- already in it, however the game adds them up.
local function TipText(def)
	local tips = AZS_SPELLTIPS;
	local t = def.spell and type(tips) == "table" and tips[def.spell];
	return type(t) == "string" and t ~= "" and t or nil;
end
function TL.TipSize(text, near)
	if not (text and near and near > 0) then
		return nil;
	end
	text = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "");
	text = string.gsub(text, "|r", "");
	local best;
	-- "14.4 yd", "14,4 m", "12yd": a number and a unit of length (yards; "m" in the other languages)
	for num, unit in string.gmatch(text .. " ", "(%d+[%.,]?%d*)%s?(%a+)") do
		if unit == "yd" or unit == "yds" or unit == "yards" or unit == "m" then
			local n = tonumber((string.gsub(num, ",", ".")));
			if n and n > 0 and (not best or abs(n - near) < abs(best - near)) then
				best = n;
			end
		end
	end
	if best and best >= near / 1.8 and best <= near * 1.8 then
		return best;
	end
	return nil;
end
local tipSeen = {};
function TL.TipsChanged()
	local changed = false;
	for i = 1, getn(owned) do
		local def = owned[i];
		local t = TipText(def);
		if t ~= tipSeen[def.id] then
			tipSeen[def.id] = t;
			changed = true;
		end
	end
	return changed;
end

-- The area stat ("+12%") as a factor.
local function ReadArea()
	local rs = AZS_RUNSTATS;
	local v = type(rs) == "table" and rs.area;
	if v == nil then
		return 1;
	end
	local n = tonumber(v) or tonumber((string.gsub(tostring(v), "[^%d%.%-]", "")));
	if not n then
		return 1;
	end
	return max(0.1, 1 + n / 100);
end

-- The skill's area factor as the game works it out: 1 plus every area line, the run's area stat among
-- them (with Area stat in the settings on), all added.
function TL.AreaFactor(def)
	local f = def.grown or 1;
	if Saved().areaStat then
		f = f + (have.area - 1);
	end
	return max(0.1, f);
end

local function Refresh(now)
	have.at = now;
	have.spellsT, have.statsT, have.armorT, have.gearT, have.powersT = AZS_SPELLS, AZS_RUNSTATS, AZS_ARMOR, AZS_GEAR, AZS_POWERS;
	local sp = have.spells;
	for k in pairs(sp) do
		sp[k] = nil;
	end
	local list = AZS_SPELLS;
	if type(list) == "table" then
		for i = 1, getn(list) do
			local s = list[i];
			if type(s) == "table" and s.key and (tonumber(s.rank) or 1) > 0 then
				sp[tostring(s.key)] = s;
			end
		end
	end
	local class = HeroClass();
	ReadTalents(class);
	ReadSets();
	have.gear = type(AZS_GEAR) == "table" and AZS_GEAR or {};
	have.area = ReadArea();
	ReadCards();
	for i = getn(owned), 1, -1 do
		owned[i] = nil;
	end
	for i = getn(ranges), 1, -1 do
		ranges[i] = nil;
	end
	needLog = false;
	for i = 1, getn(TL.defs) do
		local def = TL.defs[i];
		local yes;
		if def.range then
			-- a spell's range ring: while it's in your spells (a set's: while you wear it)
			if (def.anyClass or def.class == class) and (not def.spell or sp[def.spell] ~= nil)
				and (not def.own or Owns(def.own)) then
				table.insert(ranges, def);
			end
		elseif def.own then
			yes = Owns(def.own);
		else
			yes = def.spell and sp[def.spell] ~= nil;
		end
		if yes then
			table.insert(owned, def);
			if def.on == "hit" or def.on == "tick" or def.on == "kill" or def.on == "heal" then
				needLog = true;
			end
			def.grown = Grow(def);
			-- the game's own size for it, from its tooltip (nil: not told, or no figure near ours)
			local worked = (def.size or 8) * TL.AreaFactor(def);
			def.tipSize = (def.group == "Spells") and TL.TipSize(TipText(def), worked) or nil;
			local f = def.follows;
			if type(f) == "table" then
				def.followNow = false;
				for j = 1, getn(f) do
					if SetOn(f[j].set, f[j].pieces, f[j].tier, f[j].sclass) then
						def.followNow = true;
					end
				end
			else
				def.followNow = f and true or false;
			end
		end
	end
	if TL.Sweep then
		TL.Sweep(now);
	end
	if TL.WatchCasts then
		TL.WatchCasts();
	end
	local cfg = LW.Settings and LW.Settings();
	if TL.Listen then
		TL.Listen(needLog and cfg and cfg.tele and not Saved().hidden);
	end
end
TL.Refresh = Refresh;

-- Its size now, in yards. Grown by its skill it may reach 200 yd; your own size stops at 100.
TL.MAX_GROWN = 200;
local function SizeOf(def, st)
	if def.range then
		-- yours to set, with no upper limit (and no talents or area stat)
		return max(0.5, tonumber(st.length) or def.size or 30);
	end
	local L = tonumber(st.length) or 0;
	if L > 0 then
		return min(100, L);
	end
	return TL.AutoSize(def);
end
TL.SizeOf = SizeOf;

-- Its size as the game works it out, whatever size of your own is set: the game's own figure where
-- its tooltip gives one, otherwise its base size times its area factor (AreaFactor).
function TL.AutoSize(def)
	if def.range then
		return def.size or 30;
	end
	if def.tipSize then
		return min(TL.MAX_GROWN, def.tipSize);
	end
	return min(TL.MAX_GROWN, (def.size or 8) * TL.AreaFactor(def));
end

-- ─── the clock: it stands still while the run does (level-up choices, pauses) ───────────────────

local clock, lastNow = 0, nil;
local function Playing()
	return type(AZS_GetPhase) == "function" and AZS_GetPhase() == "playing";
end

-- ─── your hero: where it stood lately (a ground spell goes down where you stood as it went off) ─

local trail = { n = 0, i = 0 };
local TRAIL = 80;
local hero = { x = nil, y = nil, z = nil, h = 0 };
TL.hero = hero;

-- Which way you face, in radians (0 north, as GetPlayerFacing). AZS_UnitWorldPosition's 4th value
-- is the unit's height, not its facing. GetPlayerFacing first (the game's own API reads it so),
-- then AZS_RUN.pf; the compat file's stand-in GetPlayerFacing only ever says 0, so a 0 that never
-- changes gives way to the way you last walked.
local face = { real = false, pfReal = false, mx = nil, my = nil, walk = nil };
local function HeroFacing()
	local f = type(GetPlayerFacing) == "function" and tonumber(GetPlayerFacing()) or nil;
	if f and f ~= 0 then
		face.real = true;
	end
	if f and face.real then
		return f;
	end
	local pf = type(AZS_RUN) == "table" and tonumber(AZS_RUN.pf) or nil;
	if pf and pf ~= 0 then
		face.pfReal = true;
	end
	if pf and face.pfReal then
		return pf;
	end
	return face.walk or f or pf or 0;
end

local function ReadHero(now)
	hero.x, hero.y, hero.z = nil, nil, nil;
	if type(AZS_UnitWorldPosition) == "function" then
		local x, y, z = AZS_UnitWorldPosition("player");
		hero.x, hero.y, hero.z = tonumber(x), tonumber(y), tonumber(z);
	end
	if not (hero.x and hero.y) and LW.ReadHero and LW.ReadHero() then
		local s = LW.state.hero;
		hero.x, hero.y, hero.z = s.x, s.y, s.z;
	end
	if not (hero.x and hero.y) then
		return false;
	end
	-- the ground under you (kept through a jump), so rings round you and spots laid where you stood
	-- stay on the ground; hero.rz: your own height
	hero.rz = hero.z or 0;
	hero.z = (LW.GroundZ and LW.GroundZ(hero, hero.z)) or hero.z or 0;
	-- the way you walk (for a client with no facing of its own)
	if not face.mx then
		face.mx, face.my = hero.x, hero.y;
	else
		local dx, dy = hero.x - face.mx, hero.y - face.my;
		if dx * dx + dy * dy > 0.36 then
			face.walk = math.atan2(dy, dx);
			face.mx, face.my = hero.x, hero.y;
		end
	end
	hero.h = HeroFacing();
	local last = trail[trail.i];
	if not last or now - last.t >= 0.05 then
		trail.i = trail.i % TRAIL + 1;
		local e = trail[trail.i] or {};
		trail[trail.i] = e;
		e.t, e.x, e.y, e.z = now, hero.x, hero.y, hero.z;
		trail.n = min(TRAIL, trail.n + 1);
	end
	return true;
end

-- Where you stood at `at` (the nearest place kept).
local function HeroAt(at)
	local best, bd;
	for k = 1, trail.n do
		local e = trail[k];
		local d = abs(e.t - at);
		if not bd or d < bd then
			best, bd = e, d;
		end
	end
	if best then
		return best.x, best.y, best.z;
	end
	return hero.x, hero.y, hero.z;
end

-- ─── cooldowns: the first addon's tracker (Core.lua UpdateCooldowns), as it was ─────────────────

local cds = {};         -- spell key -> { left, max, castAt, sureAt, up, down, lineCd, lineAt, armed, guessed, waits }
local hitCast, freeCast = {}, {}; -- the casts the hits show (see "casts the hits show", below)
TL.cds = cds;
local lastLine, lastRun;
local casts = {};       -- spell key -> the last cast handed on (OnCast)

local OnCast;           -- below

local EMPTY, SEEN = {}, {};
local function UpdateCooldowns(now, dt, playing)
	local run = type(AZS_ZONE) == "table" and AZS_ZONE.run or nil;
	if run ~= lastRun then
		lastRun = run;
		for k in pairs(cds) do
			cds[k] = nil;
		end
		lastLine = nil;
		TL.NewRun();
	end
	local stamp = AZS_SPELLS_AT or AZS_SPELLS_UPDATED;
	if stamp and stamp ~= lastLine then
		lastLine = stamp;
		local list = type(AZS_SPELLS) == "table" and AZS_SPELLS or EMPTY;
		local seen = SEEN;
		for k in pairs(seen) do
			seen[k] = nil;
		end
		-- when the line came (AZS_SPELLS_AT is GetTime() as it came)
		local came = tonumber(stamp) or now;
		if came > now + 1 or came < now - 30 then
			came = now;
		end
		for i = 1, getn(list) do
			local e = list[i];
			local cd, mx = tonumber(e.cd), tonumber(e.cdmax);
			if e.key and cd and mx and mx > 0 and (tonumber(e.rank) or 1) > 0 then
				local key = tostring(e.key);
				seen[key] = true;
				local c = cds[key];
				if not c then
					c = { up = 0, down = 0 };
					cds[key] = c;
				end
				-- which way cd runs (down: time left, the usual; up: time gone); only two lines well
				-- inside the cooldown, less than half a cooldown apart, tell
				if c.lineCd and now - c.lineAt < 1.5 and now - c.lineAt >= 0.2 and now - c.lineAt <= 0.45 * mx - 0.2
					and min(cd, c.lineCd) >= 0.5 and abs(cd - c.lineCd) >= 0.15 then
					local d, t = cd - c.lineCd, now - c.lineAt;
					if d < -0.02 and abs(-d - t) < 0.3 then
						c.down = c.down + 1;
					elseif d > 0.02 and abs(d - t) < 0.3 then
						c.up = c.up + 1;
					end
				end
				c.lineCd, c.lineAt = cd, now;
				local left = cd;
				if c.up > c.down + 3 then
					left = mx - cd;
				end
				-- the time left now, not when the line came
				left = max(0, left - max(0, now - came));
				-- (1.39: from a third of its cooldown, not a half: cooldown cuts can take a good share
				-- of it off before the line comes)
				if c.left and left > c.left + 0.25 and left >= 0.3 * mx then
					-- the cooldown started again: a cast (unless the local clock already called it);
					-- it went off when the line came, less what the cooldown shows run already
					c.sureAt = came - min(1, max(0, mx - left - max(0, now - came)));
					if not c.castAt or now - c.castAt > max(0.4, 0.5 * mx) or c.guessed then
						c.castAt = now;
					end
					c.lineCast = now;
					if c.guessed then
						c.waits = true;
					end
					c.armed, c.guessed = true, nil;
				elseif c.guessed and left >= c.max - (now - c.guessed) - 0.5 then
					-- the local clock's cast was right
					c.lineCast, c.guessed = c.guessed, nil;
					c.sureAt = came - min(1, max(0, mx - left - max(0, now - came)));
				elseif c.guessed and now - c.guessed > 0.3 then
					-- it wasn't: this spell waits for enemies once ready; only the line says when
					c.waits, c.guessed = true, nil;
					left = 0;
				elseif c.left and c.left <= 0.05 and left < 0.5 * mx then
					-- ready and waiting for an enemy in reach: the line's short retries don't count
					left = 0;
				end
				c.left, c.max, c.seen = left, mx, now;
			end
		end
		for key in pairs(cds) do
			if not seen[key] then
				cds[key] = nil;
			end
		end
	end
	if playing then
		for key, c in pairs(cds) do
			if c.left then
				local before = c.left;
				c.left = c.left - dt;
				if before > 0 and c.left <= 0 and c.armed and not c.waits
					and (not c.guessed or c.lineAt < c.guessed) then
					-- ready after a cast: most spells go off again at once
					c.castAt, c.guessed = now, now;
					c.left = c.left + c.max;
				elseif c.left < 0 then
					c.left, c.armed = 0, false;
				end
			end
		end
	end
	-- a cast the line shows (not one the local clock only guessed) goes on to the spots and bursts
	for key, c in pairs(cds) do
		if c.sureAt and c.sureAt ~= casts[key] and now - c.sureAt < 2 then
			casts[key] = c.sureAt;
			-- (1.39: not when its own hits already set that cast off)
			local h = hitCast[key];
			if not (h and h.at and h.at > now - 1.5) then
				OnCast(key, c.sureAt, now);
			end
		end
	end
end

-- ─── spots and bursts ─────────────────────────────────────────────────────────────────────────

local spots = {};       -- def id -> list of { at (clock), x, y, z }
local rings = {};       -- def id -> list of { at (clock), x, y, z }
local lastFire = {};    -- def id -> clock of its last burst
local lines = {};       -- def id -> list of strips: { at (clock), x, y, z, ang, h (the cast's hits), hAt } or a
                        -- path { at, x, y, z, x2, y2, z2 } (1.39.01)
local linkPrev = {};    -- def id -> the last cast a path starts from: { at (clock), x, y, z }
TL.spots, TL.rings, TL.lines = spots, rings, lines;
local MAX_RINGS = 64;

local function Push(store, id, at, x, y, z, cap)
	local list = store[id];
	if not list then
		list = {};
		store[id] = list;
	end
	if getn(list) >= cap then
		table.remove(list, 1);
	end
	table.insert(list, { at = at, x = x, y = y, z = z });
end

-- A burst of `def` at (x, y, z), at most one per its gap.
local function Fire(def, x, y, z)
	if not (x and y) then
		return;
	end
	local gap = def.gap or 0.1;
	local last = lastFire[def.id];
	if last and clock - last < gap and clock >= last then
		return;
	end
	lastFire[def.id] = clock;
	Push(rings, def.id, clock, x, y, z or hero.z or 0, MAX_RINGS);
end
TL.Fire = Fire;

-- (1.39.02) A strip into lines[def.id].
local function PushLine(def, e)
	local list = lines[def.id];
	if not list then
		list = {};
		lines[def.id] = list;
	end
	if getn(list) >= 8 then
		table.remove(list, 1);
	end
	table.insert(list, e);
end

-- (1.39.02) The enemies round you (AZS_WorldUnits), for where a beast is sent: the nearest one within
-- `reach`, and the middle of the largest group (the most enemies within `radius` of one of them).
local function Enemies()
	return LW.WorldUnits();
end
local function NearestPoint(reach)
	local units = Enemies();
	if not (units and hero.x) then
		return nil;
	end
	local bd, bx, by;
	for i = 1, getn(units) do
		local u = units[i];
		local x, y = tonumber(u.x), tonumber(u.y);
		if x and y and not u.player then
			local d = (x - hero.x) ^ 2 + (y - hero.y) ^ 2;
			if d <= reach * reach and (not bd or d < bd) then
				bd, bx, by = d, x, y;
			end
		end
	end
	return bx, by;
end
local function DensestPoint(reach, radius)
	local units = Enemies();
	if not (units and hero.x) then
		return nil;
	end
	local pts = {};
	for i = 1, getn(units) do
		local u = units[i];
		local x, y = tonumber(u.x), tonumber(u.y);
		if x and y and not u.player and (x - hero.x) ^ 2 + (y - hero.y) ^ 2 <= reach * reach then
			table.insert(pts, { x, y });
		end
	end
	local best, bx, by = 0, nil, nil;
	for i = 1, getn(pts) do
		local n, sx, sy = 0, 0, 0;
		for j = 1, getn(pts) do
			if (pts[j][1] - pts[i][1]) ^ 2 + (pts[j][2] - pts[i][2]) ^ 2 <= radius * radius then
				n, sx, sy = n + 1, sx + pts[j][1], sy + pts[j][2];
			end
		end
		if n > best then
			best, bx, by = n, sx / n, sy / n;
		end
	end
	return bx, by;
end
TL.NearestPoint, TL.DensestPoint = NearestPoint, DensestPoint;

local seqN, seqOff = {}, {}; -- spell key -> its casts this run; the turn the game is on, as its beasts' hits showed
TL.seqN, TL.seqOff = seqN, seqOff;

-- Whether `def` (one of a spell's beasts called in turn) is called by the spell's latest cast.
local function OnTurn(def, key)
	if not def.seq then
		return true;
	end
	local of = tonumber(def.of) or 1;
	return ((seqN[key] or 1) - 1 + (seqOff[key] or 0)) % of + 1 == def.seq;
end
TL.OnTurn = OnTurn;

-- What a cast sets off: a ground spell's spot where you stood, a burst round you.
OnCast = function(key, at, now, free)
	if not free then
		seqN[key] = (seqN[key] or 0) + 1;
	end
	-- the enemy it struck, from its first hits (the nearest within 30 yd when none placed it)
	local hc = hitCast[key];
	local tx, ty;
	if hc and hc.at == at and hc.tx then
		tx, ty = hc.tx, hc.ty;
	end
	for i = 1, getn(owned) do
		local def = owned[i];
		if def.spell == key and (not def.seq or (not free and OnTurn(def, key))) then
			if def.shape == "ground" then
				local x, y, z = HeroAt(at);
				if x then
					Push(spots, def.id, clock - max(0, now - at), x, y, z, 16);
				end
			elseif def.shape == "burst" and def.on == "cast" and not free then
				if def.at == "target" then
					if not tx then
						tx, ty = NearestPoint(30);
					end
					Fire(def, tx, ty, hero.z);
				else
					Fire(def, hero.x, hero.y, hero.z);
				end
			elseif def.shape == "line" and def.aim and not free then
				-- (1.39.02) a beast's path: through your target or the largest group, or straight ahead
				local x, y, z = HeroAt(at);
				if x then
					local ax, ay;
					if def.aim == "group" then
						ax, ay = DensestPoint(30, 10);
					end
					if def.aim ~= "ahead" and not ax then
						ax, ay = tx, ty;
						if not ax then
							ax, ay = NearestPoint(30);
						end
					end
					local ang = hero.h or 0;
					if ax and (ax - x) ^ 2 + (ay - y) ^ 2 > 0.01 then
						ang = math.atan2(ay - y, ax - x);
					end
					if def.aim == "ahead" or not ax then
						ax, ay = x, y;
					end
					PushLine(def, { at = clock - max(0, now - at), x = ax, y = ay, z = z or hero.z or 0, ang = ang,
						fixed = true, center = def.center and def.aim ~= "ahead" and ax ~= x });
				end
			elseif def.shape == "line" and def.link then
				-- a path: from the last cast's spot (while its seal lasts) to this one
				local x, y, z = HeroAt(at);
				if x then
					local t = clock - max(0, now - at);
					local pv = linkPrev[def.id];
					if pv and t - pv.at <= (def.seal or 8) and t >= pv.at then
						PushLine(def, { at = t, x = pv.x, y = pv.y, z = pv.z, x2 = x, y2 = y, z2 = z });
					end
					linkPrev[def.id] = { at = t, x = x, y = y, z = z };
				end
			elseif def.shape == "line" and not free then
				-- a wave from where you stood, the way the spell went (its hits say which way, as a cone's)
				local x, y, z = HeroAt(at);
				local h = hitCast[key];
				if x then
					PushLine(def, { at = clock - max(0, now - at), x = x, y = y, z = z or hero.z or 0,
						h = h, hAt = h and h.at == at and at or nil });
				end
			end
		end
	end
end

-- ─── the combat log: your hits, ticks, heals and kills ─────────────────────────────────────────

local Norm = LW.Norm;

-- def.by / def.byNames (and dot / dotNames) as sets, made once.
local function Set(def, ids, names, into)
	local s = def[into];
	if s == nil then
		s = false;
		if def[ids] or def[names] then
			s = {};
			for _, v in ipairs(def[ids] or {}) do
				s[tonumber(v)] = true;
			end
			for _, v in ipairs(def[names] or {}) do
				s[Norm(v)] = true;
			end
		end
		def[into] = s;
	end
	return s;
end

local function Matches(s, id, name)
	if not s then
		return true;
	end
	return (id and s[tonumber(id)]) or (name and s[Norm(name)]) or false;
end

local lastHit = {};     -- guid -> { at, id, name }
local dots = {};        -- guid -> { [id] = at, [normName] = at, any = at }
local died = {};        -- guid -> when its death counted
local DOT_KEEP = 4.5;
TL.lastHit, TL.dots = lastHit, dots;

local function Place(guid)
	local W = AZS_ApiWorld;
	if type(W) == "table" and type(W.UnitPlace) == "function" then
		local ok, p = pcall(W.UnitPlace, guid);
		if ok and type(p) == "table" and p.x and p.y then
			return tonumber(p.x), tonumber(p.y), tonumber(p.z);
		end
	end
	if type(AZS_UnitWorldPosition) == "function" then
		local x, y, z = AZS_UnitWorldPosition(guid);
		if x and y then
			return tonumber(x), tonumber(y), tonumber(z);
		end
	end
	return nil;
end

local function Mine(guid, flags)
	if type(UnitGUID) == "function" and guid and guid == UnitGUID("player") then
		return true;
	end
	flags = tonumber(flags);
	return flags ~= nil and flags % 2 == 1;
end

local function Dotted(guid, set, now)
	local d = dots[guid];
	if not d then
		return false;
	end
	if not set then
		return d.any and now - d.any < DOT_KEEP;
	end
	for k in pairs(set) do
		local t = d[k];
		if t and now - t < DOT_KEEP then
			return true;
		end
	end
	return false;
end

local function Kill(guid, now, id, name)
	if not guid or (died[guid] and now - died[guid] < 2) then
		return;
	end
	died[guid] = now;
	local hit = lastHit[guid];
	if not id and hit and now - hit.at < 2 then
		id, name = hit.id, hit.name;
	end
	local x, y, z;
	for i = 1, getn(owned) do
		local def = owned[i];
		if def.shape == "burst" and def.on == "kill" then
			local by = Set(def, "by", "byNames", "bySet");
			local ok;
			if def.dotted then
				ok = Dotted(guid, by or nil, now);
			else
				ok = Matches(by, id, name);
			end
			if ok then
				if not x then
					x, y, z = Place(guid);
				end
				Fire(def, x, y, z);
			end
		end
	end
	lastHit[guid], dots[guid] = nil, nil;
end

local DAMAGE = { SPELL_DAMAGE = true, RANGE_DAMAGE = true, SPELL_PERIODIC_DAMAGE = true, SWING_DAMAGE = true,
	DAMAGE_SHIELD = true, DAMAGE_SPLIT = true };
local HEAL = { SPELL_HEAL = true, SPELL_PERIODIC_HEAL = true };


-- Forgets enemies not hit lately (once a second, from Refresh).
local function Sweep(now)
	for g, h in pairs(lastHit) do
		if now - h.at > 5 then
			lastHit[g] = nil;
		end
	end
	for g, d in pairs(dots) do
		if not d.any or now - d.any > 6 then
			dots[g] = nil;
		end
	end
	for g, at in pairs(died) do
		if now - at > 3 then
			died[g] = nil;
		end
	end
end
TL.Sweep = Sweep;

local function OnLog(...)
	if not needLog then
		return;
	end
	local _, sub, srcGUID, _, srcFlags, dstGUID, _, dstFlags = ...;
	local now = GetTime();
	if sub == "UNIT_DIED" then
		local hit = dstGUID and lastHit[dstGUID];
		if hit and now - hit.at < 2 then
			Kill(dstGUID, now);
		end
		return;
	end
	if not Mine(srcGUID, srcFlags) then
		return;
	end
	if sub == "PARTY_KILL" then
		Kill(dstGUID, now);
		return;
	end
	if DAMAGE[sub] then
		local id, name, amount, overkill;
		if sub == "SWING_DAMAGE" then
			amount, overkill = select(9, ...);
		else
			id, name = select(9, ...);
			amount, overkill = select(12, ...);
		end
		if not dstGUID or Mine(dstGUID, dstFlags) then
			return;
		end
		local h = lastHit[dstGUID];
		if not h then
			h = {};
			lastHit[dstGUID] = h;
		end
		h.at, h.id, h.name = now, id, name;
		local tick = sub == "SPELL_PERIODIC_DAMAGE";
		if tick then
			local d = dots[dstGUID];
			if not d then
				d = {};
				dots[dstGUID] = d;
			end
			d.any = now;
			if id then
				d[tonumber(id) or id] = now;
			end
			if name then
				d[Norm(name)] = now;
			end
		end
		local x, y, z;
		for i = 1, getn(owned) do
			local def = owned[i];
			if def.shape == "line" and def.on == "hit" and not tick then
				-- (1.39.02) a shot that pierces: its lane behind the enemy it struck, the way it flew
				local by = Set(def, "by", "byNames", "bySet");
				if Matches(by, id, name) and (not by or id or name) then
					if not x then
						x, y, z = Place(dstGUID);
					end
					local last = lastFire[def.id];
					if x and hero.x and not (last and clock - last < (def.gap or 0.3) and clock >= last) then
						lastFire[def.id] = clock;
						local dx, dy = x - hero.x, y - hero.y;
						local ang = (dx * dx + dy * dy > 0.01) and math.atan2(dy, dx) or (hero.h or 0);
						PushLine(def, { at = clock, x = x, y = y, z = z or hero.z or 0, ang = ang, fixed = true });
					end
				end
			elseif def.shape == "burst" and (def.on == "hit" or (tick and def.on == "tick")) then
				local by = Set(def, "by", "byNames", "bySet");
				if Matches(by, id, name) and (not by or id or name)
					and (not def.dot or Dotted(dstGUID, Set(def, "dot", "dotNames", "dotSet"), now)) then
					if not x then
						x, y, z = Place(dstGUID);
					end
					Fire(def, x, y, z);
				end
			end
		end
		if tonumber(overkill) and tonumber(overkill) > 0 then
			Kill(dstGUID, now, id, name);
		end
	elseif HEAL[sub] then
		for i = 1, getn(owned) do
			local def = owned[i];
			if def.shape == "burst" and def.on == "heal" then
				Fire(def, hero.x, hero.y, hero.z);
			end
		end
	end
end
TL.OnLog = OnLog;

-- The combat log is read only while a telegraph you have needs it (a busy run sends a great many
-- lines; each one read costs a call into this addon).
local events = CreateFrame("Frame");
local listening = false;
function TL.Listen(on)
	if on and not listening then
		events:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED");
	elseif listening and not on then
		events:UnregisterEvent("COMBAT_LOG_EVENT_UNFILTERED");
	end
	listening = on and true or false;
end
TL.Listening = function() return listening; end
events:SetScript("OnEvent", function(_, event, ...)
	if event == "COMBAT_LOG_EVENT_UNFILTERED" then
		OnLog(...);
	end
end);

-- ─── shields: one that goes before its time broke (AZS_BUFFS) ──────────────────────────────────

local shields = {};     -- def id -> { up, endsAt }
local buffLine, buffAt;

local function UpdateShields(now)
	local stamp = AZS_BUFFS_UPDATED;
	if stamp ~= buffLine then
		buffLine, buffAt = stamp, now;
	end
	local list = type(AZS_BUFFS) == "table" and AZS_BUFFS or EMPTY;
	for i = 1, getn(owned) do
		local def = owned[i];
		if def.shape == "burst" and def.on == "shield" then
			local set = Set(def, "by", "byNames", "bySet");
			local s = shields[def.id];
			if not s then
				s = {};
				shields[def.id] = s;
			end
			local up, ends = false, nil;
			for k = 1, getn(list) do
				local b = list[k];
				if type(b) == "table" and Matches(set, b.spell, b.name) then
					up = true;
					local left = tonumber(b.left);
					if left and left > 0 and buffAt then
						ends = buffAt + left;
					end
				end
			end
			if s.up and not up and not (s.endsAt and now > s.endsAt - 0.5) then
				Fire(def, hero.x, hero.y, hero.z);
			end
			s.up = up;
			if up then
				s.endsAt = ends;
			end
		end
	end
end

-- ─── the nearest enemy (cones aimed at it, by the Aim setting) ─────────────────────────────────

local nearest = { at = -1 };
local function NearestAngle(now)
	if now - nearest.at >= 0.1 then
		nearest.at = now;
		nearest.ang = nil;
		local units = LW.WorldUnits();
		if type(units) == "table" and hero.x then
			local bd;
			for i = 1, getn(units) do
				local u = units[i];
				local x, y = tonumber(u.x), tonumber(u.y);
				if x and y and not u.player then
					local dx, dy = x - hero.x, y - hero.y;
					local d = dx * dx + dy * dy;
					if not bd or d < bd then
						bd, nearest.ang = d, math.atan2(dy, dx);
					end
				end
			end
		end
	end
	return nearest.ang;
end

-- ─── Test: three seconds of a telegraph as its settings have it ────────────────────────────────

local preview = {};     -- def id -> when its test ends (GetTime)
TL.preview = preview;

function TL.Test(def)
	preview[def.id] = GetTime() + 3;
end

-- ─── the drawing ──────────────────────────────────────────────────────────────────────────────

local HH = {};          -- the frame round the hero
local FH = {};          -- a frame round a ground point (built only when its shape is laid again)

-- Keys for the shapes kept from frame to frame (Draw.lua D.Keep): one per telegraph and part.
local function KeyOf(def, k)
	local keys = def.keys;
	if not keys then
		keys = {};
		def.keys = keys;
	end
	local key = keys[k];
	if not key then
		key = { def = def, k = k };
		keys[k] = key;
	end
	return key;
end

-- ─── casts the hits show: when a spell really went off, and which way ───────────────────────────
-- The game's combat text feed (AZS_GetCombatTextEvents) lists your hits as they land, each with its
-- spell, the enemy struck and (on this server) where the hit came from: "cast" (the spell itself),
-- "echo" or "double" (a free cast of it), "copy" (one more of it), or "talent", "set", "jewel" (some
-- other effect that does a share of its damage, like a set's rings). 1.39: a cast's hits come close
-- together, so a hit more than HIT_GAP after the spell's last one starts a new cast, however soon
-- after the last cast (cooldown cuts from sets and talents can make it much sooner than its listed
-- cooldown); free casts are kept apart, each its own flash; hits from other effects, ticks over time
-- and your pets' hits aren't the spell's own cast and are left out. The spell list's line is the
-- other way to see a cast (late, but never a guess): it counts when no hit already did.

-- hitCast: spell key -> the spell's own casts { at, last, ang, n, vx, vy, hx, hy, face, near, count };
-- freeCast: its free casts (echo, double, copy), the same (both declared with cds, above)
local hitSeen = {};     -- spell key -> when the feed last showed one of its hits
local castBySid, castByName, groundKey = {}, {}, {};
local srcSeq = {};      -- a beast's name -> { spell, seq, of } (1.39.02)
local setRow = {};      -- a set effect's meter line (lower case) -> { key = its spell, wave = a wave's }: logged only (/lairs tele feed)
local feed = { cursor = nil, on = false, want = false };
local aimScore = { facing = 0, nearest = 0 };
TL.hitCast, TL.freeCast, TL.hitSeen, TL.aimScore = hitCast, freeCast, hitSeen, aimScore;
TL.ORIGIN = { cast = "own", spell = "own", echo = "free", double = "free", copy = "free" };

local function AngDiff(a, b)
	local d = (a - b) % (2 * PI);
	if d > PI then
		d = 2 * PI - d;
	end
	return d;
end

-- The gap between two hits that splits casts: a third of its cooldown, from 0.3 to 0.6 s.
local function HitGap(key)
	local c = cds[key];
	return max(0.3, min(0.6, 0.3 * (c and c.max or 0)));
end
TL.HitGap = HitGap;

-- A hit of `key` at `at` (free: from a free cast). True when it started a new cast.
local function OnHit(key, at, guid, now, free, tick)
	local store = free and freeCast or hitCast;
	local h = store[key];
	if not h then
		h = { n = 0, count = 0 };
		store[key] = h;
	end
	hitSeen[key] = now;
	local fresh = false;
	if groundKey[key] then
		-- a ground spell's ticks run on for its whole time: one spot for each of its times at most
		local dur = groundKey[key];
		if not h.at or at - h.at >= max(1, 0.8 * dur) or at < h.at then
			h.at, fresh = at, true;
			h.count = (h.count or 0) + 1;
		end
		h.last = at;
		return fresh;
	end
	local c = cds[key];
	local new;
	if tick then
		-- a tick of a channel or a spell that burns on: they come one after another all through it,
		-- so a new cast only well into its cooldown (as before 1.39)
		new = not h.at or at < h.at or at - h.at >= max(0.4, 0.6 * (c and c.max or 0));
	else
		new = not h.at or at < h.at or (h.tick and at - h.at >= 0.25) or (at - (h.last or -1e9) > HitGap(key) and at - h.at >= 0.25);
	end
	h.tick = tick and true or nil;
	if new then
		h.at, h.n, h.vx, h.vy, h.ang, h.tx, h.ty = at, 0, 0, 0, nil, nil, nil;
		h.hx, h.hy = HeroAt(at);
		h.face, h.near = hero.h, NearestAngle(now);
		h.count = (h.count or 0) + 1;
		fresh = true;
	end
	h.last = max(h.last or at, at);
	if h.n < 6 and at - h.at < 0.3 and guid and h.hx then
		local x, y = Place(guid);
		if x then
			local dx, dy = x - h.hx, y - h.hy;
			local d = sqrt(dx * dx + dy * dy);
			if not h.tx then
				h.tx, h.ty = x, y;
			end
			if d > 0.5 then
				h.vx, h.vy, h.n = h.vx + dx / d, h.vy + dy / d, h.n + 1;
				h.ang = math.atan2(h.vy, h.vx);
				if h.n == 1 and h.face and h.near and not free then
					-- which guess would have pointed it right: learnt for Cones point: Auto
					local ef, en = AngDiff(h.ang, h.face), AngDiff(h.ang, h.near);
					if en + 0.15 < ef then
						aimScore.nearest = aimScore.nearest + 1;
					elseif ef + 0.15 < en then
						aimScore.facing = aimScore.facing + 1;
					end
				end
			end
		end
	end
	return fresh;
end
TL.OnHit = OnHit;

-- Whose a hit is, by its origin: "own" (the spell's own cast), "free" (a free cast), or nil (another
-- effect's share: not a cast of this spell's shape). The feed holds only your
-- own hits and your pets' (its source isn't checked: the game may strike for you from a stand-in).
local function HitKind(e)
	if e.origin == nil then
		return "own"; -- an older server: no origins told
	end
	return TL.ORIGIN[tostring(e.origin)];
end
TL.HitKind = HitKind;

-- (1.39.04) The last feed events for your watched spells, as they came (/lairs tele feed), for a
-- report from the game: what the server says of each hit.
-- Only what each says is kept, in rows used again; TL.Feed writes them out when asked.
local feedLog, FEEDLOG = {}, 40;
local feedN = 0; -- how many came in all (row (n - 1) % FEEDLOG + 1 holds the nth)
function TL.LogEvent(e, now)
	if type(e) ~= "table" then
		return;
	end
	local sid = tonumber(e.spellId);
	local watched = (sid and castBySid[sid]) or (e.abilityName and castByName[Norm(e.abilityName)])
		or (e.meterSource and setRow[string.lower(tostring(e.meterSource))]);
	if not watched then
		return;
	end
	feedN = feedN + 1;
	local i = (feedN - 1) % FEEDLOG + 1;
	local l = feedLog[i];
	if not l then
		l = {};
		feedLog[i] = l;
	end
	l.ago, l.kind, l.spellId, l.abilityName, l.meterSource = (tonumber(e.at) or now) - now, e.kind, e.spellId, e.abilityName, e.meterSource;
	l.origin, l.count, l.periodic, l.sourceName = e.origin, e.count, e.periodic, e.sourceName;
end
local function FeedLine(e)
	return string.format("%+.2f s %s %s%s%s%s%s%s%s", e.ago, tostring(e.kind),
		tostring(e.spellId), e.abilityName and (" '" .. tostring(e.abilityName) .. "'") or "",
		e.meterSource and (" line '" .. tostring(e.meterSource) .. "'") or "", e.origin and (" origin " .. tostring(e.origin)) or "",
		e.count and (" count " .. tostring(e.count)) or "", e.periodic and " tick" or "",
		e.sourceName and (" from '" .. tostring(e.sourceName) .. "'") or "");
end

local function ReadFeed(now)
	if not feed.want or type(AZS_GetCombatTextEvents) ~= "function" then
		feed.on = false;
		return;
	end
	feed.on = true;
	for _ = 1, 4 do
		local r = LW.HitsAfter(feed.cursor);
		if not r then
			feed.on = false;
			return;
		end
		if r.cursor ~= nil then
			feed.cursor = r.cursor;
		end
		local evs = r.events;
		if type(evs) == "table" then
			for i = 1, getn(evs) do
				local e = evs[i];
				TL.LogEvent(e, now);
				local beast = e.kind == "damage" and e.sourceName and srcSeq[Norm(e.sourceName)];
				if beast then
					-- (1.39.02) one of a spell's beasts striking: the game's turn is that beast's (its next
					-- cast calls the next one), and its hits are no cast of the spell
					local n = seqN[beast.spell] or 1;
					seqOff[beast.spell] = (beast.seq - 1 - (n - 1)) % beast.of;
				elseif e.kind == "damage" then
					local key = (e.spellId and castBySid[tonumber(e.spellId)]) or (e.abilityName and castByName[Norm(e.abilityName)]);
					local at = tonumber(e.at) or now;
					local kind = key and HitKind(e);
					if kind and now - at < 1.5 then
						at = min(at, now);
						if groundKey[key] then
							-- a ground spell: its own casts come from the spell list (its ticks would blur
							-- them); a free one drops a spot where you stood
							if kind == "free" and OnHit(key, at, e.anchorId, now, true) then
								OnCast(key, at, now, true);
							end
						elseif OnHit(key, at, e.anchorId, now, kind == "free", e.periodic and true or false) then
							-- (not again when the spell list's line already set this cast off)
							local line = casts[key];
							if kind == "free" or not (line and abs(line - at) < 1.5) then
								OnCast(key, at, now, kind == "free");
							end
						end
					end
				end
			end
		end
		if not r.hasMore then
			return;
		end
	end
end

-- Which spells the feed watches (from Refresh): rings and cones round you, and ground spells (for
-- their free casts).
local function WatchCasts()
	for k in pairs(castBySid) do
		castBySid[k] = nil;
	end
	for k in pairs(castByName) do
		castByName[k] = nil;
	end
	for k in pairs(groundKey) do
		groundKey[k] = nil;
	end
	for k in pairs(srcSeq) do
		srcSeq[k] = nil;
	end
	for k in pairs(setRow) do
		setRow[k] = nil;
	end
	feed.want = false;
	for i = 1, getn(owned) do
		local def = owned[i];
		if def.spell and def.group == "Spells" and (def.shape == "cone" or def.shape == "circle" or def.shape == "ground") then
			feed.want = true;
			if def.sid then
				castBySid[tonumber(def.sid)] = def.spell;
			end
			castByName[Norm(def.name)] = def.spell;
			castByName[Norm((string.gsub(def.name, "%s*%b()", "")))] = def.spell;
			if def.shape == "ground" then
				groundKey[def.spell] = def.dur or 5;
			end
		elseif (def.shape == "line" or def.shape == "burst") and def.on == "cast" and def.spell and not def.link
			and (def.shape == "line" or def.seq) then
			for _, n in ipairs(def.src or {}) do
				srcSeq[Norm(n)] = { spell = def.spell, seq = def.seq, of = tonumber(def.of) or 1 };
			end

			-- (1.39.01) a set's wave: the spell that sends it is watched, for when and which way
			feed.want = true;
			for _, id in ipairs(def.by or {}) do
				castBySid[tonumber(id)] = castBySid[tonumber(id)] or def.spell;
			end
			for _, n in ipairs(def.byNames or {}) do
				castByName[Norm(n)] = castByName[Norm(n)] or def.spell;
			end
		end
	end
	for i = 1, getn(owned) do
		local def = owned[i];
		for _, n in ipairs(def.rows or {}) do
			setRow[string.lower(n)] = { key = def.spell, wave = def.shape == "line" };
		end
	end
end
TL.WatchCasts = WatchCasts;

local function Facing(now)
	local aim = Saved().aim;
	if aim == "nearest" or (aim == "auto" and aimScore.nearest >= aimScore.facing) then
		local a = NearestAngle(now);
		if a then
			return a;
		end
	end
	return hero.h or 0;
end

-- A telegraph round you (a ring or a cone): kept as it was when nothing changed.
local function DrawShape(def, st, now, R, alpha, p, since, k, ang)
	local key = KeyOf(def, k or 0);
	if def.shape == "cone" then
		local f = ang or Facing(now);
		local half = max(5, min(360, tonumber(st.angle) or 90)) * PI / 360;
		if D.KeepCone(key, HH, R, f - half, f + half, alpha, st, p, since) == false then
			D.TelCone(HH, R, f - half, f + half, st, 1, p, since);
			D.Done();
		end
	elseif D.KeepRing(key, HH, 0, 0, nil, R, alpha, st, p, since) == false then
		D.TelCircle(HH, 0, 0, R, st, 1, p, since);
		D.Done();
	end
end

-- A spot on the ground at the world point (x, y, z): at its own height, not yours.
local function DrawSpotAt(key, x, y, z, R, st, alpha, grow, age, now)
	local around = age and age < 0.4;
	if D.KeepRing(key, nil, x, y, z, R, alpha, st, grow, around and age or nil) == false then
		if D.Frame(FH, x, y, z, 6) then
			D.TelSpot(FH, 0, 0, R, st, 1, grow, age, now, false, false);
		end
		D.Done();
	end
end

-- A burst at the world point (x, y, z), at its own height: grows to its size as it fades. A quick
-- flash, so its ring is laid whole (D.thin).
local function DrawBurstAt(key, x, y, z, R, st, alpha, age)
	local flash = st.flash or 0.6;
	local r = R * (0.6 + 0.4 * age / flash);
	local a = alpha * (1 - age / flash);
	if D.KeepRing(key, nil, x, y, z, r, a, st) == false then
		if D.Frame(FH, x, y, z, 6) then
			D.thin = true;
			D.TelCircle(FH, 0, 0, r, st, 1, nil, nil);
			D.thin = nil;
		end
		D.Done();
	end
end

-- (1.39.01) A strip on the ground from the world point (x, y, z), L yd long the way ang points.
local function DrawRectAt(key, x, y, z, ang, L, hw, st, alpha, p, since)
	if not D.Frame(FH, x, y, z, 6) then
		return;
	end
	if D.KeepRect(key, FH, 0, 0, ang, L, hw, alpha, st, p, since) == false then
		D.TelRect(FH, 0, 0, ang, L, hw, st, 1, p, since);
		D.Done();
	end
end

-- One telegraph's test.
local function DrawTest(def, st, now, ends)
	local t = 3 - (ends - now);
	local alpha = min(1, (ends - now) / 0.5);
	local R = SizeOf(def, st);
	if def.shape == "burst" then
		local flash = st.flash or 0.6;
		for k = 0, 2 do
			local age = t - k * 0.8;
			if age >= 0 and age < flash then
				local a = k * 2.1;
				DrawBurstAt(KeyOf(def, 100 + k), hero.x + 8 * cos(a), hero.y + 8 * sin(a), hero.z, R, st, alpha, age);
			end
		end
	elseif def.shape == "ground" then
		local grow = st.durFill and min(1, t / 3) or nil;
		if def.followNow then
			local key = KeyOf(def, "test");
			if D.KeepRing(key, HH, 0, 0, nil, R, alpha, st, grow, t < 0.4 and t or nil) == false then
				D.TelSpot(HH, 0, 0, R, st, 1, grow, t, now, true, false);
				D.Done();
			end
		else
			local tp = def.testAt;
			if not tp or now - tp.t > 3.5 then
				tp = { t = now, x = hero.x + 6, y = hero.y + 3, z = hero.z };
				def.testAt = tp;
			end
			DrawSpotAt(KeyOf(def, "test"), tp.x, tp.y, tp.z, R, st, alpha, grow, t, now);
		end
	elseif def.shape == "line" then
		-- a wave every 1.5 s the way you face (a path: one from beside you to in front of you)
		local cycle = t - floor(t / 1.5) * 1.5;
		local hw = max(0.25, tonumber(st.wide) or tonumber(def.width) or 1) / 2;
		local f = hero.h or 0;
		if def.link then
			DrawRectAt(KeyOf(def, "test"), hero.x - 4 * cos(f), hero.y - 4 * sin(f), hero.z, f, 12, hw, st, alpha, nil, t);
		else
			local secs = tonumber(def.secs) or 0.5;
			DrawRectAt(KeyOf(def, "test"), hero.x, hero.y, hero.z, f, R, hw, st, alpha * (1 - cycle / 1.5),
				st.frontOn ~= false and min(1, cycle / max(0.1, secs)) or nil, cycle);
		end
	elseif st.mode == "cooldown" then
		local cycle = t - floor(t / 1.5) * 1.5;
		DrawShape(def, st, now, R, alpha, st.cdFill and cycle / 1.5 or nil, cycle, "test");
	else
		DrawShape(def, st, now, R, alpha, nil, t, "test");
	end
end

local held = {};        -- def id -> { at, ang }: a cone's way, held through its flash
-- When `key` last went off (GetTime), which way (a cone), and how it was seen: its own hits, a free
-- cast's hits, or the spell list's line (only when no hit of its own had shown that cast).
local function LastCast(key)
	local c = cds[key];
	local h, f = hitCast[key], freeCast[key];
	local at, ang, how;
	if h and h.at then
		at, ang, how = h.at, h.ang, "hit";
	end
	if f and f.at and (not at or f.at > at) then
		at, ang, how = f.at, f.ang, "free";
	end
	local line = c and c.lineCast;
	if line and not (h and h.at and h.at > line - 1.5 and h.at <= line + 0.5) and (not at or line > at) then
		at, ang, how = line, nil, "line";
	end
	return at, ang, how;
end
TL.LastCast = LastCast;

local function DrawCooldown(def, st, now, R)
	local c = def.spell and cds[def.spell];
	local h = def.spell and hitCast[def.spell];
	local at, ang = LastCast(def.spell);
	if st.mode == "cast" then
		-- a flash each time it went off (a free cast too): never the local clock's guess
		local flash = st.flash or 0.6;
		local since = at and now - at;
		if since and since >= 0 and since < flash then
			if def.shape == "cone" and not ang then
				-- no hit placed yet: where it points as it goes off, kept for the flash
				local hd = held[def.id];
				if not hd then
					hd = {};
					held[def.id] = hd;
				end
				if hd.at ~= at then
					hd.at, hd.ang = at, Facing(now);
				end
				ang = hd.ang;
			end
			DrawShape(def, st, now, R, 1 - since / flash, nil, st.pulseOn ~= false and since or nil, nil, ang);
		end
		return;
	end
	-- Always: the pulse at each cast (free ones too), the cooldown fill from its own last cast
	-- (the local clock's guess only when the feed isn't showing this spell's hits)
	local seen = hitSeen[def.spell];
	local castAt = not (seen and now - seen < 90) and c and c.castAt or nil;
	if at and (not castAt or at > castAt - 0.5) then
		castAt = at;
	end
	local since = castAt and now - castAt or nil;
	local p;
	if st.cdFill and c and c.max and c.max > 0 then
		local own = h and h.at;
		if own and now - own < c.max and (not c.lineCast or own > c.lineCast) then
			-- a cast its hits show that the spell list hasn't caught up with yet
			p = max(0, min(1, (now - own) / c.max));
		else
			p = max(0, min(1, 1 - (c.left or 0) / c.max));
		end
		if since and since < 0.25 then
			p = 0;
		end
	end
	DrawShape(def, st, now, R, 1, p, st.pulseOn ~= false and since or nil);
end

local function DrawSpots(def, st, now, R)
	local list = spots[def.id];
	if not list then
		return;
	end
	local dur = def.dur or 5;
	local c = def.spell and cds[def.spell];
	local running = st.uptime and c and c.max and dur >= c.max;
	local shown, most = 0, tonumber(st.most) or 0;
	for i = getn(list), 1, -1 do
		local s = list[i];
		local age = clock - s.at;
		if age > dur + 0.4 or age < -1 then
			table.remove(list, i);
		elseif most <= 0 or shown < most then
			shown = shown + 1;
			local alpha = age > dur and 1 - (age - dur) / 0.4 or 1;
			local grow = st.durFill and max(0, min(1, age / dur)) or nil;
			if def.followNow then
				-- it follows you: only the newest, round you
				if shown == 1 then
					local run = running and i == getn(list);
					local breath = run and st.fillOn ~= false and sin(now * 2 * PI / 3) * 60 or 0;
					if D.KeepRing(s, HH, 0, 0, nil, R, alpha, st, grow, age < 0.4 and age or nil, breath) == false then
						D.TelSpot(HH, 0, 0, R, st, 1, grow, age, now, true, run);
						D.Done();
					end
				end
			else
				DrawSpotAt(s, s.x, s.y, s.z or hero.z, R, st, alpha, grow, nil, now);
			end
		end
	end
end

local function DrawRings(def, st, now, R)
	local list = rings[def.id];
	if not list then
		return;
	end
	local flash = st.flash or 0.6;
	local shown, most = 0, tonumber(st.most) or 0;
	for i = getn(list), 1, -1 do
		local r = list[i];
		local age = clock - r.at;
		if age >= flash or age < -1 then
			table.remove(list, i);
		elseif most <= 0 or shown < most then
			shown = shown + 1;
			DrawBurstAt(r, r.x, r.y, r.z or hero.z, R, st, 1, max(0, age));
		end
	end
end

-- A set's waves and paths (shape "line").
local function DrawLines(def, st, now, R)
	local list = lines[def.id];
	if not list then
		return;
	end
	local flash = st.flash or 0.8;
	local hw = max(0.25, tonumber(st.wide) or tonumber(def.width) or 1) / 2;
	local secs = tonumber(def.secs) or 0;
	for i = getn(list), 1, -1 do
		local e = list[i];
		local age = clock - e.at;
		if age >= flash or age < -1 then
			table.remove(list, i);
		else
			age = max(0, age);
			local key = KeyOf(def, i);
			if e.x2 then
				local dx, dy = e.x2 - e.x, e.y2 - e.y;
				local L = sqrt(dx * dx + dy * dy);
				if L > 0.1 then
					DrawRectAt(key, e.x, e.y, ((e.z or 0) + (e.z2 or e.z or 0)) / 2, math.atan2(dy, dx), L, hw, st,
						min(1, (flash - age) / 0.5), nil, age);
				end
			else
				-- its way: from the cast's hits once they've placed it, otherwise held from its first frame
				local h = e.h;
				if e.fixed then
					-- (its way was settled when it was cast)
				elseif e.hAt and h and h.at == e.hAt and h.ang then
					e.ang = h.ang;
				elseif not e.ang then
					e.ang = Facing(now);
				end
				local p = st.frontOn ~= false and secs > 0 and min(1, age / secs) or nil;
				local x, y = e.x, e.y;
				if e.center then
					x, y = x - cos(e.ang) * R / 2, y - sin(e.ang) * R / 2;
				end
				DrawRectAt(key, x, y, e.z, e.ang, R, hw, st, 1 - age / flash, p, age);
			end
		end
	end
end

-- (1.39.04) A part that failed: said once in chat (each new error), kept for /lairs tele status.
TL.errors = {};
function TL.Report(part, err)
	local text = tostring(part) .. ": " .. tostring(err);
	if not TL.errors[text] then
		TL.errors[text] = 0;
		TL.lastError = text;
		if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
			DEFAULT_CHAT_FRAME:AddMessage("|cffffd100Lair Watch|r telegraphs: an error (the rest carry on): " .. text
				.. " (/lairs tele status)");
		end
	end
	TL.errors[text] = TL.errors[text] + 1;
end

local function DrawOne(def, st, now)
	local R = SizeOf(def, st);
	if def.shape == "ground" then
		DrawSpots(def, st, now, R);
	elseif def.shape == "burst" then
		DrawRings(def, st, now, R);
	elseif def.shape == "line" then
		DrawLines(def, st, now, R);
	else
		DrawCooldown(def, st, now, R);
	end
end

-- Every frame (LairWatch's DrawFrame, between D.Begin and D.Finish).
function TL.Frame()
	local cfg = LW.Settings and LW.Settings();
	local now = GetTime();
	local dt = lastNow and max(0, min(0.5, now - lastNow)) or 0;
	lastNow = now;
	local playing = Playing();
	if playing then
		clock = clock + dt;
	end
	local testing = next(preview) ~= nil;
	local on = cfg and cfg.tele and not Saved().hidden and type(AZS_GetPhase) == "function" and AZS_GetPhase() ~= nil;
	if not (on or testing) then
		return;
	end
	-- 1.38.01: a new hand of cards, spell bar or stats line is read the frame it comes (it used to
	-- wait for the once-a-second read, and a hand picked within that second was never seen)
	if AZS_CARDS ~= lastHand and type(AZS_CARDS) == "table" then
		ReadCards();
	end
	if AZS_SPELLS ~= have.spellsT or AZS_RUNSTATS ~= have.statsT or AZS_ARMOR ~= have.armorT or AZS_GEAR ~= have.gearT
		or AZS_POWERS ~= have.powersT or TL.TipsChanged() then
		have.at = -1e9;
	end
	if now - have.at >= 1 or now < have.at then
		Refresh(now);
	end
	if not ReadHero(now) then
		return;
	end
	if on then
		-- (1.39.04) each part on its own: one that fails can't stop the others or the drawing
		local ok, err = pcall(UpdateCooldowns, now, dt, playing);
		if not ok then
			TL.Report("cooldowns", err);
		end
		ok, err = pcall(UpdateShields, now);
		if not ok then
			TL.Report("shields", err);
		end
		ok, err = pcall(ReadFeed, now);
		if not ok then
			TL.Report("hits", err);
		end
	end
	if not D.Frame(HH, hero.x, hero.y, hero.z, 8) then
		return;
	end
	if on then
		for i = 1, getn(owned) do
			local def = owned[i];
			local st = Settings(def);
			if st.enabled and not preview[def.id] then
				local ok, err = pcall(DrawOne, def, st, now);
				if not ok then
					D.Done();
					TL.Report(def.name, err);
				end
			end
		end
		for i = 1, getn(ranges) do
			local def = ranges[i];
			local st = Settings(def);
			if st.enabled and not preview[def.id] then
				DrawShape(def, st, now, SizeOf(def, st), 1, nil, nil);
			end
		end
	end
	for id, ends in pairs(preview) do
		local def = TL.byId[id];
		if not def or now >= ends then
			preview[id] = nil;
		else
			DrawTest(def, Settings(def), now, ends);
		end
	end
end

-- A new run: nothing carries over.
function TL.NewRun()
	for _, store in ipairs({ spots, rings, lastFire, lastHit, dots, died, shields, casts, hitCast, freeCast, hitSeen,
		cardArea, cardRank, cardPend, cardPick, lines, linkPrev, seqN, seqOff }) do
		for k in pairs(store) do
			store[k] = nil;
		end
	end
end

-- /lairs tele status: what it sees (for a report from the game).
function TL.Feed(print)
	print(string.format("the last %d hits of your watched spells (newest last; time from when read):", getn(feedLog)));
	for n = max(1, feedN - FEEDLOG + 1), feedN do
		print("  " .. FeedLine(feedLog[(n - 1) % FEEDLOG + 1]));
	end
	if getn(feedLog) == 0 then
		print(feed.on and "  none yet" or "  none: the hits feed isn't on (no watched spell, or the game's API is missing)");
	end
end

function TL.Status(print)
	local now = GetTime();
	Refresh(now);
	for text, n in pairs(TL.errors) do
		print(string.format("|cffff6060error|r (%d times): %s", n, text));
	end
	print(string.format("telegraphs: %d known, %d your hero has (class %s); area stat %+.0f%% (added to each skill's area)%s.", getn(TL.defs), getn(owned),
		tostring(HeroClass()), (have.area - 1) * 100, Saved().areaStat and "" or " (not used)"));
	for i = 1, getn(owned) do
		local def = owned[i];
		local st = Settings(def);
		local c = def.spell and cds[def.spell];
		local ca = def.spell and cardArea[def.spell];
		print(string.format("  %s (%s, %s): %.1f yd%s%s%s%s%s", def.name, def.shape, def.group or "?", SizeOf(def, st),
			def.tipSize and " (the game's own figure, from its tooltip)" or "",
			ca and ca > 0 and string.format(" (+%g%% area from its cards)", ca) or "",
			st.enabled and "" or ", hidden",
			c and c.max and string.format(", cooldown %.1f of %.1f s%s", c.left or 0, c.max, c.waits and ", waits" or "") or "",
			def.followNow and ", follows you" or ""));
		-- 1.39: how its casts are being seen (for a report from the game)
		if def.spell then
			local at, _, how = LastCast(def.spell);
			local h, f = hitCast[def.spell], freeCast[def.spell];
			print(string.format("    casts seen: %d from its own hits, %d free casts (echo, double, copy)%s",
				h and h.count or 0, f and f.count or 0,
				at and string.format("; the last %.1f s ago, from %s", now - at,
					how == "hit" and "its hits" or how == "free" and "a free cast's hits" or "the spell list") or ""));
		end
	end
	local n = 0;
	for _ in pairs(lastHit) do
		n = n + 1;
	end
	print(string.format("  combat log: %d enemies hit lately%s.", n, needLog and "" or " (not read: nothing needs it)"));
	print(string.format("  casts from hits: %s; cones point %s (hits matched: facing %d, nearest %d).",
		feed.on and "read" or (feed.want and "no feed" or "not needed"), tostring(Saved().aim), aimScore.facing, aimScore.nearest));
end

-- 1.38.01: your own pick going out ("pick 2" to the server) moves that spell's size at once.
if type(hooksecurefunc) == "function" and type(SendAddonMessage) == "function" then
	hooksecurefunc("SendAddonMessage", function(prefix, msg)
		if prefix == "AZSCMD" then
			local i = tonumber(string.match(tostring(msg or ""), "^pick (%d+)"));
			if i then
				pcall(TL.Picked, i);
			end
		end
	end);
end
