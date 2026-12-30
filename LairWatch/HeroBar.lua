-- LairWatch (1.29): the hero bar, brought over from Azeroth Survivors Telegraphs 1.2.4 with every
-- feature and setting it had. Your health as a bar you can move and lock (or float above or under
-- your hero), your shields laid over it in layers (each 100% of your max health a layer of its own
-- colour), your mana under it, your level by it, and your skills', jewelry's and buffs' icons with
-- their cooldowns. Every part has a switch on its page (Hero bar), with three looks to start from.
-- It can also hide the game's own player frame, the enemy's frame, your buffs by the minimap and
-- the game's skill and jewelry icons.
--
-- The original was written for the game's older client; this one reads the same things the way the
-- newer client gives them:
--   * health: UnitHealth / UnitHealthMax; mana (or rage, energy): UnitPower;
--   * your shield: the game's own number for it (AZS_RUN.sh, as its player frame shows it), else a
--     shield buff's tooltip ("Absorbs N damage.": the game writes your whole shield pool there);
--   * skills: the game's spell list (AZS_SPELLS: each spell's icon, name and cooldown), else action
--     slots 1-6 with their cooldowns;
--   * jewelry: what you wear (AZS_GEAR: each piece's name and icon), its clock from AZS_GetTimers;
--   * buffs: the game's own list of them (AZS_PLAYER_BUFFS), else the client's auras;
--   * your level: AZS_RUN.lvl;
--   * the icons to choose from (HeroCatalog.lua): this game's own spells for all 12 classes, its
--     jewelry and the buffs it gives you, from its data (tools/make_herocatalog.py).

LairWatch = LairWatch or {};
local LW = LairWatch;
local B = { icons = {}, parked = {}, groups = {}, buffMax = {}, names = {}, test = nil, shown = {} };
LW.heroBar = B;
local Say, Tint, SeenOn, Pin = LW.Say, LW.Tint, LW.Seen, LW.Pin; -- (Draw.lua: only what changed is sent)

local floor, max, min, abs = math.floor, math.max, math.min, math.abs;
local function getglobal(name)
	return _G and _G[name];
end
local getn = table.getn;

-- Whether the game's cards are up (a level's or a new piece of jewelry's): its "choosing" phase.
function B.CardsUp()
	local ph = type(AZS_GetPhase) == "function" and AZS_GetPhase() or (AZS_RUN and AZS_RUN.ph);
	return ph == "choosing";
end

local SOLID = "Interface\\Buttons\\WHITE8X8";
local SHADED = "Interface\\TargetingFrame\\UI-StatusBar";
local GLOW = "Spells\\GENERICGLOW64";
local RIM = "Interface\\Buttons\\UI-ActionButton-Border";
local FONT = "Fonts\\FRIZQT__.TTF";
local SKILL_SLOTS = { 1, 2, 3, 4, 5, 6 };   -- the game's spell slots (action bars 1 to 6)
local SHIELD_PAT = "Absorbs ([%d%.,]+) damage";            -- a shield buff's line: your whole pool
local SHIELD_OWN_PAT = "Absorbs up to ([%d%.,]+) damage";    -- or that one shield's own amount
local CLASS = {
	warrior = { 0.78, 0.61, 0.43 }, paladin = { 0.96, 0.55, 0.73 }, hunter = { 0.67, 0.83, 0.45 },
	rogue = { 1, 0.96, 0.41 }, priest = { 0.95, 0.95, 0.95 }, shaman = { 0.0, 0.44, 0.87 },
	mage = { 0.41, 0.8, 0.94 }, warlock = { 0.58, 0.51, 0.79 }, druid = { 1, 0.49, 0.04 },
	deathknight = { 0.77, 0.12, 0.23 }, monk = { 0.0, 1, 0.59 }, demonhunter = { 0.64, 0.19, 0.79 },
};
local POWER = { [0] = { 0.25, 0.5, 1 }, [1] = { 0.9, 0.2, 0.2 }, [2] = { 1, 0.5, 0.25 }, [3] = { 1, 0.85, 0.2 },
	[6] = { 0, 0.82, 1 } };
-- the game's own frames it can hide: yours, the enemy's (the client's and the game's own UI's)
local PLAYER_FRAMES = { "PlayerFrame", "AzerothSurvivorsUnitFramePlayer", "AzerothSurvivorsUnitFramePlayerAlternate",
	"AzeriteUnitFramePlayer" };
-- your buffs by the minimap: their own setting
-- (and your debuffs' buttons by name, as the original had them: should anything move them out of the
-- buff frame into a row of their own, they'd stay; this client's are DebuffButtonN)
local BUFF_FRAMES = { "BuffFrame", "TemporaryEnchantFrame", "ConsolidatedBuffs", "AzerothSurvivorsBuffHeaderFrame",
	"AzerothSurvivorsBuffHeader" };
for i = 1, 16 do
	table.insert(BUFF_FRAMES, "DebuffButton" .. i);
end
local TARGET_FRAMES = { "TargetFrame", "TargetFrameToT", "TargetofTargetFrame", "ComboFrame", "AzerothSurvivorsUnitFrameTarget",
	"AzerothSurvivorsUnitFrameToT" };
B.PLAYER_FRAMES, B.BUFF_FRAMES, B.TARGET_FRAMES = PLAYER_FRAMES, BUFF_FRAMES, TARGET_FRAMES;

-- Every setting and where it starts (the Sleek look).
local DEF = {
	-- off to start with: it's turned on in its settings page
	-- anchor: "screen" (where you put it), "hero" (`above` yd over your feet) or "under" (its top
	-- `below` px under your feet)
	on = false, locked = true, anchor = "screen", point = "BOTTOM", rel = "BOTTOM", x = 0, y = 190, above = 2.8, below = 20,
	width = 230, height = 16, scale = 1, alpha = 1, fadeFull = false, fadeAlpha = 0.35,
	look = "sleek", texture = "shaded",
	healthColor = "health", healthRGB = { 0.25, 0.8, 0.35 }, bgAlpha = 0.55, border = true, gloss = true,
	sheen = true, smooth = true, trail = true, lowAt = 30,
	text = "percent", textSize = 11, textPos = "center", textShield = false,
	power = false, powerHeight = 4,
	-- your level in the run: "left" (a part at the bar's left end), "inside" or "above"
	level = false, levelPos = "left", levelSize = 11, levelRGB = { 1, 0.82, 0.2 },
	shield = true, shieldLook = "energy", shieldText = true, shieldAlpha = 0.7, shieldFx = true,
	-- "amount": layers as long as the shield holds; "marker": the bar's right end (shieldMark %)
	-- covered while you have any shield, the same however much it holds
	shieldStyle = "amount", shieldMark = 25,
	-- "amount"'s end: "left" (it fills from the bar's left end and wears away from its right) or
	-- "right" (the other way round)
	shieldFrom = "left",
	-- your health the same way: "left" (fills from the bar's left end, drains from its right) or "right"
	hpFrom = "left",
	-- the light running along the shield in the Energy look
	shieldSheen = true,
	shield1 = { 0.35, 0.75, 1 }, shield2 = { 1, 0.78, 0.25 }, shield3 = { 0.85, 0.45, 1 },
	-- the bell shield of a priest's Mythic set (this game's own: AZS_RUN.bsh, apart from the rest of
	-- your shield, with its seconds left): a gold band along the bar's lower part, as the game's own
	-- player frame shows it
	bell = true, bellRGB = { 1, 0.77, 0.16 },
	skills = true, jewelry = true, buffs = false, buffsMax = 8,
	-- a skill's icon only while it's on cooldown
	skillsCooling = false,
	iconSize = 22, iconGap = 3, iconSide = "below", iconRows = "each", iconAlign = "center",
	-- cooldowns on the icons: off to start with (what you have, not when it's back); each part when on
	cooldowns = false, sweep = true, timers = true, glow = true, grey = true,
	hidePlayer = false, hideTarget = false, hideBuffs = false,
	-- the game's skill and jewelry icons under your frame (its "build" part), hidden: nil or true
	hideBuild = false,
	-- the experience bar (1.35): your experience to the next level (AZS_RUN.xp of .xpn), a strip of the
	-- bar's own: "below" the bar, "above" it or "inside" (along the health's lower edge)
	xp = false, xpPos = "below", xpHeight = 5, xpGap = 1, xpWidth = 100, xpAlign = "center",
	xpTexture = "shaded", xpRGB = { 0.45, 0.09, 0.9 }, xpRGB2 = { 0.82, 0.55, 1 }, xpGradient = true,
	xpBgAlpha = 0.6, xpBgRGB = { 0.05, 0.02, 0.09 }, xpBorder = true,
	-- its numbers: "none", "percent", "value" (xp / needed), "left" (still to go), "both" or "level"
	-- (Lv 12 · 37%); where: "on" the bar, "left" or "right" in it, "outside" past its right end, "above"
	xpText = "percent", xpTextSize = 9, xpTextPos = "outside", xpTextRGB = { 0.9, 0.82, 1 },
	-- marks across it (0, or 4, 5, 10 or 20 parts), eased fill, a light running along it, a flash at a
	-- level up, the level-ups waiting (stored, AZS_RUN.sl) beside it (it shows only in a run)
	xpStyle = "game", xpTicks = 0, xpSmooth = true, xpSheen = true, xpFlash = true, xpPending = true,
	-- (1.36) on its own: a frame of its own anywhere on the screen (shown even with the hero bar off),
	-- its own width, scale and opacity, dragged while unlocked (or in edit mode); its place kept in the
	-- screen's units, as the hero bar's
	xpDetach = false, xpLocked = true, xpBarWidth = 300, xpScale = 1, xpAlpha = 1,
	xpPoint = "BOTTOM", xpRel = "BOTTOM", xpX = 0, xpY = 160,
	-- (1.36) experience a minute or a second: "none", "min", "sec" or "both"; over the whole run or the
	-- last minute; with the numbers or at a place of its own
	xpRate = "none", xpRateOver = "run", xpRatePos = "with",
	v = 4,
};

-- The three looks: what each sets (position, the icon groups and the hiding stay yours).
B.LOOKS = {
	subdued = { width = 200, height = 9, alpha = 0.85, texture = "flat", healthColor = "custom", healthRGB = { 0.42, 0.62, 0.48 },
		bgAlpha = 0.35, border = false, gloss = false, sheen = false, smooth = true, trail = false, lowAt = 0,
		text = "none", powerHeight = 3, shieldLook = "flat", shieldAlpha = 0.5, shieldFx = false, shieldText = false,
		shield1 = { 0.55, 0.72, 0.85 }, shield2 = { 0.85, 0.78, 0.55 }, shield3 = { 0.72, 0.6, 0.82 },
		iconSize = 18, iconGap = 2, xpHeight = 3, xpTexture = "flat", xpGradient = false, xpSheen = false, xpBorder = false,
		xpBgAlpha = 0.35, xpText = "none" },
	sleek = { width = 230, height = 16, alpha = 1, texture = "shaded", healthColor = "health", bgAlpha = 0.55, border = true,
		gloss = true, sheen = true, smooth = true, trail = true, lowAt = 30, text = "percent", textSize = 11, powerHeight = 4,
		shieldLook = "energy", shieldAlpha = 0.7, shieldFx = true, shieldText = true,
		shield1 = { 0.35, 0.75, 1 }, shield2 = { 1, 0.78, 0.25 }, shield3 = { 0.85, 0.45, 1 },
		iconSize = 22, iconGap = 3, xpHeight = 5, xpTexture = "shaded", xpGradient = true, xpSheen = true, xpBorder = true,
		xpBgAlpha = 0.6, xpText = "percent", xpTextSize = 9 },
	bold = { width = 290, height = 22, alpha = 1, texture = "shaded", healthColor = "class", bgAlpha = 0.7, border = true,
		gloss = true, sheen = true, smooth = true, trail = true, lowAt = 35, text = "full", textSize = 13, powerHeight = 6,
		shieldLook = "energy", shieldAlpha = 0.85, shieldFx = true, shieldText = true,
		shield1 = { 0.3, 0.8, 1 }, shield2 = { 1, 0.75, 0.15 }, shield3 = { 0.95, 0.35, 1 },
		iconSize = 30, iconGap = 4, xpHeight = 7, xpTexture = "shaded", xpGradient = true, xpSheen = true, xpBorder = true,
		xpBgAlpha = 0.7, xpText = "both", xpTextSize = 10 },
};

-- The experience bar's colours, ready made (its colours only; "custom" is your own).
B.XP_STYLES = {
	game = { xpRGB = { 0.45, 0.09, 0.9 }, xpRGB2 = { 0.82, 0.55, 1 }, xpBgRGB = { 0.05, 0.02, 0.09 }, xpTextRGB = { 0.9, 0.82, 1 } },
	gold = { xpRGB = { 0.75, 0.45, 0.05 }, xpRGB2 = { 1, 0.86, 0.35 }, xpBgRGB = { 0.08, 0.05, 0.01 }, xpTextRGB = { 1, 0.9, 0.6 } },
	frost = { xpRGB = { 0.1, 0.45, 0.85 }, xpRGB2 = { 0.6, 0.95, 1 }, xpBgRGB = { 0.01, 0.04, 0.08 }, xpTextRGB = { 0.8, 0.95, 1 } },
	fel = { xpRGB = { 0.2, 0.6, 0.08 }, xpRGB2 = { 0.7, 1, 0.3 }, xpBgRGB = { 0.02, 0.06, 0.01 }, xpTextRGB = { 0.85, 1, 0.7 } },
	ember = { xpRGB = { 0.7, 0.1, 0.05 }, xpRGB2 = { 1, 0.6, 0.2 }, xpBgRGB = { 0.08, 0.02, 0.01 }, xpTextRGB = { 1, 0.85, 0.7 } },
	mono = { xpRGB = { 0.55, 0.55, 0.6 }, xpRGB2 = { 0.95, 0.95, 1 }, xpBgRGB = { 0.03, 0.03, 0.04 }, xpTextRGB = { 0.92, 0.92, 0.95 } },
};



local function Copy(v)
	if type(v) == "table" then
		return { v[1], v[2], v[3], v[4] };
	end
	return v;
end

-- Its settings, the defaults filled in (nil before the saved settings are there): LairWatchDB.heroBar.
function B.S()
	if type(LairWatchDB) ~= "table" then
		return nil;
	end
	local s = LairWatchDB.heroBar;
	if type(s) ~= "table" then
		s = {};
		LairWatchDB.heroBar = s;
	end
	-- the defaults filled in once for each settings table
	if B.filled ~= s then
		for k, v in pairs(DEF) do
			if s[k] == nil then
				s[k] = Copy(v);
			end
		end
		B.filled = s;
	end
	return s;
end

function B.Defaults()
	return DEF;
end

-- Your class, as the catalog names it ("warrior", "deathknight"...).
function B.Class()
	if type(UnitClass) ~= "function" then
		return nil;
	end
	local _, c = UnitClass("player");
	return c and string.lower(c) or nil;
end

-- A look: its settings over yours.
function B.ApplyLook(name)
	local s, look = B.S(), B.LOOKS[name];
	if not (s and look) then
		return;
	end
	for k, v in pairs(look) do
		s[k] = Copy(v);
	end
	s.look = name;
	B.dirty = true;
end

-- Put one of them on: its colours over yours.
function B.ApplyXPStyle(name)
	local s, st = B.S(), B.XP_STYLES[name];
	if not (s and st) then
		return;
	end
	for k, v in pairs(st) do
		s[k] = Copy(v);
	end
	s.xpStyle = name;
	B.dirty = true;
end

-- Everything back as it started (its place too).
function B.Reset()
	if type(LairWatchDB) == "table" then
		LairWatchDB.heroBar = nil;
		B.S();
		B.dirty = true;
		B.Park();
	end
end

---------------------------------------------------------------------------------------------
-- A tooltip's lines, read off the screen: SetAction, SetUnitBuff and the like.

local scan;
function B.TipLines(method, a, b)
	if not scan and type(CreateFrame) == "function" then
		scan = CreateFrame("GameTooltip", "LairWatchHeroScanTip", UIParent, "GameTooltipTemplate");
	end
	if not scan or type(scan[method]) ~= "function" then
		return nil;
	end
	if scan.SetOwner then
		scan:SetOwner(WorldFrame or UIParent, "ANCHOR_NONE");
	end
	if scan.ClearLines then
		scan:ClearLines();
	end
	local ok = pcall(scan[method], scan, a, b);
	if not ok then
		return nil;
	end
	local lines = {};
	local n = scan.NumLines and scan:NumLines() or 30;
	for i = 1, n do
		local fs = getglobal("LairWatchHeroScanTipTextLeft" .. i);
		local text = fs and fs.GetText and fs:GetText();
		if text then
			table.insert(lines, text);
		end
	end
	if scan.Hide then
		scan:Hide();
	end
	return lines;
end

---------------------------------------------------------------------------------------------
-- The game's own frames: hidden by moving them into a frame that never shows (as the game does
-- with its spare action buttons), so nothing of theirs can show them again; back where they were
-- when the setting is turned off. (A protected frame is never touched in combat: it's done once
-- combat ends.)

local attic = CreateFrame("Frame", "LairWatchHeroAttic", UIParent);
attic:Hide();

-- Shown again on the way back only when it would be: the enemy frames with something targeted.
local SHOWN_IF = { TargetFrame = "target", TargetFrameToT = "targettarget", TargetofTargetFrame = "targettarget",
	AzerothSurvivorsUnitFrameTarget = "target", AzerothSurvivorsUnitFrameToT = "targettarget" };
local UPDATE = { PlayerFrame = "PlayerFrame_Update", TargetFrame = "TargetFrame_Update", ComboFrame = "ComboFrame_Update",
	TargetFrameToT = "TargetofTarget_Update", TargetofTargetFrame = "TargetofTarget_Update" };

-- An enemy frame already hidden with a target there (something else keeps it away): put back as it
-- was, it isn't shown or updated.
local function Foreign(fr, name)
	local unit = name and SHOWN_IF[name];
	return unit ~= nil and UnitExists ~= nil and UnitExists(unit) and not fr:IsShown();
end

local function Locked()
	return type(InCombatLockdown) == "function" and InCombatLockdown() and true or false;
end

local function ParkOne(fr, name)
	if B.parked[fr] then
		return;
	end
	local protected = fr.IsProtected and fr:IsProtected();
	-- (its own Show kept, to put back: a UI addon may have set one, e.g. to keep it hidden)
	B.parked[fr] = { parent = fr:GetParent() or UIParent, shown = fr:IsShown(), name = name, show = rawget(fr, "Show"),
		foreign = Foreign(fr, name) and true or nil, protected = protected and true or nil };
	fr:SetParent(attic);
	fr:Hide();
	-- nothing of its own shows it again while it's put away (a protected frame keeps its own Show:
	-- its parent, never shown, keeps it out of sight)
	if not protected then
		fr.Show = function() end;
	end
