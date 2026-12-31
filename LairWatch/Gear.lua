-- Your hero's gear as a code to copy: /lairs gear (or General > Gear export) opens a window with one
-- line of text, everything worn with the talents, the run's abilities and its jewelry, for a gear planner
-- outside the game to read.
-- /lairs gear debug shows the game's own lines it's made from, and how the asking for them went.
--
-- Where it comes from (the game's own addon messages):
--   * AZSARMOR, during a run: a row a slot, "slot,rarity,stars,icon,name,set,stats,ilvl,kind,implicit,
--     affixes,...", rows split by ";". An empty slot is its number alone.
--   * the bag's lines (AZSACCT): "bag;...", then "bagi;<part>;<item>|<item>|...", then "bagr;...". An
--     item is fields split by "~".
--   * your class talents: the game's own setting azsTalents<CLASS>, which the run itself reads.
--   * AZSACCT "perks;...;owned=...": account talents; "racials;...": the racials picked, as the hero menu
--     gets them.
--   * AZSACCT "paragon;...", then a "paragonstat;..." a stat and a "paragonglyph;..." a glyph, then
--     "paragonend": Paragon points and the glyph.
--   * AZSSPELLS, during a run: an ability a row, "key,spell,rank,cooldown left,cooldown", by itself and often.
--     What an ability's cards add up to isn't in there: that's read off the cards themselves (AZSCARDS), whose
--     lines say what the ability has now and would have ("d18:80:98").
--   * AZSGEAR, during a run: a piece of jewelry a row, "slot,rarity,key,amount,icon,name,what it gives".
-- What it sends: four requests, each answered with the lines above and changing nothing: "bag <class id>
-- worn" (the game's own bag window's), "perks", "racials" and "paragon" (the hero menu's), the last three
-- as the bare word. They go out once your gear has come in a run: up to 5 times, 3 seconds apart, each only
-- until its answer has come since you entered the world. The bag's goes once more each time the gear window
-- opens during a run; the others never go more than those 5 times. Nothing else is sent.
--
-- The worn row doesn't say which of its lines the Forge has changed; the item's own entry in the bag
-- does. So the two are matched by name, item level and affixes.
--
-- The code: AZG1!<class>!<locale>!<version>!<the AZSARMOR message><parts>!f=<slot>:<line>:<times>,...
-- The message goes in as it came ("|" as %7C, no line breaks); "!f=" lists the reforged items by slot,
-- and is left out when there are none. The parts before it, each left out when it can't be read (so a
-- missing part is one not known, and zeros are the game's own word that there's nothing there):
--   !t=<tree>:<tree>:<tree>   class talents: a digit a talent, its rank, in the game's own order, and
--                             after them 1 if the tree is open (the game's own positional build)
--   !a=<digits>               account talents: a digit each, its rank, in ACCOUNT's order
--   !p=<n>:<n>:<n>:<n>:<n>    Paragon points, in PARAGON's order
--   !g=<id>:<level>           the glyph: its place in GLYPHS and its level; 0:0 with none in
--   !r=<active>:<lasting>     racials: the race's id x 10 + the racial's place among that race's
--   !s=<key>:<rank>:<cooldown>:<d>:<c>:<t>:<a>:<u>:<h>:<b>:<k>:<m>,...   the run's abilities: the cooldown now
--                             in tenths of a second, then what their cards come to: damage, cooldown,
--                             targets, area, duration, healing, absorb, critical strike, a passive's
--                             damage; each empty when it isn't known
--   !j=<slot>:<key>:<rarity>:<strength>:<rank>,...   the run's jewelry: slot 1 ring, 2 trinket, 3 amulet;
--                             rarity 0 to 4; a ring's or trinket's strength in tenths, an amulet's rank (the
--                             other one empty). 0 alone: none worn
--   !m=<now>:<clock>:<level>  when !s= and !j= are from: 1 the run going on, 0 the last one as it was last
--                             seen; the run's clock in seconds; the hero's level
-- A <key> is the game's own, two digits a character: a to z 01 to 26, _ 27, : 28, 0 to 9 30 to 39.
-- They hold digits, colons and commas only: a planner made before them skips such parts.
--
-- Under the code, apart from it, the window lists what each worn item's next reroll and next star cost.
-- The game works these out and sends them with each item in the bag's lines (0.8.30); a reroll's price is
-- one step dearer each time, up to 16 steps, so the reroll after the next is worked out from the next.
--
-- Both are kept in LairWatchDB.gear, by character and class, so the code can be had outside a run too.

LairWatch = LairWatch or {};
local LW = LairWatch;
local G = {};
LW.gear = G;

local floor, min = math.floor, math.min;
local getn = table.getn;

-- an item's fields in the bag's lines, counted from 1
local ILVL, NAME, AFFIXES, FLAGS, WORN, LINE = 3, 5, 9, 11, 12, 18;
-- and its prices: the next reroll's gold and dust, its stars, the next star's gold and dust (empty at the most)
local REROLL_GOLD, REROLL_DUST, STARS, STAR_GOLD, STAR_DUST = 14, 21, 17, 26, 27;
local MAX_STARS = 5;
local MAX_STEPS = 15;   -- rerolls after which the price stops rising (the game's rules: forge.max)

-- The orders the code counts by (0.8.30). A planner goes by them: a new key goes at the end, none moves.
local ACCOUNT = { "scholar", "thoughts", "banish", "veteran", "opening", "prospector", "magnetism", "keen", "lucky", "fortune", "lucky_star",
	"toughness", "swiftness", "dodge", "plating", "mending", "might", "alacrity" };
local PARAGON = { "crit_damage", "max_health", "lifesteal", "move_speed", "damage_reduction" };
local GLYPHS = { "long_blade", "wide_edge", "farflight", "wayfarers_step", "wispkeeper", "second_wind",
	"giant_slayer", "executioner", "prospector", "scholar", "leech", "iron_skin" };

-- ─── reading the lines ───────────────────────────────────────────────────────────────────────

local function Split(s, sep)
	local out, from = {}, 1;
	while true do
		local at = string.find(s, sep, from, true);
		if not at then
			table.insert(out, string.sub(s, from));
			return out;
		end
		table.insert(out, string.sub(s, from, at - 1));
		from = at + string.len(sep);
	end
end

-- A whole number of digits only, or nil.
local function Whole(s)
	return type(s) == "string" and string.find(s, "^%d+$") and tonumber(s) or nil;
end

-- The worn rows of an AZSARMOR message, by slot. (Rows with only their number are empty slots.)
local function Rows(msg)
	local rows, seen = {}, {};
	for entry in string.gmatch(msg, "[^;]+") do
		local f = Split(entry, ",");
		local slot = Whole(f[1]);
		if slot and not seen[slot] and (f[5] or "") ~= "" and f[11] then
			seen[slot] = true;
			table.insert(rows, { slot = slot, name = f[5], ilvl = f[8], affixes = f[11] });
		end
	end
	table.sort(rows, function(a, b) return a.slot < b.slot; end);
	return rows;
end

-- Whether an AZSARMOR message holds any worn item. The end screen clears the gear: such a message
-- never replaces the last one that had some.
local function HasGear(msg)
	for entry in string.gmatch(msg, "[^;]+") do
		if string.find(entry, "^%s*%d+,.*[^,%s]") then
			return true;
		end
	end
	return false;
end

-- The items of one "bagi" message. They're split by "|", which a text inside one may hold too (a
-- colour code): a piece that doesn't start as an item does (its number, then "~") goes on the last.
local function Items(msg)
	local body = string.match(msg, "^bagi;[^;]*;(.*)$");
	local out = {};
	if not body or body == "" then
		return out;
	end
	for _, piece in ipairs(Split(body, "|")) do
		local n = getn(out);
		if n == 0 or string.find(piece, "^%d+~") then
			out[n + 1] = piece;
		else
			out[n] = out[n] .. "|" .. piece;
		end
	end
	return out;
