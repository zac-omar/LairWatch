-- LairWatch 1.40: what each level-up and jewelry card does to your skills, in numbers.
--
-- The game's cards say what they add ("-10% cooldown", "+25% area", "+1 targets") but not what that
-- makes of the skill. Two things here, both on the game's own cards (AzerothSurvivors' Cards.lua,
-- AZSCard1..4 in AZSCardsFrame) and in their look:
--   * In the card: a known spell's card leaves its text space empty (the game fills it only for a new
--     spell's description and for jewelry). LairWatch writes the change there in the game's own
--     jewelry lines: "Cooldown  8 sec » 7.3 sec", the new value green, a wasted one grey "(max)".
--   * Beside the card the mouse or the keys are on: a window in the game's tooltip border with the
--     skill's numbers now (cooldown, radius, duration, targets, damage from its cards) and what the
--     card makes of each, and under them how far the skill can still go (cooldown left to its floor,
--     targets to the cap, a duration's cap). For a jewelry card: each of your skills it changes.
--     It sits on the card's outer side, so it never covers the heading or the card you're reading,
--     takes no mouse (the card under it still answers the mouse), fades and scales with its card.
--
-- Where the numbers come from (the game's rules as its CODEX traces them; the live game first):
--   * Cooldown: the game's own figure for the skill now (its tooltip, AZS_SPELLTIPS, else the spell
--     bar's AZS_SPELLS cdmax). A card's cooldown line "c10:20:30" carries the skill's card cut total
--     before and after: the cuts add, so the new cooldown is now x (1 - after) / (1 - before), but
--     never under the skill's floor: 20% of its base cooldown, or its own shortest gap between casts
--     (min_cast_interval, CardData.lua). Room left = how much more card cut would still count.
--   * Area: base size x (1 + the spell's area cards + gear area + amulet + talents + sets), all
--     added; the game's own tooltip figure for the size now where it gives one (Telegraphs' TipSize).
--   * Duration: base x (1 + the duration cards), up to the skill's cap (buff_duration_cap).
--   * Targets: base + the target cards + "+N targets for every spell", at most 12 (or the skill's cap).
--   * Damage: a spell's damage cards add in their own group, which multiplies with the rest, so a
--     card's real gain is (1 + after) / (1 + before) - 1. Gear damage adds to the damage stat.
--   * Jewelry: the server's own before and after lines where it sends them ("Cooldown reduction=
--     25.4%=35.4%"), else the piece's own text ("-14.7% cooldowns", "+37.8% area of effect"), less
--     what the amulet it replaces gives (AZS_GEAR). Gear cooldown counts up to 40%, all cooldown
--     recovery up to 80%. A legendary amulet's "Remakes <spell>, +3 targets, -35% cooldown" changes
--     that one spell.

LairWatch = LairWatch or {};
local LW = LairWatch;
local CP = {};
LW.cards = CP;

local floor, max, min, abs = math.floor, math.max, math.min, math.abs;
local getn = table.getn;
local format = string.format;

CP.MAX_CARDS = 4;
CP.W = 222;             -- the window's width
CP.GAP = 10;            -- between the card and the window
CP.FLOOR = 0.2;         -- no cooldown below 20% of its base
CP.RECOVERY_CAP = 80;   -- cooldown recovery from all sources counts up to 80%
CP.GEAR_CDR_CAP = 40;   -- what you wear gives 40% at most
CP.TARGET_CAP = 12;

local function Cfg()
	local c = LW.Settings and LW.Settings();
	return c or {};
end

local function Data()
	return LW.CARD_DATA or { spells = {}, legends = {} };
end

-- ------------------------------------------------------------------ numbers

local function Num(v)
	if not v then
		return "?";
	end
	local s = format("%.1f", v);
	s = string.gsub(s, "%.0$", "");
	return s;
end
CP.Num = Num;

local function Pct(v)
	local s = format("%.1f", v);
	s = string.gsub(s, "%.0$", "");
	return s .. "%";
end

local function Plain(text)
	text = string.gsub(tostring(text or ""), "|c%x%x%x%x%x%x%x%x", "");
	return (string.gsub(text, "|r", ""));
end

-- A number in the text nearest `est`, if within a factor `spread` of it (the game's tooltips carry
-- the numbers the skill casts with now; which one is which isn't marked, so the nearest wins).
function CP.Nearest(text, est, spread)
	if not (text and est and est > 0) then
		return nil;
	end
	spread = spread or 1.25;
	local best;
	for num in string.gmatch(Plain(text) .. " ", "(%d+[%.,]?%d*)") do
		local n = tonumber((string.gsub(num, ",", ".")));
		if n and n > 0 and (not best or abs(n - est) < abs(best - est)) then
			best = n;
		end
	end
	if best and best >= est / spread and best <= est * spread then
		return best;
	end
	return nil;
end

local function Stat(name)
	local rs = AZS_RUNSTATS;
	local v = type(rs) == "table" and rs[name];
	if v == nil then
		return 0;
	end
	return tonumber(v) or tonumber((string.gsub(tostring(v), "[^%d%.%-]", ""))) or 0;
end
CP.Stat = Stat;

-- Your spells now, by key (rank above 0).
local function Owned()
	local out = {};
	local list = AZS_SPELLS;
	if type(list) == "table" then
		for i = 1, getn(list) do
			local e = list[i];
			if type(e) == "table" and e.key and (tonumber(e.rank) or 0) > 0 then
				out[tostring(e.key)] = e;
			end
		end
	end
	return out;
end
CP.Owned = Owned;

local function Tip(key)
	local t = type(AZS_SPELLTIPS) == "table" and AZS_SPELLTIPS[key];
	return type(t) == "string" and t ~= "" and t or nil;
end

-- A spell's name and icon: the game's own (its spell id), else the game data's English name.
local function NameOf(key, sid)
	local name, icon;
	sid = tonumber(sid);
	if sid and sid > 0 and type(GetSpellInfo) == "function" then
		local n, _, ic = GetSpellInfo(sid);
		name, icon = n, ic;
	end
	if (not name or name == "") and type(AZS_SpellName) == "function" and sid then
		local ok, n = pcall(AZS_SpellName, sid);
		if ok and type(n) == "string" and n ~= "" then
			name = n;
		end
	end
	local d = Data().spells[key];
	return name or (d and d.n) or tostring(key), icon;
end

-- ------------------------------------------------------------------ card totals by spell
-- What each spell's own rank cards add up to, by letter (c cooldown, a area, u duration, t targets,
-- d damage), in the game's units (percent; targets a count). A hand's card line "c7:14:21" tells the
-- total before and after; the spell's next rank shows the pick. Kept for jewelry, whose own lines
-- don't carry them.
local tot, pend, lastHand = {}, {}, nil;
CP.tot = tot;

local function Lines(s)
	local out = {};
	for code, n, rest in string.gmatch(tostring(s or ""), "(%a)([%d%.]+)([:%d%.]*)") do
		local _, _, b, a = string.find(rest, "^:([%d%.]+):([%d%.]+)");
		table.insert(out, { code = code, n = tonumber(n), b = tonumber(b), a = tonumber(a) });
	end
	return out;
end
CP.Lines = Lines;

function CP.Track()
	local sp = Owned();
	for key in pairs(tot) do
		if not sp[key] then
			tot[key] = nil;
		end
	end
	local hand = AZS_CARDS;
	if type(hand) == "table" and hand ~= lastHand and hand.kind ~= "jewel" and type(hand.cards) == "table" then
		lastHand = hand;
		for i = 1, getn(hand.cards) do
			local c = hand.cards[i];
			if type(c) == "table" and c.key then
				local key, r = tostring(c.key), tonumber(c.rank) or 1;
				for _, ln in ipairs(Lines(c.lines)) do
					if ln.b and ln.a then
						pend[key] = pend[key] or {};
						pend[key][ln.code] = { rank = r, after = ln.a };
						local s = sp[key];
						if s and (tonumber(s.rank) or 1) == r - 1 then
							tot[key] = tot[key] or {};
							tot[key][ln.code] = ln.b;
						end
					end
				end
			end
		end
	end
	for key, byCode in pairs(pend) do
		local s = sp[key];
		for code, p in pairs(byCode) do
			if s and (tonumber(s.rank) or 1) >= p.rank then
				tot[key] = tot[key] or {};
				tot[key][code] = p.after;
				byCode[code] = nil;
			end
		end
	end
end

local function TotOf(key, code)
	local t = tot[key];
	return t and t[code];
end

-- ------------------------------------------------------------------ one spell's numbers

-- Its cooldown now (seconds) and where that came from; its floor.
local function CooldownNow(key, row, d, tip)
	local mx = row and tonumber(row.cdmax);
	local est;
	if mx and mx > 0 then
		est = mx;
	elseif d and d.cd and d.cd > 0 then
		est = d.cd * (1 - min(CP.RECOVERY_CAP, Stat("cdr")) / 100);
	end
	if not est or est <= 0 then
		return nil;
	end
	local t = CP.Nearest(tip, est, 1.25);
	return t or est, t and "tip" or (mx and mx > 0 and "bar" or "about");
end
local function FloorOf(d)
	if not (d and d.cd and d.cd > 0) then
		return 0;
	end
	return max(CP.FLOOR * d.cd, d.mci or 0);
end
CP.FloorOf = FloorOf;

local SIZE_WORD = { cone = "Length", chain = "Jump range", line = "Length" };
local function SizeWord(d)
	return SIZE_WORD[d and d.sh or ""] or "Radius";
end

-- Its size now and the sum of everything but its own area cards (the area factor's other part).
local function SizeNow(key, d, tip, cardArea)
	local TL = LW.tele;
	local def = TL and TL.byId and TL.byId[key];
	if def and (def.range or def.group ~= "Spells") then
		def = nil;
	end
	local base = (def and def.size) or (d and d.r);
	if not base or base <= 0 then
		return nil;
	end
	local other = 1;
	if def and TL.Grow then
		local ok, g = pcall(TL.Grow, def);
		if ok and type(g) == "number" then
			local pk = TL.cardPick and TL.cardPick[key];
			local used = (pk and pk.after) or (TL.cardArea and TL.cardArea[key]) or 0;
			other = g - used / 100;
		end
	end
	other = other + Stat("area") / 100;
	local model = base * (other + (cardArea or 0) / 100);
	local t = TL and TL.TipSize and TL.TipSize(tip, model);
	return t or model, other, t and "tip" or "about";
end

local function DurationNow(d, tip, cardDur)
	if not (d and d.secs and d.secs > 0) then
		return nil;
	end
	local est = d.secs * (1 + (cardDur or 0) / 100);
	if d.bdc then
		est = min(est, d.bdc);
	end
	return CP.Nearest(tip, est, 1.5) or est;
end

-- ------------------------------------------------------------------ a spell card

-- a card line in the game's own words (its Cards.lua BOOST_TEXT and the packs' card lines)
local LINE_TEXT = { c = "-%s%% cooldown", a = "+%s%% area", u = "+%s%% duration", t = "+%s targets", d = "+%s%% damage",
	k = "+%s%% critical strike", m = "+%s%% damage", h = "+%s%% healing", b = "+%s%% absorb" };
local LABEL = { c = "Cooldown", a = "Area", u = "Duration", t = "Targets", d = "Damage",
	k = "Critical strike", m = "Damage", h = "Healing", b = "Absorb" };

-- One row: label, the value now, the value after (nil: unchanged), unit, and how it moved
-- ("+" better, "-" worse, "=" no change: the card adds nothing here).
-- kind: which switch shows it (cd, size, dur, tgt, dmg, boost); capped: the card reaches the
-- skill's limit, so part of it goes to waste ("(max)" after the new value).
local function Row(rows, kind, label, now, after, unit, way, raw)
	local r = { kind = kind, label = label, now = now, after = after, unit = unit or "", way = way, raw = raw };
	table.insert(rows, r);
	return r;
end

-- The model of card i of the hand: the view the window and the card's own lines draw.
function CP.SpellModel(hand, i)
	local c = type(hand) == "table" and type(hand.cards) == "table" and hand.cards[i];
	if type(c) ~= "table" or not c.key then
		return nil;
	end
	local key = tostring(c.key);
	local D = Data();
	local d = D.spells[key];
	local sp = Owned();
	local row = sp[key];
	local new = tonumber(c.new) == 1 or not row;
	local rank = tonumber(c.rank) or 1;
	local tip = new and (type(hand.tips) == "table" and hand.tips[i]) or Tip(key);
	if type(tip) ~= "string" or tip == "" then
		tip = Tip(key);
	end
	if not d and not row then
		return nil; -- not a spell LairWatch knows (a dash card, a spell of a newer game)
	end
	local name, icon = NameOf(key, c.spell or (row and row.spell));
	local m = { kind = "spell", key = key, name = name, icon = icon, rarity = tonumber(c.rarity) or 0,
		new = new, rows = {}, notes = {}, lines = {} };
	if new then
		m.rankText = "New spell";
	elseif d and d.sh == "passive" then
		m.rankText = format("Rank %d  »  %d of 8", rank - 1, rank);
	else
		m.rankText = format("Rank %d  »  %d", rank - 1, rank);
	end
	-- the card's lines, and the conversions a set makes of them (one entry per line, `~` between)
	local conv = {};
	for entry in string.gmatch(tostring(c.conv or "") .. "~", "([^~]*)~") do
		table.insert(conv, entry);
	end
	local lines = Lines(c.lines);
	local by = {};
	for n, ln in ipairs(lines) do
		ln.conv = conv[n] ~= "" and conv[n] or nil;
		if not ln.b and new then
			ln.b, ln.a = 0, ln.n;
		end
		if not ln.b and not new then
			local t = TotOf(key, ln.code);
			if t then
				ln.b, ln.a = t, t + ln.n;
			end
		end
		by[ln.code] = ln;
	end
	local function Card(code)
		local ln = by[code];
		if ln and not ln.conv then
			return ln;
		end
	end
	local function Before(code)
		local ln = by[code];
		return (ln and ln.b) or TotOf(key, code) or 0;
	end

	-- Cooldown
	local cur, src = CooldownNow(key, row, d, tip);
	local fl = FloorOf(d);
	if cur then
		local ln = Card("c");
		if ln and ln.b and ln.a then
			local K = cur / max(0.01, 1 - ln.b / 100);
			local raw = K * (1 - ln.a / 100);
			local after = max(fl, raw);
			local atFloor = fl > 0 and cur <= fl + 0.05;
			if atFloor then
				Row(m.rows, "cd", "Cooldown", cur, nil, "sec", "=");
			else
				local r = Row(m.rows, "cd", "Cooldown", cur, after, "sec", "+");
				if fl > 0 then
					-- how much more card cut still counts before its floor (and how many more cards like this)
					local room = (1 - fl / K) * 100 - ln.a;
					if raw < fl - 0.005 or room < 0.5 then
						r.capped = true;
					else
						r.room = room;
						r.more = ln.n and ln.n > 0 and floor(room / ln.n + 0.001) or 0;
					end
				end
			end
		else
			Row(m.rows, "cd", "Cooldown", cur, nil, "sec");
		end
		m.cdSource = src;
	end

	-- Area
	if d and d.r or (LW.tele and LW.tele.byId and LW.tele.byId[key]) then
		local ln = Card("a");
		local bA = Before("a");
		local size, other = SizeNow(key, d, tip, bA);
		if size then
			if ln and ln.a then
				local after = size * (other + ln.a / 100) / max(0.01, other + bA / 100);
				Row(m.rows, "size", SizeWord(d), size, after, "yd", "+");
			else
				Row(m.rows, "size", SizeWord(d), size, nil, "yd");
			end
		end
	end

	-- Duration
	if d and d.secs then
		local ln = Card("u");
		local bU = Before("u");
		local dur = DurationNow(d, tip, bU);
		if dur then
			if ln and ln.a then
				local raw = dur * (1 + ln.a / 100) / (1 + bU / 100);
				local after = d.bdc and min(d.bdc, raw) or raw;
				if d.bdc and dur >= d.bdc - 0.05 then
					Row(m.rows, "dur", "Duration", dur, nil, "sec", "=");
				else
					local r = Row(m.rows, "dur", "Duration", dur, after, "sec", "+");
					r.capped = d.bdc and raw > d.bdc - 0.05 or nil;
				end
			else
				Row(m.rows, "dur", "Duration", dur, nil, "sec");
			end
		end
	end

	-- Targets
	local ln = Card("t");
	if d and d.t then
		local cap = d.tc or CP.TARGET_CAP;
		local g = Stat("tgt");
		local bT = Before("t");
		local now = min(cap, d.t + bT + g);
		if ln and ln.a then
			local after = min(cap, d.t + ln.a + g);
			if now >= cap then
				Row(m.rows, "tgt", "Targets", now, nil, "", "=");
			else
				local r = Row(m.rows, "tgt", "Targets", now, after, "", "+");
				r.capped = d.t + ln.a + g >= cap or nil;
			end
		else
			Row(m.rows, "tgt", "Targets", now, nil, "");
		end
	elseif ln then
		Row(m.rows, "tgt", "Targets", nil, ln.n, "", "+", "+" .. Num(ln.n));
	end

	-- Damage, from the spell's own damage cards (their group multiplies with the rest)
	local dl = Card("d");
	if dl and dl.a then
		local r = Row(m.rows, "dmg", "Damage", "+" .. Pct(dl.b or 0), "+" .. Pct(dl.a), "", "+");
		-- what it really adds to each hit (its cards' group multiplies with the rest)
		r.gain = not new and ((1 + dl.a / 100) / (1 + (dl.b or 0) / 100) - 1) or nil;
	elseif dl then
		Row(m.rows, "dmg", "Damage", nil, "+" .. Pct(dl.n), "", "+", "+" .. Pct(dl.n));
	end

	-- the boosts (crit, damage, healing, absorb) as the card gives them
	for _, code in ipairs({ "k", "m", "h", "b" }) do
		local bl = Card(code);
		if bl then
			if bl.b and bl.a then
				Row(m.rows, code == "m" and "dmg" or "boost", LABEL[code], "+" .. Pct(bl.b), "+" .. Pct(bl.a), "", "+");
			else
				Row(m.rows, code == "m" and "dmg" or "boost", LABEL[code], nil, "+" .. Pct(bl.n), "", "+", "+" .. Pct(bl.n));
			end
		end
	end

	-- a line a set converts: the server's words for what it becomes
	for _, l2 in ipairs(lines) do
		if l2.conv then
			table.insert(m.notes, { tone = "info", text = format(LINE_TEXT[l2.code] or (l2.code .. " %s"), Num(l2.n)) .. " " .. l2.conv });
		end
	end
	for at = getn(lines) + 1, getn(conv) do
		if conv[at] ~= "" then
			table.insert(m.notes, { tone = "info", text = conv[at] });
		end
	end

	-- the lines for the card's own empty text space: what changes, in the game's jewelry style
	for _, r in ipairs(m.rows) do
		if r.after ~= nil or r.way == "=" then
			table.insert(m.lines, r);
		end
	end
	if getn(m.rows) == 0 and getn(m.notes) == 0 then
		return nil;
	end
	return m;
end

-- ------------------------------------------------------------------ a jewelry card

-- A piece's text as numbers: { cdr, area, tgt (every spell), dmg, remakes = spell name, spell = {
-- tgt, cd, dur, area, dmg } } (the spell's own when it remakes one).
function CP.ParseEffect(text)
	local e = { cdr = 0, area = 0, tgt = 0, dmg = 0, spell = { tgt = 0, cd = 0, dur = 0, area = 0, dmg = 0 } };
	text = Plain(text);
	local _, _, rm = string.find(text, "[Rr]emakes ([^,]+)");
	if rm then
		e.remakes = string.gsub(rm, "%s+$", "");
	end
	for part in string.gmatch(text .. ",", "([^,]*),") do
		local p = string.lower(string.gsub(part, "^%s+", ""));
		local own = rm and not string.find(p, "every spell");
		local n;
		n = string.match(p, "^%-([%d%.]+)%% cooldowns?$");
		if n then
			if own then e.spell.cd = e.spell.cd + tonumber(n); else e.cdr = e.cdr + tonumber(n); end
		end
		n = string.match(p, "^%+([%d%.]+)%% area");
		if n then
			if own then e.spell.area = e.spell.area + tonumber(n); else e.area = e.area + tonumber(n); end
		end
		n = string.match(p, "^%+(%d+) targets?");
		if n then
			if own then e.spell.tgt = e.spell.tgt + tonumber(n); else e.tgt = e.tgt + tonumber(n); end
		end
		n = string.match(p, "^%+([%d%.]+)%% damage$");
		if n then
			if own then e.spell.dmg = e.spell.dmg + tonumber(n); else e.dmg = e.dmg + tonumber(n); end
		end
		n = string.match(p, "^%+([%d%.]+)%% duration$");
		if n and own then
			e.spell.dur = e.spell.dur + tonumber(n);
		end
	end
	return e;
end

-- The amulet you wear (AZS_GEAR), and what all you wear gives in cooldown.
local function Worn()
	local amulet, cdr = nil, 0;
	local gear = AZS_GEAR;
	if type(gear) == "table" then
		for i = 1, getn(gear) do
			local g = gear[i];
			if type(g) == "table" then
				local e = CP.ParseEffect(g.text or g.bonus or "");
				cdr = cdr + e.cdr;
				if g.slot == "amulet" then
					amulet = { name = g.name, e = e };
				end
			end
		end
	end
	return amulet, cdr;
end

-- A spell by its name in any language (your own first), then by the amulet's name.
local function SpellByName(nm, amuletName)
	local sp = Owned();
	local D = Data();
	if nm then
		local low = string.lower(nm);
		for key, row in pairs(sp) do
			local n = NameOf(key, row.spell);
			if n and string.lower(n) == low then
				return key;
			end
		end
		for key, d in pairs(D.spells) do
			if d.n and string.lower(d.n) == low then
				return key;
			end
		end
	end
	local list = amuletName and D.legends[amuletName];
	if not list and amuletName then
		list = D.legends[(string.gsub(amuletName, ":.*$", ""))];
	end
	if type(list) == "table" then
		for _, key in ipairs(list) do
			if sp[key] then
				return key;
			end
		end
	end
	return nil;
end

local function DetailOf(c)
	local out = {};
	for entry in string.gmatch(tostring(c.detail or ""), "[^%^]+") do
		local name, b, a = string.match(entry, "^(.-)=(.-)=(.-)=.$");
		if name then
			local low = string.lower(name);
			local kind;
			if string.find(low, "cooldown") then
				kind = "cdr";
			elseif string.find(low, "area") then
				kind = "area";
			elseif string.find(low, "target") then
				kind = "tgt";
			elseif low == "damage" then
				kind = "dmg";
			end
			if kind then
				out[kind] = { b = tonumber((string.gsub(b, "[^%d%.%-]", ""))), a = tonumber((string.gsub(a, "[^%d%.%-]", ""))) };
			end
		end
	end
	return out;
end

function CP.JewelModel(hand, i)
	local c = type(hand) == "table" and type(hand.cards) == "table" and hand.cards[i];
	if type(c) ~= "table" or c.mode == "gold" then
		return nil;
	end
	local m = { kind = "jewel", name = c.name or "", icon = c.icon, rarity = tonumber(c.rarity) or 0,
		rows = {}, notes = {}, lines = {} };
	local e = CP.ParseEffect(c.effect);
	local amulet, gearCdr = Worn();
	local old;
	if c.mode == "amulet" or c.mode == "empower" then
		old = amulet and amulet.e;
	elseif c.mode ~= "grow" and c.mode ~= "new" then
		return nil;
	end
	local det = DetailOf(c);
	-- the change in each stat: the server's before and after first
	local function Delta(kind)
		if det[kind] and det[kind].a and det[kind].b then
			return det[kind].a - det[kind].b, det[kind];
		end
		return e[kind] - (old and old[kind] or 0), nil;
	end
	local dCdr, cdrDet = Delta("cdr");
	local dArea = Delta("area");
	local dTgt = Delta("tgt");
	local dDmg = Delta("dmg");
	local sp = Owned();
	local D = Data();
	-- the spell an amulet remakes (and the one the amulet it replaces remade)
	local newKey = e.remakes and SpellByName(e.remakes, c.name) or (c.mode ~= "new" and c.mode ~= "grow" and SpellByName(nil, c.name));
	local oldKey = old and old.remakes and SpellByName(old.remakes, amulet and amulet.name);
	if c.mode == "empower" and amulet and not oldKey then
		oldKey = newKey;
	end

	-- cooldown recovery: gear counts up to 40%, everything up to 80%
	local R = min(CP.RECOVERY_CAP, Stat("cdr"));
	local gB = cdrDet and cdrDet.b or gearCdr;
	local gA = gB + dCdr;
	local diff = min(CP.GEAR_CDR_CAP, max(0, gA)) - min(CP.GEAR_CDR_CAP, max(0, gB));
	local RA = max(0, min(CP.RECOVERY_CAP, R + diff));
	if dCdr > 0 and gA > CP.GEAR_CDR_CAP + 0.05 then
		table.insert(m.notes, { tone = gB >= CP.GEAR_CDR_CAP and "bad" or "warn", text = "Gear cooldown (max 40%)" });
	elseif dCdr > 0 and R + diff > CP.RECOVERY_CAP + 0.05 then
		table.insert(m.notes, { tone = "warn", text = "Cooldown (max 80%)" });
	end

	local keys = {};
	for key in pairs(sp) do
		table.insert(keys, key);
	end
	local names = {};
	for _, key in ipairs(keys) do
		names[key] = NameOf(key, sp[key].spell) or key;
	end
	table.sort(keys, function(a, b)
		return names[a] < names[b];
	end);
	local any = false;
	for _, key in ipairs(keys) do
		local row = sp[key];
		local d = D.spells[key];
		local tip = Tip(key);
		local name, icon = NameOf(key, row.spell);
		local first = true;
		local function Add(kind, now, after, unit, way)
			table.insert(m.rows, { kind = kind, label = first and name or "", name = name, icon = first and icon or nil, now = now, after = after,
				unit = unit, way = way, spell = true });
			first = false;
			any = true;
		end
		local mine = key == newKey;
		local lost = key == oldKey and not mine;
		-- cooldown
		local cut = (mine and e.spell.cd or 0) - ((key == oldKey) and old and old.spell.cd or 0);
		if abs(RA - R) > 0.01 or abs(cut) > 0.01 then
			local cur = CooldownNow(key, row, d, tip);
			if cur and d and (d.cd or 0) > 0 then
				local fl = FloorOf(d);
				local after = cur * (1 - RA / 100) / max(0.01, 1 - R / 100);
				if abs(cut) > 0.01 then
					local oc = (key == oldKey and old) and old.spell.cd or 0;
					after = after * (1 - min(50, (mine and e.spell.cd or 0)) / 100) / max(0.01, 1 - min(50, oc) / 100);
				end
				after = max(fl, after);
				if abs(after - cur) >= 0.05 then
					Add("cd", cur, after, "sec", after < cur and "+" or "-");
				elseif fl > 0 and cur <= fl + 0.05 and (RA > R or cut > 0) then
					Add("cd", cur, nil, "sec", "=");
				end
			end
		end
		-- area
		local addA = dArea + (mine and e.spell.area or 0) - ((key == oldKey and old) and old.spell.area or 0);
		if abs(addA) > 0.01 then
			local size, other = SizeNow(key, d, tip, TotOf(key, "a") or (LW.tele and LW.tele.cardArea and LW.tele.cardArea[key]) or 0);
			if size then
				local F = other + (TotOf(key, "a") or 0) / 100;
				local after = size * max(0.01, F + addA / 100) / max(0.01, F);
				Add("size", size, after, "yd", after > size and "+" or "-");
			end
		end
		-- targets
		local addT = dTgt + (mine and e.spell.tgt or 0) - ((key == oldKey and old) and old.spell.tgt or 0);
		if addT ~= 0 and d and d.t then
			local cap = d.tc or CP.TARGET_CAP;
			local now = min(cap, d.t + (TotOf(key, "t") or 0) + Stat("tgt"));
			local after = max(1, min(cap, d.t + (TotOf(key, "t") or 0) + Stat("tgt") + addT));
			if after ~= now then
				Add("tgt", now, after, "targets", after > now and "+" or "-");
			elseif addT > 0 then
				Add("tgt", now, nil, "targets", "=");
			end
		end
		-- duration (an amulet's own)
		local addU = (mine and e.spell.dur or 0) - ((key == oldKey and old) and old.spell.dur or 0);
		if abs(addU) > 0.01 and d and d.secs then
			local bU = TotOf(key, "u") or 0;
			local dur = DurationNow(d, tip, bU);
			if dur then
				local raw = dur * (1 + (bU + addU) / 100) / (1 + bU / 100);
				local after = d.bdc and min(d.bdc, raw) or raw;
				Add("dur", dur, after, "sec", after > dur and "+" or after < dur and "-" or "=");
			end
		end
		-- the amulet's own damage on its spell (its own group)
		local oD = (key == oldKey and old) and old.spell.dmg or 0;
		local nD = mine and e.spell.dmg or 0;
		if abs(nD - oD) > 0.01 then
			local gain = (1 + nD / 100) / (1 + oD / 100) - 1;
			Add("dmg", "+" .. Pct(oD), "+" .. Pct(nD), "damage", gain > 0 and "+" or "-");
		end
		if lost and not first then
			m.rows[getn(m.rows)].lost = true;
		end
	end
	-- damage: gear damage adds to your damage stat
	if abs(dDmg) > 0.01 then
		local Dm = Stat("dmg");
		local gain = (1 + (Dm + dDmg) / 100) / (1 + Dm / 100) - 1;
		m.allDmg = gain;
	end
	if newKey and not sp[newKey] then
		table.insert(m.notes, { tone = "info", text = format("%s: not learned", NameOf(newKey)) });
	end
	if not any and getn(m.notes) == 0 and not m.allDmg then
		return nil;
	end
	m.sub = c.mode == "amulet" and "New amulet" or c.mode == "empower" and "Empower" or c.mode == "grow" and "Upgrade" or "New piece";
	return m;
end

function CP.Model(hand, i)
	if type(hand) ~= "table" then
		return nil;
	end
	local ok, m;
	if hand.kind == "jewel" then
		ok, m = pcall(CP.JewelModel, hand, i);
	else
		ok, m = pcall(CP.SpellModel, hand, i);
	end
	if not ok then
		CP.lastError = m;
		return nil;
	end
	return m;
end

-- ------------------------------------------------------------------ text

local GREEN, RED, GREY, WHITE, GOLD = "ff1eff00", "ffff4040", "ff999999", "ffe6e6e6", "fff2d79d";
local TONE = { good = GREEN, bad = "ffff6a40", warn = "ffffc040", info = "ffa8a8a8" };
CP.TONE = TONE;

-- A number and its unit, short: "7.3s", "10 yd", "5 targets".
local function Val(v, unit)
	if type(v) == "string" then
		return v;
	end
	if v == nil then
		return "";
	end
	if unit == "sec" then
		return Num(v) .. "s";
	end
	if unit == "" or unit == nil then
		return Num(v);
	end
	return Num(v) .. " " .. unit;
end
CP.Val = Val;

-- (1.41.02) the switches, each kind of number on its own
CP.KIND_KEY = { cd = "cardCooldown", size = "cardSize", dur = "cardDuration", tgt = "cardTargets", dmg = "cardDamage",
	boost = "cardBoosts" };
function CP.Shown(kind, cfg)
	cfg = cfg or Cfg();
	local k = CP.KIND_KEY[kind];
	return not k or cfg[k] ~= false;
end
-- (the same words given back while nothing in them changed: it's asked for every card, every frame)
local sigOf, sigText = {}, nil;
local function Sig(cfg)
	local o = sigOf;
	if sigText and o[1] == cfg.cardCooldown and o[2] == cfg.cardRoom and o[3] == cfg.cardSize and o[4] == cfg.cardDuration
		and o[5] == cfg.cardTargets and o[6] == cfg.cardDamage and o[7] == cfg.cardBoosts and o[8] == cfg.cardJewelry
		and o[9] == cfg.cardJewelryLines and o[10] == cfg.cardUnchanged then
		return sigText;
	end
	o[1], o[2], o[3], o[4], o[5] = cfg.cardCooldown, cfg.cardRoom, cfg.cardSize, cfg.cardDuration, cfg.cardTargets;
	o[6], o[7], o[8], o[9], o[10] = cfg.cardDamage, cfg.cardBoosts, cfg.cardJewelry, cfg.cardJewelryLines, cfg.cardUnchanged;
	sigText = tostring(cfg.cardCooldown) .. tostring(cfg.cardRoom) .. tostring(cfg.cardSize) .. tostring(cfg.cardDuration)
		.. tostring(cfg.cardTargets) .. tostring(cfg.cardDamage) .. tostring(cfg.cardBoosts) .. tostring(cfg.cardJewelry)
		.. tostring(cfg.cardJewelryLines) .. tostring(cfg.cardUnchanged);
	return sigText;
end
CP.Sig = Sig;

-- One change in the game's own jewelry style: "before » after", green better, red worse, grey
-- "(max)" when the card can't move it, and "(max)" after the new value when the card reaches the
-- skill's limit (part of it goes to waste).
function CP.ChangeText(r)
	local unit = r.unit ~= "targets" and r.unit or (r.label == "Targets" and "" or "targets");
	if r.way == "=" then
		return format("|c%s%s (max)|r", GREY, Val(r.now, unit));
	end
	if r.after == nil then
		return format("|c%s%s|r", WHITE, Val(r.now, unit));
	end
	local color = r.way == "-" and RED or GREEN;
	local tail = r.capped and format(" |c%s(max)|r", GREY) or "";
	if r.now == nil then
		return format("|c%s%s|r%s", color, r.raw or Val(r.after, unit), tail);
	end
	local sameUnit = type(r.now) ~= "string" and type(r.after) ~= "string" and unit ~= "";
	return format("|c%s%s|r » |c%s%s|r%s", WHITE, sameUnit and Num(r.now) or Val(r.now, unit), color, Val(r.after, unit), tail);
end

-- How much more cooldown cut still counts: "40% to max".
function CP.RoomText(r)
	if r.room and r.room >= 0.5 then
		return format("%s to max", Pct(floor(r.room + 0.5)));
	end
	return nil;
end

local function Signed(g)
	return (g >= 0 and "+" or "-") .. Pct(abs(g) * 100);
end
CP.Signed = Signed;

-- The card's own lines: a known spell's changes in its empty text space, or a jewelry card's
-- changes to your spells under the server's own lines. Only the switched-on kinds.
function CP.CardText(m, cfg)
	if not m then
		return nil;
	end
	cfg = cfg or Cfg();
	local sig = Sig(cfg);
	if m.textSig == sig then
		return m.text;
	end
	local out = {};
	if m.kind == "spell" and not m.new then
		for _, r in ipairs(m.rows) do
			if (r.after ~= nil or r.way == "=") and CP.Shown(r.kind, cfg) then
				local line = format("|c%s%s|r  %s", GREY, r.label, CP.ChangeText(r));
				local room = r.kind == "cd" and cfg.cardRoom ~= false and CP.RoomText(r);
				if room then
					line = line .. format("  |c%s%s|r", GREY, room);
				end
				table.insert(out, line);
			end
		end
	elseif m.kind == "jewel" and cfg.cardJewelry ~= false then
		local most = max(1, floor(tonumber(cfg.cardJewelryLines) or 3));
		local shown, left = 0, 0;
		if m.allDmg and CP.Shown("dmg", cfg) then
			table.insert(out, format("|c%sAll spells|r  |c%s%s|r", GREY, m.allDmg >= 0 and GREEN or RED, Signed(m.allDmg)));
		end
		-- the biggest changes first (by how much of the number moves); a maxed one last
		local pick = {};
		for _, r in ipairs(m.rows) do
			if r.spell and (r.after ~= nil or r.way == "=") and CP.Shown(r.kind, cfg) then
				local w = 0;
				if type(r.now) == "number" and type(r.after) == "number" and r.now > 0 then
					w = abs(r.after - r.now) / r.now;
				elseif r.after ~= nil then
					w = 0.5;
				end
				table.insert(pick, { r = r, w = w, n = getn(pick) });
			end
		end
		table.sort(pick, function(a, b)
			if a.w ~= b.w then
				return a.w > b.w;
			end
			return a.n < b.n;
		end);
		for _, e in ipairs(pick) do
			local r = e.r;
			do
				if shown < most then
					table.insert(out, format("|c%s%s|r  %s", GREY, r.name or r.label or "", CP.ChangeText(r)));
					shown = shown + 1;
				else
					left = left + 1;
				end
			end
		end
		if left > 0 then
			table.insert(out, format("|c%s+%d more|r", GREY, left));
		end
	end
	m.textSig = sig;
	m.text = getn(out) > 0 and table.concat(out, "\n") or nil;
	return m.text;
end

-- ------------------------------------------------------------------ the window

local AZERITE = "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\";
local RARITY_RGB = { [0] = { 0.75, 0.75, 0.75 }, { 0.28, 0.66, 0.41 }, { 0.34, 0.57, 0.83 }, { 0.66, 0.40, 0.79 }, { 0.88, 0.60, 0.26 } };

local function Font(fs, size, fallback)
	local object = _G["AzeriteFont" .. size .. "Outline"];
	fs:SetFontObject(object or fallback);
	if fs.SetShadowOffset then
		fs:SetShadowOffset(0, object and 0 or 1);
	end
end

local function Backdrop()
	local azerite = type(IsAddOnLoaded) == "function" and IsAddOnLoaded("AzerothSurvivorsUI");
	if azerite then
		return { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = AZERITE .. "border-tooltip", edgeSize = 32, tile = true,
			insets = { left = 8, right = 8, top = 16, bottom = 16 } }, 16, 20;
	end
	return { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16, tile = true,
		insets = { left = 4, right = 4, top = 4, bottom = 4 } }, 10, 10;
end

local ROWS = 12;
local panels = {};
CP.panels = panels;

local function MakePanel(b, i)
	local p = CreateFrame("Frame", "LairWatchCardPreview" .. i, b);
	local bd, padX, padY = Backdrop();
	p.padX, p.padY = padX, padY;
	p:SetWidth(CP.W);
	p:SetHeight(80);
	p:SetBackdrop(bd);
	p:SetBackdropColor(0.02, 0.02, 0.02, 0.94);
	p:SetBackdropBorderColor(1, 1, 1, 1);
	p:SetFrameLevel(b:GetFrameLevel() + 30);
	p:EnableMouse(false);
	p.icon = p:CreateTexture(nil, "ARTWORK");
	p.icon:SetWidth(22);
	p.icon:SetHeight(22);
	p.icon:SetPoint("TOPLEFT", p, "TOPLEFT", padX, -padY);
	p.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
	p.title = p:CreateFontString(nil, "OVERLAY");
	Font(p.title, 14, GameFontNormal);
	p.title:SetJustifyH("LEFT");
	p.title:SetPoint("TOPLEFT", p.icon, "TOPRIGHT", 7, 1);
	p.title:SetPoint("RIGHT", p, "RIGHT", -padX, 0);
	p.sub = p:CreateFontString(nil, "OVERLAY");
	Font(p.sub, 11, GameFontHighlightSmall);
	p.sub:SetJustifyH("LEFT");
	p.sub:SetTextColor(0.5, 0.5, 0.5);
	p.sub:SetPoint("TOPLEFT", p.title, "BOTTOMLEFT", 0, -2);
	-- the rule under the head, in the card's rarity colour, fading out to both ends (the cards' own)
	p.ruleL = p:CreateTexture(nil, "ARTWORK");
	p.ruleL:SetTexture("Interface\\Buttons\\WHITE8X8");
	p.ruleL:SetHeight(1);
	p.ruleL:SetWidth((CP.W - 2 * padX) / 2);
	p.ruleR = p:CreateTexture(nil, "ARTWORK");
	p.ruleR:SetTexture("Interface\\Buttons\\WHITE8X8");
	p.ruleR:SetHeight(1);
	p.ruleR:SetWidth((CP.W - 2 * padX) / 2);
	p.rows = {};
	for n = 1, ROWS do
		local r = {};
		r.icon = p:CreateTexture(nil, "ARTWORK");
		r.icon:SetWidth(14);
		r.icon:SetHeight(14);
		r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
		r.label = p:CreateFontString(nil, "OVERLAY");
		Font(r.label, 12, GameFontHighlightSmall);
		r.label:SetJustifyH("LEFT");
		r.label:SetTextColor(0.6, 0.6, 0.6);
		r.value = p:CreateFontString(nil, "OVERLAY");
		Font(r.value, 12, GameFontHighlightSmall);
		r.value:SetJustifyH("RIGHT");
		p.rows[n] = r;
	end
	p.note = p:CreateFontString(nil, "OVERLAY");
	Font(p.note, 11, GameFontHighlightSmall);
	p.note:SetJustifyH("LEFT");
	p.note:SetJustifyV("TOP");
	p.note:SetWidth(CP.W - 2 * padX);
	if p.note.SetSpacing then
		p.note:SetSpacing(2);
	end
	p.fade = 0;
	p:Hide();
	return p;
end

local function H(fs)
	return (fs.GetStringHeight and fs:GetStringHeight()) or fs:GetHeight() or 12;
end

-- Fill window p with model m; its height to fit.
function CP.Paint(p, m)
	local padX, padY = p.padX, p.padY;
	if m.icon and m.icon ~= "" then
		local path = string.find(m.icon, "\\", 1, true) and m.icon or ("Interface\\Icons\\" .. m.icon);
		p.icon:SetTexture(path);
		p.icon:Show();
	else
		p.icon:SetTexture(nil);
		p.icon:Hide();
	end
	local rgb = RARITY_RGB[m.rarity or 0] or RARITY_RGB[0];
	local nameColor = m.kind == "jewel" and format("ff%02x%02x%02x", floor(rgb[1] * 255), floor(rgb[2] * 255), floor(rgb[3] * 255)) or GOLD;
	p.title:SetText(format("|c%s%s|r", nameColor, m.name or ""));
	p.sub:SetText(m.kind == "jewel" and (m.sub or "") or (m.rankText or ""));
	p.ruleL:ClearAllPoints();
	p.ruleR:ClearAllPoints();
	local y = padY + 26 + 6;
	p.ruleL:SetPoint("TOPRIGHT", p, "TOP", 0, -y);
	p.ruleR:SetPoint("TOPLEFT", p, "TOP", 0, -y);
	p.ruleL:SetGradientAlpha("HORIZONTAL", rgb[1], rgb[2], rgb[3], 0, rgb[1], rgb[2], rgb[3], 0.6);
	p.ruleR:SetGradientAlpha("HORIZONTAL", rgb[1], rgb[2], rgb[3], 0.6, rgb[1], rgb[2], rgb[3], 0);
	y = y + 8;
	-- the switched-on kinds; the stats the card doesn't move too, unless switched off
	local cfg = Cfg();
	local list, extra = {}, {};
	for _, r in ipairs(m.rows) do
		if CP.Shown(r.kind, cfg) and (cfg.cardUnchanged ~= false or r.after ~= nil or r.way == "=") then
			table.insert(list, r);
			local room = r.kind == "cd" and cfg.cardRoom ~= false and CP.RoomText(r);
			if room then
				table.insert(extra, { tone = "info", text = room .. ((r.more or 0) >= 1 and format(" · %d card%s", r.more, r.more == 1 and "" or "s") or "") });
			end
			if r.gain then
				table.insert(extra, { tone = "info", text = Signed(r.gain) .. " a hit" });
			end
		end
	end
	if m.allDmg and CP.Shown("dmg", cfg) then
		table.insert(extra, 1, { tone = m.allDmg >= 0 and "good" or "bad", text = "All spells " .. Signed(m.allDmg) });
	end
	local shown = 0;
	for n = 1, ROWS do
		local r, src = p.rows[n], list[n];
		if src then
			shown = n;
			r.label:ClearAllPoints();
			r.value:ClearAllPoints();
			local x = padX;
			if src.icon then
				r.icon:SetTexture(src.icon);
				r.icon:ClearAllPoints();
				r.icon:SetPoint("TOPLEFT", p, "TOPLEFT", padX, -y);
				r.icon:Show();
				x = padX + 18;
			elseif src.spell then
				r.icon:Hide();
				x = padX + 18;
			else
				r.icon:Hide();
			end
			r.label:SetPoint("TOPLEFT", p, "TOPLEFT", x, -y - 1);
			r.value:SetPoint("TOPRIGHT", p, "TOPRIGHT", -padX, -y - 1);
			local label = src.label or "";
			if src.lost then
				label = label .. " |cff808080(lost)|r";
			end
			r.label:SetText(label);
			if src.spell then
				r.label:SetTextColor(0.85, 0.85, 0.85);
			else
				r.label:SetTextColor(0.6, 0.6, 0.6);
			end
			r.value:SetText(CP.ChangeText(src));
			r.label:Show();
			r.value:Show();
			y = y + 17;
		else
			r.icon:Hide();
			r.label:Hide();
			r.value:Hide();
		end
	end
	local notes = {};
	if getn(list) > ROWS then
		table.insert(notes, format("|c%s+%d more|r", TONE.info, getn(list) - ROWS));
	end
	for _, nt in ipairs(extra) do
		table.insert(notes, format("|c%s%s|r", TONE[nt.tone] or TONE.info, nt.text));
	end
	for _, nt in ipairs(m.notes) do
		table.insert(notes, format("|c%s%s|r", TONE[nt.tone] or TONE.info, nt.text));
	end
	if getn(notes) > 0 then
		p.note:ClearAllPoints();
		p.note:SetPoint("TOPLEFT", p, "TOPLEFT", padX, -(y + (shown > 0 and 5 or 0)));
		p.note:SetText(table.concat(notes, "\n"));
		p.note:Show();
		y = y + (shown > 0 and 5 or 0) + H(p.note);
	else
		p.note:SetText("");
		p.note:Hide();
	end
	p:SetHeight(floor(y + padY + 2));
end

-- ------------------------------------------------------------------ on the game's cards

local function Card(i)
	return _G["AZSCard" .. i];
end

-- Which card has the game's focus: its rim light (rimFocus, 0 to 1), else the mouse.
function CP.Focused()
	local best, bv;
	for i = 1, CP.MAX_CARDS do
		local b = Card(i);
		if b and b:IsShown() then
			if type(MouseIsOver) == "function" and MouseIsOver(b) then
				return i;
			end
			local v = tonumber(b.rimFocus);
			if v and v >= 0.5 and (not bv or v > bv) then
				best, bv = i, v;
			end
		end
	end
	return best;
end

local function CardCount()
	local hand = AZS_CARDS;
	local n = type(hand) == "table" and type(hand.cards) == "table" and getn(hand.cards) or 0;
	return max(1, min(CP.MAX_CARDS, n));
end

-- The window's side of card i: its outer side (left of the hand's middle: left), the right for the
-- middle one; the other side when the game's own tooltip (a new spell's description) is up on this
-- side or the screen ends.
function CP.Side(i, n, b)
	local side = (i <= floor(n / 2)) and "LEFT" or "RIGHT";
	if type(GameTooltip) == "table" and GameTooltip.IsShown and GameTooltip:IsShown() and GameTooltip.GetOwner then
		local owner = GameTooltip:GetOwner();
		local o = owner;
		for _ = 1, 4 do
			if not o then
				break;
			end
			if o == b then
				side = side == "RIGHT" and "LEFT" or "RIGHT";
				break;
			end
			o = o.GetParent and o:GetParent();
		end
	end
	if b and b.GetLeft and b.GetRight and UIParent and UIParent.GetRight then
		local s = b:GetEffectiveScale() / max(0.01, UIParent:GetEffectiveScale());
		local l, r = b:GetLeft(), b:GetRight();
		local room = (CP.W + CP.GAP) * s;
		if l and r then
			if side == "RIGHT" and r * s + room > (UIParent:GetRight() or 1e9) then
				side = "LEFT";
			elseif side == "LEFT" and l * s - room < 0 then
				side = "RIGHT";
			end
		end
	end
	return side;
end

-- The card shows this hand's card i (and not the one leaving): its name matches.
local function Matches(b, m)
	local t = b.title and b.title.GetText and b.title:GetText();
	if not t or not m or not m.name then
		return false;
	end
	return string.find(Plain(t), m.name, 1, true) ~= nil;
end

local cache = { hand = nil, at = 0, models = {}, key = "" };
CP.cache = cache;
local written, base = {}, {};
CP.written = written;

local handOf, handText = {}, nil; -- (what the last one was made of: made again only when one of them changes)
local function Signature()
	local hand = AZS_CARDS;
	local tips = type(hand) == "table" and hand.tips;
	local o = handOf;
	local same = handText and o.hand == hand and o.spells == AZS_SPELLS and o.stats == AZS_RUNSTATS and o.tips == AZS_SPELLTIPS
		and o.gear == AZS_GEAR and o.has == (type(tips) == "table");
	if same and o.has then
		for i = 1, CP.MAX_CARDS do
			if o[i] ~= (tips[i] and string.len(tips[i]) or 0) then
				same = false;
				break;
			end
		end
	end
	if same then
		return handText;
	end
	o.hand, o.spells, o.stats, o.tips, o.gear, o.has = hand, AZS_SPELLS, AZS_RUNSTATS, AZS_SPELLTIPS, AZS_GEAR, type(tips) == "table";
	if o.has then
		for i = 1, CP.MAX_CARDS do
			o[i] = tips[i] and string.len(tips[i]) or 0;
		end
	end
	local t = "";
	if type(tips) == "table" then
		for i = 1, CP.MAX_CARDS do
			t = t .. "|" .. tostring(tips[i] and string.len(tips[i]) or 0);
		end
	end
	handText = tostring(hand) .. tostring(AZS_SPELLS) .. tostring(AZS_RUNSTATS) .. tostring(AZS_SPELLTIPS) .. tostring(AZS_GEAR) .. t;
	return handText;
end

function CP.Models()
	local sig = Signature();
	if sig ~= cache.key then
		cache.key = sig;
		CP.Track();
		cache.models = {};
		for i = 1, CP.MAX_CARDS do
			cache.models[i] = CP.Model(AZS_CARDS, i) or false;
		end
	end
	return cache.models;
end

local function HidePanel(i)
	local p = panels[i];
	if p and p:IsShown() then
		p:Hide();
		p.fade = 0;
	end
end

function CP.HideAll()
	for i = 1, CP.MAX_CARDS do
		HidePanel(i);
	end
end

-- The card's own lines: write them in its empty text space, or take back what was written.
local function CardLines(i, b, m, on)
	local det = b.detail;
	if not (det and det.GetText and det.SetText) then
		return;
	end
	-- Shift's compare: the game has its own text there now, and puts ours back with it
	if b.saved then
		return;
	end
	local cur = det:GetText() or "";
	local w = written[i];
	local mine = w ~= nil and cur == w;
	if w and not mine then
		written[i], base[i] = nil, nil; -- the game wrote its own since
	end
	-- a card leaving (the next hand already in) keeps what it had as it fades
	if on and not (m and Matches(b, m)) then
		return;
	end
	local gameText = mine and (base[i] or "") or cur;
	local add = on and m and CP.CardText(m) or nil;
	-- a spell card's only into its empty space (a new spell's description stays alone); a jewelry
	-- card's under the server's own lines
	if add and m.kind == "spell" and gameText ~= "" then
		add = nil;
	end
	local want = add and (gameText ~= "" and (gameText .. "\n" .. add) or add) or nil;
	if want then
		if cur ~= want then
			det:SetText(want);
			written[i], base[i] = want, gameText;
			if b.Fit and b.textVisible ~= false then
				pcall(b.Fit);
			end
		end
	elseif mine then
		-- switched off, every kind off, or the cards closing: the card as the game left it
		det:SetText(gameText);
		written[i], base[i] = nil, nil;
		if b.Fit then
			pcall(b.Fit);
		end
	end
end

function CP.Update(elapsed)
	local cfg = Cfg();
	local frame = _G.AZSCardsFrame;
	local on = cfg.enabled ~= false and frame and frame:IsShown();
	-- (1.41.02) both off: nothing worked out, only what was shown taken back
	if not (cfg.cardLines or cfg.cardPreview) then
		if CP.anyShown then
			CP.anyShown = false;
			CP.HideAll();
			for i = 1, CP.MAX_CARDS do
				local b = Card(i);
				if b then
					CardLines(i, b, nil, false);
				end
			end
		end
		return;
	end
	CP.anyShown = true;
	local confirm = _G.AZSReplaceConfirm;
	local models = on and CP.Models() or {};
	local focus = on and CP.Focused();
	local n = CardCount();
	for i = 1, CP.MAX_CARDS do
		local b = Card(i);
		local m = models[i] or nil;
		if b then
			CardLines(i, b, m, on and cfg.cardLines ~= false and b:IsShown());
		end
		local want = on and cfg.cardPreview ~= false and b and b:IsShown() and m and i == focus
			and not b.saved and not (confirm and confirm:IsShown()) and Matches(b, m);
		if want then
			local p = panels[i];
			if not p then
				p = MakePanel(b, i);
				panels[i] = p;
			end
			local sig = CP.Sig(cfg);
			if p.model ~= m or p.sig ~= sig then
				p.model, p.sig = m, sig;
				CP.Paint(p, m);
			end
			local side = CP.Side(i, n, b);
			if p.side ~= side then
				p.side = side;
				p:ClearAllPoints();
				if side == "LEFT" then
					p:SetPoint("TOPRIGHT", b, "TOPLEFT", -CP.GAP, -4);
				else
					p:SetPoint("TOPLEFT", b, "TOPRIGHT", CP.GAP, -4);
				end
			end
			-- it fades in, and with the card's own text (out when a pick takes the cards away)
			p.fade = min(1, (p.fade or 0) + (elapsed or 0) / 0.12);
			local text = tonumber(b.textAlpha) or 1;
			p:SetAlpha(p.fade * text);
			if not p:IsShown() then
				p:Show();
			end
		else
			HidePanel(i);
		end
	end
end

-- The driver: runs while the cards are up.
local driver = CreateFrame("Frame");
CP.driver = driver;
local hooked = false;
local function Hook()
	if hooked then
		return true;
	end
	local frame = _G.AZSCardsFrame;
	if not frame or not frame.HookScript then
		return false;
	end
	hooked = true;
	frame:HookScript("OnShow", function()
		driver:Show();
	end);
	frame:HookScript("OnHide", function()
		CP.HideAll();
		for i = 1, CP.MAX_CARDS do
			local b = Card(i);
			if b then
				CardLines(i, b, nil, false);
			end
		end
	end);
	return true;
end
CP.Hook = Hook;

local idle = 0;
driver:SetScript("OnUpdate", function(self, elapsed)
	if not Hook() then
		-- the game's cards not there (yet): look again for a few seconds, then wait for an addon to load
		idle = idle + (elapsed or 0);
		if idle > 5 then
			self:Hide();
		end
		return;
	end
	local frame = _G.AZSCardsFrame;
	local ok, err = pcall(CP.Update, elapsed);
	if not ok then
		CP.lastError = err;
		if LW.tele and LW.tele.Report then
			LW.tele.Report("card preview", err);
		end
		CP.HideAll();
	end
	if not (frame and frame:IsShown()) then
		self:Hide();
	end
end);
driver:RegisterEvent("PLAYER_LOGIN");
driver:RegisterEvent("ADDON_LOADED");
driver:SetScript("OnEvent", function(self)
	if Hook() then
		if _G.AZSCardsFrame:IsShown() then
			self:Show();
		end
	elseif idle > 5 then
		idle = 0;
		self:Show();
	end
end);

-- /lairs cards: what the preview reads (for a report).
function CP.Status(print)
	local models = CP.Models();
	local hand = AZS_CARDS;
	print(format("Card numbers: on the cards %s, window %s; hand: %s", Cfg().cardLines and "on" or "off",
		Cfg().cardPreview and "on" or "off", type(hand) == "table" and tostring(hand.kind) or "none"));
	for i = 1, CP.MAX_CARDS do
		local m = models[i];
		if m then
			local parts = {};
			for _, r in ipairs(m.rows) do
				table.insert(parts, (r.label ~= "" and r.label or "-") .. " " .. Plain(CP.ChangeText(r)));
			end
			print(format("  %d. %s: %s", i, m.name or "?", table.concat(parts, "; ")));
			for _, nt in ipairs(m.notes) do
				print("     " .. Plain(nt.text));
			end
		end
	end
	if CP.lastError then
		print("  last error: " .. tostring(CP.lastError));
	end
end