end

local function Unpark(fr)
	local p = B.parked[fr];
	if not p then
		return;
	end
	B.parked[fr] = nil;
	if not p.protected then
		fr.Show = p.show;
	end
	fr:SetParent(p.parent);
	if p.foreign then
		-- not ours to show: left as it was
		return;
	end
	local unit = p.name and SHOWN_IF[p.name];
	if (unit and UnitExists and UnitExists(unit)) or (not unit and p.shown) then
		fr:Show();
	end
	local up = p.name and UPDATE[p.name] and getglobal(UPDATE[p.name]);
	if type(up) == "function" then
		pcall(up, fr);
	end
end

-- A group (yours, the enemy's, your buffs) hidden or back: the frames by name.
local function Group(key, names, on)
	if on and not B.groups[key] then
		local list = {};
		for i = 1, getn(names) do
			local fr = getglobal(names[i]);
			if type(fr) == "table" and fr.SetParent then
				table.insert(list, { fr, names[i] });
			end
		end
		for i = 1, getn(list) do
			ParkOne(list[i][1], list[i][2]);
		end
		B.groups[key] = list;
	elseif not on and B.groups[key] then
		local list = B.groups[key];
		for i = 1, getn(list) do
			Unpark(list[i][1]);
		end
		B.groups[key] = nil;
	end
end

function B.Park()
	local s = B.S();
	if not s then
		return;
	end
	if Locked() then
		B.dirty = true; -- once combat ends
		return;
	end
	Group("player", PLAYER_FRAMES, s.hidePlayer);
	Group("target", TARGET_FRAMES, s.hideTarget);
	Group("buffs", BUFF_FRAMES, s.hideBuffs);
end

-- What's hidden now, by name (for /lairs what).
function B.Hidden()
	local out = {};
	for _, p in pairs(B.parked) do
		table.insert(out, p.name or "(no name)");
	end
	table.sort(out);
	return out;
end

-- The game's skill and jewelry icons ("build"): whether the game's API can hide them.
function B.HasBuild()
	return type(AZS_SetHudShown) == "function" and type(AZS_IsHudShown) == "function";
end

---------------------------------------------------------------------------------------------
-- The frame and its pieces

local f;          -- the bar's frame
local P = {};     -- its textures and texts by name
local layers, tops = {}, {}; -- the shield's three layers and their top lines

local function Font(fs, size)
	if fs.size ~= size then
		local path = GameFontHighlightSmall and GameFontHighlightSmall.GetFont and GameFontHighlightSmall:GetFont() or FONT;
		fs:SetFont(path, size, "OUTLINE");
		fs.size = size;
	end
end

local function Tex(layer, path, blend, owner)
	local t = (owner or f):CreateTexture(nil, layer);
	t.owner = owner;
	t:SetTexture(path);
	t.path = path;
	if blend and t.SetBlendMode then
		t:SetBlendMode(blend);
	end
	t:Hide();
	t.on = false;
	return t;
end

-- Texture t at (x, y) from the bar's bottom left, w x h, coloured: only what changed is sent.
local function Put(t, x, y, w, h, r, g, b, a)
	if w < 0.5 or h < 0.5 or a <= 0.004 then
		if t.on then
			t:Hide();
			t.on = false;
		end
		return;
	end
	x, y = floor(x * 2 + 0.5) / 2, floor(y * 2 + 0.5) / 2;
	w, h = floor(w * 2 + 0.5) / 2, floor(h * 2 + 0.5) / 2;
	if t.x ~= x or t.y ~= y then
		t:ClearAllPoints();
		t:SetPoint("BOTTOMLEFT", t.owner or f, "BOTTOMLEFT", x, y);
		t.x, t.y = x, y;
	end
	if t.w ~= w then
		t:SetWidth(w);
		t.w = w;
	end
	if t.h ~= h then
		t:SetHeight(h);
		t.h = h;
	end
	if t.r ~= r or t.g ~= g or t.b ~= b or not t.a or abs(t.a - a) > 0.004 then
		t:SetVertexColor(r, g, b, min(1, a));
		t.r, t.g, t.b, t.a = r, g, b, a;
	end
	if not t.on then
		t:Show();
		t.on = true;
	end
end

local function Coords(t, l, r, top, bottom)
	if t.l ~= l or t.rr ~= r or t.tt ~= top or t.bb ~= bottom then
		t:SetTexCoord(l, r, top, bottom);
		t.l, t.rr, t.tt, t.bb = l, r, top, bottom;
	end
end

local function Off(t)
	if t.on then
		t:Hide();
		t.on = false;
	end
end

-- The experience bar's pieces on `owner` (the hero bar, or its own frame): over the bar's own parts, in
-- order, as it can sit inside the health.
function B.XPSet(owner)
	local Q = { owner = owner };
	Q.bg = Tex("OVERLAY", SOLID, nil, owner);
	Q.fill = Tex("OVERLAY", SHADED, nil, owner);
	Q.sheen = Tex("OVERLAY", GLOW, "ADD", owner);
	Q.flash = Tex("OVERLAY", SOLID, "ADD", owner);
	Q.ticks = {};
	for i = 1, 19 do
		Q.ticks[i] = Tex("OVERLAY", SOLID, nil, owner);
	end
	if Q.bg.SetDrawLayer then
		Q.bg:SetDrawLayer("OVERLAY", 3);
		Q.fill:SetDrawLayer("OVERLAY", 4);
		Q.sheen:SetDrawLayer("OVERLAY", 5);
		for i = 1, 19 do
			Q.ticks[i]:SetDrawLayer("OVERLAY", 6);
		end
		Q.flash:SetDrawLayer("OVERLAY", 7);
	end
	Q.edges = {};
	for k = 1, 4 do
		Q.edges[k] = Tex("BORDER", SOLID, nil, owner);
	end
	Q.fs = owner:CreateFontString(nil, "OVERLAY");
	Q.pend = owner:CreateFontString(nil, "OVERLAY");
	Q.rate = owner:CreateFontString(nil, "OVERLAY");
	Font(Q.fs, 9);
	Font(Q.pend, 10);
	Font(Q.rate, 9);
	return Q;
end

local function Make()
	f = CreateFrame("Frame", "LairWatchHeroBar", UIParent);
	f:SetFrameStrata("MEDIUM");
	f:SetWidth(230);
	f:SetHeight(20);
	f:SetMovable(true);
	if f.SetClampedToScreen then
		f:SetClampedToScreen(true);
	end
	f:RegisterForDrag("LeftButton");
	f:SetScript("OnDragStart", function()
		local s = B.S();
		if s and not s.locked then
			f.dragging = true;
			f:StartMoving();
		end
	end);
	f:SetScript("OnDragStop", function()
		f:StopMovingOrSizing();
		f.dragging = nil;
		-- the addon keeps where it goes: not the game, which would put it back where it was last
		-- time when you enter a game, after the addon has placed it
		if f.SetUserPlaced then
			f:SetUserPlaced(false);
		end
		local s = B.S();
		if s then
			-- kept as its centre, in the screen's units (its own are its scale's): a new scale then
			-- grows or shrinks it round its middle, where it is
			local sc = (f.GetScale and f:GetScale()) or 1;
			local cx, cy = f:GetCenter();
			if cx and cy then
				s.point, s.rel, s.x, s.y = "CENTER", "BOTTOMLEFT", cx * sc, cy * sc;
			else
				local point, _, rel, x, y = f:GetPoint();
				s.point, s.rel, s.x, s.y = point, rel or point, (x or 0) * sc, (y or 0) * sc;
			end
			s.anchor = "screen";
			f.where = nil;
		end
	end);
	f:SetScript("OnMouseUp", function(_, button)
		local s = B.S();
		if s and button == "RightButton" then
			s.locked = true;
			B.dirty = true;
			if LW.options and LW.options.Refresh then
				LW.options.Refresh();
			end
		end
	end);
	-- back to front
	P.bg = Tex("BACKGROUND", SOLID);
	for _, side in ipairs({ "edgeT", "edgeB", "edgeL", "edgeR" }) do
		P[side] = Tex("BORDER", SOLID);
	end
	P.powerBg = Tex("BORDER", SOLID);
	P.trail = Tex("ARTWORK", SOLID);
	P.fill = Tex("ARTWORK", SHADED);
	P.gloss = Tex("ARTWORK", SOLID);
	P.low = Tex("ARTWORK", SOLID);
	P.sheen = Tex("ARTWORK", GLOW, "ADD");
	P.power = Tex("ARTWORK", SHADED);
	for k = 1, 3 do
		P["shield" .. k] = Tex("OVERLAY", SOLID);
		P["shieldTop" .. k] = Tex("OVERLAY", SOLID);
		layers[k], tops[k] = P["shield" .. k], P["shieldTop" .. k];
	end
	P.front = Tex("OVERLAY", SOLID);
	P.frontGlow = Tex("OVERLAY", GLOW, "ADD");
	P.shieldSheen = Tex("OVERLAY", GLOW, "ADD");
	P.flash = Tex("OVERLAY", SOLID);
	P.burst = Tex("OVERLAY", GLOW, "ADD");
	P.bell = Tex("OVERLAY", SOLID);
	P.bellGlow = Tex("OVERLAY", GLOW, "ADD");
	P.bellFlash = Tex("OVERLAY", SOLID, "ADD");
	P.handle = Tex("OVERLAY", SOLID);
	P.levelBg = Tex("BORDER", SOLID);
	P.levelLine = Tex("ARTWORK", SOLID);
	-- the experience bar, on the bar (its own frame is made when first wanted: B.MakeXP)
	P.xpA = B.XPSet(f);
	P.text = f:CreateFontString(nil, "OVERLAY");
	P.shieldTextFs = f:CreateFontString(nil, "OVERLAY");
	P.bellTextFs = f:CreateFontString(nil, "OVERLAY");
	P.hint = f:CreateFontString(nil, "OVERLAY");
	P.levelFs = f:CreateFontString(nil, "OVERLAY");
	Font(P.levelFs, 11);
	Font(P.text, 11);
	Font(P.shieldTextFs, 10);
	Font(P.bellTextFs, 10);
	Font(P.hint, 10);
	B.frame, B.P = f, P;