end

-- field 12, once the field after it has begun (one cut short might name another class)
local WORN_PATTERN = "^" .. string.rep("[^~]*~", WORN - 1) .. "([^~]*)~";

local function WornBy(item, id)
	for c in string.gmatch(string.match(item, WORN_PATTERN) or "", "[^%.]+") do
		if tonumber(c) == id then
			return true;
		end
	end
	return false;
end

-- What the Forge did to an item: "line:times", "" if it was never there, nil if it can't be read.
local function Reforge(f)
	if getn(f) <= LINE then
		return nil;   -- cut off
	end
	if f[LINE] == "" then
		return "";
	end
	local line, flags = Whole(f[LINE]), Whole(f[FLAGS]);
	if not line or not flags or f[AFFIXES] == "" or line >= getn(Split(f[AFFIXES], "^")) then
		return nil;
	end
	return line .. ":" .. (floor(flags / 16) % 16);
end

-- A text to compare. The AZSARMOR line can't hold a comma inside a text, so the game writes ", " as
-- " · " there ("Dragonwrath · Tarecgosa's Rest"); the bag's lines keep the comma.
local function Plain(s)
	return (string.gsub(string.gsub(s or "", "\194\183", ""), "[%s,;]+", ""));
end

-- What an item costs: { times (rerolled so far), gold, dust (the next reroll), gold2, dust2 (the one
-- after), stars, starGold, starDust }, each left out if it can't be read.
local function Prices(f)
	-- (the last field of an item cut short may be cut short itself)
	local function At(i)
		return getn(f) > i and Whole(f[i]) or nil;
	end
	local flags = At(FLAGS);
	local p = { gold = At(REROLL_GOLD), dust = At(REROLL_DUST), stars = At(STARS), starGold = At(STAR_GOLD), starDust = At(STAR_DUST) };
	if flags then
		p.times = floor(flags / 16) % 16;
		-- the price now is so many steps; the next one has a step more
		local steps = min(p.times, MAX_STEPS) + 1;
		local after = min(p.times + 1, MAX_STEPS) + 1;
		if p.gold and p.gold % steps == 0 then
			p.gold2 = p.gold / steps * after;
		end
		if p.dust and p.dust % steps == 0 then
			p.dust2 = p.dust / steps * after;
		end
	end
	return p;
end

local PRICES = { "times", "gold", "dust", "gold2", "dust2", "stars", "starGold", "starDust" };

