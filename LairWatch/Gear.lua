-- Your hero's gear as a code to copy: /lairs gear (or General > Gear export) opens a window with one
-- line of text, everything worn, for a gear planner outside the game to read. /lairs gear debug shows
-- the game's own lines it's made from, and how the asking for them went.
--
-- Where it comes from (the game's own addon messages):
--   * AZSARMOR, during a run: a row a slot, "slot,rarity,stars,icon,name,set,stats,ilvl,kind,implicit,
--     affixes,...", rows split by ";". An empty slot is its number alone.
--   * the bag's lines (AZSACCT): "bag;...", then "bagi;<part>;<item>|<item>|...", then "bagr;...". An
--     item is fields split by "~".
-- What it sends: one command, "bag <class id> worn", the game's own bag window's request for those lines.
-- (That window asks as you enter the world, and then only while it's open.) It goes out once your gear
-- has come in a run and no whole list has since you entered the world: up to 5 times, 3 seconds apart,
-- until one comes; and once each time the gear window opens during a run. Nothing else is sent.
--
-- The worn row doesn't say which of its lines the Forge has changed; the item's own entry in the bag
-- does. So the two are matched by name, item level and affixes.
--
-- The code: AZG1!<class>!<locale>!<version>!<the AZSARMOR message>!f=<slot>:<line>:<times>,...
-- The message goes in as it came ("|" as %7C, no line breaks); "!f=" lists the reforged items by slot,
-- and is left out when there are none.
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
-- { armor, at (time()), locale, version (the client's as it came), bag (the raw items worn) }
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

-- a part of the code's head: none of the marks it's split by
local function Head(s)
	return (string.gsub(tostring(s or ""), "[!|%s]", ""));
end

-- ─── asking for the bag ──────────────────────────────────────────────────────────────────────

G.WAIT = 3;    -- seconds an answer is waited for
G.TRIES = 5;   -- asks in a run, at most (the gear window's own apart)

-- since you entered the world: armor (your gear has come), full (a whole bag list has), tries (asks made
-- for the run), due (when the wait for an answer is over), asked (every ask), bag, bagi, bagr (the lines
-- that came), err (the last error a "bagr" named)
local ask;
local function NewAsk()
	ask = { armor = false, full = false, tries = 0, due = nil, asked = 0, bag = 0, bagi = 0, bagr = 0, err = nil };
end
NewAsk();
G.Refresh = function() end;   -- (the window's, below)

local waiter = CreateFrame("Frame");
waiter:Hide();

-- The request, as the game's own bag window makes it. False if it can't be made.
local function Ask()
	local token = Token();
	local id = token and ClassId(token);
	if not id or type(AZS) ~= "table" or type(AZS.SendCommand) ~= "function" then
		return false;
	end
	ask.asked = ask.asked + 1;
	ask.due = GetTime() + G.WAIT;
	waiter:Show();
	AZS.SendCommand("bag " .. id .. " worn");
	return true;
end

-- Whether a run is on (its gear has come, and it hasn't ended).
local function InRun()
	local ph = type(AZS_RUN) == "table" and AZS_RUN.ph;
	return ask.armor and ph ~= "dead" and ph ~= "victory";
end

-- For the run: once the gear has come, till a whole list has or the tries are used up.
local function AskForRun()
	if InRun() and not ask.full and ask.tries < G.TRIES and Ask() then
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
	mine.version = Head(type(GetBuildInfo) == "function" and (GetBuildInfo()));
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
	StopWaiting();
	G.Refresh();
end

-- ─── the texts ───────────────────────────────────────────────────────────────────────────────

-- As it can stand in one line of an edit box, which reads "|" as a colour code's start.
local function OneLine(s)
	return (string.gsub(string.gsub(s, "[\r\n]", ""), "|", "%%7C"));
end

-- The code, the worn rows (Worn) and the gear it's from; nil with no gear seen.
function G.Code()
	local mine, token = Mine();
	if not mine or type(mine.armor) ~= "string" then
		return nil;
	end
	local code = table.concat({ "AZG1", string.lower(token), Head(mine.locale), Head(mine.version), OneLine(mine.armor) }, "!");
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
	return string.format("asked=%d; came back: bag=%d bagi=%d bagr=%d; whole list=%s; class id=%s; err=%s", ask.asked, ask.bag, ask.bagi, ask.bagr,
		ask.full and "yes" or "no", tostring(token and ClassId(token) or "unknown"), OneLine(ask.err or "none"));
end

-- How the asking went, then the game's own lines: the AZSARMOR message and the bag's items your class
-- wears, one a line. And the gear they're from, nil with none seen.
function G.Debug()
	local mine = Mine();
	local out = { Asking() };
	if mine and type(mine.armor) == "string" then
		table.insert(out, OneLine(mine.armor));
	end
	for _, item in ipairs(mine and type(mine.bag) == "table" and mine.bag or {}) do
		table.insert(out, OneLine(item));
	end
	return table.concat(out, "\n"), getn(out) > 1 and mine or nil;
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
		table.insert(out, "Asking the game which items were reforged...");
	elseif type(mine.bag) ~= "table" then
		table.insert(out, (ask.asked > 0 and "The game hasn't answered with the bag" or "The bag hasn't been seen") .. ", so nothing here says which items were reforged or what they cost.");
	elseif getn(unknown) > 0 then
		table.insert(out, "Couldn't tell whether these were reforged: " .. table.concat(unknown, ", ") .. ".");
	end
	return table.concat(out, "\n");
end

-- ─── the window ──────────────────────────────────────────────────────────────────────────────

local win;
local WIDTH = 720;
local FIELD_Y, LINE_H = -92, 15;   -- where the text field starts; a price row's height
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
		Ask();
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

local onArmor, onBag = false, false;
local function Hook()
	if type(AZS) ~= "table" then
		return;
	end
	if not onArmor and type(AZS.On) == "function" then
		onArmor = true;
		AZS.On("AZSARMOR", Safely(OnArmor));
	end
	if not onBag and type(AZS.OnAcct) == "function" then
		onBag = true;
		AZS.OnAcct("bag", Safely(OnBag));
		AZS.OnAcct("bagi", Safely(OnBagItems));
		AZS.OnAcct("bagr", Safely(OnBagEnd));
	end
end

Hook();
local f = CreateFrame("Frame");
f:RegisterEvent("PLAYER_ENTERING_WORLD");
f:SetScript("OnEvent", function()
	Hook();   -- (if the game's own addon came after this one)
	StopWaiting();
	NewAsk();
	list = nil;
end);