end
B.Make = function()
	if not f then
		Make();
	end
	return f;
end

---------------------------------------------------------------------------------------------
-- What it shows: read from the game, or the Test demo's

-- The run clock (stands still in pauses), else the client's.
local function RunNow()
	local t = type(AZS_GetRunTime) == "function" and AZS_GetRunTime();
	return tonumber(t) or GetTime();
end

-- Your buffs: the client's auras (name, icon, stacks, seconds left, index), the game's list first.
local function Auras()
	local out = {};
	if type(AZS_PLAYER_BUFFS) == "table" and getn(AZS_PLAYER_BUFFS) > 0 then
		local now = RunNow();
		for i = 1, getn(AZS_PLAYER_BUFFS) do
			local e = AZS_PLAYER_BUFFS[i];
			if type(e) == "table" then
				local icon = e.icon and tostring(e.icon) or nil;
				if icon and icon ~= "" and not string.find(icon, "\\", 1, true) then
					icon = "Interface\\Icons\\" .. icon;
				end
				local ends, dur = tonumber(e.ends), tonumber(e.duration);
				local left = ends and max(0, ends - now) or 0;
				table.insert(out, { name = e.name, icon = icon or "Interface\\Icons\\INV_Misc_QuestionMark",
					stacks = tonumber(e.stacks), left = left, dur = dur, key = e.key });
			end
		end
		return out, true;
	end
	if type(UnitAura) == "function" then
		local now = GetTime();
		for i = 1, 40 do
			local name, _, icon, count, _, duration, expires = UnitAura("player", i, "HELPFUL");
			if not name then
				break;
			end
			local left = (tonumber(expires) or 0) > 0 and max(0, expires - now) or 0;
			table.insert(out, { name = name, icon = icon, stacks = count, left = left, dur = tonumber(duration), index = i });
		end
	end
	return out, false;
end
B.Auras = Auras;

-- The amount a line gives a shield as, and whether it's your whole shield: "Absorbs N damage." is
-- the game's whole pool (every shield together); any other line about absorbing damage ("Absorbs up
-- to N damage.", a shield's own) is that one shield's (its biggest number; not a "% more" line).
local function ShieldIn(line, pats, own)
	for q = 1, getn(own or {}) do
		local _, _, n = string.find(line, own[q]);
		if n then
			return tonumber((string.gsub(n, "[^%d]", ""))), false;
		end
	end
	for q = 1, getn(pats) do
		local _, _, n = string.find(line, pats[q]);
		if n then
			return tonumber((string.gsub(n, "[^%d]", ""))), true;
		end
	end
	if string.find(line, "bsorb") and string.find(line, "damage") and not string.find(line, "%%") then
		local pos, best = 1, nil;
		while true do
			local s1, e1, n = string.find(line, "(%d[%d,]*)", pos);
			if not s1 then
				break;
			end
			local v = tonumber((string.gsub(n, "[^%d]", "")));
			if v and (not best or v > best) then
				best = v;
			end
			pos = e1 + 1;
		end
		return best;
	end
	return nil;
end
B.ShieldIn = ShieldIn;

local SHIELD_PATS, SHIELD_OWN_PATS = { SHIELD_PAT }, { SHIELD_OWN_PAT };
-- Your whole shield and the least time left on a shield buff (nil when none says), so a shield
-- running out can be told from one broken by a hit. The game's own number first (AZS_RUN.sh), else
-- every shield buff's own amount added up, or the game's whole pool where a tooltip gives it.
local function ReadShield()
	local run = AZS_RUN;
	local sh = run and run.ph and tonumber(run.sh);
	if sh then
		return max(0, sh), nil;
	end
	if type(UnitAura) ~= "function" then
		return 0, nil;
	end
	local soonest;
	local pats, own = SHIELD_PATS, SHIELD_OWN_PATS;
	local sum, pool = 0, nil;
	local now = GetTime();
	for i = 1, 40 do
		local name, _, _, _, _, _, expires = UnitAura("player", i, "HELPFUL");
		if not name then
			break;
		end
		local lines = B.TipLines("SetUnitBuff", "player", i) or {};
		for k = 1, getn(lines) do
			local v, whole = ShieldIn(lines[k], pats, own);
			if v then
				if whole then
					pool = max(pool or 0, v);
				else
					sum = sum + v;
				end
				local left = (tonumber(expires) or 0) > 0 and expires - now or nil;
				if left and left > 0 and (not soonest or left < soonest) then
					soonest = left;
				end
				break; -- one amount a buff
			end
		end
	end
	return pool or sum, soonest;
end
B.ReadShield = ReadShield;

-- /lairs bar shield: every buff on you with its tooltip lines, the game's own list of them, and the
-- shield read; into chat and the saved settings (LairWatchDB.heroBarDump; /reload writes it).
function B.ShieldDump(print)
	local out = {};
	local function Say(line)
		table.insert(out, line);
		if print then
			print(line);
		end
	end
	for i = 1, 40 do
		local name, _, icon = type(UnitAura) == "function" and UnitAura("player", i, "HELPFUL");
		if not name then
			break;
		end
		local lines = B.TipLines("SetUnitBuff", "player", i) or {};
		Say(string.format("buff %d: %s (%s) | %s", i, tostring(name), tostring(icon), table.concat(lines, " / ")));
	end
	for i = 1, getn(AZS_PLAYER_BUFFS or {}) do
		local e = AZS_PLAYER_BUFFS[i];
		Say(string.format("game buff: %s (%s), %s stacks, ends %s", tostring(e.name), tostring(e.key), tostring(e.stacks), tostring(e.ends)));
	end
	Say(string.format("the game's shield: %s of %s", tostring(AZS_RUN and AZS_RUN.sh), tostring(AZS_RUN and AZS_RUN.hpm)));
	Say(string.format("the bell shield: %s, %s sec left", tostring(AZS_RUN and AZS_RUN.bsh), tostring(AZS_RUN and AZS_RUN.bsl)));
	Say("shield read: " .. tostring((ReadShield())));
	if type(LairWatchDB) == "table" then
		LairWatchDB.heroBarDump = out;
	end
end

-- The demo a Test press plays (8 sec): blows, a heal, a shield past 100% worn down and broken.
local function Demo(t)
	local hp = 0.82 - 0.35 * min(1, max(0, (t - 0.6) / 1.2)) + 0.4 * min(1, max(0, (t - 5.2) / 1.5));
	if t > 2.2 and t < 2.4 then
		hp = hp - 0.12;
	end
	local sh = 0;
	if t > 1.8 then
		sh = min(1.65, (t - 1.8) * 3);
	end
	if t > 2.6 then
		sh = max(0, 1.65 - (t - 2.6) * 0.55);
	end
	if t > 5.6 then
		sh = 0;
	end
	return max(0.05, min(1, hp)) * 500, 500, sh * 500, 0.6 + 0.3 * math.sin(t), 1;
end

function B.Read(now)
	if B.test and GetTime() < B.test then
		local t = 8 - (B.test - GetTime());
		local hp, mx, sh, pw, pmx = Demo(t);
		-- (and a bell shield from 3.5 sec, its 10 sec running down)
		B.bellNow, B.bellLeft, B.bellLeftAt, B.hpmGame = t > 3.5 and 0.3 * mx or 0, t > 3.5 and (13.5 - t) or nil, now, nil;
		return hp, mx, sh, pw, pmx, 0;
	end
	local hp = UnitHealth and UnitHealth("player") or 0;
	local mx = UnitHealthMax and UnitHealthMax("player") or 0;
	local kind = UnitPowerType and UnitPowerType("player") or 0;
	local pw, pmx = 0, 0;
	if type(UnitPower) == "function" then
		pw, pmx = UnitPower("player") or 0, UnitPowerMax and UnitPowerMax("player") or 0;
	elseif type(UnitMana) == "function" then
		pw, pmx = UnitMana("player") or 0, UnitManaMax and UnitManaMax("player") or 0;
	end
	if not B.shieldAt or now - B.shieldAt > 0.2 or now < B.shieldAt then
		local v, left = ReadShield();
		-- A shield that runs out and is cast again at once: a read can fall between the old buff
		-- going and the new one coming, and the bar would blink empty. So a drop just as a shield
		-- buff was in its last half second is held for one more read (0.2 sec): back by then, no
		-- blink; still gone, it shows gone (with no "broken" flash: it ran out). A shield broken by a
		-- hit (time still on it) shows at once.
		if v < (B.shieldNow or 0) and B.expiring and not B.held then
			B.held = true;
		else
			if B.held and v < (B.shieldNow or 0) then
				B.ranOut = now;
			end
			B.held, B.shieldNow = nil, v;
		end
		B.expiring = left ~= nil and left <= 0.5;
		B.shieldAt = now;
		-- the game's own numbers: your shield's share is of its max health (AZS_RUN.hpm), as its player
		-- frame reads it; and the bell shield, sent only while one stands, with its seconds left
		local run = AZS_RUN;
		local hpm = run and run.ph and tonumber(run.hpm);
		B.hpmGame = hpm and hpm > 0 and hpm or nil;
		local bsh = run and run.ph and tonumber(run.bsh) or 0;
		local bsl = run and run.ph and tonumber(run.bsl);
		if bsh > 0 and bsl ~= B.bellSaid then
			-- a new reading of its time: longer than it ran down to, or more shield, is a wave (it flashes)
			local was = B.bellLeft and B.bellLeftAt and (B.bellLeft - (now - B.bellLeftAt)) or 0;
			if (B.bellNow or 0) <= 0 or (bsl or 0) > was + 0.5 or bsh > (B.bellNow or 0) then
				B.bellWaveAt = now;
			end
			B.bellSaid, B.bellLeft, B.bellLeftAt = bsl, bsl, now;
		end
		if bsh <= 0 and (B.bellNow or 0) > 0 then
			B.bellGoneAt, B.bellSaid = now, nil;
		end
		B.bellNow = max(0, bsh);
	end
	return hp, mx, B.shieldNow or 0, pw, pmx, kind;
end

---------------------------------------------------------------------------------------------
-- Drawing the bar

local function Mix(a, b, t)
	return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t;
end

local GREEN, YELLOW, RED, WHITE = { 0.25, 0.82, 0.35 }, { 1, 0.82, 0.2 }, { 0.92, 0.22, 0.16 }, { 1, 1, 1 };

local function HealthColor(s, frac)
	if s.healthColor == "class" then
		local c = CLASS[B.Class() or ""] or GREEN;
		return c[1], c[2], c[3];
	elseif s.healthColor == "custom" then
		return s.healthRGB[1], s.healthRGB[2], s.healthRGB[3];
	end
	if frac > 0.5 then
		return Mix(YELLOW, GREEN, (frac - 0.5) / 0.5);
	end
	return Mix(RED, YELLOW, frac / 0.5);
end
B.HealthColor = HealthColor;

-- A soft light sweeping across a stretch x0..x1 of the bar (at y, h tall) every `period` sec,
-- clipped to the stretch.
local function Sweep(t, x0, x1, y, h, c, a, now, period, speed)
	local sw = max(24, h * 3);
	local k = now - floor(now / period) * period;
	local px = x0 - sw + k * speed;
	local vx0, vx1 = max(px, x0), min(px + sw, x1);
	if vx1 - vx0 < 1 or px > x1 then
		Off(t);
		return;
	end
	Coords(t, (vx0 - px) / sw, (vx1 - px) / sw, 0.3, 0.7);
	Put(t, vx0, y, vx1 - vx0, h, c[1], c[2], c[3], a);
end