-- The worn rows of a message, each with what its item in the bag says of it: `forge` (as Reforge, or
-- "?" if it can't be told) and `price`. Both nil with no such item. Items that match alike and don't
-- agree on something leave that out.
local function Worn(armor, bag)
	local items = {};
	for _, s in ipairs(bag) do
		local f = Split(s, "~");
		if f[AFFIXES] then
			table.insert(items, { name = Plain(f[NAME]), ilvl = tonumber(f[ILVL]), affixes = Plain(f[AFFIXES]),
				forge = Reforge(f) or "?", price = Prices(f) });
		end
	end
	local rows = Rows(armor);
	for _, row in ipairs(rows) do
		local name, ilvl, affixes = Plain(row.name), tonumber(row.ilvl), Plain(row.affixes);
		for _, it in ipairs(items) do
			if it.name == name and it.ilvl == ilvl and it.affixes == affixes then
				if not row.price then
					row.forge, row.price = it.forge, it.price;
				else
					row.forge = row.forge == it.forge and it.forge or "?";
					local both = {};
					for _, k in ipairs(PRICES) do
						both[k] = row.price[k] == it.price[k] and it.price[k] or nil;
					end
					row.price = both;
				end
			end
		end
	end
	return rows;
end

-- ─── talents, racials, glyph, Paragon ────────────────────────────────────────────────────────
--
-- Each of these gives its part of the code, or nil and why there is none.

local function Place(list, key)
	for i, k in ipairs(list) do
		if k == key then
			return i;
		end
	end
	return nil;
end

-- The class talents, from the game's own build text ("" with none spent).
local function TalentPart(class, build)
	if type(build) ~= "string" then
		return nil, "the game's setting for them couldn't be read";
	end
	local codec = AZS_TALENT_BUILD;
	local trees = type(AZS_TALENT_TREES) == "table" and AZS_TALENT_TREES[class];
	if type(codec) ~= "table" or type(codec.parse) ~= "function" or type(codec.legacy) ~= "function" or type(trees) ~= "table" then
		return nil, "the game's own reader for them wasn't found";
	end
	-- (the game reads a build it can't make out as an empty one: that isn't "none spent")
	if build ~= "" and build ~= "-" and type(codec.hasPoints) == "function" and not codec.hasPoints(build) and string.find(build, "[^0%-]")
		and not string.find(build, "^v1%.[01]*%.$") then
		return nil, "a build the game's own reader doesn't know";
	end
	local ok, text = pcall(function() return codec.legacy(codec.parse(class, build == "-" and "" or build)); end);
	if not ok or type(text) ~= "string" or not string.find(text, "^%d+%-[%d%-]*%d$") then
		return nil, "the game's own reader couldn't read them";
	end
	return (string.gsub(text, "%-", ":"));
end

-- What the game's texts call the parts they leave out.
local UNSAID = "the game's answer doesn't mention ";

-- Paragon points: "crit_damage=50+max_health=10+...", with `whole` all of them, zeros too.
local function PointsPart(text, whole)
	local points, seen = {}, 0;
	for i = 1, getn(PARAGON) do points[i] = 0; end
	for _, one in ipairs(Split(text, "+")) do
		local key, n = string.match(one, "^([%w_]+)=(%d+)$");
		local at = Place(PARAGON, key);
		if not at then
			return nil, "one this version doesn't know (" .. one .. ")";
		end
		points[at] = tonumber(n);
		seen = seen + 1;
	end
	if whole and seen ~= getn(PARAGON) then
		return nil, "the game's list of them wasn't whole";
	end
	return table.concat(points, ":");
end

-- The glyph: "leech=4", or "" where the game's list of them has none in.
local function GlyphPart(text)
	if text == "" then
		return "0:0";
	end
	local key, n = string.match(text, "^([%w_]+)=(%d+)$");
	local at = Place(GLYPHS, key);
	if not at then
		return nil, "one this version doesn't know (" .. text .. ")";
	end
	return at .. ":" .. tonumber(n);
end

-- The parts a (account talents), p (Paragon) and g (glyph), and by part why one is missing. From the saved
-- account: `owned`, the build as "perks" gives it ("scholar=3,thoughts=2,..."), and `paragon` and `glyph`
-- from the Paragon lines. A build can hold Paragon and a glyph too ("@crit_damage=50+...", "~leech=4"),
-- but the answer to "perks" comes without them even where there are some (0.8.30): so what it doesn't
-- mention isn't known, and never none.
local function AccountParts(account)
	local part, why = {}, {};
	local owned, paragon, glyph = account.owned, account.paragon, account.glyph;
	if type(owned) == "string" then
		local ranks = {};
		for i = 1, getn(ACCOUNT) do ranks[i] = 0; end
		why.p, why.g = UNSAID .. "them", UNSAID .. "it";
		for _, entry in ipairs(owned ~= "" and Split(owned, ",") or {}) do
			local mark = string.sub(entry, 1, 1);
			if mark == "@" then
				part.p, why.p = PointsPart(string.sub(entry, 2));
			elseif mark == "~" then
				part.g, why.g = GlyphPart(string.sub(entry, 2));
			else
				local key, n = string.match(entry, "^([%w_]+)=(%d)$");
				local at = Place(ACCOUNT, key);
				if at then
					ranks[at] = tonumber(n);
				else
					why.a = "one this version doesn't know (" .. entry .. ")";
				end
			end
		end
		part.a = not why.a and table.concat(ranks) or nil;
	end
	if type(paragon) == "string" then
		part.p, why.p = PointsPart(paragon, true);
	end
	if type(glyph) == "string" then
		part.g, why.g = GlyphPart(glyph);
	end
	return part, why;
end

-- ─── the run's abilities and jewelry ─────────────────────────────────────────────────────────

-- A key of the game's in digits, two a character; nil for one with others in it.
local function Digits(key)
	if type(key) ~= "string" or not string.find(key, "^[a-z0-9_:]+$") then
		return nil;
	end
	return (string.gsub(key, ".", function(c)
		local b = string.byte(c);
		return string.format("%02d", c == "_" and 27 or c == ":" and 28 or b <= 57 and b - 48 + 30 or b - 96);
	end));
end

-- A list's rows ("a,b,c;a,b,c"), each split by "," into `n` fields at most, the last with what's left.
local function Rows(msg, n)
	local out = {};
	for _, row in ipairs(Split(msg, ";")) do
		if row ~= "" then
			local f, from = {}, 1;
			while getn(f) < n - 1 do
				local at = string.find(row, ",", from, true);
				if not at then
					break;
				end
				table.insert(f, string.sub(row, from, at - 1));
				from = at + 1;
			end
			table.insert(f, string.sub(row, from));
			table.insert(out, f);
		end
	end
	return out;
end

-- the cards' lines by the game's letters: damage, cooldown, targets, area, duration, healing, absorb,
-- critical strike, a passive's damage
local CARD_LINES = { "d", "c", "t", "a", "u", "h", "b", "k", "m" };

-- The abilities: `spells` as AZSSPELLS has them, `cards` what's known of each one's cards, by key.
local function SpellPart(spells, cards)
	if type(spells) ~= "string" then
		return nil;
	end
	local out = {};
	for _, f in ipairs(Rows(spells, 6)) do
		local key, rank, cd = Digits(f[1]), string.match(f[3] or "", "^%d+$"), tonumber(f[5]);
		if not key or not rank then
			return nil, "a line this version can't read (" .. table.concat(f, ",") .. ")";
		end
		if tonumber(rank) > 0 then
			local row = { key, rank, cd and cd >= 0 and cd < 100000 and string.format("%d", floor(cd * 10 + 0.5)) or "" };
			local has = type(cards) == "table" and type(cards[f[1]]) == "table" and cards[f[1]] or {};
			for _, l in ipairs(CARD_LINES) do
				local v = has.rank == tonumber(rank) and tonumber(has[l]);
				table.insert(row, v and string.format("%d", floor(v + 0.5)) or "");
			end
			table.insert(out, table.concat(row, ":"));
		end
	end
	if not out[1] then
		return nil;
	end
	return table.concat(out, ",");
end

-- What a ring or trinket gives, in tenths: the number in its text that its rounded amount is of (a signed one
-- before the others). A text in % without it shows a buff held at its cap: the amount itself then. Else nil.
local function Strength(amount, text)
	local best;
	for sign, n in string.gmatch(text, "([%+%-]?)(%d+[%.,]?%d*)") do
		local v = tonumber((string.gsub(n, ",", ".")));
		if v and (math.abs(v - amount) < 0.5001 or v < amount and math.abs(v * 100 - amount) < 5.01) and (not best or sign ~= "" and not best.sign) then
			best = { v = v, sign = sign ~= "" };
		end
	end
	if not best and string.find(text, "%", 1, true) then
		best = { v = amount };
	end
	return best and string.format("%d", floor(best.v * 10 + 0.5));
end

local JEWEL_SLOTS = { ring = 1, trinket = 2, amulet = 3 };

-- The jewelry, as AZSGEAR has it ("" with none worn).
local function JewelPart(jewels)
	if type(jewels) ~= "string" then
		return nil;
	end
	local out = {};
	for _, f in ipairs(Rows(jewels, 7)) do
		local slot, rarity, key, amount = JEWEL_SLOTS[f[1]], string.match(f[2] or "", "^%d$"), Digits(f[3]), tonumber(f[4]);
		if not slot or not rarity or not key or not amount or amount < 0 or amount > 1000000 then
			return nil, "a line this version can't read (" .. table.concat(f, ",") .. ")";
		end
		local strength, rank = "", "";
		if slot == 3 then
			rank = string.format("%d", amount);
		else
			strength = Strength(amount, f[7] or "") or "";
		end
		table.insert(out, table.concat({ slot, key, rarity, strength, rank }, ":"));
	end
	return out[1] and table.concat(out, ",") or "0";
end

-- A racial's number: its race's id x 10 + its place there (of a racial two races have, the lower).
local function RacialId(key)
	local best;
	for _, race in ipairs(type(AZS_GEN) == "table" and type(AZS_GEN.races) == "table" and AZS_GEN.races or {}) do
		for i, r in ipairs(type(race) == "table" and type(race.racials) == "table" and race.racials or {}) do
			local id = tonumber(race.id);
			if id and type(r) == "table" and r.key == key and (not best or id * 10 + i < best) then
				best = id * 10 + i;
			end
		end
	end
	return best;
end

-- `picked`: "<active>,<lasting>", their keys.
local function RacialPart(picked)
	if type(picked) ~= "string" then
		return nil;
	end
	local active, lasting = string.match(picked, "^([%w_]+),([%w_]+)$");
	local a, l = active and RacialId(active), lasting and RacialId(lasting);
	if not a or not l then
		return nil, "one this version doesn't know (" .. picked .. ")";
	end
	-- (a race's active one is its first)
	if a % 10 ~= 1 and l % 10 == 1 then
		a, l = l, a;
	end
	return a .. ":" .. l;
end

-- ─── keeping it ──────────────────────────────────────────────────────────────────────────────

local live = {};   -- the saved gear (its table) that came in this session

local function Token()
	local token = type(UnitClass) == "function" and select(2, UnitClass("player")) or nil;
	return type(token) == "string" and token ~= "" and token or nil;
end

local function ClassId(token)
	local by = type(AZS_GEN) == "table" and AZS_GEN.classByToken;
	local c = type(by) == "table" and by[token];
	return type(c) == "table" and tonumber(c.id) or nil;
end

-- This character's saved gear for the class it plays now (made with `make`), and the class.
-- { armor, at (time()), locale, version (the game's), bag (the raw items worn), talents (the
-- game's build text), racials ("<active>,<lasting>") }
local function Mine(make)
	local token = Token();
	local name = type(UnitName) == "function" and UnitName("player") or nil;
	local _, db = LW.Settings();
	if not (token and type(name) == "string" and name ~= "" and type(db) == "table") then
		return nil, token;
	end
	local key = name .. "-" .. tostring(type(GetRealmName) == "function" and GetRealmName() or "");
	local t = db;
	for _, k in ipairs({ "gear", key, token }) do
		if type(t[k]) ~= "table" then
			if not make then
				return nil, token;
			end
			t[k] = {};
		end
		t = t[k];
	end
	return t, token;
end

-- What the game last said of the account, for every hero of it: { owned (its build), at }.
local function Account(make)
	local _, db = LW.Settings();
	if type(db) ~= "table" then
		return nil;
	end
	if type(db.gear) ~= "table" then
		if not make then
			return nil;
		end
		db.gear = {};
	end
	-- (a hero's name in there always has a "-")
	if type(db.gear.account) ~= "table" then
		if not make then
			return nil;
		end
		db.gear.account = {};
	end
	return db.gear.account;
end

-- The talents spent for a class, as the game's own setting has them; nil if there's no such setting yet.
local function TalentBuild(class)
	if type(GetCVar) ~= "function" then
		return nil;
	end
	local ok, build = pcall(GetCVar, "azsTalents" .. class);
	return ok and type(build) == "string" and build or nil;
end

-- a part of the code's head: none of the marks it's split by
local function Head(s)
	return (string.gsub(tostring(s or ""), "[!|%s]", ""));
end

-- The game's version ("0.8.30"), as the server gives it to the game's own addon on entering the world. The
-- client only knows the version it was built on ("3.3.5"), which stands in while there's no other.
local function Version()
	local build = type(AZS) == "table" and AZS.ServerBuild;
	if type(build) == "string" and string.find(build, "^%d") then
		return Head(build);
	end
	return Head(type(GetBuildInfo) == "function" and (GetBuildInfo()));
end

-- ─── asking for the bag ──────────────────────────────────────────────────────────────────────

G.WAIT = 3;    -- seconds an answer is waited for
G.TRIES = 5;   -- asks in a run, at most (the gear window's own apart)

-- since you entered the world: armor (your gear has come), full (a whole bag list has), tries (asks made
-- for the run), due (when the wait for an answer is over), asked (every ask), bag, bagi, bagr, perks,
-- racials (the lines that came), rest (how often those two were asked for, the window's asks included), err
-- (the last error a "bagr" named), kinds (how many of each of the account's lines came, by their first
-- word), raw (the last "perks" and "racials" as they came), odd (true by
-- word: its answers weren't all the same), paragon (whole answers), lines (the last Paragon
-- lines as they came)
local ask;
local function NewAsk()
	ask = { armor = false, full = false, tries = 0, due = nil, asked = 0, bag = 0, bagi = 0, bagr = 0, perks = 0, racials = 0, paragon = 0, rest = 0, err = nil, kinds = {}, raw = {}, odd = {}, lines = {} };
end
NewAsk();
G.Refresh = function() end;   -- (the window's, below)

local waiter = CreateFrame("Frame");
waiter:Hide();

-- Whether everything asked for has come.
local function Answered()
	return ask.full and ask.perks > 0 and ask.racials > 0 and ask.paragon > 0;
end

-- The requests, as the game's own windows make them: the bag's unless its whole list has come (`again`:
-- then too), the others while they haven't. False if they can't be made.
local function Ask(again)
	local token = Token();
	local id = token and ClassId(token);
	if not id or type(AZS) ~= "table" or type(AZS.SendCommand) ~= "function" then
		return false;
	end
	ask.asked = ask.asked + 1;
	ask.due = GetTime() + G.WAIT;
	waiter:Show();
	if again or not ask.full then
		AZS.SendCommand("bag " .. id .. " worn");
	end
	if ask.rest < G.TRIES then
		ask.rest = ask.rest + 1;
		for _, word in ipairs({ "perks", "racials", "paragon" }) do
			if ask[word] == 0 then
				AZS.SendCommand(word);
			end
		end
	end
	return true;
end

-- Whether a run is on (its gear has come, and it hasn't ended).
local function InRun()
	local ph = type(AZS_RUN) == "table" and AZS_RUN.ph;
	return ask.armor and ph ~= "dead" and ph ~= "victory";
end

-- For the run: once the gear has come, till all has or the tries are used up.
local function AskForRun()
	if InRun() and not Answered() and ask.tries < G.TRIES and Ask() then
		ask.tries = ask.tries + 1;
		return true;
	end
	return false;
end

local function StopWaiting()
	ask.due = nil;
	waiter:Hide();
end

waiter:SetScript("OnUpdate", function()
	if ask.due and GetTime() < ask.due then
		return;
	end
	StopWaiting();
	pcall(AskForRun);
	pcall(G.Refresh);
end);

local function OnArmor(msg)
	if type(msg) ~= "string" or not HasGear(msg) then
		return;
	end
	local mine = Mine(true);
	if not mine then
		return;
	end
	mine.armor = msg;
	mine.at = type(time) == "function" and time() or nil;
	mine.locale = Head(type(GetLocale) == "function" and GetLocale());
	mine.version = Version();
	mine.talents = TalentBuild(Token()) or mine.talents;
	live[mine] = true;
	if not ask.armor then
		ask.armor = true;
		AskForRun();
	end
end

local list;   -- the bag list coming in: { id (your class's), read (items so far), of (how many it says), worn }

local function OnBag(msg)
	ask.bag = ask.bag + 1;
	list = nil;
	local token = Token();
	local id = token and ClassId(token);
	if id and type(msg) == "string" then
		list = { id = id, token = token, read = 0, of = tonumber(string.match(msg, ";n=(%d+)")), worn = {} };
	end
end

local function OnBagItems(msg)
	ask.bagi = ask.bagi + 1;
	if not list or type(msg) ~= "string" then
		return;
	end
	for _, item in ipairs(Items(msg)) do
		list.read = list.read + 1;
		if WornBy(item, list.id) then
			table.insert(list.worn, item);
		end
	end
end

local function OnBagEnd(msg)
	ask.bagr = ask.bagr + 1;
	local err = type(msg) == "string" and string.match(msg, ";err=([^;]*)") or "";
	if err ~= "" then
		ask.err = err;
	end
	local got = list;
	list = nil;
	-- (a list that says it holds items and brought none tells nothing)
	local whole = got and got.token == Token() and (got.read > 0 or got.of == 0);
	local mine = whole and Mine(true);
	if mine then
		mine.bag = got.worn;
		ask.full = true;
	elseif err ~= "" then
		ask.tries = G.TRIES;   -- the game said no: asking again would bring the same
	else
		return;
	end
	if Answered() or ask.tries >= G.TRIES then
		StopWaiting();
	end
	G.Refresh();
end

-- The Paragon lines, should they come: kept once "paragonend" says that's all of them.
local function OnParagon(kind, msg)
	if kind == "paragon" then
		ask.lines = {};
	end
	if getn(ask.lines) < 60 then
		table.insert(ask.lines, msg);
	end
	if kind ~= "paragonend" or not string.find(ask.lines[1], "^paragon;") then
		return;
	end
	ask.paragon = ask.paragon + 1;
	local points, glyphs, glyph = {}, 0, "";
	for _, line in ipairs(ask.lines) do
		if string.find(line, "^paragonstat;") then
			table.insert(points, (string.match(line, ";key=([%w_]+);") or "?") .. "=" .. (string.match(line, ";points=(%d+);") or "?"));
		elseif string.find(line, "^paragonglyph;") then
			-- (the last ones: its name and description stand before them)
			local key, on, level = string.match(line, "^paragonglyph;key=([%w_]+);.*;equipped=(%d+);level=(%d+);");
			glyphs = glyphs + 1;
			if not key then
				glyph = "?";
			elseif on ~= "0" and glyph ~= "?" then
				glyph = key .. "=" .. level;
			end
		end
	end
	local account = Account(true);
	if account then
		account.paragon = points[1] and table.concat(points, "+") or nil;
		account.glyph = glyphs > 0 and glyph or nil;
	end
	if Answered() then
		StopWaiting();
	end
	G.Refresh();
end

-- Every line of the account's, for debug to count.
local function OnAccount(msg)
	local kind = type(msg) == "string" and string.match(msg, "^[%w_]+");
	if kind then
		ask.kinds[kind] = (ask.kinds[kind] or 0) + 1;
		if string.find(kind, "^paragon") then
			OnParagon(kind, msg);
		end
	end
end

-- An answer to one of the two requests, for debug.
local function Keep(word, msg)
	ask[word] = ask[word] + 1;
	if ask.raw[word] and ask.raw[word] ~= msg then
		ask.odd[word] = true;
	end
	ask.raw[word] = msg;
end

-- The account's build, should it come: "perks;points=..;...;owned=<build>", more after it after a ";".
local function OnPerks(msg)
	Keep("perks", msg);
	local owned = type(msg) == "string" and string.match(msg .. ";", ";owned=([^;]*);");
	local account = owned and Account(true);
	if account then
		account.owned = owned;
		account.at = type(time) == "function" and time() or nil;
	end
	if Answered() then
		StopWaiting();
	end
	G.Refresh();
end

-- The racials picked: "racials;c<class id>=<active>,<lasting>;...;all=<active>,<lasting>;...". A class's
-- own pick comes first, then the one for all.
local function OnRacials(msg)
	Keep("racials", msg);
	if Answered() then
		StopWaiting();
	end
	local token = Token();
	local id = token and ClassId(token);
	if not id or type(msg) ~= "string" then
		return;
	end
	local text = msg .. ";";
	local picked = string.match(text, ";c" .. id .. "=([^;]*);") or string.match(text, ";all=([^;]*);");
	local mine = picked and Mine(true);
	if mine then
		mine.racials = picked;
	end
	G.Refresh();
end

-- ─── the run's lines ─────────────────────────────────────────────────────────────────────────
--
-- Kept in the hero's saved gear as `run`: { id (the game's own for the run), spells and jewels (the lines as
-- they came), cards (by ability: the rank they're for, and what its cards add up to by line), clock, level }.
-- It stays till the next run's lines come.

local last = {};    -- the lines since you entered the world: spells, jewels
local offered = {};   -- the cards dealt in this run: by ability and the rank they'd give, their lines

local function RunId()
	local zone = type(AZS_ZONE) == "table" and AZS_ZONE or {};
	return zone.hub ~= 1 and zone.hub ~= "1" and zone.run ~= nil and tostring(zone.run) or nil;
end

-- Whether it's over: its lines are then the end screen's, which clears them.
local function Over()
	local ph = type(AZS_RUN) == "table" and AZS_RUN.ph;
	return ph == "dead" or ph == "victory";
end

-- This run's record; `make`: a new one in place of another run's.
local function Run(make)
	local id = RunId();
	local mine = id and Mine(make);
	if not mine then
		return nil;
	end
	if type(mine.run) ~= "table" or mine.run.id ~= id then
		if not make or Over() then
			return nil;
		end
		offered = {};
		mine.run = { id = id, cards = {} };
	end
	if type(mine.run.cards) ~= "table" then
		mine.run.cards = {};
	end
	return mine.run;
end

local function Moment(run)
	local t = type(AZS_GetRunTime) == "function" and AZS_GetRunTime() or type(AZS_RUN) == "table" and AZS_RUN.t;
	run.clock = tonumber(t) and floor(tonumber(t)) or run.clock;
	run.level = type(AZS_RUN) == "table" and tonumber(AZS_RUN.lvl) or run.level;
end

-- What the cards say an ability has now: a card for its next rank names, by line, what's there already.
local function FromOffer(cards, key)
	local has = cards[key];
	local next = has and offered[key] and offered[key][has.rank + 1];
	for l, v in pairs(next or {}) do
		has[l] = v.before;
	end
end

-- The abilities' ranks: what each one's cards add up to, step by step. A step whose card wasn't seen leaves
-- them not known, till a card names them again.
local function Ranks(run)
	local changed = false;
	for _, f in ipairs(Rows(run.spells, 6)) do
		local key, rank = f[1], tonumber(f[3]);
		if key ~= "" and rank and rank > 0 then
			local has = type(run.cards[key]) == "table" and run.cards[key];
			if not has or has.rank ~= rank then
				changed = true;
				local new = { rank = rank };
				local from = has and tonumber(has.rank) or 0;
				local whole = rank > from and rank - from < 50;
				if whole and has then
					for _, l in ipairs(CARD_LINES) do new[l] = has[l]; end
				elseif whole then
					for _, l in ipairs(CARD_LINES) do new[l] = 0; end
				end
				for r = from + 1, whole and rank or from do
					local card = offered[key] and offered[key][r];
					if card then
						for l, v in pairs(card) do new[l] = v.after; end
					elseif not (r == 1 and not has and type(AZS_RUN) == "table" and tonumber(AZS_RUN.lvl) == 1) then
						-- (one there at level 1 is what the hero starts with: no card)
						for _, l in ipairs(CARD_LINES) do new[l] = nil; end
					end
				end
				run.cards[key] = new;
				FromOffer(run.cards, key);
			end
		end
	end
	return changed;
end

local function OnSpells(msg)
	if type(msg) ~= "string" or msg == "" or Over() then
		return;
	end
	last.spells = msg;
	local run = Run(true);
	if not run then
		return;
	end
	run.jewels = run.jewels or last.jewels;
	run.spells = msg;
	Moment(run);
	-- (these lines come with every cast: the window only follows a new rank)
	if Ranks(run) then
		G.Refresh();
	end
end

-- An empty line is no jewelry only while none was seen: later it's the end screen's.
local function OnJewels(msg)
	if type(msg) ~= "string" or Over() then
		return;
	end
	local run = Run(true);
	if msg == "" and (run and run.jewels or last.jewels) then
		return;
	end
	last.jewels = msg;
	if run then
		run.jewels = msg;
		Moment(run);
		G.Refresh();
	end
end

-- A hand dealt: "kind=..;...;c=<card>/<card>/...", an ability's card "key,spell,rank,rarity,new,lines,...",
-- its lines "d18:80:98" each: how much, what the ability has now, what it would have.
local function OnCards(msg)
	local hand = type(msg) == "string" and string.match(msg, ";c=(.*)$");
	if not hand or string.find(";" .. msg, ";kind=jewel;", 1, true) then
		return;
	end
	local run = Run(true);
	for _, card in ipairs(Split(hand, "/")) do
		local f = Split(card, ",");
		local key, rank = f[1], tonumber(f[3]);
		if key ~= "" and rank and rank > 0 then
			local lines = {};
			for l, before, after in string.gmatch(f[6] or "", "(%a)[%d%.]+:([%d%.]+):([%d%.]+)") do
				before, after = tonumber(before), tonumber(after);
				if before and after then
					lines[l] = { before = before, after = after };
				end
			end
			offered[key] = offered[key] or {};
			offered[key][rank] = lines;
			if run then
				FromOffer(run.cards, key);
			end
		end
	end
end

-- The record the code goes by: this run's, else the last one's; and whether it's the run going on.
local function RunSeen(mine)
	local run = mine and type(mine.run) == "table" and mine.run or nil;
	local on = InRun() and RunId();
	if not run or on and run.id ~= on then
		return nil, false;
	end
	return run, on and true or false;
end

-- ─── the texts ───────────────────────────────────────────────────────────────────────────────

-- As it can stand in one line of an edit box, which reads "|" as a colour code's start.
local function OneLine(s)
	return (string.gsub(string.gsub(s, "[\r\n]", ""), "|", "%%7C"));
end

-- What there is besides the gear, in the code's order: { key, name, text (the part, or nil), why (there's
-- none), raw (the game's own text) }.
local function Parts(mine, token)
	local account = Account() or {};
	local parts, why = AccountParts(account);
	local build = token and TalentBuild(token) or mine and mine.talents;
	local t, tWhy = TalentPart(token, build);
	local r, rWhy = RacialPart(mine and mine.racials);
	local run, now = RunSeen(mine);
	run = run or {};
	local s, sWhy = SpellPart(run.spells, run.cards);
	local j, jWhy = JewelPart(run.jewels);
	local none = InRun() and "none seen in this run yet" or "the game hasn't sent them: start a run";
	local when = (s or j) and tonumber(run.clock) and string.format("%d:%d:%s", now and 1 or 0, run.clock, tonumber(run.level) and string.format("%d", run.level) or "") or nil;
	local SILENT = ask.due and "asking the game" or ask.asked > 0 and "the game hasn't answered" or "the game hasn't sent them: start a run";
	return {
		{ key = "t", name = "class talents", text = t, why = tWhy, raw = build },
		{ key = "a", name = "account talents", text = parts.a, why = why.a or SILENT, raw = account.owned },
		{ key = "p", name = "Paragon points", text = parts.p, why = why.p or SILENT, raw = account.paragon },
		{ key = "g", name = "glyph", text = parts.g, why = why.g or SILENT, raw = account.glyph },
		{ key = "r", name = "racials", text = r, why = rWhy or SILENT, raw = mine and mine.racials },
		{ key = "s", name = "abilities", text = s, why = sWhy or none, raw = run.spells },
		{ key = "j", name = "jewelry", text = j, why = jWhy or none, raw = run.jewels },
		{ key = "m", name = "seen", text = when, why = (s or j) and "the run's clock wasn't known" or "neither abilities nor jewelry", quiet = true },
	}, run, now;
end

-- The code, the worn rows (Worn) and the gear it's from; nil with no gear seen.
function G.Code()
	local mine, token = Mine();
	if not mine or type(mine.armor) ~= "string" then
		return nil;
	end
	if live[mine] then
		mine.version = Version();   -- (the server may name it after the gear came)
	end
	local code = table.concat({ "AZG1", string.lower(token), Head(mine.locale), Head(mine.version), OneLine(mine.armor) }, "!");
	for _, part in ipairs(Parts(mine, token)) do
		if part.text then
			code = code .. "!" .. part.key .. "=" .. part.text;
		end
	end
	local rows = Worn(mine.armor, type(mine.bag) == "table" and mine.bag or {});
	local forged = {};
	for _, row in ipairs(rows) do
		if row.forge and row.forge ~= "" and row.forge ~= "?" then
			table.insert(forged, row.slot .. ":" .. row.forge);
		end
	end
	if getn(forged) > 0 then
		code = code .. "!f=" .. table.concat(forged, ",");
	end
	return code, rows, mine;
end

-- How the asking went since you entered the world, in a line.
local function Asking()
	local token = Token();
	return string.format("asked=%d; came back: bag=%d bagi=%d bagr=%d perks=%d racials=%d paragon=%d; whole list=%s; class id=%s; err=%s; LairWatch %s; game %s", ask.asked, ask.bag, ask.bagi, ask.bagr, ask.perks, ask.racials, ask.paragon,
		ask.full and "yes" or "no", tostring(token and ClassId(token) or "unknown"), OneLine(ask.err or "none"),
		tostring(LW.VERSION), type(AZS) == "table" and type(AZS.ServerBuild) == "string" and OneLine(AZS.ServerBuild) or "not named");
end

-- How the asking went, a line for each part besides the gear, the account's lines that came, then the game's own lines: the AZSARMOR
-- message and the bag's items your class wears, one a line. And the gear they're from, nil with none seen.
function G.Debug()
	local mine, token = Mine();
	local out = { Asking() };
	for _, part in ipairs(Parts(mine, token)) do
		table.insert(out, part.name .. ": " .. (part.text and "!" .. part.key .. "=" .. part.text or "not in the code, " .. part.why)
			.. (type(part.raw) == "string" and "; from \"" .. OneLine(part.raw) .. "\"" or ""));
	end
	local kinds = {};
	for kind, n in pairs(ask.kinds) do
		table.insert(kinds, kind .. "=" .. n .. (n > 1 and ask.raw[kind] and (ask.odd[kind] and " (not all the same)" or " (all the same)") or ""));
	end
	table.sort(kinds);
	table.insert(out, "account lines that came: " .. (kinds[1] and table.concat(kinds, " ") or "none"));
	for _, word in ipairs({ "perks", "racials" }) do
		if type(ask.raw[word]) == "string" then
			table.insert(out, OneLine(ask.raw[word]));
		end
	end
	for _, line in ipairs(ask.lines) do
		table.insert(out, OneLine(line));
	end
	local own = getn(out);
	if mine and type(mine.armor) == "string" then
		table.insert(out, OneLine(mine.armor));
	end
	for _, item in ipairs(mine and type(mine.bag) == "table" and mine.bag or {}) do
		table.insert(out, OneLine(item));
	end
	return table.concat(out, "\n"), getn(out) > own and mine or nil;
end

local NONE = "No gear seen yet: start a run, and your gear is read as it begins.";

local SLOTS = { [0] = "Head", "Shoulders", "Chest", "Waist", "Legs", "Feet", "Wrists", "Hands", "Main hand", "Off hand", "Ranged" };

-- 12345 as "12,345".
local function Number(n)
	local s = string.format("%.0f", n);
	local k = 1;
	while k > 0 do
		s, k = string.gsub(s, "^(%d+)(%d%d%d)", "%1,%2");
	end
	return s;
end

local function Cost(gold, dust)
	return gold and dust and Number(gold) .. " / " .. Number(dust) or "?";
end

-- The price table's rows, a text a column: slot, item, times rerolled, the next reroll, the one after
-- it, the next star (gold / dust). Empty when no worn item was found in the bag.
function G.Prices(rows)
	local out, any = {}, false;
	for _, row in ipairs(rows or {}) do
		local p = row.price or {};
		any = any or row.price ~= nil;
		local star = Cost(p.starGold, p.starDust);
		if p.stars and p.stars >= MAX_STARS then
			star = p.stars .. " stars";
		end
		table.insert(out, { SLOTS[row.slot] or tostring(row.slot), (string.gsub(row.name, "|", "||")), p.times and tostring(p.times) or "?",
			Cost(p.gold, p.dust), Cost(p.gold2, p.dust2), star });
	end
	return any and out or {};
end

-- What the window says over the code.
local function Notes(mine, rows)
	local out, unknown = {}, {};
	for _, row in ipairs(rows or {}) do
		if not row.forge or row.forge == "?" then
			table.insert(unknown, SLOTS[row.slot] or row.slot);
		end
	end
	if type(mine.armor) ~= "string" then
		table.insert(out, "No worn gear seen yet, only the bag: start a run.");
	elseif not live[mine] then
		local when = tonumber(mine.at) and type(date) == "function" and date("%Y-%m-%d %H:%M", mine.at);
		table.insert(out, "|cffffa040This gear is from an earlier session" .. (when and " (" .. when .. ")" or "")
			.. ", not seen since you logged in or reloaded.|r Start a run to read it again.");
	end
	if ask.due then
		table.insert(out, "Asking the game which items were reforged and what else you've picked...");
	elseif type(mine.bag) ~= "table" then
		table.insert(out, (ask.asked > 0 and "The game hasn't answered with the bag" or "The bag hasn't been seen") .. ", so nothing here says which items were reforged or what they cost.");
	elseif getn(unknown) > 0 then
		table.insert(out, "Couldn't tell whether these were reforged: " .. table.concat(unknown, ", ") .. ".");
	end
	-- the parts besides the gear: those with the same reason in one sentence
	local whys, names = {}, {};
	local parts, run, now = Parts(mine, (Token()));
	if not now and live[mine] and (run.spells or run.jewels) and tonumber(run.clock) then
		table.insert(out, string.format("Abilities and jewelry: your last run's, as last seen at %d:%02d.", floor(run.clock / 60), run.clock % 60));
	end
	for _, part in ipairs(parts) do
		if not part.text and not part.quiet then
			if not names[part.why] then
				names[part.why] = {};
				table.insert(whys, part.why);
			end
			table.insert(names[part.why], part.name);
		end
	end
	for i, why in ipairs(whys) do
		whys[i] = table.concat(names[why], ", ") .. " (" .. string.gsub(why, "|", "||") .. ")";
	end
	if getn(whys) > 0 then
		table.insert(out, "Not in the code: " .. table.concat(whys, "; ") .. ".");
	end
	return table.concat(out, "\n");
end

-- ─── the window ──────────────────────────────────────────────────────────────────────────────

local win;
local WIDTH = 720;
local FIELD_Y, LINE_H = -108, 15;   -- where the text field starts; a price row's height
-- the price table's columns: heading, x, width
local COLUMNS = { { "", 14, 74 }, { "", 90, 228 }, { "Rerolled", 322, 60 }, { "Next reroll", 386, 100 }, { "The one after", 490, 100 }, { "Next star", 594, 112 } };

-- The price table under the text field (`rows` as G.Prices gives them).
local function Table(rows)
	local n = getn(rows) > 0 and getn(rows) + 1 or 0;   -- (the headings)
	for i = 1, math.max(n, getn(win.cells)) do
		win.cells[i] = win.cells[i] or {};
		for c, col in ipairs(COLUMNS) do
			local cell = win.cells[i][c];
			if not cell then
				cell = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
				cell:SetWidth(col[3]);
				cell:SetHeight(LINE_H);   -- (one line: a long name is cut)
				cell:SetJustifyH("LEFT");
				cell:SetPoint("TOPLEFT", win.field, "BOTTOMLEFT", col[2] - 12, -28 - (i - 1) * LINE_H);
				if i == 1 then
					cell:SetTextColor(0.75, 0.55, 1);
				end
				win.cells[i][c] = cell;
			end
			cell:SetText(i > n and "" or i == 1 and col[1] or rows[i - 1][c]);
		end
	end
	win.costs:SetText(n > 0 and "Prices as gold / dust, from the bag the game last sent. They aren't in the code." or "");
	return n;
end

-- The text all selected, ready for Ctrl+C.
local function Select()
	win.box:SetFocus();
	win.box:HighlightText();
end

local function Put(text)
	win.putting = true;
	win.box:SetText(text);
	win.given = win.box:GetText();   -- (as the box gives it back: what a change is told by)
	win.putting = false;
end

local function Build()
	local O = LW.options;
	win = CreateFrame("Frame", "LairWatchGear", UIParent);
	G.window = win;
	win:SetWidth(WIDTH);
	win:SetPoint("CENTER", UIParent, "CENTER", 0, 60);
	win:SetFrameStrata("FULLSCREEN_DIALOG");   -- over the settings window
	win:SetBackdrop(O.FLAT);
	win:SetBackdropColor(0.043, 0.045, 0.058, 0.97);
	win:SetBackdropBorderColor(0.75, 0.55, 1, 1);
	win:EnableMouse(true);
	win:SetMovable(true);
	win:SetClampedToScreen(true);
	win:RegisterForDrag("LeftButton");
	win:SetScript("OnDragStart", function(self) self:StartMoving(); end);
	win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); end);
	win:Hide();
	if UISpecialFrames then
		table.insert(UISpecialFrames, "LairWatchGear");
	end
	if type(AZS_SetOnTopOfScreens) == "function" then
		pcall(AZS_SetOnTopOfScreens, "LairWatchGear", true);
	end
	win.title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal");
	win.title:SetPoint("TOPLEFT", win, "TOPLEFT", 14, -12);
	win.note = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
	win.note:SetPoint("TOPLEFT", win, "TOPLEFT", 14, -34);
	win.note:SetWidth(WIDTH - 28);
	win.note:SetJustifyH("LEFT");
	win.close = O.Button(win, "Close", 60, 20, function() win:Hide(); end);
	win.close:SetPoint("TOPRIGHT", win, "TOPRIGHT", -10, -8);

	-- the text, in a scrolling field
	win.field = CreateFrame("Frame", nil, win);
	win.field:SetPoint("TOPLEFT", win, "TOPLEFT", 12, FIELD_Y);
	win.field:SetWidth(WIDTH - 24);
	win.field:SetBackdrop(O.FLAT);
	win.field:SetBackdropColor(0.03, 0.032, 0.045, 1);
	win.field:SetBackdropBorderColor(0.23, 0.24, 0.3, 1);
	win.field:EnableMouse(true);
	win.field:SetScript("OnMouseDown", Select);
	win.cells = {};
	win.costs = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
	win.costs:SetPoint("TOPLEFT", win.field, "BOTTOMLEFT", 2, -10);
	win.costs:SetTextColor(0.68, 0.69, 0.75);
	win.scroll = CreateFrame("ScrollFrame", "LairWatchGearScroll", win.field, "UIPanelScrollFrameTemplate");
	win.scroll:SetPoint("TOPLEFT", win.field, "TOPLEFT", 6, -6);
	win.scroll:SetPoint("BOTTOMRIGHT", win.field, "BOTTOMRIGHT", -28, 6);
	local box = CreateFrame("EditBox", nil, win.scroll);
	win.box = box;
	box:SetMultiLine(true);
	box:SetMaxLetters(0);
	box:SetAutoFocus(false);
	box:SetFontObject(ChatFontNormal or GameFontHighlightSmall);
	box:SetWidth(WIDTH - 66);
	box:SetHeight(200);
	win.scroll:SetScrollChild(box);
	-- to be copied, not changed: anything typed is put back
	box:SetScript("OnTextChanged", function()
		if not win.putting and box:GetText() ~= win.given then
			Put(win.text);
			Select();
		end
	end);
	box:SetScript("OnMouseUp", Select);
	box:SetScript("OnEscapePressed", function() win:Hide(); end);
	win:HookScript("OnHide", function() box:ClearFocus(); end);
end

-- Writes the window: the code, or (debug) the lines it's made from. An unchanged text is left as it is,
-- with what's selected in it; `opening`: written and selected anyway.
local function Write(opening)
	local debug = win.debug;
	local text, rows, mine;
	if debug then
		text, mine = G.Debug();
	else
		text, rows, mine = G.Code();
	end
	local n = Table(G.Prices(rows));
	local field = debug and 260 or 130;
	win.field:SetHeight(field);
	win:SetHeight(text and -FIELD_Y + field + 12 + (n > 0 and 22 + n * LINE_H or 0) or 70);
	win.title:SetText(debug and "Gear export: the game's own lines" or "Gear export");
	if text then
		local notes = mine and Notes(mine, rows) or NONE;
		win.note:SetText((debug and "Ctrl+C copies the lines below, Escape closes this." or "Ctrl+C copies the code below, Escape closes this.") .. (notes ~= "" and "\n" .. notes or ""));
		win.field:Show();
	else
		win.note:SetText(NONE);
		win.field:Hide();
	end
	if opening then
		win:Show();
	elseif win.text == (text or "") then
		return;
	end
	-- (a rewrite takes the keys only if the text had them)
	local focused = opening or not win.box.HasFocus or win.box:HasFocus();
	win.text = text or "";
	Put(win.text);
	if text then
		win.scroll:SetVerticalScroll(0);
		if focused then
			Select();
		end
	else
		win.box:ClearFocus();
	end
end

-- The bag came, or the wait for it is over, with the window open.
G.Refresh = function()
	if win and win:IsShown() then
		Write(false);
	end
end;

-- Opens the window. During a run it asks for the bag once more, and the answer rewrites the text.
function G.Show(debug)
	if not win then
		Build();
	end
	win.debug = debug;
	if InRun() then
		Ask(true);
	end
	Write(true);
end

function G.Slash(arg)
	G.Show(arg == "debug");
end

-- ─── listening ───────────────────────────────────────────────────────────────────────────────

-- (an odd line must stop neither this nor the handlers after it)
local function Safely(fn)
	return function(msg) pcall(fn, msg); end;
end

local onArmor, onAccount, onBag = false, false, false;
local function Hook()
	if type(AZS) ~= "table" then
		return;
	end
	if not onArmor and type(AZS.On) == "function" then
		onArmor = true;
		AZS.On("AZSARMOR", Safely(OnArmor));
	end
	if not onAccount and type(AZS.On) == "function" then
		onAccount = true;
		AZS.On("AZSACCT", Safely(OnAccount));
		AZS.On("AZSSPELLS", Safely(OnSpells));
		AZS.On("AZSGEAR", Safely(OnJewels));
		AZS.On("AZSCARDS", Safely(OnCards));
	end
	if not onBag and type(AZS.OnAcct) == "function" then
		onBag = true;
		AZS.OnAcct("bag", Safely(OnBag));
		AZS.OnAcct("bagi", Safely(OnBagItems));
		AZS.OnAcct("bagr", Safely(OnBagEnd));
		AZS.OnAcct("perks", Safely(OnPerks));
		AZS.OnAcct("racials", Safely(OnRacials));
	end
end

Hook();
local f = CreateFrame("Frame");
f:RegisterEvent("PLAYER_ENTERING_WORLD");
f:SetScript("OnEvent", function()
	Hook();   -- (if the game's own addon came after this one)
	StopWaiting();
	NewAsk();
	list, last = nil, {};
end);