local function Text(s, hp, mx)
	local pct = mx > 0 and floor(hp / mx * 100 + 0.5) or 0;
	if s.text == "percent" then
		return pct .. "%";
	elseif s.text == "current" then
		return tostring(floor(hp + 0.5));
	elseif s.text == "both" then
		return floor(hp + 0.5) .. " / " .. floor(mx + 0.5);
	elseif s.text == "full" then
		return floor(hp + 0.5) .. " / " .. floor(mx + 0.5) .. "  (" .. pct .. "%)";
	end
	return "";
end
B.Text = Text;

-- The shield's layers over the health: each 100% of your max health a layer of its own colour.
-- Each stretch of the bar shows only the topmost layer there (an overshield takes over the colour
-- where it reaches), as light glass over your health with a bright top line, the higher layers a
-- little stronger.
local LC = {}; -- the shield's edge colour (filled anew each time)
local function Shields(s, frac, W, y, h, now, a)
	local energy = s.shieldLook == "energy";
	local breath = energy and (0.9 + 0.1 * math.sin(now * 3.1)) or 1;
	local hit = 0;
	if s.shieldFx and B.hitAt and now - B.hitAt < 0.25 then
		hit = 1 - (now - B.hitAt) / 0.25;
	end
	-- how full each layer is
	local part1, part2, part3 = max(0, min(1, frac)), max(0, min(1, frac - 1)), max(0, min(1, frac - 2));
	-- from the bar's right end instead (shieldFrom "right"): the same, mirrored
	local right = s.shieldFrom == "right";
	local top, topC = 0, nil;
	for k = 1, 3 do
		local c, part, over = s.shield1, part1, part2;
		if k == 2 then
			c, part, over = s.shield2, part2, part3;
		elseif k == 3 then
			c, part, over = s.shield3, part3, 0;
		end
		local x0, x1 = W * over, W * part;
		local w = x1 - x0;
		local x = right and (W - x0 - w) or x0;
		local body = s.shieldAlpha * (energy and (0.34 + 0.1 * (k - 1)) or (0.55 + 0.08 * (k - 1))) * breath + hit * 0.3;
		Put(layers[k], x, y, w, h, c[1], c[2], c[3], a * body);
		if energy then
			local lh = max(1, h * 0.14);
			Put(tops[k], x, y + h - lh, w, lh, c[1], c[2], c[3], a * min(1, s.shieldAlpha + 0.25));
		else
			Off(tops[k]);
		end
		if part > 0 then
			top, topC = W * part, c;
		end
	end
	if energy and top > 0 then
		-- its front (where it's wearing away): a bright edge with a glow; a light running along it
		local lc = LC;
		lc[1], lc[2], lc[3] = 0.6 + 0.4 * topC[1], 0.6 + 0.4 * topC[2], 0.6 + 0.4 * topC[3];
		Put(P.front, right and (W - (top - 2) - 2) or (top - 2), y, 2, h, lc[1], lc[2], lc[3], a * (0.9 + 0.1 * hit));
		Coords(P.frontGlow, 0, 1, 0, 1);
		Put(P.frontGlow, right and (W - (top - h * 0.9) - h * 1.8) or (top - h * 0.9), y - h * 0.4, h * 1.8, h * 1.8, topC[1], topC[2], topC[3], a * 0.45 * breath);
		if s.shieldSheen then
			local sw = W * part1;
			local sx = right and (W - 0 - sw) or 0;
			Sweep(P.shieldSheen, sx, sx + sw, y, h, lc, a * 0.5, now, 2.2, (sw + 60) / 0.9);
		else
			Off(P.shieldSheen);
		end
	else
		Off(P.front);
		Off(P.frontGlow);
		Off(P.shieldSheen);
	end
end

-- The shield as a mark only (shieldStyle "marker"): the bar's right end, shieldMark % of it,
-- covered while you have any shield at all; it doesn't shrink as the shield wears.
local function Marker(s, W, y, h, now, a)
	local c = s.shield1;
	local energy = s.shieldLook == "energy";
	local breath = energy and (0.9 + 0.1 * math.sin(now * 3.1)) or 1;
	local hit = 0;
	if s.shieldFx and B.hitAt and now - B.hitAt < 0.25 then
		hit = 1 - (now - B.hitAt) / 0.25;
	end
	local mw = W * max(1, min(100, s.shieldMark)) / 100;
	local x0 = W - mw;
	Put(P.shield1, x0, y, mw, h, c[1], c[2], c[3], a * (s.shieldAlpha * (energy and 0.34 or 0.55) * breath + hit * 0.3));
	if energy then
		local lh = max(1, h * 0.14);
		Put(P.shieldTop1, x0, y + h - lh, mw, lh, c[1], c[2], c[3], a * min(1, s.shieldAlpha + 0.25));
	else
		Off(P.shieldTop1);
	end
	for k = 2, 3 do
		Off(layers[k]);
		Off(tops[k]);
	end
	-- its inner edge: a bright line; a light running across it
	local lc = LC;
	lc[1], lc[2], lc[3] = 0.6 + 0.4 * c[1], 0.6 + 0.4 * c[2], 0.6 + 0.4 * c[3];
	Put(P.front, x0, y, 2, h, lc[1], lc[2], lc[3], a * (0.9 + 0.1 * hit));
	Off(P.frontGlow);
	if energy and s.shieldSheen then
		Sweep(P.shieldSheen, x0, W, y, h, lc, a * 0.5, now, 2.2, (mw + 60) / 0.9);
	else
		Off(P.shieldSheen);
	end
end

-- Your level in the run (the game's run line, else the client's), nil with none.
local function LevelNow()
	local lv = (B.test and GetTime() < B.test) and 12 or (tonumber(AZS_RUN and AZS_RUN.lvl)
		or (UnitLevel and UnitLevel("player")));
	return lv and lv > 0 and lv or nil;
end

-- Your level as a part at the bar's left end ("left"): its text set, and how wide the part is (0:
-- none). Drawn as part of the bar: its background, a line between, the border round both.
local function LevelPart(s, H)
	local lv = s.level and s.levelPos == "left" and LevelNow();
	if not lv then
		return 0;
	end
	local fs = P.levelFs;
	Font(fs, s.levelSize);
	Say(fs, tostring(lv));
	local tw = (fs.GetStringWidth and fs:GetStringWidth()) or s.levelSize * 0.6 * string.len(tostring(lv));
	if not tw or tw <= 0 then
		tw = s.levelSize * 0.6 * string.len(tostring(lv));
	end
	-- just the number with a little room round it
	return floor(max(tw + 6, s.levelSize * 0.8) + 0.5);
end

-- Your level: the part at the bar's left end (lw px wide), inside it at its left, or over it.
local function Level(s, W, H, y0, a, lw)
	local lv = LevelNow();
	if not s.level or not lv then
		Off(P.levelBg);
		Off(P.levelLine);
		SeenOn(P.levelFs, false);
		return;
	end
	local fs, c = P.levelFs, s.levelRGB;
	Font(fs, s.levelSize);
	Say(fs, tostring(lv));
	Tint(fs, c[1], c[2], c[3], a);
	if s.levelPos == "inside" then
		Pin(fs, "LEFT", f, "BOTTOMLEFT", 4, y0 + H / 2);
		Off(P.levelBg);
		Off(P.levelLine);
	elseif s.levelPos == "above" then
		Pin(fs, "BOTTOMLEFT", f, "TOPLEFT", 0, 2);
		Off(P.levelBg);
		Off(P.levelLine);
	else
		Put(P.levelBg, -lw, 0, lw, H + y0, 0, 0, 0, a * max(s.bgAlpha, 0.35));
		Put(P.levelLine, -1, 0, 1, H + y0, 0.02, 0.02, 0.03, a * 0.9);
		Pin(fs, "CENTER", f, "BOTTOMLEFT", -lw / 2, (H + y0) / 2);
	end
	SeenOn(fs, true);
end

-- The bell shield (a priest's Mythic set: the game's AZS_RUN.bsh while one stands, AZS_RUN.bsl its
-- seconds left), as the game's own player frame draws it: a gold band in the bar's lower part (42% of
-- its height), its share of your max health, from where your shield fills, its end glowing; a wave
-- that fills or refreshes it flashes it white; in its last 3 sec it beats faster; it fades as it ends.
local BELL_SHARE, BELL_ENDING, BELL_FLASH, BELL_FADE = 0.42, 3, 0.3, 0.4;
function B.Bell(s, W, y, H, now, a, smx)
	local amount = B.bellNow or 0;
	local on = s.shield and s.bell and smx and smx > 0;
	local c = s.bellRGB or { 1, 0.77, 0.16 };
	local h = max(1, H * BELL_SHARE);
	local right = s.shieldFrom == "right";
	if on and amount > 0 then
		local share = min(1, amount / smx);
		local w = W * share;
		local x = right and (W - w) or 0;
		local left = B.bellLeft and B.bellLeftAt and (B.bellLeft - (now - B.bellLeftAt)) or 99;
		local k = 1;
		if left < BELL_ENDING then
			k = 0.55 + 0.45 * (0.5 + 0.5 * math.sin(now * BELL_ENDING * 2 * math.pi));
		end
		Put(P.bell, x, y, w, h, c[1], c[2], c[3], a * 0.9 * k);
		if share > 0.004 and share < 0.996 then
			local gx = right and x or (x + w);
			Coords(P.bellGlow, 0, 1, 0, 1);
			Put(P.bellGlow, gx - h, y - h * 0.5, h * 2, h * 2, 1, 0.84, 0.35, a * 0.35 * k);
		else
			Off(P.bellGlow);
		end
		if B.bellWaveAt and now - B.bellWaveAt < BELL_FLASH then
			Put(P.bellFlash, x, y, w, h, 1, 1, 1, a * 0.7 * (1 - (now - B.bellWaveAt) / BELL_FLASH));
		else
			Off(P.bellFlash);
		end
		local shown = B.bellShown or {};
		shown.x, shown.w = x, w;
		B.bellShown = shown;
		return;
	end
	-- gone: it fades out
	if on and B.bellGoneAt and now - B.bellGoneAt < BELL_FADE and B.bellShown then
		local k = 1 - (now - B.bellGoneAt) / BELL_FADE;
		Put(P.bell, B.bellShown.x, y, B.bellShown.w, h, c[1], c[2], c[3], a * 0.9 * k);
	else
		Off(P.bell);
		B.bellShown = nil;
	end
	Off(P.bellGlow);
	Off(P.bellFlash);
end

-- Your experience: how far to the next level (0 to 1), the numbers, your level and the level-ups
-- waiting; nil outside a run (or the Test demo's).
function B.XP(now)
	if B.test and GetTime() < B.test then
		local t = 8 - (B.test - GetTime());
		local fr = (0.35 + t * 0.16) % 1;
		local need = 120;
		return fr, floor(fr * need), need, 12 + floor((0.35 + t * 0.16)), t > 4 and 1 or 0;
	end
	local r = AZS_RUN;
	local need = r and r.ph and tonumber(r.xpn);
	if not need or need <= 0 then
		return nil;
	end
	local xp = max(0, tonumber(r.xp) or 0);
	return max(0, min(1, xp / need)), xp, need, tonumber(r.lvl), tonumber(r.sl) or 0;
end

-- Experience gained this run, for the rates (LW.XPTracker on the run clock, fed each frame).
B.xpTrack = LW.XPTracker and LW.XPTracker();
function B.XPRate(now, over)
	if B.test and GetTime() < B.test then
		return 840;
	end
	local T = B.xpTrack;
	return T and T:Rate(RunNow(), over == "recent" and 60 or "run");
end

-- A number short: 1234 as 1,234; 12345 as 12.3k; a million as 1.2m.
local function Short(v)
	v = floor(v + 0.5);
	if v >= 1000000 then
		return string.format("%.1fm", v / 1000000);
	elseif v >= 10000 then
		return string.format("%.1fk", v / 1000);
	elseif v >= 1000 then
		return string.format("%d,%03d", floor(v / 1000), v % 1000);
	end
	return tostring(v);
end
B.Short = Short;

-- The rate's words: "840/min", "14.0/s" or both; "" with none (or nothing to tell yet: "-/min").
function B.XPRateText(s, rate)
	local m = s.xpRate;
	if m ~= "min" and m ~= "sec" and m ~= "both" then
		return "";
	end
	local pm = rate and (Short(rate) .. "/min") or "-/min";
	local ps = rate and (string.format(rate / 60 >= 100 and "%d/s" or "%.1f/s", rate / 60)) or "-/s";
	if m == "min" then
		return pm;
	elseif m == "sec" then
		return ps;
	end
	return pm .. "  " .. ps;
end

-- The numbers on the experience bar.
local function XPText(s, fr, xp, need, lvl)
	local m = s.xpText;
	local pct = string.format("%d%%", floor(fr * 100));
	if m == "percent" then
		return pct;
	elseif m == "value" then
		return string.format("%d / %d", xp, need);
	elseif m == "left" then
		return string.format("%d to go", max(0, need - xp));
	elseif m == "both" then
		return string.format("%d / %d  (%s)", xp, need, pct);
	elseif m == "level" then
		return lvl and string.format("Lv %d  %s", lvl, pct) or pct;
	end
	return "";
end
B.XPText = XPText;

local function XPOff(Q)
	if not Q or Q.away then
		return;
	end
	Q.away = true; -- (all of it hidden, until PaintXP draws it again)
	Off(Q.bg); Off(Q.fill); Off(Q.sheen); Off(Q.flash);
	for i = 1, 19 do Off(Q.ticks[i]); end
	for k = 1, 4 do Off(Q.edges[k]); end
	SeenOn(Q.fs, false);
	SeenOn(Q.pend, false);
	SeenOn(Q.rate, false);
end
B.XPOff = XPOff;

-- A text on the strip at `pos` ("on", "left", "right", "outside", "above", "below").
local function XPPlace(fs, owner, pos, x, y, xw, xh)
	if pos == "left" then
		Pin(fs, "LEFT", owner, "BOTTOMLEFT", x + 3, y + xh / 2);
	elseif pos == "right" then
		Pin(fs, "RIGHT", owner, "BOTTOMLEFT", x + xw - 3, y + xh / 2);
	elseif pos == "outside" then
		Pin(fs, "LEFT", owner, "BOTTOMLEFT", x + xw + 4, y + xh / 2);
	elseif pos == "above" then
		Pin(fs, "BOTTOM", owner, "BOTTOMLEFT", x + xw / 2, y + xh + 1);
	elseif pos == "below" then
		Pin(fs, "TOP", owner, "BOTTOMLEFT", x + xw / 2, y - 2);
	else
		Pin(fs, "CENTER", owner, "BOTTOMLEFT", x + xw / 2, y + xh / 2);
	end
end

-- The experience bar in the pieces Q: a strip `xh` px high at y (from its owner's bottom left), `xw`
-- px wide from x. `lw`: the level part's width at the hero bar's left end (the waiting level-ups go
-- past it). With no `fr`, it's put away.
function B.PaintXP(Q, s, now, dt, x, y, xw, xh, a, fr, xp, need, lvl, pending, lw)
	if not fr then
		XPOff(Q);
		B.xpShown, B.xpLvl = nil, nil;
		return;
	end
	Q.away = nil;
	local owner = Q.owner;
	-- a level up: the fill starts again from empty, with a flash
	if (B.xpLvl and lvl and lvl > B.xpLvl) or (B.xpRaw and fr < B.xpRaw - 0.25) then
		B.xpShown, B.xpUpAt = 0, now;
	end
	B.xpLvl, B.xpRaw = lvl, fr;
	B.xpShown = B.xpShown or fr;
	if s.xpSmooth then
		B.xpShown = B.xpShown + (fr - B.xpShown) * min(1, dt * 8);
	else
		B.xpShown = fr;
	end
	local shown = B.xpShown;
	local c, bg = s.xpRGB, s.xpBgRGB;
	Put(Q.bg, x, y, xw, xh, bg[1], bg[2], bg[3], a * s.xpBgAlpha);
	local tex = s.xpTexture == "flat" and SOLID or SHADED;
	if Q.fill.path ~= tex then
		Q.fill:SetTexture(tex);
		Q.fill.path, Q.fill.l, Q.fill.ga = tex, nil, nil;
	end
	local fw = xw * shown;
	Coords(Q.fill, 0, max(0.01, shown), 0, 1);
	if s.xpGradient and Q.fill.SetGradientAlpha and fw >= 1 then
		-- from its first colour at the left to the second at the fill's end
		Put(Q.fill, x, y, fw, xh, 1, 1, 1, 1);
		local c2 = s.xpRGB2;
		local c1r, c1g, c1b = c[1], c[2], c[3];
		local er, eg, eb = c1r + (c2[1] - c1r) * shown, c1g + (c2[2] - c1g) * shown, c1b + (c2[3] - c1b) * shown;
		-- (exactly as last time, as it is most frames: nothing to look at)
		local t = Q.fill;
		if not (t.ga and t.g1 == c1r and t.g2 == c1g and t.g3 == c1b and t.g4 == er and t.g5 == eg and t.g6 == eb and t.g7 == a) then
			t.g1, t.g2, t.g3, t.g4, t.g5, t.g6, t.g7 = c1r, c1g, c1b, er, eg, eb, a;
			local key = string.format("%.3f%.3f%.3f%.3f%.3f%.3f%.2f", c1r, c1g, c1b, er, eg, eb, a);
			if t.ga ~= key then
				t:SetGradientAlpha("HORIZONTAL", c1r, c1g, c1b, a, er, eg, eb, a);
				t.ga = key;
			end
		end
	else
		Q.fill.ga = nil;
		Put(Q.fill, x, y, fw, xh, c[1], c[2], c[3], a);
	end
	-- marks across it
	local n = tonumber(s.xpTicks) or 0;
	for i = 1, 19 do
		if n > 1 and i < n then
			Put(Q.ticks[i], x + xw * i / n - 0.5, y, 1, xh, 0, 0, 0, a * 0.55);
		else
			Off(Q.ticks[i]);
		end
	end
	local E = Q.edges;
	if s.xpBorder then
		Put(E[1], x - 1, y - 1, xw + 2, 1, 0.02, 0.02, 0.03, a * 0.9);
		Put(E[2], x - 1, y + xh, xw + 2, 1, 0.02, 0.02, 0.03, a * 0.9);
		Put(E[3], x - 1, y, 1, xh, 0.02, 0.02, 0.03, a * 0.9);
		Put(E[4], x + xw, y, 1, xh, 0.02, 0.02, 0.03, a * 0.9);
	else
		for k = 1, 4 do Off(E[k]); end
	end
	if s.xpSheen and fw > 4 then
		Sweep(Q.sheen, x, x + fw, y, xh, WHITE, a * 0.35, now, 4.2, (xw + 60) / 1.4);
	else
		Off(Q.sheen);
	end
	-- a level up: a flash along it
	if s.xpFlash and B.xpUpAt and now - B.xpUpAt < 0.7 then
		local k = (now - B.xpUpAt) / 0.7;
		local c2 = s.xpRGB2;
		Put(Q.flash, x, y - 1, xw, xh + 2, c2[1], c2[2], c2[3], a * 0.8 * (1 - k));
	else
		Off(Q.flash);
	end
	-- its numbers, and the rate with them or at a place of its own
	local text = XPText(s, fr, xp, need, lvl);
	local rate = B.XPRateText(s, (s.xpRate ~= "none") and B.XPRate(now, s.xpRateOver) or nil);
	local apart = rate ~= "" and s.xpRatePos ~= "with";
	if rate ~= "" and not apart then
		text = text ~= "" and (text .. "  ·  " .. rate) or rate;
	end
	local tc = s.xpTextRGB;
	if text ~= "" then
		Font(Q.fs, s.xpTextSize);
		XPPlace(Q.fs, owner, s.xpTextPos, x, y, xw, xh);
		Say(Q.fs, text);
		Tint(Q.fs, tc[1], tc[2], tc[3], a);
		SeenOn(Q.fs, true);
	else
		SeenOn(Q.fs, false);
	end
	if apart then
		Font(Q.rate, s.xpTextSize);
		XPPlace(Q.rate, owner, s.xpRatePos, x, y, xw, xh);
		Say(Q.rate, rate);
		Tint(Q.rate, tc[1], tc[2], tc[3], a);
		SeenOn(Q.rate, true);
	else
		SeenOn(Q.rate, false);
	end
	-- the level-ups waiting, gold, beside it (on the left past the bar's end), beating gently
	if s.xpPending and (pending or 0) > 0 then
		local fs = Q.pend;
		Font(fs, max(8, s.xpTextSize + 1));
		-- (past the level part, where that sits at the bar's left end)
		Pin(fs, "RIGHT", owner, "BOTTOMLEFT", x - 4 - (x < 1 and (lw or 0) or 0), y + xh / 2);
		Say(fs, "+" .. pending);
		Tint(fs, 1, 0.82, 0.2, a * (0.75 + 0.25 * math.sin(now * 5)));
		SeenOn(fs, true);
	else
		SeenOn(Q.pend, false);
	end
end

---------------------------------------------------------------------------------------------
-- The experience bar on its own (1.36): a frame of its own, dragged while unlocked

local X;
function B.MakeXP()
	if X then
		return X;
	end
	X = CreateFrame("Frame", "LairWatchXPBar", UIParent);
	X:SetFrameStrata("MEDIUM");
	X:SetWidth(300);
	X:SetHeight(8);
	X:SetMovable(true);
	if X.SetClampedToScreen then
		X:SetClampedToScreen(true);
	end
	X:RegisterForDrag("LeftButton");
	X:SetScript("OnDragStart", function()
		local s = B.S();
		if s and not s.xpLocked then
			X.dragging = true;
			X:StartMoving();
		end
	end);
	X:SetScript("OnDragStop", function()
		X:StopMovingOrSizing();
		X.dragging = nil;
		if X.SetUserPlaced then
			X:SetUserPlaced(false);
		end
		local s = B.S();
		if s then
			local sc = (X.GetScale and X:GetScale()) or 1;
			local cx, cy = X:GetCenter();
			if cx and cy then
				s.xpPoint, s.xpRel, s.xpX, s.xpY = "CENTER", "BOTTOMLEFT", cx * sc, cy * sc;
			end
			X.where = nil;
		end
	end);
	X:SetScript("OnMouseUp", function(_, button)
		local s = B.S();
		if s and button == "RightButton" then
			s.xpLocked = true;
			if LW.options and LW.options.Refresh then
				LW.options.Refresh();
			end
		end
	end);
	X.Q = B.XPSet(X);
	X.handle = Tex("BACKGROUND", SOLID, nil, X);
	X.hint = X:CreateFontString(nil, "OVERLAY");
	Font(X.hint, 10);
	X:Hide();
	B.xframe = X;
	return X;
end

-- Where it stands: its place, in the screen's units over its scale (as the hero bar's).
function B.PlaceXP()
	local s = B.S();
	if not (s and X) or X.dragging then
		return;
	end
	local sc = tonumber(s.xpScale) or 1;
	if X.scaleSet ~= sc then
		X:SetScale(sc);
		X.scaleSet = sc;
	end
	if X.where ~= "screen" or X.px ~= s.xpX or X.py ~= s.xpY or X.pp ~= s.xpPoint or X.ps ~= sc then
		X:ClearAllPoints();
		X:SetPoint(s.xpPoint or "BOTTOM", UIParent, s.xpRel or s.xpPoint or "BOTTOM", (s.xpX or 0) / sc, (s.xpY or 0) / sc);
		X.where, X.px, X.py, X.pp, X.ps = "screen", s.xpX, s.xpY, s.xpPoint, sc;
	end
end
function B.PlaceXPNow()
	if B.S() then
		B.MakeXP();
		X.where = nil;
		B.PlaceXP();
	end
end

-- Edit mode's save (Edit.lua): its new place in its own units, kept in the screen's; nil: back to
-- where it starts.
function B.SaveXPPlace(p)
	local s = B.S();
	if not s then
		return;
	end
	if type(p) == "table" then
		local sc = tonumber(s.xpScale) or 1;
		s.xpPoint, s.xpRel, s.xpX, s.xpY = p[1], p[2] or p[1], (tonumber(p[3]) or 0) * sc, (tonumber(p[4]) or 0) * sc;
	else
		s.xpPoint, s.xpRel, s.xpX, s.xpY = DEF.xpPoint, DEF.xpRel, DEF.xpX, DEF.xpY;
	end
	if X then
		X.where = nil;
	end
end

-- Each frame: fed to the rate's count (always, so the rate is right when it's turned on), and drawn on
-- its own frame when it's on its own.
function B.TickXP(now, dt)
	local s = B.S();
	if not s then
		return;
	end
	local r = AZS_RUN;
	if B.xpTrack and r and r.ph then
		B.xpTrack:Feed(r.xp, r.xpn, r.lvl, RunNow(), AZS_ZONE and AZS_ZONE.run);
	end
	if not (s.xp and s.xpDetach) then
		if X then
			X:Hide();
		end
		return;
	end
	local fr, xp, need, lvl, pend = B.XP(now);
	-- unlocked with no run: shown half full, to place it
	local placing = not s.xpLocked;
	if not fr and placing then
		fr, xp, need, lvl, pend = 0.6, 72, 120, 12, 0;
	end
	if not fr or B.CardsUp() then
		if X then
			X:Hide();
		end
		return;
	end
	B.MakeXP();
	local W = max(20, tonumber(s.xpBarWidth) or 300);
	local h = max(1, tonumber(s.xpHeight) or 5);
	local bd = s.xpBorder and 1 or 0;
	if X.w ~= W or X.h ~= h then
		X:SetWidth(W);
		X:SetHeight(h);
		X.w, X.h = W, h;
	end
	X:Show();
	B.PlaceXP();
	local a = tonumber(s.xpAlpha) or 1;
	B.PaintXP(X.Q, s, now, dt, 0, 0, W, h, a, fr, xp, need, lvl, pend, 0);
	if placing then
		Put(X.handle, -3 - bd, -3 - bd, W + 6 + 2 * bd, h + 6 + 2 * bd, 0.75, 0.55, 1, 0.25 + 0.1 * math.sin(now * 4));
		X.hint:ClearAllPoints();
		X.hint:SetPoint("BOTTOM", X, "TOP", 0, (s.xpTextPos == "above" or s.xpRatePos == "above") and 16 or 5);
		X.hint:SetText("Drag to move, right-click to lock");
		X.hint:SetTextColor(0.85, 0.75, 1, 1);
		X.hint:Show();
	else
		Off(X.handle);
		X.hint:Hide();
	end
	if X.mouse ~= placing then
		X:EnableMouse(placing);
		X.mouse = placing;
	end
end

function B.Paint(now, dt)
	local s = B.S();
	if not s then
		return;
	end
	local hp, mx, sh, pw, pmx, kind = B.Read(now);
	local W, H = s.width, s.height;
	local ph = (s.power and pmx > 0) and s.powerHeight or 0;
	-- the experience bar: below the stack, above it, or inside the health (no room of its own)
	local xfr, xpv, xpn, xlv, xpend = nil, nil, nil, nil, nil;
	if s.xp and not s.xpDetach then
		xfr, xpv, xpn, xlv, xpend = B.XP(now);
	end
	local xh = xfr and s.xpHeight or 0;
	local xb = (xh > 0 and s.xpPos == "below") and xh + s.xpGap + (s.xpBorder and 1 or 0) or 0;
	local xa = (xh > 0 and s.xpPos == "above") and xh + s.xpGap + (s.xpBorder and 1 or 0) or 0;
	local py = xb;    -- the power bar's bottom
	local y0 = xb + (ph > 0 and ph + 1 or 0);
	local TH = y0 + H + xa;   -- the whole stack's height
	if f.w ~= W or f.h ~= TH then
		f:SetWidth(W);
		f:SetHeight(TH);
		f.w, f.h = W, TH;
	end
	if mx <= 0 then
		if f.alphaSet ~= 0 then
			f:SetAlpha(0);
			f.alphaSet = 0;
		end
		return;
	end
	local frac = max(0, min(1, hp / mx));
	-- what's shown eases to what is; what was lost lingers, then drains away
	B.hp = B.hp or frac;
	if s.smooth then
		B.hp = B.hp + (frac - B.hp) * min(1, dt * 12);
	else
		B.hp = frac;
	end
	if not B.trail or frac >= B.trail then
		B.trail, B.trailAt = frac, now;
	elseif now - (B.trailAt or now) > 0.35 then
		B.trail = max(frac, B.trail - dt * 0.9);
	end
	-- the shield: eased the same way; worn (a hit) and broken (all gone) noticed
	local smx = B.hpmGame or mx;
	local sfrac = max(0, sh / smx);
	B.sh = B.sh or sfrac;
	-- (not for one that ran out by its time: nothing hit it or broke it)
	local ranOut = B.ranOut and now - B.ranOut < 0.5;
	if sfrac < B.sh - 0.01 and not ranOut then
		B.hitAt = now;
	end
	if sfrac <= 0 and B.sh > 0.02 and not ranOut then
		B.breakAt, B.breakColor = now, s.shield1;
	end
	if s.smooth then
		B.sh = B.sh + (sfrac - B.sh) * min(1, dt * 10);
	else
		B.sh = sfrac;
	end
	-- faded while full with no shield, if wanted
	local alpha = s.alpha;
	if s.fadeFull and frac >= 0.999 and sfrac <= 0 and (B.bellNow or 0) <= 0 and not (B.test and GetTime() < B.test) then
		alpha = s.alpha * s.fadeAlpha;
	end
	if f.alphaSet ~= 1 then
		f:SetAlpha(1);
		f.alphaSet = 1;
	end
	local a = alpha;
	B.alphaNow = a;
	local tex = s.texture == "flat" and SOLID or SHADED;
	if P.fill.path ~= tex then
		P.fill:SetTexture(tex);
		P.power:SetTexture(tex);
		P.fill.path, P.fill.l, P.power.l = tex, nil, nil;
	end
	-- your level as a part at its left end (lw px), inside its border
	local lw = LevelPart(s, TH);
	-- the frame round it
	Put(P.bg, 0, 0, W, TH, 0, 0, 0, a * s.bgAlpha);
	if s.border then
		-- a thin dark line round it, red and pulsing at low health
		local low = s.lowAt > 0 and frac < s.lowAt / 100;
		local pulse = low and (0.5 + 0.5 * math.sin(now * 7)) or 0;
		local er, eg, eb, ea = 0.02 + 0.85 * pulse, 0.02 + 0.08 * pulse, 0.03, a * (0.9 + 0.1 * pulse);
		local th = 1 + pulse;
		Put(P.edgeB, -lw - th, -th, W + lw + 2 * th, th, er, eg, eb, ea);
		Put(P.edgeT, -lw - th, TH, W + lw + 2 * th, th, er, eg, eb, ea);
		Put(P.edgeL, -lw - th, 0, th, TH, er, eg, eb, ea);
		Put(P.edgeR, W, 0, th, TH, er, eg, eb, ea);
	else
		Off(P.edgeB);
		Off(P.edgeT);
		Off(P.edgeL);
		Off(P.edgeR);
	end
	-- health, what's draining, the gloss, the low-health pulse, the sweep of light
	local r, g, b = HealthColor(s, frac);
	local fw = W * B.hp;
	-- where the health starts: the bar's left end, or its right (hpFrom "right": all of it mirrored)
	local hr = s.hpFrom == "right";
	local fx = hr and (W - fw) or 0;
	if s.trail and B.trail > B.hp + 0.002 then
		local tw = W * (B.trail - B.hp);
		Put(P.trail, hr and (fx - tw) or fw, y0, tw, H, 1, 0.62, 0.4, a * 0.7);
	else
		Off(P.trail);
	end
	if hr then
		Coords(P.fill, 1 - max(0.01, B.hp), 1, 0, 1);
	else
		Coords(P.fill, 0, max(0.01, B.hp), 0, 1);
	end
	Put(P.fill, fx, y0, fw, H, r, g, b, a);
	if s.gloss and P.gloss.SetGradientAlpha and fw > 1 then
		-- light at its top fading down (a gradient: its colour isn't set the usual way, which would undo it)
		local gl = P.gloss;
		Put(gl, fx, y0 + H * 0.45, fw, H * 0.55, 1, 1, 1, 1);
		if gl.ga ~= a then
			gl:SetGradientAlpha("VERTICAL", 1, 1, 1, 0, 1, 1, 1, 0.22 * a);
			gl.ga = a;
		end
	else
		Off(P.gloss);
	end
	if s.lowAt > 0 and frac < s.lowAt / 100 then
		Put(P.low, fx, y0, fw, H, 1, 0.1, 0.05, a * 0.3 * (0.5 + 0.5 * math.sin(now * 7)));
	else
		Off(P.low);
	end
	if s.sheen and fw > 4 then
		Sweep(P.sheen, fx, fx + fw, y0, H, WHITE, a * 0.28, now, 3.5, (W + 80) / 1.2);
	else
		Off(P.sheen);
	end
	-- the shield's layers (or its mark only)
	if s.shield and s.shieldStyle == "marker" and sfrac > 0 then
		Marker(s, W, y0, H, now, a);
	elseif s.shield and s.shieldStyle ~= "marker" and B.sh > 0.002 then
		Shields(s, B.sh, W, y0, H, now, a);
	else
		for k = 1, 3 do
			Off(layers[k]);
			Off(tops[k]);
		end
		Off(P.front);
		Off(P.frontGlow);
		Off(P.shieldSheen);
	end
	-- the bell shield: a gold band along the bar's lower part (see B.Bell)
	B.Bell(s, W, y0, H, now, a, smx);
	-- broken: a flash of its colour over the bar, a burst of light
	if s.shield and s.shieldFx and B.breakAt and now - B.breakAt < 0.5 then
		local k = (now - B.breakAt) / 0.5;
		local c = B.breakColor or s.shield1;
		Put(P.flash, 0, y0, W, H, c[1], c[2], c[3], a * 0.55 * (1 - k));
		Coords(P.burst, 0, 1, 0, 1);
		Put(P.burst, -W * 0.1 * k, y0 - H * (0.5 + k), W * (1 + 0.2 * k), H * (2 + 2 * k), c[1], c[2], c[3], a * 0.5 * (1 - k));
	else
		Off(P.flash);
		Off(P.burst);
	end
	-- mana (or rage, energy) under it
	if ph > 0 then
		local pc = POWER[kind] or POWER[0];
		local pf = max(0, min(1, pw / pmx));
		Put(P.powerBg, 0, py, W, ph, pc[1] * 0.25, pc[2] * 0.25, pc[3] * 0.25, a * 0.8);
		Coords(P.power, 0, max(0.01, pf), 0, 1);
		Put(P.power, 0, py, W * pf, ph, pc[1], pc[2], pc[3], a);
	else
		Off(P.powerBg);
		Off(P.power);
	end
	-- the numbers (with your shield added, if wanted: health + shield, of your max health)
	local text = Text(s, hp + (s.textShield and sh or 0), mx);
	Font(P.text, s.textSize);
	if text ~= "" then
		if s.textPos == "left" then
			Pin(P.text, "LEFT", f, "BOTTOMLEFT", 4, y0 + H / 2);
		elseif s.textPos == "right" then
			Pin(P.text, "RIGHT", f, "BOTTOMRIGHT", -4, y0 + H / 2);
		elseif s.textPos == "above" then
			Pin(P.text, "BOTTOM", f, "TOP", 0, 2);
		else
			Pin(P.text, "CENTER", f, "BOTTOM", 0, y0 + H / 2);
		end
		Say(P.text, text);
		Tint(P.text, 1, 1, 1, a);
		SeenOn(P.text, true);
	else
		SeenOn(P.text, false);
	end
	local bell = s.shield and s.bell and (B.bellNow or 0) > 0 and B.bellNow or 0;
	if s.shield and s.shieldText and bell > 0 then
		local c = s.bellRGB;
		Font(P.bellTextFs, max(8, s.textSize - 1));
		-- beside the shield's number (or where that goes, with none)
		local gap = sh > 0 and (8 + (string.len("+" .. floor(sh + 0.5)) * max(8, s.textSize - 1) * 0.6)) or 4;
		if s.textPos == "right" then
			Pin(P.bellTextFs, "LEFT", f, "BOTTOMLEFT", gap, y0 + H / 2);
		else
			Pin(P.bellTextFs, "RIGHT", f, "BOTTOMRIGHT", -gap, y0 + H / 2);
		end
		Say(P.bellTextFs, "+" .. floor(bell + 0.5));
		Tint(P.bellTextFs, c[1], 0.15 + 0.85 * c[2], 0.15 + 0.85 * c[3], a);
		SeenOn(P.bellTextFs, true);
	else
		SeenOn(P.bellTextFs, false);
	end
	if s.shield and s.shieldText and sh > 0 then
		local c = sfrac > 2 and s.shield3 or (sfrac > 1 and s.shield2 or s.shield1);
		Font(P.shieldTextFs, max(8, s.textSize - 1));
		if s.textPos == "right" then
			Pin(P.shieldTextFs, "LEFT", f, "BOTTOMLEFT", 4, y0 + H / 2);
		else
			Pin(P.shieldTextFs, "RIGHT", f, "BOTTOMRIGHT", -4, y0 + H / 2);
		end
		Say(P.shieldTextFs, "+" .. floor(sh + 0.5));
		Tint(P.shieldTextFs, 0.55 + 0.45 * c[1], 0.55 + 0.45 * c[2], 0.55 + 0.45 * c[3], a);
		SeenOn(P.shieldTextFs, true);
	else
		SeenOn(P.shieldTextFs, false);
	end
	Level(s, W, H, y0, a, lw);
	-- the experience bar: its width (a share of the bar's), set left, centred or right
	if xh > 0 then
		local xw = max(10, W * (s.xpWidth or 100) / 100);
		local xx = (s.xpAlign == "left" and 0) or (s.xpAlign == "right" and (W - xw)) or (W - xw) / 2;
		local xy = (s.xpPos == "below" and 0) or (s.xpPos == "above" and (y0 + H + s.xpGap + (s.xpBorder and 1 or 0))) or y0;
		B.PaintXP(P.xpA, s, now, dt, xx, xy, xw, xh, a, xfr, xpv, xpn, xlv, xpend, lw or 0);
	else
		XPOff(P.xpA);
	end
	-- unlocked: a handle and a hint, and it takes the mouse
	if not s.locked then
		Put(P.handle, -3 - lw, -3, W + lw + 6, TH + 6, 0.75, 0.55, 1, 0.25 + 0.1 * math.sin(now * 4));
		Font(P.hint, 10);
		Pin(P.hint, "BOTTOM", f, "TOP", 0, s.textPos == "above" and 16 or 4);
		Say(P.hint, "Drag to move, right-click to lock");
		Tint(P.hint, 0.85, 0.75, 1, 1);
		SeenOn(P.hint, true);
	else
		Off(P.handle);
		SeenOn(P.hint, false);
	end
	if f.mouse ~= not s.locked then
		f:EnableMouse(not s.locked);
		f.mouse = not s.locked;
	end
end

---------------------------------------------------------------------------------------------
-- The icons: skills, jewelry, buffs

local function Icon(n)
	local ic = B.icons[n];
	if ic then
		return ic;
	end
	ic = CreateFrame("Frame", nil, f);
	ic.bg = ic:CreateTexture(nil, "BACKGROUND");
	ic.bg:SetTexture(SOLID);
	ic.bg:SetVertexColor(0, 0, 0, 0.85);
	ic.bg:SetPoint("TOPLEFT", ic, "TOPLEFT", -1, 1);
	ic.bg:SetPoint("BOTTOMRIGHT", ic, "BOTTOMRIGHT", 1, -1);
	ic.tex = ic:CreateTexture(nil, "ARTWORK");
	ic.tex:SetAllPoints(ic);
	ic.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92);
	ic.shade = ic:CreateTexture(nil, "OVERLAY");
	ic.shade:SetTexture(SOLID);
	ic.shade:SetVertexColor(0, 0, 0, 0.62);
	ic.shade:SetPoint("TOPLEFT", ic, "TOPLEFT", 0, 0);
	ic.glow = ic:CreateTexture(nil, "OVERLAY");
	ic.glow:SetTexture(RIM);
	if ic.glow.SetBlendMode then
		ic.glow:SetBlendMode("ADD");
	end
	ic.glow:SetPoint("CENTER", ic, "CENTER", 0, 0);
	SeenOn(ic.glow, false);
	local font = GameFontHighlightSmall and GameFontHighlightSmall.GetFont and GameFontHighlightSmall:GetFont() or FONT;
	ic.time = ic:CreateFontString(nil, "OVERLAY");
	ic.time:SetFont(font, 10, "OUTLINE");
	ic.time:SetPoint("CENTER", ic, "CENTER", 0, 0);
	ic.stack = ic:CreateFontString(nil, "OVERLAY");
	ic.stack:SetFont(font, 9, "OUTLINE");
	ic.stack:SetPoint("BOTTOMRIGHT", ic, "BOTTOMRIGHT", 1, 1);
	B.icons[n] = ic;
	return ic;
end

local function IconPath(p)
	if type(p) ~= "string" or p == "" then
		return nil;
	end
	if not string.find(p, "\\", 1, true) then
		return "Interface\\Icons\\" .. p;
	end
	return p;
end
B.IconPath = IconPath;

-- A name's letters and digits only, lowered ("Shadow Word: Pain" and "shadow_word_pain" alike).
local Norm = LW.Norm;
B.Norm = Norm;

-- A skill slot's name (its tooltip's first line), kept while its icon stays the same.
local function SlotName(slot, tex)
	local c = B.names[slot];
	if not c or c.tex ~= tex then
		local lines = B.TipLines("SetAction", slot);
		c = { tex = tex, name = lines and lines[1] };
		B.names[slot] = c;
	end
	return c.name;
end

-- A spell's cooldown from the game's spell list (by its name or key): left, max; nil when the list
-- doesn't have it. The telegraphs' own reading of it first (it follows the cooldown between lines).
function B.CooldownOf(name)
	local want = Norm(name);
	if want == "" then
		return nil;
	end
	local now = GetTime();
	local tc = LW.tele and LW.tele.cds;
	if type(tc) == "table" then
		for key, c in pairs(tc) do
			if Norm(key) == want and c.left and c.max and c.seen and now - c.seen < 10 then
				return max(0, c.left), c.max;
			end
		end
	end
	local list = type(AZS_SPELLS) == "table" and AZS_SPELLS or {};
	for i = 1, getn(list) do
		local e = list[i];
		local nm = e.spell and type(GetSpellInfo) == "function" and GetSpellInfo(e.spell);
		if Norm(e.key) == want or (nm and Norm(nm) == want) then
			local cd, mx = tonumber(e.cd), tonumber(e.cdmax);
			if cd and mx and mx > 0 then
				local came = tonumber(AZS_SPELLS_AT or AZS_SPELLS_UPDATED) or now;
				if came > now + 1 or came < now - 30 then
					came = now;
				end
				return max(0, cd - max(0, now - came)), mx;
			end
		end
	end
	return nil;
end

-- The skills: the game's spell list (each spell's icon and name by its spell id), else action
-- slots 1 to 6.
local function Skills(now)
	local list = {};
	local spells = type(AZS_SPELLS) == "table" and AZS_SPELLS or {};
	if getn(spells) > 0 and type(GetSpellInfo) == "function" then
		for i = 1, getn(spells) do
			local e = spells[i];
			if (tonumber(e.rank) or 1) > 0 then
				local name, _, tex = GetSpellInfo(tonumber(e.spell) or 0);
				if tex then
					local left, mx = B.CooldownOf(e.key);
					if not mx then
						left, mx = B.CooldownOf(name);
					end
					table.insert(list, { tex = tex, left = left or 0, max = mx or 0, key = "k" .. tostring(e.key), name = name });
				end
			end
		end
		if getn(list) > 0 then
			return list;
		end
	end
	if type(GetActionTexture) == "function" then
		for i = 1, getn(SKILL_SLOTS) do
			local slot = SKILL_SLOTS[i];
			local tex = GetActionTexture(slot);
			if tex then
				local left, mx;
				local name = SlotName(slot, tex);
				if name then
					left, mx = B.CooldownOf(name);
				end
				if not mx and GetActionCooldown then
					local start, dur = GetActionCooldown(slot);
					if start and dur and dur > 0 and start > 0 then
						left, mx = start + dur - now, dur;
					end
				end
				table.insert(list, { tex = tex, left = left or 0, max = mx or 0, key = "s" .. slot, name = name });
			end
		end
	end
	return list;
end

-- The icons each group shows now: { tex, left, max, stacks, key }.
local function Gather(s)
	local groups = {};
	local now = GetTime();
	if B.test and now < B.test then
		local t = 8 - (B.test - now);
		local function cd(per, off)
			local k = (t + off) - floor((t + off) / per) * per;
			return per - k, per;
		end
		local a1, m1 = cd(3, 0);
		local a2, m2 = cd(5, 1.5);
		local a3, m3 = cd(2.2, 0.4);
		groups.skills = { { tex = "Interface\\Icons\\Spell_Holy_HolyNova", left = a1 > 2.6 and 0 or a1, max = m1, key = "d1" },
			{ tex = "Interface\\Icons\\Spell_Shadow_ShadowWordPain", left = a2, max = m2, key = "d2" },
			{ tex = "Interface\\Icons\\Spell_Frost_FrostNova", left = a3 > 1.8 and 0 or a3, max = m3, key = "d3" },
			{ tex = "Interface\\Icons\\Spell_Fire_FlameBolt", left = 0, max = 1, key = "d4" } };
		groups.jewelry = { { tex = "Interface\\Icons\\INV_Jewelry_Necklace_07", left = max(0, 6 - t), max = 6, key = "d5" },
			{ tex = "Interface\\Icons\\INV_Misc_Gem_Pearl_04", left = 0, max = 1, key = "d6" } };
		groups.buffs = { { tex = "Interface\\Icons\\Spell_Nature_LightningShield", left = 12 - t, max = 12, stacks = 3, key = "d7" },
			{ tex = "Interface\\Icons\\Spell_Holy_HealingAura", left = 0, max = 0, key = "d8" } };
		return groups;
	end
	if s.skills then
		groups.skills = Skills(now);
	end
	-- the clocks (jewelry's among them), by name
	local clocks = {};
	if s.jewelry and type(AZS_GetTimers) == "function" then
		local ok, timers = pcall(AZS_GetTimers);
		for i = 1, getn(ok and type(timers) == "table" and timers or {}) do
			local t = timers[i];
			if type(t) == "table" and t.name then
				clocks[t.name] = t;
			end
		end
	end
	if s.jewelry then
		-- the jewelry you wear (each piece's name and icon), its clock if it has one
		local list = {};
		local gear = type(AZS_GEAR) == "table" and AZS_GEAR or {};
		for i = 1, getn(gear) do
			local g = gear[i];
			local icon = type(g) == "table" and IconPath(g.icon);
			if icon then
				local c = g.name and clocks[g.name];
				table.insert(list, { tex = icon, left = c and c.remaining or 0, max = c and c.duration or 0,
					key = "j" .. tostring(g.slot or i) .. tostring(g.name or ""), name = g.name });
			end
		end
		groups.jewelry = list;
	end
	if s.buffs then
		local list = {};
		local auras = Auras();
		for i = 1, getn(auras) do
			if getn(list) >= s.buffsMax then
				break;
			end
			local x = auras[i];
			local left = x.left or 0;
			-- its length: the game's when it says, else the longest seen of it
			local mx = x.dur and x.dur > 0 and x.dur or max(left, B.buffMax[x.icon] or 0);
			B.buffMax[x.icon] = max(mx, B.buffMax[x.icon] or 0);
			table.insert(list, { tex = x.icon, left = left, max = mx, stacks = x.stacks, key = "b" .. tostring(x.icon), buff = true,
				index = x.index, name = x.name });
		end
		groups.buffs = list;
	end
	return groups;
end
B.Gather = Gather;

-- Which icons each class shows: for each class and group, everything that has been on its bar, by
-- its icon (the same in every language) with the name it had: s.pick[class][group][key] = { n = name,
-- t = texture, off = true while it's not shown }. At most PICK_MAX a group (buffs come and go).
local PICK_MAX = 40;

function B.Picks(class, group)
	local s = B.S();
	-- buffs and jewelry are chosen once for every class; skills class by class
	if group ~= "skills" then
		class = "all";
	end
	if not s or not class then
		return nil;
	end
	s.pick = type(s.pick) == "table" and s.pick or {};
	local c = s.pick[class];
	if not c then
		c = {};
		s.pick[class] = c;
	end
	if not c[group] then
		c[group] = {};
	end
	return c[group];
end

-- An icon's key: its path with A to Z lowered (only those: the code page could turn other bytes).
-- (each path's worked out once and kept: the page asks for every icon there is)
local pickKeys = {};
local function Lowered(c)
	return string.char(string.byte(c) + 32);
end
local function PickKey(tex)
	local key = pickKeys[tex or false];
	if not key then
		key = string.gsub(tostring(tex), "[A-Z]", Lowered);
		pickKeys[tex or false] = key;
	end
	return key;
end
B.PickKey = PickKey;

-- What's on the bar now remembered for your class (a buff's name read from its tooltip the first
-- time); the ones turned off for it left out.
local function Choose(groups, class)
	for group, list in pairs(groups) do
		local picks = B.Picks(class, group);
		if picks then
			local count = 0;
			for _ in pairs(picks) do
				count = count + 1;
			end
			for i = getn(list), 1, -1 do
				local it = list[i];
				local key = PickKey(it.tex);
				local e = picks[key];
				if not e and count < PICK_MAX then
					local name = it.name;
					if not name and it.index then
						local lines = B.TipLines("SetUnitBuff", "player", it.index);
						name = lines and lines[1];
					end
					if not name then
						-- no name to be read: its icon's ("Spell_Holy_HolyNova" -> "Spell Holy HolyNova")
						local _, _, file = string.find(tostring(it.tex), "([^\\]+)$");
						name = file and string.gsub(file, "_", " ");
					end
					e = { t = it.tex, n = name };
					picks[key] = e;
					count = count + 1;
					B.seenV = (B.seenV or 0) + 1;
				end
				if e and not e.n and it.name then
					e.n = it.name;
				end
				if e and e.off then
					table.remove(list, i);
				end
			end
		end
	end
end
B.Choose = Choose;

-- Everything a group can hold, to choose from on the Hero bar page: the catalog's (HeroCatalog.lua:
-- the class's skills; every buff and every piece of jewelry, the same for every class) and then
-- whatever else has been on the bar. One entry an icon (two skills with one icon are one choice, as
-- the bar can't tell them apart): { key, name, icon, e }, e its saved entry (nil until it's been on
-- the bar or chosen).
function B.Choices(class, group)
	local out, at = {}, {};
	local cat = B.catalog or {};
	local list;
	if group == "jewelry" then
		list = cat.jewelry;
	elseif group == "skills" then
		list = cat.skills and cat.skills[class];
	elseif group == "buffs" then
		list = cat.buffs;
	end
	local picks = B.Picks(class, group) or {};
	for i = 1, getn(list or {}) do
		-- { name, icon, spell id }: with no icon in the game's data, the spell's own (GetSpellInfo)
		local name, icon, sid = list[i][1], list[i][2], list[i][3];
		if not icon and sid and type(GetSpellInfo) == "function" then
			local _, _, tex = GetSpellInfo(sid);
			icon = tex;
		end
		icon = IconPath(icon);
		local key = icon and PickKey(icon);
		if key and at[key] then
			-- (one icon, several names: each name once)
			local c = at[key];
			c.names = c.names or { [c.name] = true };
			if not c.names[name] then
				c.names[name] = true;
				c.name = c.name .. " / " .. name;
			end
		elseif key then
			local c = { key = key, name = name, icon = icon, e = picks[key] };
			at[key] = c;
			table.insert(out, c);
		end
	end
	-- then what else has been on the bar, by name
	local more = {};
	for key, e in pairs(picks) do
		if not at[key] then
			table.insert(more, { key = key, name = e.n or key, icon = e.t, e = e });
		end
	end
	table.sort(more, function(a, b) return tostring(a.name) < tostring(b.name); end);
	for i = 1, getn(more) do
		table.insert(out, more[i]);
	end
	return out;
end

-- Show or hide choice c (from B.Choices) for class's group.
function B.SetChoice(class, group, c, off)
	local picks = B.Picks(class, group);
	if not picks then
		return;
	end
	local e = picks[c.key];
	if not e then
		e = { t = c.icon, n = c.name };
		picks[c.key] = e;
		c.e = e;
	end
	e.off = off or nil;
end

-- Lays the icons out in rows (a row a group, or one row), under or over the bar.
function B.Icons(now)
	local s = B.S();
	if not s then
		return;
	end
	local groups = Gather(s);
	local class = B.Class();
	if class and not (B.test and GetTime() < B.test) then
		Choose(groups, class);
	end
	-- skills only while on cooldown: each from its cast until it's back, and the glow's moment longer
	-- when it glows as it's ready
	if s.skillsCooling and groups.skills then
		local keep, linger = {}, (s.cooldowns and s.glow) and 0.7 or 0;
		B.cooled = B.cooled or {};
		for i = 1, getn(groups.skills) do
			local d = groups.skills[i];
			if d.left and d.left > 0.05 and d.max and d.max > 0 then
				B.cooled[d.key] = true;
				table.insert(keep, d);
			else
				if B.cooled[d.key] == true then
					B.cooled[d.key] = now;
				end
				if type(B.cooled[d.key]) == "number" and now - B.cooled[d.key] < linger then
					table.insert(keep, d);
				end
			end
		end
		groups.skills = keep;
	end
	local rows = {};
	local order = { "skills", "jewelry", "buffs" };
	local one = s.iconRows == "one" and {} or nil;
	for i = 1, getn(order) do
		local g = groups[order[i]];
		if g and getn(g) > 0 and s[order[i]] ~= false then
			if one then
				for k = 1, getn(g) do
					table.insert(one, g[k]);
				end
			else
				table.insert(rows, g);
			end
		end
	end
	if one and getn(one) > 0 then
		rows = { one };
	end
	local size, gap = s.iconSize, s.iconGap;
	local cd = s.cooldowns;
	local n = 0;
	local below = s.iconSide ~= "above";
	local font = GameFontHighlightSmall and GameFontHighlightSmall.GetFont and GameFontHighlightSmall:GetFont() or FONT;
	for r = 1, getn(rows) do
		local row = rows[r];
		local count = getn(row);
		local rw = count * size + (count - 1) * gap;
		local x0 = 0;
		if s.iconAlign == "center" then
			x0 = (s.width - rw) / 2;
		elseif s.iconAlign == "right" then
			x0 = s.width - rw;
		end
		local dy = (r - 1) * (size + gap) + gap + 2;
		for k = 1, count do
			local d = row[k];
			n = n + 1;
			local ic = Icon(n);
			if below then
				Pin(ic, "TOPLEFT", f, "BOTTOMLEFT", x0 + (k - 1) * (size + gap), -dy);
			else
				Pin(ic, "BOTTOMLEFT", f, "TOPLEFT", x0 + (k - 1) * (size + gap), dy + (s.textPos == "above" and 14 or 0));
			end
			if ic.sized ~= size then
				ic:SetWidth(size);
				ic:SetHeight(size);
				ic.shade:SetWidth(size);
				ic.sized = size;
			end
			if ic.path ~= d.tex then
				ic.tex:SetTexture(d.tex);
				ic.path, ic.greyed = d.tex, nil;
			end
			local cooling = d.left and d.left > 0.05 and d.max and d.max > 0;
			-- ready again: a glow for a moment
			if ic.key == d.key and ic.cooling and not cooling and not d.buff then
				ic.readyAt = now;
			end
			ic.key, ic.cooling = d.key, cooling;
			local grey = (cd and s.grey and cooling and not d.buff) and true or false;
			if ic.greyed ~= grey and ic.tex.SetDesaturated then
				ic.tex:SetDesaturated(grey and 1 or nil);
				ic.greyed = grey;
			end
			-- the shade: what's left of the cooldown, from the top
			if cd and s.sweep and cooling and not d.buff then
				local k2 = max(0, min(1, d.left / d.max));
				ic.shade:SetHeight(max(0.5, size * k2));
				SeenOn(ic.shade, true);
			else
				SeenOn(ic.shade, false);
			end
			if ic.fsize ~= size then
				ic.time:SetFont(font, max(8, floor(size * 0.45)), "OUTLINE");
				ic.stack:SetFont(font, max(7, floor(size * 0.38)), "OUTLINE");
				ic.fsize = size;
			end
			if cd and s.timers and d.left and d.left > 0.05 then
				local left = d.left;
				Say(ic.time, (left >= 60 and (floor(left / 60) .. "m")) or (left >= 10 and tostring(floor(left)))
					or string.format("%.1f", left));
				-- the last 3 sec in orange
				Tint(ic.time, 1, left < 3 and 0.6 or 1, left < 3 and 0.3 or 1);
				SeenOn(ic.time, true);
			else
				SeenOn(ic.time, false);
			end
			if d.stacks and d.stacks > 1 then
				Say(ic.stack, tostring(d.stacks));
				SeenOn(ic.stack, true);
			else
				SeenOn(ic.stack, false);
			end
			if cd and s.glow and ic.readyAt and now - ic.readyAt < 0.7 then
				local k3 = (now - ic.readyAt) / 0.7;
				ic.glow:SetWidth(size * (1.9 + 0.4 * k3));
				ic.glow:SetHeight(size * (1.9 + 0.4 * k3));
				ic.glow:SetVertexColor(1, 0.9, 0.5, 1 - k3);
				SeenOn(ic.glow, true);
			else
				SeenOn(ic.glow, false);
			end
			SeenOn(ic, true);
		end
	end
	for i = n + 1, getn(B.icons) do
		SeenOn(B.icons[i], false);
	end
	B.shown.icons = n;
end

---------------------------------------------------------------------------------------------
-- Where it is: on the screen where you put it, or floating over or under your hero

-- Whether the bar is anchored by `point` at x, y now: something else may have moved it (the game puts
-- frames you've dragged back where they were last time, after the addon has placed it), and it's
-- then put back at once rather than when you next move.
local function At(point, x, y)
	local p1, _, _, x1, y1 = f:GetPoint();
	return p1 == point and x1 ~= nil and y1 ~= nil and abs(x1 - x) < 0.5 and abs(y1 - y) < 0.5;
end

-- Your feet (dz yd above them) on the screen, in UIParent's units; nil when not known.
local function HeroOnScreen(dz)
	if type(AZS_UnitWorldPosition) ~= "function" or type(AZS_ProjectWorldPoint) ~= "function" then
		return nil;
	end
	local x, y, z = AZS_UnitWorldPosition("player");
	if not (x and y and z) then
		return nil;
	end
	local sx, sy = AZS_ProjectWorldPoint(x, y, z + (dz or 0));
	return sx, sy;
end
B.HeroOnScreen = HeroOnScreen;

function B.Place(now)
	local s = B.S();
	if f.scaleSet ~= s.scale then
		f:SetScale(s.scale);
		f.scaleSet = s.scale;
	end
	-- (being dragged: where the mouse takes it)
	if f.dragging then
		return;
	end
	local follow = s.anchor == "hero" or s.anchor == "under";
	if follow then
		-- over you: that high above your feet; under you: at your feet
		local x, y = HeroOnScreen(s.anchor == "hero" and s.above or 0);
		if x then
			-- the projection's units are UIParent's; the bar's its own (its scale)
			local k = ((UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1) / ((f.GetEffectiveScale and f:GetEffectiveScale()) or 1);
			x, y = x * k, y * k;
			local point = "BOTTOM";
			if s.anchor == "under" then
				-- its top that far under your feet (the gap in the screen's units, so its own / its scale)
				point, y = "TOP", y - (s.below or 20) / (s.scale or 1);
			end
			if not f.hx or abs(f.hx - x) > 0.4 or abs(f.hy - y) > 0.4 or f.where ~= s.anchor or not At(point, f.hx, f.hy) then
				f:ClearAllPoints();
				f:SetPoint(point, UIParent, "BOTTOMLEFT", x, y);
				f.hx, f.hy, f.where = x, y, s.anchor;
			end
			-- where that is on the screen (its units: the bar's times its scale), kept for when there's
			-- no place yet
			local m, ux, uy = s.lastAt, x * (s.scale or 1), y * (s.scale or 1);
			if type(m) ~= "table" then
				m = {};
				s.lastAt = m;
			end
			if m.anchor ~= s.anchor or m.point ~= point or abs((m.x or 0) - ux) > 1 or abs((m.y or 0) - uy) > 1 then
				m.anchor, m.point, m.x, m.y = s.anchor, point, ux, uy;
			end
			return;
		end
	end
	-- following you with no place yet (a game's first moments, before your hero's place on the
	-- screen is known): where it last was over or under you, not where it was once dragged to
	local m = s.lastAt;
	if follow and type(m) == "table" and m.anchor == s.anchor and m.x and m.y then
		local x, y = m.x / (s.scale or 1), m.y / (s.scale or 1);
		if f.where ~= "last" or not At(m.point, x, y) then
			f:ClearAllPoints();
			f:SetPoint(m.point, UIParent, "BOTTOMLEFT", x, y);
			f.where = "last";
		end
		return;
	end
	-- its offsets are kept in the screen's units; the game reads them in the bar's own (times its
	-- scale), so they're divided by it: its point stays where it is as its scale changes
	local sc = s.scale or 1;
	if f.where ~= "screen" or f.px ~= s.x or f.py ~= s.y or f.pp ~= s.point or f.ps ~= sc
		or not At(s.point or "BOTTOM", s.x / sc, s.y / sc) then
		f:ClearAllPoints();
		f:SetPoint(s.point or "BOTTOM", UIParent, s.rel or s.point or "BOTTOM", s.x / sc, s.y / sc);
		f.where, f.px, f.py, f.pp, f.ps = "screen", s.x, s.y, s.point, sc;
	end
end

-- Edit mode's save (LairWatch's edit mode, Edit.lua): its new place, in the bar's own units, kept
-- in the screen's; nil: back to its starting place.
function B.SavePlace(p)
	local s = B.S();
	if not s then
		return;
	end
	if type(p) == "table" then
		local sc = s.scale or 1;
		s.point, s.rel, s.x, s.y = p[1], p[2] or p[1], (tonumber(p[3]) or 0) * sc, (tonumber(p[4]) or 0) * sc;
	else
		s.point, s.rel, s.x, s.y = DEF.point, DEF.rel, DEF.x, DEF.y;
	end
	s.anchor = "screen";
	if f then
		f.where = nil;
	end
end

function B.PlaceNow()
	if f and B.S() then
		B.Place(GetTime());
	end
end

---------------------------------------------------------------------------------------------
-- Each frame

local driver = CreateFrame("Frame", "LairWatchHeroBarDriver", UIParent);
local acc, last = 0, nil;
function B.Tick(now)
	local s = B.S();
	if not s then
		return;
	end
	local dt = last and min(0.5, now - last) or 0;
	last = now;
	if (B.dirty or not B.parkedOnce) and not Locked() then
		B.parkedOnce, B.dirty = true, nil;
		B.Park();
		B.buildUntil = now + 5;
	end
	-- "Hide your skill icons": put on again at the start (and on entering the world) and kept for a few
	-- seconds (the game may show its row again as you enter), then left alone
	if s.hideBuild and B.buildUntil and now < B.buildUntil and B.HasBuild() and AZS_IsHudShown("build") then
		AZS_SetHudShown("build", false);
	end
	-- the experience bar on its own (shown even with the hero bar off)
	B.TickXP(now, dt);
	-- (a Test press shows it even while it's off)
	-- The game's cards up (a level's, a new piece of jewelry): put away. The game draws over its veil
	-- any art its card screen shows too, so a skill's icon here would come through on the cards.
	if (not s.on and not B.Testing()) or B.CardsUp() then
		if f then
			f:Hide();
		end
		return;
	end
	if not f then
		Make();
	end
	f:Show();
	B.Place(now);
	B.Paint(now, dt);
	acc = acc + dt;
	if acc >= 0.1 or not B.shown.icons then
		acc = 0;
		B.Icons(now);
	end
end
driver:SetScript("OnUpdate", function()
	B.Tick(GetTime());
end);

-- Entering the world (or combat ending): the game's frames put away again, "Hide your skill icons"
-- kept a few seconds more (above).
driver:RegisterEvent("PLAYER_ENTERING_WORLD");
driver:RegisterEvent("PLAYER_REGEN_ENABLED");
driver:SetScript("OnEvent", function()
	B.dirty = true;
end);

-- A Test press: the demo for 8 sec (shown even while the bar is off; your settings unchanged); a
-- second press while it plays stops it.
function B.Testing()
	return B.test ~= nil and GetTime() < B.test;
end

function B.Test()
	if B.Testing() then
		B.test = nil;
	else
		B.test = GetTime() + 8;
	end
	B.hp, B.sh, B.trail = nil, nil, nil;
end

-- /lairs what: the frame under the mouse, and what it sits in; what the hero bar hides.
function B.What(print)
	local fr = GetMouseFocus and GetMouseFocus();
	local chain = {};
	local guard = 0;
	while fr and guard < 12 do
		table.insert(chain, (fr.GetName and fr:GetName()) or "(no name)");
		fr = fr.GetParent and fr:GetParent();
		guard = guard + 1;
	end
	print("under the mouse: " .. (getn(chain) > 0 and table.concat(chain, " < ") or "nothing"));
	local hidden = B.Hidden();
	if getn(hidden) > 0 then
		print("hidden by the hero bar's settings: " .. table.concat(hidden, ", "));
	end
	local off = LW.gameUI and LW.gameUI.Names() or {};
	if getn(off) > 0 then
		print("switched off on the Game settings page: " .. table.concat(off, ", "));
	end
end

-- /lairs bar [lock | unlock | test | reset | shield | xp [detach | attach | lock | unlock]]
function B.Slash(rest, print)
	local s = B.S();
	if not s then
		return;
	end
	if rest == "lock" or rest == "unlock" then
		s.locked = rest == "lock";
		print("hero bar " .. (s.locked and "locked" or "unlocked: drag it, right-click it to lock it"));
	elseif rest == "reset" then
		B.Reset();
		print("hero bar: every setting back as it came, its place too");
	elseif rest == "test" then
		B.Test();
	elseif rest == "shield" then
		B.ShieldDump(print);
	elseif rest == "xp" then
		s.xp = not s.xp;
		B.dirty = true;
		print("hero bar: experience bar " .. (s.xp and "on" or "off"));
	elseif rest == "xp detach" or rest == "xp attach" then
		-- on its own (unlocked, to place it), or back on the hero bar
		s.xp, s.xpDetach = true, rest == "xp detach";
		s.xpLocked = not s.xpDetach;
		print(s.xpDetach and "experience bar on its own: drag it, right-click it to lock it" or "experience bar back on the hero bar");
	elseif rest == "xp lock" or rest == "xp unlock" then
		s.xpLocked = rest == "xp lock";
		print("experience bar " .. (s.xpLocked and "locked" or "unlocked: drag it, right-click it to lock it"));
	else
		s.on = not s.on;
		print("hero bar " .. (s.on and "on" or "off"));
	end
	if LW.options and LW.options.Refresh then
		LW.options.Refresh();
	end
end
