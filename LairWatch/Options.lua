-- LairWatch: the settings window, built as the first game's telegraph addon built its own. Its pages
-- are tabs down the left side: General (what isn't one telegraph's), All telegraphs (one change to
-- many at a time), Guardians (the spawn timers, the next guardian's timer, the pointer, the next
-- guardian's marks and the arrival line), then one per class, yours first. A class's page lists its
-- telegraphs by kind, with the chosen one's settings beside the list. The minimap button (a compass)
-- and /lairs open it. Every change is saved at once (LairWatchDB) and seen at once.
--
-- Everything is drawn from plain frames and the client's own textures (all in the base MPQs), no
-- templates, so it looks and works the same wherever the game runs.

LairWatch = LairWatch or {};
local LW = LairWatch;
local floor, max, min = math.floor, math.max, math.min;
local getn = table.getn;
local PI = math.pi;

local O = { swatches = {}, panels = {} };
LW.options = O;

local SOLID = "Interface\\Buttons\\WHITE8X8";
local ROUND = "Interface\\CharacterFrame\\TempPortraitAlphaMask";
local BACKDROP = {
	bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
	tile = true, tileSize = 16, edgeSize = 16,
	insets = { left = 4, right = 4, top = 4, bottom = 4 },
};
-- Every box, button and list: a flat fill with a one-pixel edge (the client's plain white texture,
-- tinted), crisp at any interface scale.
local FLAT = {
	bgFile = "Interface\\Buttons\\WHITE8X8",
	edgeFile = "Interface\\Buttons\\WHITE8X8",
	tile = false, tileSize = 0, edgeSize = 1,
	insets = { left = 1, right = 1, top = 1, bottom = 1 },
};
-- The window's colours: a dark slate, a violet accent, and text in three strengths.
local THEME = {
	bg = { 0.043, 0.045, 0.058, 0.97 }, edge = { 0.2, 0.21, 0.27, 1 },
	card = { 0.072, 0.075, 0.095, 1 }, cardEdge = { 0.15, 0.155, 0.195, 1 },
	button = { 0.13, 0.135, 0.17, 1 }, buttonEdge = { 0.23, 0.24, 0.3, 1 },
	accent = { 0.75, 0.55, 1, 1 }, accentFill = { 0.3, 0.2, 0.48, 1 }, hover = { 0.88, 0.76, 1, 1 },
	text = { 0.93, 0.93, 0.96 }, soft = { 0.68, 0.69, 0.75 }, faint = { 0.47, 0.48, 0.55 },
	on = { 0.36, 0.86, 0.5 }, warn = { 1, 0.62, 0.25 },
};
O.THEME = THEME;
O.BACKDROP, O.FLAT = BACKDROP, FLAT;
local PRESETS = {
	{ 1, 0.25, 0.25 }, { 1, 0.6, 0.15 }, { 1, 0.95, 0.3 }, { 0.35, 1, 0.35 },
	{ 0.3, 0.9, 1 }, { 0.35, 0.5, 1 }, { 0.75, 0.45, 1 }, { 1, 1, 1 },
};
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT", "SHAMAN", "MAGE", "WARLOCK",
	"MONK", "DRUID", "DEMONHUNTER" };
local CLASS_NAMES = { WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest",
	DEATHKNIGHT = "Death Knight", SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", MONK = "Monk", DRUID = "Druid",
	DEMONHUNTER = "Demon Hunter" };
local CLASS_ICONS = {
	WARRIOR = "Interface\\Icons\\Ability_Warrior_DefensiveStance", PALADIN = "Interface\\Icons\\Spell_Holy_HolyBolt",
	HUNTER = "Interface\\Icons\\Ability_Marksmanship", ROGUE = "Interface\\Icons\\Ability_BackStab",
	PRIEST = "Interface\\Icons\\Spell_Holy_Heal", DEATHKNIGHT = "Interface\\Icons\\Spell_Deathknight_ClassIcon",
	SHAMAN = "Interface\\Icons\\Spell_Nature_BloodLust", MAGE = "Interface\\Icons\\Spell_Frost_FrostBolt02",
	WARLOCK = "Interface\\Icons\\Spell_Shadow_ShadowBolt", DRUID = "Interface\\Icons\\Ability_Druid_CatForm",
	MONK = "Interface\\Icons\\Spell_Nature_HealingWaveGreater", DEMONHUNTER = "Interface\\Icons\\Spell_Shadow_Metamorphosis",
};
O.CLASSES, O.CLASS_NAMES = CLASSES, CLASS_NAMES;
local KINDS = { "Range", "Spells", "Talents", "Set bonuses", "Jewelry" };
O.KINDS = KINDS;
local ICONS = {
	general = "Interface\\Icons\\INV_Misc_Gear_01",
	all = "Interface\\Icons\\Spell_Holy_HolyNova",
	guardians = "Interface\\Icons\\INV_Misc_PocketWatch_01",
	arena = "Interface\\Icons\\INV_Misc_Coin_02",
	bosses = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01",
	meter = "Interface\\Icons\\Ability_DualWield",
	herobar = "Interface\\Icons\\Spell_Holy_SealOfMight",
	targetbar = "Interface\\Icons\\Ability_Hunter_SniperShot",
	sounds = "Interface\\Icons\\INV_Misc_Drum_02",
	icons = "Interface\\Icons\\Spell_Holy_BorrowedTime",
	game = "Interface\\Icons\\INV_Misc_Wrench_01",
	video = "Interface\\Icons\\Spell_Nature_Sentinal",
	speedrun = "Interface\\Icons\\INV_Misc_PocketWatch_02",
	class = "Interface\\Icons\\INV_Misc_QuestionMark",
	addon = "Interface\\Icons\\Ability_Hunter_Pathfinding",   -- a compass rose
};
O.ICON = ICONS.addon;

local W, H = 800, 600;          -- the window
local NAV_W, LIST_W = 150, 184; -- the tabs, a page's list
local TOP = 112;                -- where a page's list and settings start, below its heading
local BODY_H = H - TOP - 12;
-- The window can be resized (its corner grip): O.size is its width and height now; the pages were
-- laid out for W by H, so each gives its rows the difference.
O.size = { W, H };
O.MIN_SIZE, O.MAX_SIZE = { 720, 480 }, { 1700, 1150 };
local function DW() return (O.size[1] or W) - W; end
local function DH() return (O.size[2] or H) - H; end
-- Where a scrolling panel's rows stop: its design floor, lower by however much taller the window is.
local function Floor(panel)
	return panel.floor and (panel.floor - DH()) or -100000;
end
local CX = 124;                 -- where a row's controls start, right of its label

-- The settings the window doesn't show: the rings round the guardians, shelved in 1.12 (kept, for
-- when they come back), and the colours only they use.
O.SHELVED = { wake = true, reach = true, leash = true, fill = true, glow = true, pop = true, lairText = true,
	wakeYd = true, reachYd = true, leashYd = true, warnYd = true };
O.SHELVED_COLORS = { hot = true, reach = true, leash = true, edge = true };

local win;              -- the window, made the first time it opens
local page;             -- the page shown: "general", "all", "guardians" or a class
local selected;         -- the telegraph whose settings show
local refreshers = {};  -- the header's, the tabs' and the list's
local ui = {};          -- the window's parts
O.ui = ui;

local ShowPage;         -- below; the tabs call it
local HEADINGS_REF;     -- each page's icon, title and line (HEADINGS, below), for the search

local function Cfg()
	return (LW.Settings());
end
local function TL()
	return LW.tele;
end
local function TeleSaved()
	return TL() and TL().Saved() or {};
end
local function HeroClass()
	return TL() and TL().HeroClass() or nil;
end

local function Piece(t)
	t:SetTexture(SOLID);
	return t;
end

-- Whatever a change touches outside the drawing (which reads the settings each frame).
local Refresh;
local function Changed()
	if LW.Sounds then
		LW.Sounds.Refresh();
	end
	if LW.cursor then
		LW.cursor.Refresh();
	end
	if LW.toggles then
		LW.toggles.Refresh();
	end
	if LW.ApplyPanel then
		LW.ApplyPanel();
	end
	if O.button then
		O.PlaceButton();
	end
	if win and win:IsShown() then
		Refresh();
	end
end
LW.OnSettingsChanged = Changed;

-- While the window is refreshed or laid out, each of its rows asks for the same lists (what the hero
-- bar can show, the maps): the first one asked for is kept until that pass is over. Outside a pass
-- (a click) they're always made afresh.
local passOn, passAt, passN = false, nil, 0;
local function PassStart()
	local now = GetTime();
	if passOn and passAt == now then
		return false; -- within one going on
	end
	passOn, passAt, passN = true, now, passN + 1;
	return true;
end
local function PassEnd(mine)
	if mine then
		passOn = false;
	end
end
-- The pass going on, or nil.
local function Pass()
	return passOn and passAt == GetTime() and passN or nil;
end

local RefreshRows;
Refresh = function()
	local mine = PassStart();
	RefreshRows();
	PassEnd(mine);
end
RefreshRows = function()
	for i = 1, getn(refreshers) do
		refreshers[i]();
	end
	if ui.panel and ui.panel:IsShown() and selected then
		for i = 1, getn(ui.panel.refreshers) do
			ui.panel.refreshers[i]();
		end
	end
	for _, p in ipairs(O.panels) do
		if p ~= ui.panel and p:IsShown() then
			for i = 1, getn(p.refreshers) do
				p.refreshers[i]();
			end
		end
	end
end
O.Refresh = function()
	if win then
		Refresh();
	end
end

-- After a change: what it touches, then the window.
local function Done()
	if LW.Sounds then
		LW.Sounds.Refresh();
	end
	if LW.cursor then
		LW.cursor.Refresh();
	end
	if LW.toggles then
		LW.toggles.Refresh();
	end
	if LW.ApplyPanel then
		LW.ApplyPanel();
	end
	if O.button then
		O.PlaceButton();
	end
	Refresh();
end

local function ClassColor(class)
	local c = TL() and TL().CLASS_RGB and TL().CLASS_RGB[class];
	return c or { 1, 0.82, 0 };
end

local function Pct(v) return string.format("%d%%", floor(v * 100 + 0.5)); end
local function Px(v) return string.format("%g px", v); end
local function Yd(v) return string.format("%g yd", v); end
local function Sec(v) return string.format("%.1f sec", v); end
O.Pct, O.Px, O.Yd, O.Sec = Pct, Px, Yd, Sec;

-- ─── pieces ──────────────────────────────────────────────────────────────────────────────────

local function Label(parent, text, font)
	local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall");
	fs:SetText(text or "");
	return fs;
end

-- A thin line, under headings and between the window's parts.
local function Rule(parent, alpha)
	local t = Piece(parent:CreateTexture(nil, "ARTWORK"));
	t:SetVertexColor(1, 1, 1, alpha or 0.12);
	t:SetHeight(1);
	return t;
end

local function Button(parent, text, w, h, onClick)
	local b = CreateFrame("Button", nil, parent);
	b:SetWidth(w);
	b:SetHeight(h);
	b:SetBackdrop(FLAT);
	b:SetBackdropColor(0.13, 0.135, 0.17, 1);
	b:SetBackdropBorderColor(0.23, 0.24, 0.3, 1);
	b.text = Label(b, text);
	b.text:SetPoint("CENTER", b, "CENTER", 0, 0);
	-- wide enough for its text
	if text ~= "" and b.text.GetStringWidth then
		b:SetWidth(max(w, (b.text:GetStringWidth() or 0) + 16));
	end
	b:SetScript("OnClick", onClick);
	-- a control in a settings row carries the row's tip
	b.tipRow = parent and parent.isRow and parent or nil;
	b:SetScript("OnEnter", function()
		b:SetBackdropBorderColor(0.88, 0.76, 1, 1);
		if b.tipRow and O.ShowTip then
			O.ShowTip(b.tipRow, b);
		end
	end);
	b:SetScript("OnLeave", function()
		if b.active then
			b:SetBackdropBorderColor(0.75, 0.55, 1, 1);
		else
			b:SetBackdropBorderColor(0.23, 0.24, 0.3, 1);
		end
		if b.tipRow and O.HideTip then
			O.HideTip(b.tipRow);
		end
	end);
	return b;
end
O.Button = Button;

local function SetActive(b, on)
	b.active = on;
	if on then
		b:SetBackdropColor(0.3, 0.2, 0.48, 1);
		b:SetBackdropBorderColor(0.75, 0.55, 1, 1);
		if b.text then
			b.text:SetTextColor(1, 1, 1);
		end
	else
		b:SetBackdropColor(0.13, 0.135, 0.17, 1);
		b:SetBackdropBorderColor(0.23, 0.24, 0.3, 1);
		if b.text then
			b.text:SetTextColor(0.8, 0.81, 0.86);
		end
	end
end

-- A dark box for a part of the window.
local function Box(parent)
	local f = CreateFrame("Frame", nil, parent);
	f:SetBackdrop(FLAT);
	f:SetBackdropColor(0.072, 0.075, 0.095, 1);
	f:SetBackdropBorderColor(0.15, 0.155, 0.195, 1);
	return f;
end

-- Asked first, for what can't be undone (a misclick mustn't wipe a setup): `text`, a red button
-- `yes` that does it, and Cancel; the window shaded behind it and taking no clicks meanwhile.
local function Confirm(text, yes, onYes)
	local c = ui.confirm;
	if not c then
		c = CreateFrame("Frame", "LairWatchConfirm", win);
		c:SetAllPoints(win);
		c:SetFrameLevel((win:GetFrameLevel() or 1) + 40);
		c:EnableMouse(true);
		c.shade = Piece(c:CreateTexture(nil, "BACKGROUND"));
		c.shade:SetAllPoints(c);
		c.shade:SetVertexColor(0, 0, 0, 0.65);
		local box = CreateFrame("Frame", nil, c);
		box:SetWidth(400);
		box:SetHeight(150);
		box:SetPoint("CENTER", c, "CENTER", 0, 30);
		box:SetBackdrop(FLAT);
		box:SetBackdropColor(0.07, 0.07, 0.09, 0.98);
		box:SetBackdropBorderColor(1, 0.45, 0.3, 1);
		c.title = Label(box, "Are you sure?", "GameFontNormalLarge");
		c.title:SetPoint("TOP", box, "TOP", 0, -14);
		c.text = Label(box, "");
		c.text:SetPoint("TOPLEFT", box, "TOPLEFT", 20, -44);
		c.text:SetPoint("RIGHT", box, "RIGHT", -20, 0);
		c.text:SetJustifyH("CENTER");
		c.yes = Button(box, "", 170, 24, function()
			c:Hide();
			if c.onYes then
				c.onYes();
			end
		end);
		c.yes:SetPoint("BOTTOMRIGHT", box, "BOTTOM", -6, 16);
		c.yes:SetBackdropColor(0.5, 0.12, 0.08, 0.95);
		c.no = Button(box, "Cancel", 110, 24, function() c:Hide(); end);
		c.no:SetPoint("BOTTOMLEFT", box, "BOTTOM", 6, 16);
		ui.confirm = c;
	end
	c.text:SetText(text);
	c.yes.text:SetText(yes);
	c.onYes = onYes;
	c:Show();
end
O.Confirm = Confirm;

-- ─── the colour editor, where the client has no colour picker ───────────────────────────────

local editor;
local function Editor()
	if editor then
		return editor;
	end
	local E = CreateFrame("Frame", "LairWatchColorEditor", UIParent);
	editor = E;
	E:SetWidth(260);
	E:SetHeight(150);
	E:SetFrameStrata("FULLSCREEN_DIALOG");
	E:SetBackdrop(FLAT);
	E:SetBackdropColor(0.07, 0.07, 0.09, 0.98);
	E:SetBackdropBorderColor(0.75, 0.55, 1, 1);
	E:EnableMouse(true);
	E:SetMovable(true);
	E:RegisterForDrag("LeftButton");
	E:SetScript("OnDragStart", function(self) self:StartMoving(); end);
	E:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); end);
	E:Hide();
	if UISpecialFrames then
		table.insert(UISpecialFrames, "LairWatchColorEditor");
	end
	E.title = Label(E, "", "GameFontNormal");
	E.title:SetPoint("TOPLEFT", E, "TOPLEFT", 12, -10);
	E.swatch = Piece(E:CreateTexture(nil, "OVERLAY"));
	E.swatch:SetWidth(18);
	E.swatch:SetHeight(18);
	E.swatch:SetPoint("TOPRIGHT", E, "TOPRIGHT", -12, -8);
	E.steps = {};
	local names = { "Red", "Green", "Blue" };
	for i = 1, 3 do
		local k = i;
		local row = CreateFrame("Frame", nil, E);
		row:SetWidth(236);
		row:SetHeight(20);
		row:SetPoint("TOPLEFT", E, "TOPLEFT", 12, -32 - (i - 1) * 24);
		local label = Label(row, names[i]);
		label:SetPoint("LEFT", row, "LEFT", 0, 0);
		local value = Label(row, "");
		value:SetPoint("LEFT", row, "LEFT", 84, 0);
		value:SetWidth(64);
		local function Nudge(n)
			if IsShiftKeyDown and IsShiftKeyDown() then
				n = n * 5;
			end
			local c = E.color;
			c[k] = max(0, min(1, floor((c[k] + n * 0.05) * 20 + 0.5) / 20));
			E.Changed();
		end
		local minus = Button(row, "-", 20, 18, function() Nudge(-1); end);
		minus:SetPoint("LEFT", row, "LEFT", 58, 0);
		local plus = Button(row, "+", 20, 18, function() Nudge(1); end);
		plus:SetPoint("LEFT", row, "LEFT", 150, 0);
		row:EnableMouseWheel(true);
		row:SetScript("OnMouseWheel", function(_, delta) Nudge((delta or 0) > 0 and 1 or -1); end);
		E.steps[i] = { value = value, minus = minus, plus = plus, Nudge = Nudge };
	end
	E.Changed = function()
		local c = E.color;
		for i = 1, 3 do
			E.steps[i].value:SetText(Pct(c[i]));
		end
		E.swatch:SetVertexColor(c[1], c[2], c[3], 1);
		if E.onChange then
			E.onChange();
		end
	end;
	E.default = Button(E, "Default", 70, 20, function()
		local d = E.defaults;
		if d then
			E.color[1], E.color[2], E.color[3] = d[1], d[2], d[3];
			E.Changed();
		end
	end);
	E.default:SetPoint("BOTTOMLEFT", E, "BOTTOMLEFT", 12, 10);
	E.done = Button(E, "Done", 70, 20, function() E:Hide(); end);
	E.done:SetPoint("BOTTOMRIGHT", E, "BOTTOMRIGHT", -12, 10);
	return E;
end

-- Opens a colour (its table c: r, g, b; changed in place) to edit: the client's colour picker if it
-- has one, else LairWatch's own. `defaults`: what Default puts back.
local function EditColor(title, c, defaults, onChange)
	if ColorPickerFrame and ColorPickerFrame.SetColorRGB and ColorPickerFrame.GetColorRGB then
		local before = { r = c[1], g = c[2], b = c[3] };
		ColorPickerFrame.hasOpacity = nil;
		ColorPickerFrame.previousValues = before;
		ColorPickerFrame.func = function()
			c[1], c[2], c[3] = ColorPickerFrame:GetColorRGB();
			onChange();
		end;
		ColorPickerFrame.cancelFunc = function()
			c[1], c[2], c[3] = before.r, before.g, before.b;
			onChange();
		end;
		ColorPickerFrame:SetColorRGB(c[1], c[2], c[3]);
		if ShowUIPanel then
			ShowUIPanel(ColorPickerFrame);
		else
			ColorPickerFrame:Show();
		end
		return;
	end
	local E = Editor();
	E.title:SetText(title);
	E.color, E.defaults, E.onChange = c, defaults, onChange;
	E:ClearAllPoints();
	if win and win:IsShown() then
		E:SetPoint("TOPLEFT", win, "TOPRIGHT", 4, -60);
	else
		E:SetPoint("CENTER", UIParent, "CENTER", 0, 0);
	end
	E.Changed();
	E:Show();
end
O.EditColor = EditColor;

-- ─── rows of settings ────────────────────────────────────────────────────────────────────────
-- A panel keeps its rows (panel.rows), what updates them (panel.refreshers) and the texts that
-- change on their own (panel.live).

-- A row: its label on the left, the caller fills the rest. `when(def)` says whether it shows.
-- The tip for a row (hovering its label or any of its controls): its label, then what it does.
function O.ShowTip(row, owner)
	if row.hl then
		row.hl:Show();
	end
	local tip = row.tip;
	if type(tip) == "function" then
		tip = tip();
	end
	if not (tip and tip ~= "") or not GameTooltip then
		return;
	end
	GameTooltip:SetOwner(owner or row, "ANCHOR_CURSOR");
	local title = row.tipTitle or (row.label and row.label:GetText());
	if title and title ~= "" then
		GameTooltip:AddLine(title, 1, 1, 1);
	end
	GameTooltip:AddLine(tip, 0.78, 0.79, 0.85, true);
	GameTooltip:Show();
	O.tipRow = row;
end
function O.HideTip(row)
	if row and row.hl then
		row.hl:Hide();
	end
	if GameTooltip and O.tipRow then
		GameTooltip:Hide();
		O.tipRow = nil;
	end
end

local function Row(panel, label, when, h)
	local row = CreateFrame("Frame", nil, panel);
	row.height = h or 22;
	row:SetHeight(row.height);
	row.isRow, row.panel = true, panel;
	-- a soft band behind the row under the mouse
	row.hl = Piece(row:CreateTexture(nil, "BACKGROUND"));
	row.hl:SetVertexColor(1, 1, 1, 0.035);
	row.hl:SetPoint("TOPLEFT", row, "TOPLEFT", -6, 1);
	row.hl:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 6, -1);
	row.hl:Hide();
	row.label = Label(row, label);
	row.label:SetTextColor(0.82, 0.83, 0.88);
	row.label:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -5);
	row.label:SetWidth(CX - 6);
	row.label:SetJustifyH("LEFT");
	row.when = when;
	row:EnableMouse(true);
	-- (the wheel over a row scrolls its page)
	row:EnableMouseWheel(true);
	row:SetScript("OnMouseWheel", function(_, delta)
		if panel.Scroll then
			panel.Scroll(delta);
		end
	end);
	row:SetScript("OnEnter", function() O.ShowTip(row); end);
	row:SetScript("OnLeave", function() O.HideTip(row); end);
	table.insert(panel.rows, row);
	return row;
end

-- A heading over the rows after it, hidden when they all are.
local function Section(panel, title)
	local row = CreateFrame("Frame", nil, panel);
	row.height, row.section = 30, true;
	row:SetHeight(row.height);
	row.isRow, row.panel = true, panel;
	row.text = Label(row, string.upper(title), "GameFontNormalSmall");
	row.text:SetTextColor(0.75, 0.55, 1);
	row.text:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 7);
	local rule = Rule(row, 0.08);
	rule:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 2);
	rule:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 2);
	-- the section's notes (Text rows marked as notes) as a tip on a small (i) beside its heading
	row.notes = {};
	row.info = CreateFrame("Button", nil, row);
	row.info:SetWidth(16);
	row.info:SetHeight(16);
	row.info:SetPoint("LEFT", row.text, "RIGHT", 6, 0);
	row.info.ring = Piece(row.info:CreateTexture(nil, "ARTWORK"));
	row.info.ring:SetTexture(ROUND);
	row.info.ring:SetVertexColor(0.3, 0.22, 0.45, 1);
	row.info.ring:SetAllPoints(row.info);
	row.info.text = Label(row.info, "i", "GameFontHighlightSmall");
	row.info.text:SetPoint("CENTER", row.info, "CENTER", 0, 0);
	row.info:Hide();
	row.tipTitle = title;
	row.tip = function()
		local out = {};
		for i = 1, getn(row.notes) do
			local t = row.notes[i]();
			if t and t ~= "" then
				table.insert(out, t);
			end
		end
		return table.concat(out, "\n\n");
	end;
	row.info:SetScript("OnEnter", function() O.ShowTip(row, row.info); end);
	row.info:SetScript("OnLeave", function() O.HideTip(row); end);
	table.insert(panel.rows, row);
	panel.lastSection = row;
	return row;
end

-- Places a panel's rows from panel.top down, scrolled by panel.offset (its mouse wheel); a row that
-- would reach past panel.floor (the panel's bottom bar) waits below it.
local function Layout(panel)
	local mine = PassStart();
	local rows, shown = panel.rows, {};
	for i = 1, getn(rows) do
		shown[i] = rows[i].section or not rows[i].when or rows[i].when(selected);
		if rows[i].noteOnly then
			shown[i] = false;
		end
	end
	for i = 1, getn(rows) do
		if rows[i].section then
			local any, j = false, i + 1;
			while rows[j] and not rows[j].section do
				any = any or shown[j];
				j = j + 1;
			end
			shown[i] = any;
		end
	end
	PassEnd(mine);
	local top, bottom, off = panel.top, Floor(panel), panel.offset or 0;
	local y = top + off;
	-- on a wide page two switches in a row share it, side by side
	local half = panel.wide and floor((panel.wide + DW() - 28) / 2) or nil;
	local left;   -- a switch waiting for a partner on its right
	for i = 1, getn(rows) do
		local row = rows[i];
		if shown[i] then
			local x, rowY, w = 14, y, nil;
			if half and row.kind == "check" then
				if left then
					x, rowY, w, left = 14 + half + 8, left.ly + off, half - 8, nil;
				else
					w, left = half - 8, row;
				end
			else
				left = nil;
			end
			row.ly = rowY - off;
			-- a tall row (the spot map) shows in part as it scrolls in or out, cut to the page
			local vt, vb = min(rowY, top), max(rowY - row.height, bottom);
			if row.partial and vt - vb >= 24 and not (rowY <= top + 0.5 and rowY - row.height >= bottom) then
				row:ClearAllPoints();
				row:SetPoint("TOPLEFT", panel, "TOPLEFT", x, vt);
				row:SetPoint("RIGHT", panel, "RIGHT", -14, 0);
				row:SetHeight(vt - vb);
				row.cut = true;
				row:Show();
				row.partial(rowY - vt, vb - (rowY - row.height));
			elseif rowY <= top + 0.5 and rowY - row.height >= bottom then
				if row.cut then
					row.cut = nil;
					row:SetHeight(row.height);
				end
				if row.partial then
					row.partial(0, 0);
				end
				row:ClearAllPoints();
				row:SetPoint("TOPLEFT", panel, "TOPLEFT", x, rowY);
				if w then
					row:SetWidth(w);
				else
					row:SetPoint("RIGHT", panel, "RIGHT", -14, 0);
				end
				row:Show();
			else
				row:Hide();
			end
			if rowY == y then
				y = y - row.height - 2;
			end
		else
			row:Hide();
		end
		row.visible = shown[i];
	end
	panel.total = top + off - y;
	if panel.more then
		local most = max(0, panel.total - (top - bottom));
		if most > 1 then
			panel.more:SetText(off < most - 1 and "Scroll for more" or "Scroll up for more");
			panel.more:Show();
		else
			panel.more:Hide();
		end
	end
end

-- A panel of rows that scrolls with the mouse wheel, its rows above `bottom`.
local function Scrolls(panel, bottom, moreY)
	panel.floor, panel.offset = bottom, 0;
	panel.more = Label(panel, "");
	panel.more:SetTextColor(0.5, 0.5, 0.58);
	panel.more:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -16, moreY or 6);
	panel.Scroll = function(delta)
		local most = max(0, (panel.total or 0) - (panel.top - Floor(panel)));
		if most <= 1 then
			return false;
		end
		panel.offset = max(0, min(most, (panel.offset or 0) - (delta or 0) * 44));
		Layout(panel);
		return true;
	end;
	panel:EnableMouseWheel(true);
	panel:SetScript("OnMouseWheel", function(_, delta) panel.Scroll(delta); end);
end

-- A page of rows (General, All telegraphs, Guardians): a box right of the tabs.
local function Page(name)
	local p = Box(win);
	p:SetPoint("TOPLEFT", win, "TOPLEFT", NAV_W + 18, -TOP);
	p:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -10, 10);
	p.rows, p.refreshers, p.live, p.top, p.name = {}, {}, {}, -4, name;
	p.wide = W - NAV_W - 28;   -- its width, for two switches to a row
	p:Hide();
	table.insert(O.panels, p);
	return p;
end

-- A check box. `hint`: a line beside the box on what it does.
-- A switch (on: violet with the knob right; off: grey with the knob left). `hint`: what it does,
-- shown as the row's tip.
local function Check(panel, label, when, get, set, hint, key)
	local row = Row(panel, label, when);
	row.kind = "check";
	local b = Button(row, "", 30, 16, function()
		set(not get());
		Done();
	end);
	b:SetPoint("LEFT", row, "LEFT", CX, 0);
	b:SetBackdropColor(0.18, 0.185, 0.23, 1);
	if hint then
		-- (kept, hidden: the tip shows it)
		local text = Label(row, hint);
		text:Hide();
		row.hint = text;
		row.tip = hint;
	end
	local mark = Piece(b:CreateTexture(nil, "ARTWORK"));
	mark:SetVertexColor(0.55, 0.38, 0.9, 1);
	mark:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1);
	mark:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1);
	local knob = b:CreateTexture(nil, "OVERLAY");
	knob:SetTexture(ROUND);
	knob:SetWidth(12);
	knob:SetHeight(12);
	b.mark, b.knob, b.key, row.box, row.key, row.get = mark, knob, key, b, key, get;
	table.insert(panel.refreshers, function()
		knob:ClearAllPoints();
		if get() then
			mark:Show();
			knob:SetVertexColor(1, 1, 1, 1);
			knob:SetPoint("RIGHT", b, "RIGHT", -2, 0);
		else
			mark:Hide();
			knob:SetVertexColor(0.55, 0.56, 0.62, 1);
			knob:SetPoint("LEFT", b, "LEFT", 2, 0);
		end
	end);
	return row;
end

-- choices: { value, label, width } each, or a function of the selected telegraph giving them.
local function Choice(panel, label, when, choices, get, set, key)
	local row = Row(panel, label, when);
	local buttons = {};
	-- as many as it has choices (5 made to start with; more as a list grows)
	local function Make(index)
		buttons[index] = Button(row, "", 60, 18, function()
			set(buttons[index].value);
			Done();
		end);
		buttons[index]:Hide();
	end
	local n = type(choices) == "table" and max(5, getn(choices)) or 5;
	for i = 1, n do
		Make(i);
	end
	row.buttons, row.key, row.get = buttons, key, get;
	table.insert(panel.refreshers, function()
		local list = choices;
		if type(list) == "function" then
			list = list(selected) or {};
		end
		row.choices = list;
		while getn(buttons) < getn(list) do
			Make(getn(buttons) + 1);
		end
		local x = CX;
		for i = 1, getn(buttons) do
			local b, ch = buttons[i], list[i];
			if ch then
				b.value = ch[1];
				b.text:SetText(ch[2]);
				local w = max(ch[3] or 60, b.text.GetStringWidth and (b.text:GetStringWidth() or 0) + 16 or 0);
				b:SetWidth(w);
				b:ClearAllPoints();
				b:SetPoint("LEFT", row, "LEFT", x, 0);
				x = x + w - 1;
				SetActive(b, get() == ch[1]);
				b:Show();
			else
				b:Hide();
			end
		end
	end);
	return row;
end

-- A dropdown of the 8 raid icons: a button with the chosen icon and its name; a click opens the list
-- under it (each icon with its name), a pick sets it and closes the list. A click on the button again,
-- or the page going away, closes it too.
O.RAID_ICONS = { "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" };
local function RaidIconPath(i)
	return "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. tostring(i);
end
local function IconDrop(panel, label, when, get, set, key)
	local row = Row(panel, label, when, 24);
	local drop = Button(row, "", 150, 22, nil);
	drop:SetPoint("LEFT", row, "LEFT", CX, 0);
	drop.icon = drop:CreateTexture(nil, "ARTWORK");
	drop.icon:SetWidth(16);
	drop.icon:SetHeight(16);
	drop.icon:SetPoint("LEFT", drop, "LEFT", 6, 0);
	drop.text:ClearAllPoints();
	drop.text:SetPoint("LEFT", drop, "LEFT", 28, 0);
	drop.arrow = Label(drop, "v");
	drop.arrow:SetTextColor(0.7, 0.7, 0.75);
	drop.arrow:SetPoint("RIGHT", drop, "RIGHT", -8, 0);
	local list = CreateFrame("Frame", nil, drop);
	list:SetBackdrop(FLAT);
	list:SetBackdropColor(0.06, 0.06, 0.09, 0.98);
	list:SetBackdropBorderColor(0.75, 0.55, 1, 1);
	list:SetFrameStrata("FULLSCREEN_DIALOG");
	list:SetWidth(150);
	list:SetHeight(8 * 20 + 6);
	list:SetPoint("TOPLEFT", drop, "BOTTOMLEFT", 0, -2);
	list:Hide();
	local items = {};
	for i = 1, 8 do
		local index = i;
		local b = Button(list, "", 144, 20, function()
			set(index);
			list:Hide();
			Done();
		end);
		b:SetBackdropColor(0, 0, 0, 0);
		b:SetBackdropBorderColor(0, 0, 0, 0);
		b:SetPoint("TOPLEFT", list, "TOPLEFT", 3, -3 - (i - 1) * 20);
		b.icon = b:CreateTexture(nil, "ARTWORK");
		b.icon:SetTexture(RaidIconPath(i));
		b.icon:SetWidth(16);
		b.icon:SetHeight(16);
		b.icon:SetPoint("LEFT", b, "LEFT", 4, 0);
		b.text:SetText(O.RAID_ICONS[i]);
		b.text:ClearAllPoints();
		b.text:SetPoint("LEFT", b, "LEFT", 26, 0);
		b.value = i;
		items[i] = b;
	end
	drop:SetScript("OnClick", function()
		if list:IsShown() then
			list:Hide();
		else
			list:Show();
		end
	end);
	row:SetScript("OnHide", function()
		list:Hide();
	end);
	row.drop, row.list, row.items, row.key, row.get = drop, list, items, key, get;
	table.insert(panel.refreshers, function()
		local v = max(1, min(8, floor(tonumber(get()) or 8)));
		drop.icon:SetTexture(RaidIconPath(v));
		drop.text:SetText(O.RAID_ICONS[v]);
		for i = 1, 8 do
			SetActive(items[i], i == v);
		end
	end);
	return row;
end
O.IconDrop = IconDrop;

-- A dropdown of a list: items() gives { value, text } each (at most 16); a button with the chosen
-- one's text, a click opens the list under it, a pick sets it and closes it.
local function ListDrop(panel, label, when, items, get, set, key)
	local row = Row(panel, label, when, 24);
	local drop = Button(row, "", 150, 22, nil);
	drop:SetPoint("LEFT", row, "LEFT", CX, 0);
	drop.text:ClearAllPoints();
	drop.text:SetPoint("LEFT", drop, "LEFT", 8, 0);
	drop.arrow = Label(drop, "v");
	drop.arrow:SetTextColor(0.7, 0.7, 0.75);
	drop.arrow:SetPoint("RIGHT", drop, "RIGHT", -8, 0);
	local list = CreateFrame("Frame", nil, drop);
	list:SetBackdrop(FLAT);
	list:SetBackdropColor(0.06, 0.06, 0.09, 0.98);
	list:SetBackdropBorderColor(0.75, 0.55, 1, 1);
	list:SetFrameStrata("FULLSCREEN_DIALOG");
	list:SetWidth(150);
	list:SetPoint("TOPLEFT", drop, "BOTTOMLEFT", 0, -2);
	list:Hide();
	local buttons = {};
	for i = 1, 16 do
		local index = i;
		local b = Button(list, "", 144, 18, function()
			local it = items()[index];
			if it then
				set(it[1]);
			end
			list:Hide();
			Done();
		end);
		b:SetBackdropColor(0, 0, 0, 0);
		b:SetBackdropBorderColor(0, 0, 0, 0);
		b:SetPoint("TOPLEFT", list, "TOPLEFT", 3, -3 - (i - 1) * 18);
		b.text:ClearAllPoints();
		b.text:SetPoint("LEFT", b, "LEFT", 6, 0);
		b:Hide();
		buttons[i] = b;
	end
	local function Fill()
		local its = items();
		for i = 1, 16 do
			local it = its[i];
			if it then
				buttons[i].text:SetText(it[2]);
				buttons[i].value = it[1];
				SetActive(buttons[i], get() == it[1]);
				buttons[i]:Show();
			else
				buttons[i]:Hide();
			end
		end
		list:SetHeight(min(16, getn(its)) * 18 + 6);
	end
	drop:SetScript("OnClick", function()
		if list:IsShown() then
			list:Hide();
		else
			Fill();
			list:Show();
		end
	end);
	row:SetScript("OnHide", function()
		list:Hide();
	end);
	row.drop, row.list, row.items, row.key, row.get, row.listItems = drop, list, buttons, key, get, items;
	table.insert(panel.refreshers, function()
		local v = get();
		local text = tostring(v);
		for _, it in ipairs(items()) do
			if it[1] == v then
				text = it[2];
			end
		end
		drop.text:SetText(text);
	end);
	return row;
end
O.ListDrop = ListDrop;

-- A number with - and + (shift: five steps), the mouse wheel over the row too. A click on the
-- number opens a box to type it in, any value from lo to hi (it takes effect as you type; Enter or a
-- click away keeps it, Escape puts the old one back).
local function Stepper(panel, label, when, get, set, step, lo, hi, fmt, key)
	local row = Row(panel, label, when);
	local value = Label(row, "");
	local box = CreateFrame("EditBox", nil, row);
	local function Nudge(n)
		if box.open then
			box.Close();
		end
		if IsShiftKeyDown and IsShiftKeyDown() then
			n = n * 5;
		end
		local v = floor((get() + n * step) / step + 0.5) * step;
		set(max(lo, min(hi, v)));
		Done();
	end
	if box.SetAutoFocus then
		box:SetAutoFocus(false);
	end
	if box.SetMaxLetters then
		box:SetMaxLetters(10);
	end
	if box.SetFontObject and GameFontHighlightSmall then
		box:SetFontObject(GameFontHighlightSmall);
	end
	box:SetWidth(78);
	box:SetHeight(18);
	box:SetPoint("LEFT", row, "LEFT", CX + 18, 0);
	box:SetBackdrop(FLAT);
	box:SetBackdropColor(0.05, 0.05, 0.08, 0.95);
	box:SetBackdropBorderColor(0.75, 0.55, 1, 1);
	if box.SetTextInsets then
		box:SetTextInsets(5, 5, 0, 0);
	end
	box:Hide();
	-- what is typed: its first number ("27.5", "27,5" and "27.5 yd" all are 27.5), or nil
	local function Typed()
		local text = string.gsub(box:GetText() or "", ",", ".");
		local _, _, n = string.find(text, "(%-?[0-9]*%.?[0-9]+)");
		n = tonumber(n);
		return n and max(lo, min(hi, floor(n * 100 + 0.5) / 100));
	end
	box.Close = function(put, quiet)
		if not box.open then
			return;
		end
		box.open = false;
		if put and selected == box.owner then
			set(put);
		end
		if box.ClearFocus then
			box:ClearFocus();
		end
		box:Hide();
		value:Show();
		if not quiet then
			Done();
		end
	end;
	box:SetScript("OnTextChanged", function()
		local n = box.open and selected == box.owner and Typed();
		if n then
			set(n);
			Done();
		end
	end);
	box:SetScript("OnEnterPressed", function() box.Close(); end);
	box:SetScript("OnEditFocusLost", function() box.Close(); end);
	box:SetScript("OnEscapePressed", function() box.Close(box.before); end);
	row:SetScript("OnHide", function() box.Close(nil, true); end);
	-- the number itself is the button that opens it
	local hit = CreateFrame("Button", nil, row);
	hit:SetWidth(78);
	hit:SetHeight(18);
	hit:SetPoint("LEFT", row, "LEFT", CX + 18, 0);
	-- the number's field, between - and +
	local field = Piece(row:CreateTexture(nil, "BORDER"));
	field:SetVertexColor(0.03, 0.032, 0.045, 1);
	field:SetWidth(78);
	field:SetHeight(16);
	field:SetPoint("LEFT", row, "LEFT", CX + 18, 0);
	hit:SetScript("OnEnter", function()
		value:SetTextColor(0.85, 0.7, 1);
		if row.hl then
			row.hl:Show();
		end
		GameTooltip:SetOwner(hit, "ANCHOR_CURSOR");
		if row.tip then
			GameTooltip:AddLine(row.label:GetText() or "", 1, 1, 1);
			GameTooltip:AddLine(type(row.tip) == "function" and row.tip() or row.tip, 0.78, 0.79, 0.85, true);
		end
		GameTooltip:AddLine("Click to type a number", 0.6, 0.6, 0.66);
		GameTooltip:Show();
	end);
	hit:SetScript("OnLeave", function()
		value:SetTextColor(1, 1, 1);
		if row.hl then
			row.hl:Hide();
		end
		GameTooltip:Hide();
	end);
	hit:SetScript("OnClick", function()
		box.owner, box.before = selected, get();
		box:SetText(string.format("%g", box.before));
		box.open = true;
		value:Hide();
		box:Show();
		if box.SetFocus then
			box:SetFocus();
		end
		if box.HighlightText then
			box:HighlightText();
		end
	end);
	-- another telegraph picked: it closes
	table.insert(panel.refreshers, function()
		if box.open and selected ~= box.owner then
			box.Close(nil, true);
		end
	end);
	local minus = Button(row, "-", 19, 18, function() Nudge(-1); end);
	minus:SetPoint("LEFT", row, "LEFT", CX, 0);
	value:SetPoint("LEFT", row, "LEFT", CX + 18, 0);
	value:SetWidth(78);
	local plus = Button(row, "+", 19, 18, function() Nudge(1); end);
	plus:SetPoint("LEFT", row, "LEFT", CX + 95, 0);
	-- a slider track beside it: where the value sits in its range; click or drag on it to set it
	local track = CreateFrame("Button", nil, row);
	track:SetWidth(110);
	track:SetHeight(14);
	track:SetPoint("LEFT", row, "LEFT", CX + 124, 0);
	track.tipRow = row;
	track.bar = Piece(track:CreateTexture(nil, "BACKGROUND"));
	track.bar:SetVertexColor(0.2, 0.205, 0.25, 1);
	track.bar:SetHeight(4);
	track.bar:SetPoint("LEFT", track, "LEFT", 0, 0);
	track.bar:SetPoint("RIGHT", track, "RIGHT", 0, 0);
	track.fill = Piece(track:CreateTexture(nil, "ARTWORK"));
	track.fill:SetVertexColor(0.6, 0.42, 0.95, 1);
	track.fill:SetHeight(4);
	track.fill:SetPoint("LEFT", track, "LEFT", 0, 0);
	track.knob = track:CreateTexture(nil, "OVERLAY");
	track.knob:SetTexture(ROUND);
	track.knob:SetWidth(10);
	track.knob:SetHeight(10);
	track.knob:SetVertexColor(1, 1, 1, 1);
	local function Frac()
		local v = get() or lo;
		return (hi > lo) and max(0, min(1, (v - lo) / (hi - lo))) or 0;
	end
	local function Paint()
		local f = Frac();
		track.fill:SetWidth(max(1, f * 110));
		track.knob:ClearAllPoints();
		track.knob:SetPoint("CENTER", track, "LEFT", f * 110, 0);
	end
	-- the value under the cursor, on the step
	local function AtCursor()
		local x = GetCursorPosition();
		local scale = (track.GetEffectiveScale and track:GetEffectiveScale()) or 1;
		local left = track:GetLeft() or 0;
		local f = max(0, min(1, (x / scale - left) / 110));
		return max(lo, min(hi, floor((lo + f * (hi - lo)) / step + 0.5) * step));
	end
	track.SetAt = function()
		local v = AtCursor();
		if v ~= get() then
			set(v);
			Done();
		end
	end;
	track:SetScript("OnMouseDown", function()
		track.dragging = true;
		track.SetAt();
	end);
	track:SetScript("OnMouseUp", function() track.dragging = false; end);
	track:SetScript("OnUpdate", function()
		if track.dragging then
			if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
				track.dragging = false;
			else
				track.SetAt();
			end
		end
	end);
	track:SetScript("OnEnter", function()
		track.knob:SetWidth(12);
		track.knob:SetHeight(12);
		O.ShowTip(row, track);
	end);
	track:SetScript("OnLeave", function()
		track.knob:SetWidth(10);
		track.knob:SetHeight(10);
		O.HideTip(row);
	end);
	row.track, row.hit = track, hit;
	row:EnableMouseWheel(true);
	row:SetScript("OnMouseWheel", function(_, delta)
		-- a panel with more than shows scrolls; else the wheel steps the number
		if panel.Scroll and panel.Scroll(delta) then
			return;
		end
		Nudge((delta or 0) > 0 and 1 or -1);
	end);
	table.insert(panel.refreshers, function()
		value:SetText(fmt(get()));
		Paint();
	end);
	row.minus, row.plus, row.box, row.value, row.key, row.get, row.lo, row.hi = minus, plus, box, value, key, get, lo, hi;
	row.Nudge = Nudge;
	return row;
end

-- A colour: its swatch, the presets, and Pick (the colour picker). colour(): its table (r, g, b, a),
-- changed in place; defaults(): what Default puts back; onSet(def): after a change (`def`: the
-- telegraph it was picked for, as the picker stays open while you look at another page).
local function Color(panel, label, when, colour, defaults, onSet, key)
	local row = Row(panel, label, when);
	local swatch = Piece(row:CreateTexture(nil, "OVERLAY"));
	swatch:SetWidth(18);
	swatch:SetHeight(18);
	swatch:SetPoint("LEFT", row, "LEFT", CX, 0);
	local function SetRGB(r, g, b)
		local c = colour();
		c[1], c[2], c[3] = r, g, b;
		if onSet then
			onSet();
		end
		Done();
	end
	local x = CX + 26;
	for i = 1, getn(PRESETS) do
		local pc = PRESETS[i];
		local b = CreateFrame("Button", nil, row);
		b:SetWidth(14);
		b:SetHeight(14);
		b:SetPoint("LEFT", row, "LEFT", x, 0);
		local t = Piece(b:CreateTexture(nil, "OVERLAY"));
		t:SetVertexColor(pc[1], pc[2], pc[3], 1);
		t:SetAllPoints(b);
		b:SetScript("OnClick", function() SetRGB(pc[1], pc[2], pc[3]); end);
		x = x + 17;
	end
	local pick = Button(row, "Pick", 40, 18, function()
		local def = selected;
		EditColor(label, colour(), defaults and defaults(), function()
			if onSet then
				onSet(def);
			end
			Done();
		end);
	end);
	pick:SetPoint("LEFT", row, "LEFT", x + 4, 0);
	row.pick, row.key, row.colour, row.SetRGB = pick, key, colour, SetRGB;
	table.insert(panel.refreshers, function()
		local c = colour();
		swatch:SetVertexColor(c[1], c[2], c[3], 1);
	end);
	return row;
end

-- A text that keeps itself up to date (`get` four times a second), `h` tall for more lines.
-- (`note`: in a check box's hint grey)
local function Text(panel, label, when, get, h, note)
	local command = type(label) == "string" and string.sub(label, 1, 1) == "/";
	local sec = panel.lastSection;
	if (note or command) and sec then
		local row = Row(panel, label, when, h);
		row.noteOnly = true;
		row.text = Label(row, "");
		row.text:Hide();
		local function Note()
			if when and not when(selected) then
				return nil;
			end
			local t = get();
			row.text:SetText(t);
			if command then
				return "|cffffffff" .. label .. "|r  " .. (t or "");
			end
			return t;
		end
		table.insert(sec.notes, Note);
		sec.info:Show();
		table.insert(panel.refreshers, function() row.text:SetText(get()); end);
		return row;
	end
	local row = Row(panel, label, when, h);
	local text = Label(row, "");
	text:SetPoint("TOPLEFT", row, "TOPLEFT", CX, -4);
	text:SetPoint("RIGHT", row, "RIGHT", 0, 0);
	text:SetJustifyH("LEFT");
	if text.SetJustifyV then
		text:SetJustifyV("TOP");
	end
	if note then
		text:SetTextColor(0.55, 0.55, 0.6);
	end
	if h then
		text:SetHeight(h - 4);
	end
	row.text = text;
	local function Put() text:SetText(get()); end
	table.insert(panel.live, Put);
	table.insert(panel.refreshers, Put);
	return row;
end

-- A row of buttons that act (rather than show a setting): { text, onClick } each.
local function Actions(panel, label, when, list)
	local row = Row(panel, label, when);
	local x = CX;
	row.buttons = {};
	for i = 1, getn(list) do
		local act = list[i];
		local w = max(40, string.len(act[1]) * 6.5 + 18);
		local b = Button(row, act[1], w, 18, act[2]);
		b:SetPoint("LEFT", row, "LEFT", x, 0);
		x = x + max(w, b:GetWidth() or 0) + 4;
		row.buttons[i] = b;
	end
	return row;
end

O.Row, O.Section, O.Check, O.Choice, O.Stepper, O.Color, O.Text, O.Actions, O.Layout =
	Row, Section, Check, Choice, Stepper, Color, Text, Actions, Layout;

-- Rows for LairWatch's own settings (LairWatchDB.cfg): the key's getter and setter.
local function CGet(key) return function() return Cfg()[key]; end; end
local function CSet(key) return function(v) Cfg()[key] = v; end; end
local function CCheck(panel, label, key, hint, when)
	return Check(panel, label, when, CGet(key), CSet(key), hint, key);
end
local function CStep(panel, label, key, step, lo, hi, fmt, when)
	return Stepper(panel, label, when, CGet(key), CSet(key), step, lo, hi, fmt, key);
end
local function CChoice(panel, label, key, choices, when)
	return Choice(panel, label, when, choices, CGet(key), CSet(key), key);
end
-- one of LairWatch's colours (LW.COLOR, the saved tables): a swatch row, listed for the tests
local function CIcon(panel, label, key, when)
	return IconDrop(panel, label, when, CGet(key), CSet(key), key);
end
local function CColor(panel, label, key)
	local row = Color(panel, label, nil, function() return LW.COLOR[key]; end, function() return LW.COLOR_DEFAULTS[key]; end, nil, key);
	table.insert(O.swatches, row);
	panel.colours = panel.colours or {};
	table.insert(panel.colours, key);
	return row;
end
-- A page's last section: its colours back as they came (only the ones on that page).
local function PageColours(panel)
	Section(panel, "Colours");
	Actions(panel, "Defaults", nil, { { "Every colour on this page back as it came", function()
		for _, k in ipairs(panel.colours or {}) do
			local c, d = LW.COLOR[k], LW.COLOR_DEFAULTS[k];
			if c and d then
				c[1], c[2], c[3] = d[1], d[2], d[3];
			end
		end
		Done();
	end } });
end
O.PageColours = PageColours;

-- ─── the telegraphs: what each page lists ────────────────────────────────────────────────────

local function Kind(def)
	return def.group or "Spells";
end

local function PageDefs(p)
	local out = {};
	local t = TL();
	if not t then
		return out;
	end
	for i = 1, getn(t.defs) do
		if t.defs[i].class == p or (t.defs[i].anyClass and CLASS_NAMES[p]) then
			table.insert(out, t.defs[i]);
		end
	end
	return out;
end
O.PageDefs = PageDefs;

local function Has(def)
	local t = TL();
	if not t then
		return false;
	end
	for i = 1, getn(t.owned) do
		if t.owned[i] == def then
			return true;
		end
	end
	return false;
end

-- Whether your hero has what a telegraph needs right now, and if not, why: its dot in the list is
-- green or amber by it.
local function Readiness(def)
	local myClass = HeroClass();
	if def.range then
		if not (def.anyClass or def.class == myClass) then
			return false, string.format("You're playing %s.", myClass and CLASS_NAMES[myClass] or "another class");
		end
		-- a spell's range ring (1.37): only while the spell is in your spells, or you wear the set
		if def.spell or def.own then
			local t = TL();
			for i = 1, getn(t and t.ranges or {}) do
				if t.ranges[i] == def then
					return true;
				end
			end
			return false, def.own and "Your hero needs the set's pieces on." or "Not in your spells this run.";
		end
		return true;
	end
	if def.class ~= myClass then
		return false, string.format("You're playing %s.", myClass and CLASS_NAMES[myClass] or "another class");
	end
	if Has(def) then
		return true;
	end
	local own = def.own or {};
	if def.group == "Spells" then
		return false, "Not in your spells this run.";
	elseif own.talent then
		return false, string.format("Your hero needs the %s talent.", def.name);
	elseif own.set then
		-- (1.39.02) the pieces and stars the game asks (AZS_GEN.setRules), where it says
		local R = type(AZS_GEN) == "table" and type(AZS_GEN.setRules) == "table" and AZS_GEN.setRules or nil;
		local n = tonumber(own.pieces) or 6;
		local stars;
		if R and type(R.pieces) == "table" then
			for i, p in ipairs(R.pieces) do
				if p == n and R.stars then
					stars = tonumber(R.stars[i]);
				end
			end
		end
		return false, stars and stars > 1 and string.format("Your hero needs %d of the set's pieces on, at %d+ stars.", n, stars)
			or string.format("Your hero needs %d of the set's pieces on.", n);
	elseif own.legend then
		return false, string.format("Your hero needs %s.", own.lname or "the jewelry");
	end
	return false, "Your hero doesn't have it now.";
end

-- (a range ring is round too, but it has no cast, cooldown or "when": it shows while it's on)
local function Round(d) return (d.shape == "circle" or d.shape == "cone") and not d.range; end
local function Many(d) return d.shape == "ground" or d.shape == "burst"; end

-- ─── the tabs down the left side ─────────────────────────────────────────────────────────────

-- Lair Watch's own pages, in the order their tabs stand; the telegraphs' come after them
local NAV_PAGES = { "general", "guardians", "arena", "bosses", "meter", "herobar", "icons", "sounds", "game" };
O.NAV_PAGES = NAV_PAGES;
local TAB_STEP = 24;  -- a tab and the gap under it

local function Tab(id, icon, text)
	local b = CreateFrame("Button", nil, ui.nav);
	b:SetWidth(NAV_W - 12);
	b:SetHeight(TAB_STEP - 2);
	b:SetBackdrop(FLAT);
	b:SetBackdropColor(0, 0, 0, 0);
	b:SetBackdropBorderColor(0, 0, 0, 0);
	b.icon = b:CreateTexture(nil, "ARTWORK");
	b.icon:SetTexture(icon);
	b.icon:SetWidth(16);
	b.icon:SetHeight(16);
	b.icon:SetPoint("LEFT", b, "LEFT", 9, 0);
	b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
	b.text = Label(b, text, "GameFontHighlightSmall");
	b.text:SetPoint("LEFT", b, "LEFT", 32, 0);
	b.tag = Label(b, "");
	b.tag:SetTextColor(0.55, 0.55, 0.6);
	b.tag:SetPoint("RIGHT", b, "RIGHT", -8, 0);
	-- the chosen tab's mark, joining it to its page
	b.bar = Piece(b:CreateTexture(nil, "OVERLAY"));
	b.bar:SetVertexColor(0.75, 0.55, 1, 1);
	b.bar:SetWidth(3);
	b.bar:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -3);
	b.bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 2, 3);
	b.page = id;
	b:SetScript("OnClick", function() ShowPage(id); end);
	b:SetScript("OnEnter", function()
		if page ~= id then
			b:SetBackdropColor(1, 1, 1, 0.05);
		end
		if b.tile then
			GameTooltip:SetOwner(b, "ANCHOR_RIGHT");
			GameTooltip:AddLine(CLASS_NAMES[id] or id, 1, 1, 1);
			GameTooltip:AddLine(id == HeroClass() and "Your class's telegraphs" or "This class's telegraphs", 0.78, 0.79, 0.85);
			GameTooltip:Show();
		end
	end);
	b:SetScript("OnLeave", function()
		if page ~= id then
			b:SetBackdropColor(0, 0, 0, 0);
		end
		if b.tile then
			GameTooltip:Hide();
		end
	end);
	table.insert(ui.tabs, b);
	return b;
end


-- Your class first, then the others in the game's order.
local function ClassOrder()
	local myClass = HeroClass();
	local list = {};
	if myClass and CLASS_NAMES[myClass] then
		table.insert(list, myClass);
	end
	for i = 1, getn(CLASSES) do
		if CLASSES[i] ~= myClass then
			table.insert(list, CLASSES[i]);
		end
	end
	return list;
end
O.ClassOrder = ClassOrder;

local function ClassIcon(class)
	local defs = PageDefs(class);
	if (class == "MONK" or class == "DEMONHUNTER") and GetSpellTexture then
		for i = 1, getn(defs) do
			if defs[i].sid then
				local ok, tex = pcall(GetSpellTexture, defs[i].sid);
				if ok and type(tex) == "string" and tex ~= "" then
					return tex;
				end
			end
		end
	end
	return CLASS_ICONS[class] or ICONS.class;
end

-- A class's tab as a square tile of its icon, in a grid under Telegraphs; its name is the tip.
local TILE = 30;
local function ClassTile(class)
	local b = Tab(class, ClassIcon(class), CLASS_NAMES[class]);
	b.tile = true;
	b:SetWidth(TILE);
	b:SetHeight(TILE);
	b.icon:ClearAllPoints();
	b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 3, -3);
	b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 3);
	b.icon:SetWidth(TILE - 6);
	b.icon:SetHeight(TILE - 6);
	b.text:Hide();
	b.tag:Hide();
	b.bar:Hide();
	-- your class: a small dot in the corner
	b.you = b:CreateTexture(nil, "OVERLAY");
	b.you:SetTexture(ROUND);
	b.you:SetWidth(8);
	b.you:SetHeight(8);
	b.you:SetPoint("TOPRIGHT", b, "TOPRIGHT", 1, 1);
	b.you:SetVertexColor(0.36, 0.86, 0.5, 1);
	b.you:Hide();
	return b;
end

-- The tabs in groups: each group's heading (none for the first), then its pages; the classes come
-- after Telegraphs as a grid of tiles, yours first.
local NAV_GROUPS = {
	{ nil, { "general" } },
	{ "IN THE ARENA", { "guardians", "arena", "bosses" } },
	{ "ON YOUR SCREEN", { "meter", "speedrun", "herobar", "icons", "sounds", "game" } },
	{ "TELEGRAPHS", { "all" } },
};
O.NAV_GROUPS = NAV_GROUPS;
local TILE_COLS = 4;

local function BuildNav()
	ui.nav = CreateFrame("Frame", nil, win);
	ui.nav:SetWidth(NAV_W);
	ui.nav:SetPoint("TOPLEFT", win, "TOPLEFT", 10, -52);
	ui.nav:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 10, 10);
	ui.tabs = {};
	Tab("general", ICONS.general, "General");
	Tab("guardians", ICONS.guardians, "Guardians");
	Tab("arena", ICONS.arena, "Arena");
	Tab("bosses", ICONS.bosses, "Bosses");
	Tab("meter", ICONS.meter, "Damage meter");
	Tab("speedrun", ICONS.speedrun, "Speedrun");
	Tab("herobar", ICONS.herobar, "Bars");
	Tab("icons", ICONS.icons, "GhettoAuras");
	Tab("sounds", ICONS.sounds, "Sounds");
	Tab("game", ICONS.game, "Game settings");
	ui.groupHeads = {};
	for g = 1, getn(NAV_GROUPS) do
		if NAV_GROUPS[g][1] then
			local h = Label(ui.nav, NAV_GROUPS[g][1], "GameFontNormalSmall");
			h:SetTextColor(0.47, 0.48, 0.55);
			ui.groupHeads[g] = h;
		end
	end
	ui.classHead = ui.groupHeads[getn(NAV_GROUPS)];
	Tab("all", ICONS.all, "All telegraphs");
	for i = 1, getn(CLASSES) do
		ClassTile(CLASSES[i]);
	end
	local v = Label(ui.nav, "");
	v:SetTextColor(0.4, 0.41, 0.47);
	v:SetPoint("BOTTOMLEFT", ui.nav, "BOTTOMLEFT", 8, 4);
	ui.version = v;
	-- the tabs in order, the chosen one marked; your class's tile dotted
	table.insert(refreshers, function()
		local myClass = HeroClass();
		local byPage = {};
		for i = 1, getn(ui.tabs) do
			local b = ui.tabs[i];
			byPage[b.page] = b;
			if b.page == page then
				b:SetBackdropColor(0.75, 0.55, 1, b.tile and 0.25 or 0.14);
				b:SetBackdropBorderColor(0.75, 0.55, 1, b.tile and 1 or 0);
				if not b.tile then
					b.bar:Show();
					b.text:SetTextColor(1, 1, 1);
				end
			else
				b:SetBackdropColor(0, 0, 0, 0);
				b:SetBackdropBorderColor(b.tile and 0.2 or 0, b.tile and 0.21 or 0, b.tile and 0.27 or 0, b.tile and 1 or 0);
				b.bar:Hide();
				if not b.tile then
					b.text:SetTextColor(0.75, 0.76, 0.81);
				end
			end
			if b.tile then
				b.you:Hide();
				if b.page == myClass then
					b.you:Show();
				end
				b.icon:SetDesaturated(b.page ~= page and b.page ~= myClass);
				b.icon:SetAlpha((b.page == page or b.page == myClass) and 1 or 0.7);
			end
			b.tag:SetText(b.page == myClass and "you" or "");
		end
		v:SetText("Lair Watch " .. (LW.VERSION or "?"));
		local y = -6;
		for g = 1, getn(NAV_GROUPS) do
			local h = ui.groupHeads[g];
			if h then
				y = y - 8;
				h:ClearAllPoints();
				h:SetPoint("TOPLEFT", ui.nav, "TOPLEFT", 10, y);
				y = y - 16;
			end
			for _, id in ipairs(NAV_GROUPS[g][2]) do
				local b = byPage[id];
				b:ClearAllPoints();
				b:SetPoint("TOPLEFT", ui.nav, "TOPLEFT", 6, y);
				y = y - TAB_STEP;
			end
		end
		y = y - 4;
		local classes = ClassOrder();
		for i = 1, getn(classes) do
			local b = byPage[classes[i]];
			local col, rowN = (i - 1) % TILE_COLS, floor((i - 1) / TILE_COLS);
			b:ClearAllPoints();
			b:SetPoint("TOPLEFT", ui.nav, "TOPLEFT", 8 + col * (TILE + 5), y - rowN * (TILE + 5));
		end
	end);
end

-- ─── a class's page: its heading, its list, the chosen telegraph's settings ──────────────────

local function Select(def)
	local db = LW.Settings and select(2, LW.Settings());
	if selected ~= def then
		ui.panel.offset = 0;
	end
	selected = def;
	if db then
		db.ui = db.ui or {};
		db.ui.sel = db.ui.sel or {};
		db.ui.sel[page] = def and def.id;
	end
	if def then
		Layout(ui.panel);
	end
	Refresh();
end
O.Select = Select;

local function Heading()
	local h = CreateFrame("Frame", nil, ui.list);
	h.height = 18;
	h:SetHeight(h.height);
	h:SetWidth(LIST_W - 16);
	h.text = Label(h, "", "GameFontNormalSmall");
	h.text:SetTextColor(0.47, 0.48, 0.55);
	h.text:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 4, 3);
	return h;
end

-- A list row chosen or not: a soft violet band when chosen, nothing round it otherwise.
local function ListActive(e, on)
	e.active = on;
	if on then
		e:SetBackdropColor(0.75, 0.55, 1, 0.2);
		e:SetBackdropBorderColor(0.75, 0.55, 1, 0.55);
	else
		e:SetBackdropColor(0, 0, 0, 0);
		e:SetBackdropBorderColor(0, 0, 0, 0);
	end
end

-- A telegraph in the list: its colour, its name, and a dot to turn it on or off (red off; green
-- on, and your hero has it now; amber on, waiting for your hero to have it).
local function Entry()
	local e = CreateFrame("Button", nil, ui.list);
	e.height = 22;
	e:SetHeight(20);
	e:SetWidth(LIST_W - 16);
	e:SetBackdrop(FLAT);
	e.chip = Piece(e:CreateTexture(nil, "OVERLAY"));
	e.chip:SetWidth(3);
	e.chip:SetHeight(12);
	e.chip:SetPoint("LEFT", e, "LEFT", 5, 0);
	e.text = Label(e, "");
	e.text:SetPoint("LEFT", e, "LEFT", 14, 0);
	e.text:SetWidth(LIST_W - 46);
	e.text:SetHeight(12);
	e.text:SetJustifyH("LEFT");
	e:SetScript("OnClick", function() if e.def then Select(e.def); end end);
	e:SetScript("OnEnter", function()
		if e.def ~= selected then
			e:SetBackdropColor(1, 1, 1, 0.05);
		end
	end);
	e:SetScript("OnLeave", function() ListActive(e, e.def == selected); end);
	e.dot = CreateFrame("Button", nil, e);
	e.dot:SetWidth(16);
	e.dot:SetHeight(16);
	e.dot:SetPoint("RIGHT", e, "RIGHT", -4, 0);
	e.dot.mark = e.dot:CreateTexture(nil, "OVERLAY");
	e.dot.mark:SetTexture(ROUND);
	e.dot.mark:SetWidth(9);
	e.dot.mark:SetHeight(9);
	e.dot.mark:SetPoint("CENTER", e.dot, "CENTER", 0, 0);
	e.dot:SetScript("OnClick", function()
		if not e.def then
			return;
		end
		local s = TL().Settings(e.def);
		s.enabled = not s.enabled;
		s.hand = s.hand or {};
		s.hand.enabled = true;
		Refresh();
	end);
	e.dot:SetScript("OnEnter", function()
		if not e.def then
			return;
		end
		GameTooltip:SetOwner(e.dot, "ANCHOR_RIGHT");
		local ready, why = Readiness(e.def);
		if not TL().Settings(e.def).enabled then
			GameTooltip:AddLine("Off", 1, 0.35, 0.35);
			GameTooltip:AddLine("Click to turn it on.", 0.8, 0.8, 0.8);
		elseif ready then
			GameTooltip:AddLine("On, and your hero has it", 0.4, 1, 0.5);
			GameTooltip:AddLine("Click to turn it off.", 0.8, 0.8, 0.8);
		else
			GameTooltip:AddLine("On, waiting", 1, 0.72, 0.2);
			GameTooltip:AddLine(why, 1, 1, 1);
			GameTooltip:AddLine("It shows once your hero has it. Click to turn it off.", 0.8, 0.8, 0.8);
		end
		GameTooltip:Show();
	end);
	e.dot:SetScript("OnLeave", function() GameTooltip:Hide(); end);
	return e;
end

-- The list's rows from the top, scrolled by ui.offset; those outside it hidden.
local function LayoutList()
	local y = -6 + ui.offset;
	local total = 0;
	for i = 1, getn(ui.items) do
		total = total + ui.items[i].height;
	end
	ui.listH = total;
	local room = BODY_H - 8 + DH();
	if total + 6 > room then
		room = room - 14;
	end
	ui.listRoom = room;
	for i = 1, getn(ui.items) do
		local item = ui.items[i];
		if y <= -5 and y - item.height >= -room then
			item:ClearAllPoints();
			item:SetPoint("TOPLEFT", ui.list, "TOPLEFT", 8, y);
			item:Show();
		else
			item:Hide();
		end
		y = y - item.height;
	end
	local most = total + 6 - room;
	if most > 1 then
		ui.listMore:SetText(ui.offset < most - 1 and "Scroll for more" or "Scroll up for more");
		ui.listMore:Show();
	else
		ui.listMore:Hide();
	end
end

-- Fills the list with the page's telegraphs, under their kinds' headings.
local function Populate()
	local defs = PageDefs(page);
	local nE, nH = 0, 0;
	ui.items = {};
	for k = 1, getn(KINDS) do
		local first = true;
		for i = 1, getn(defs) do
			if Kind(defs[i]) == KINDS[k] then
				if first then
					nH = nH + 1;
					ui.heads[nH] = ui.heads[nH] or Heading();
					ui.heads[nH].text:SetText(string.upper(KINDS[k]));
					table.insert(ui.items, ui.heads[nH]);
					first = false;
				end
				nE = nE + 1;
				ui.entries[nE] = ui.entries[nE] or Entry();
				ui.entries[nE].def = defs[i];
				ui.entries[nE].text:SetText(defs[i].name);
				table.insert(ui.items, ui.entries[nE]);
			end
		end
	end
	for i = nE + 1, getn(ui.entries) do
		ui.entries[i].def = nil;
		ui.entries[i]:Hide();
	end
	for i = nH + 1, getn(ui.heads) do
		ui.heads[i]:Hide();
	end
	ui.offset = 0;
	LayoutList();
end

local function BuildList()
	ui.list = Box(win);
	ui.list:SetWidth(LIST_W);
	ui.list:SetPoint("TOPLEFT", win, "TOPLEFT", NAV_W + 18, -TOP);
	ui.list:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", NAV_W + 18, 10);
	ui.entries, ui.heads, ui.items, ui.offset = {}, {}, {}, 0;
	ui.listMore = Label(ui.list, "");
	ui.listMore:SetTextColor(0.5, 0.5, 0.58);
	ui.listMore:SetPoint("BOTTOMRIGHT", ui.list, "BOTTOMRIGHT", -10, 6);
	ui.list:EnableMouseWheel(true);
	ui.list:SetScript("OnMouseWheel", function(_, delta)
		local most = max(0, (ui.listH or 0) + 6 - (ui.listRoom or (BODY_H - 8 + DH())));
		ui.offset = max(0, min(most, ui.offset - (delta or 0) * 22));
		LayoutList();
	end);
	-- (repainted four times a second too, as what your hero has changes)
	ui.paint = function()
		for i = 1, getn(ui.entries) do
			local e = ui.entries[i];
			if e.def then
				local s = TL().Settings(e.def);
				ListActive(e, e.def == selected);
				e.chip:SetVertexColor(s.line[1], s.line[2], s.line[3], 1);
				if s.enabled then
					e.text:SetTextColor(1, 1, 1);
				else
					e.text:SetTextColor(0.55, 0.55, 0.6);
				end
				if not s.enabled then
					e.dot.mark:SetVertexColor(0.9, 0.25, 0.25, 1);
				elseif Readiness(e.def) then
					e.dot.mark:SetVertexColor(0.4, 1, 0.5, 1);
				else
					e.dot.mark:SetVertexColor(1, 0.72, 0.2, 1);
				end
			end
		end
	end;
	table.insert(refreshers, function()
		if ui.list:IsShown() then
			ui.paint();
		end
	end);
end

-- The selected telegraph's size, and where it comes from, for the lines under its name.
local function StatusLines()
	local d = selected;
	local t = TL();
	local myClass = HeroClass();
	if d.range then
		local R = t.SizeOf(d, t.Settings(d));
		if d.spell or d.own then
			local ready, why = Readiness(d);
			return string.format(R == d.size and "Radius: %g yd (its range in the game; yours to change)"
				or "Radius: %g yd (yours; the game's is %g yd)", R, d.size or 0),
				ready and (d.own and "You wear the set" or "In your spells") or why, false;
		end
		return string.format(d.melee and R == d.size and "Radius: %g yd (the game's melee reach; yours to change)"
			or "Radius: %g yd (yours to set, no limit)", R),
			d.anyClass and "Round you whatever class you play" or (d.class == myClass and "Round you while you play this class"
			or string.format("Shown when you play %s.", CLASS_NAMES[d.class] or d.class)), false;
	end
	if d.class ~= myClass then
		return string.format("Shown when you play %s. You're playing %s.", CLASS_NAMES[d.class] or d.class,
			myClass and CLASS_NAMES[myClass] or "another class"), "", true;
	end
	local st = t.Settings(d);
	local R = t.SizeOf(d, st);
	local from = (tonumber(st.length) or 0) > 0 and "your own size"
		or ((d.grown or 1) > 1.001 and string.format("its own, x%.2f from its rank cards, talents, sets and jewelry", d.grown) or "its own");
	local size;
	if d.shape == "cone" then
		size = string.format("Size: %.1f yd long, %d degrees wide (%s)", R, st.angle or 90, from);
	elseif d.shape == "line" and d.link then
		size = string.format("Size: from one cast's spot to the next, %g yd wide", tonumber(st.wide) or d.width or 1);
	elseif d.shape == "line" then
		size = string.format("Size: %.1f yd long, %g yd wide (%s)", R, tonumber(st.wide) or d.width or 1, from);
	else
		size = string.format("Size: %.1f yd radius (%s)", R, from);
	end
	local source;
	local c = d.spell and t.cds and t.cds[d.spell];
	if d.group == "Spells" and c and Has(d) then
		source = string.format("In your spells: cooldown %.1f of %.1f sec", c.left or 0, c.max or 0);
	elseif Has(d) then
		source = "Your hero has it";
	else
		local _, why = Readiness(d);
		source = why;
	end
	return size, source, false;
end

local function ModeChoices(d)
	if Round(d) then
		return { { "cast", "Briefly on cast", 110 }, { "cooldown", "Always", 60 } };
	end
	return {};
end

-- ─── changes to many telegraphs at once (the All telegraphs page, "Copy look to") ────────────
-- Each is written into every telegraph it reaches, so afterwards any one of them can be set
-- differently on its own page; and a setting changed on a telegraph's own page (marked set by hand)
-- is left alone while the All page says to keep those.

-- The telegraphs a change reaches: your class's ("mine"), every class's ("all"), or one page's.
local function Reach(scope)
	local out = {};
	local t = TL();
	local myClass = HeroClass();
	for i = 1, getn(t.defs) do
		local d = t.defs[i];
		-- range rings aren't telegraphs of the game's: changes to many at once leave them alone
		if not d.range and (scope == "all" or (scope == "mine" and d.class == myClass) or d.class == scope) then
			table.insert(out, d);
		end
	end
	return out;
end
O.Reach = Reach;

-- Turns every spell's range ring for one class on or off (marked as set by hand, like the On button).
function O.SpellRanges(class, on)
	local t = TL();
	local n = 0;
	for i = 1, getn(t.defs) do
		local d = t.defs[i];
		if d.range and (d.spell or d.own) and d.class == class then
			local s = t.Settings(d);
			s.enabled = on and true or false;
			s.hand = s.hand or {};
			s.hand.enabled = true;
			n = n + 1;
		end
	end
	ui.said, ui.saidAt = string.format("%d range rings %s", n, on and "on" or "off"), GetTime();
	Refresh();
	return n;
end

local function BulkDB()
	local sv = TeleSaved();
	sv.ui = type(sv.ui) == "table" and sv.ui or {};
	sv.ui.bulk = type(sv.ui.bulk) == "table" and sv.ui.bulk or {};
	return sv.ui;
end

-- Whether a setting of a telegraph was set by hand and is to be kept.
local function Kept(s, key)
	return BulkDB().bulkLeave ~= false and type(rawget(s, "hand")) == "table" and s.hand[key] == true;
end

local function Said(text)
	ui.said, ui.saidAt = text, GetTime();
end

-- Puts fn(def, settings) to every telegraph in `defs` (fn returns false where it doesn't apply),
-- leaving those whose `key` was set by hand; says what it did.
local function Bulk(defs, key, fn)
	local n, kept = 0, 0;
	for i = 1, getn(defs) do
		local s = TL().Settings(defs[i]);
		if Kept(s, key) then
			kept = kept + 1;
		elseif fn(defs[i], s) ~= false then
			n = n + 1;
		end
	end
	Said(string.format("Changed %d telegraphs.", n) .. (kept > 0 and string.format(" Kept %d you set by hand.", kept) or ""));
	Refresh();
end
O.Bulk = Bulk;

-- The selected telegraph's look onto every telegraph on this page ("page") or every class ("all"),
-- key by key: one set by hand there is kept (while the All page says so).
local function CopyLook(scope)
	local t = TL();
	local from = t.Settings(selected);
	local defs = Reach(scope == "page" and page or "all");
	local n = 0;
	for i = 1, getn(defs) do
		if defs[i] ~= selected then
			local s = t.Settings(defs[i]);
			for k = 1, getn(t.LOOK) do
				local key = t.LOOK[k];
				local v = from[key];
				if type(v) == "table" then
					-- a colour: its hue and its opacity are kept apart
					local c = t.Color(defs[i], key);
					if not Kept(s, key) then
						c[1], c[2], c[3] = v[1], v[2], v[3];
					end
					if not Kept(s, key .. "A") then
						c[4] = v[4];
					end
				elseif not Kept(s, key) then
					s[key] = v;
				end
			end
			n = n + 1;
		end
	end
	Said(string.format("Copied this look to %d telegraphs.", n));
	Refresh();
end
O.CopyLook = CopyLook;

-- ─── the chosen telegraph's settings ─────────────────────────────────────────────────────────

local function SettingRows(panel)
	local function S() return TL().Settings(selected); end
	local function Mark(key, def)
		local s = TL().Settings(def or selected);
		s.hand = s.hand or {};
		s.hand[key] = true;
	end
	local function Get(key) return function() return S()[key]; end; end
	local function Put(key) return function(v) S()[key] = v; Mark(key); end; end
	local function Progress(d) return (Round(d) and S().mode == "cooldown") or d.shape == "ground" or (d.shape == "line" and not d.link); end
	local function Col(key) return function() return TL().Color(selected, key); end; end
	local function Def(key) return function() return TL().Defaults(selected)[key]; end; end

	Section(panel, "Behaviour");
	Choice(panel, "When", Round, ModeChoices, Get("mode"), Put("mode"), "mode");
	Stepper(panel, "Flash length", function(d) return (Round(d) and S().mode == "cast") or d.shape == "burst" or d.shape == "line"; end,
		Get("flash"), Put("flash"), 0.1, 0.1, 5, Sec, "flash");
	-- fewer at once (a pack dying together, many spots), for a calmer screen or a slower computer
	Stepper(panel, "Most at once", Many, Get("most"), Put("most"), 1, 0, 40,
		function(v) return v <= 0 and "no limit" or string.format("%d rings", v); end, "most");
	-- the time it shows, each on its own: a cooldown filling in, a spot's time running out, and a ring
	-- that moves with you up for good
	Check(panel, "Cooldown fill", function(d) return Round(d) and S().mode == "cooldown"; end,
		Get("cdFill"), Put("cdFill"), "Fills as the cooldown runs", "cdFill");
	Check(panel, "Duration fill", function(d) return d.shape == "ground"; end, Get("durFill"), Put("durFill"),
		"Fills as its time runs out", "durFill");
	Check(panel, "Uptime look", function(d) return d.shape == "ground" and d.follows ~= nil; end, Get("uptime"), Put("uptime"),
		"A steady ring with a slow breath while it never runs out", "uptime");

	-- each part on its own: off is gone entirely
	Section(panel, "Parts");
	Check(panel, "Outline", nil, Get("lineOn"), Put("lineOn"), "The ring's edge", "lineOn");
	Check(panel, "Glow", nil, Get("glow"), Put("glow"), "Soft light along the edge", "glow");
	Check(panel, "Fill", nil, Get("fillOn"), Put("fillOn"), "The area itself, and what fills it in", "fillOn");
	Check(panel, "Background area", Progress, Get("areaOn"), Put("areaOn"), "The faint area still to fill", "areaOn");
	Check(panel, "Front line", Progress, Get("frontOn"), Put("frontOn"), "The bright line the fill has reached", "frontOn");
	Check(panel, "Cast pulse", function(d) return Round(d) or d.follows ~= nil; end, Get("pulseOn"), Put("pulseOn"),
		"The flash and shockwave of a cast", "pulseOn");

	Section(panel, "Size");
	Stepper(panel, "Size override", function(d) return not d.range; end, Get("length"), Put("length"), 0.5, 0, 100,
		function(v) return v <= 0 and "off (automatic)" or Yd(v); end, "length");
	-- a range ring's radius: no upper limit (type any number)
	Stepper(panel, "Radius", function(d) return d.range; end, Get("length"), Put("length"), 1, 0.5, 1e9,
		function(v) return string.format(v >= 100000 and "%.0f yd" or "%g yd", v); end, "radius");
	-- every spell's range ring on this class's page at once (1.37): they're off until you turn them on
	Actions(panel, "Every spell's range ring", function(d) return d.range and (d.spell or d.own) ~= nil; end,
		{ { "All on", function() O.SpellRanges(selected.class, true); end },
		  { "All off", function() O.SpellRanges(selected.class, false); end } });
	Stepper(panel, "Cone width", function(d) return d.shape == "cone"; end, Get("angle"), Put("angle"), 5, 20, 180,
		function(v) return string.format("%d degrees", v); end, "angle");
	-- (1.39.01) a strip's width
	Stepper(panel, "Strip width", function(d) return d.shape == "line"; end, Get("wide"), Put("wide"), 0.5, 0.5, 20,
		function(v) return Yd(v or 1); end, "wide");

	Section(panel, "Look");
	Color(panel, "Outline colour", nil, Col("line"), Def("line"), function(def) Mark("line", def); end, "line");
	Stepper(panel, "Outline opacity", nil, function() return S().line[4] or 1; end,
		function(v) TL().Color(selected, "line")[4] = v; Mark("lineA"); end, 0.05, 0, 1, Pct, "lineA");
	Stepper(panel, "Outline width", nil, Get("width"), Put("width"), 0.5, 1, 12, Px, "width");
	Color(panel, "Fill colour", nil, Col("fill"), Def("fill"), function(def) Mark("fill", def); end, "fill");
	Stepper(panel, "Fill opacity", nil, function() return S().fill[4] or 1; end,
		function(v) TL().Color(selected, "fill")[4] = v; Mark("fillA"); end, 0.05, 0, 1, Pct, "fillA");
	Stepper(panel, "Fill detail", nil, Get("strip"), Put("strip"), 1, 1, 8,
		function(v) return string.format("%g px strips", v); end, "strip");
	-- the mode changes which rows show
	table.insert(panel.refreshers, function() Layout(panel); end);
end

local function BuildPanel()
	local panel = Box(win);
	ui.panel = panel;
	panel:SetPoint("TOPLEFT", ui.list, "TOPRIGHT", 8, 0);
	panel:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -10, 10);
	panel.rows, panel.refreshers, panel.live, panel.top = {}, {}, {}, -96;
	panel:Hide();

	-- its name, on/off, what it is and how it stands
	ui.name = Label(panel, "", "GameFontNormalLarge");
	ui.name:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -12);
	ui.name:SetTextColor(1, 1, 1);
	ui.onoff = Button(panel, "", 64, 20, function()
		local s = TL().Settings(selected);
		s.enabled = not s.enabled;
		s.hand = s.hand or {};
		s.hand.enabled = true;
		Refresh();
	end);
	ui.onoff:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, -10);
	ui.desc = Label(panel, "");
	ui.desc:SetTextColor(0.75, 0.75, 0.8);
	ui.desc:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -36);
	ui.desc:SetPoint("RIGHT", panel, "RIGHT", -14, 0);
	ui.desc:SetJustifyH("LEFT");
	ui.desc:SetHeight(26);
	if ui.desc.SetJustifyV then
		ui.desc:SetJustifyV("TOP");
	end
	ui.status1 = Label(panel, "");
	ui.status1:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -64);
	ui.status2 = Label(panel, "");
	ui.status2:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -78);
	table.insert(panel.refreshers, function()
		local s = TL().Settings(selected);
		ui.name:SetText(selected.name);
		ui.desc:SetText(selected.text or "");
		ui.onoff.text:SetText(s.enabled and "On" or "Off");
		if s.enabled then
			ui.onoff:SetBackdropColor(0.12, 0.4, 0.18, 0.95);
			ui.onoff:SetBackdropBorderColor(0.35, 0.9, 0.45, 1);
		else
			SetActive(ui.onoff, false);
		end
	end);
	local function Status()
		local a, b, warn = StatusLines();
		ui.status1:SetText(a);
		ui.status2:SetText(b);
		if warn then
			ui.status1:SetTextColor(1, 0.6, 0.2);
			ui.status2:SetTextColor(1, 0.6, 0.2);
		else
			ui.status1:SetTextColor(0.55, 0.8, 1);
			ui.status2:SetTextColor(0.55, 0.8, 1);
		end
	end
	table.insert(panel.live, Status);
	table.insert(panel.refreshers, Status);

	SettingRows(panel);
	Scrolls(panel, -(H - TOP - 10 - 42), 38);

	-- Test hides this window while it plays, as the window sits over your hero.
	local reopenAt;
	local reopener = CreateFrame("Frame");
	reopener:SetScript("OnUpdate", function()
		if reopenAt and GetTime() >= reopenAt then
			reopenAt = nil;
			win:Show();
		end
	end);
	ui.test = Button(panel, "Test", 60, 22, function()
		TL().Test(selected);
		reopenAt = GetTime() + 3.2;
		win:Hide();
	end);
	ui.test:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 12, 10);
	ui.reset = Button(panel, "Reset", 60, 22, function()
		TL().Reset(selected);
		Refresh();
	end);
	ui.reset:SetPoint("LEFT", ui.test, "RIGHT", 6, 0);
	-- this one's look onto others: a small menu above the button
	local menu = CreateFrame("Frame", nil, panel);
	menu:SetBackdrop(FLAT);
	menu:SetBackdropColor(0.08, 0.08, 0.11, 0.98);
	menu:SetBackdropBorderColor(0.75, 0.55, 1, 1);
	menu:SetWidth(232);
	menu:SetHeight(82);
	menu:SetFrameLevel((panel:GetFrameLevel() or 0) + 20);
	menu:EnableMouse(true);
	menu:Hide();
	ui.copy = Button(panel, "Copy look to...", 120, 22, function()
		if menu:IsShown() then
			menu:Hide();
		else
			menu:Show();
		end
	end);
	ui.copy:SetPoint("LEFT", ui.reset, "RIGHT", 6, 0);
	menu:SetPoint("BOTTOMLEFT", ui.copy, "TOPLEFT", 0, 4);
	local note = Label(menu, "Colours, width and parts:");
	note:SetTextColor(0.7, 0.7, 0.75);
	note:SetPoint("TOPLEFT", menu, "TOPLEFT", 10, -8);
	ui.toPage = Button(menu, "Every telegraph on this page", 212, 20, function() menu:Hide(); CopyLook("page"); end);
	ui.toPage:SetPoint("TOPLEFT", menu, "TOPLEFT", 10, -26);
	ui.toAll = Button(menu, "Every telegraph, every class", 212, 20, function() menu:Hide(); CopyLook("all"); end);
	ui.toAll:SetPoint("TOPLEFT", ui.toPage, "BOTTOMLEFT", 0, -4);
	-- what a copy did, for a few seconds
	local said = Label(panel, "");
	said:SetTextColor(0.4, 1, 0.5);
	said:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 14, 38);
	table.insert(panel.live, function()
		said:SetText((ui.said and ui.saidAt and GetTime() - ui.saidAt < 5) and ui.said or "");
	end);
end

-- ─── the General page ────────────────────────────────────────────────────────────────────────

-- Every setting back as it came (the colours, the telegraphs and where things sit too).
local function ResetEverything()
	if LW.saved then
		LW.saved.Keep(); -- the settings as they are, kept as a copy (/lairs restore)
	end
	local cfg, db = LW.Settings();
	if not cfg then
		return;
	end
	for k, v in pairs(LW.DEFAULTS) do
		cfg[k] = v;
	end
	for k, d in pairs(LW.COLOR_DEFAULTS) do
		local c = LW.COLOR[k];
		c[1], c[2], c[3] = d[1], d[2], d[3];
	end
	db.panelPos, db.pointerPos, db.timerPos, db.portalPos, db.chestPos = nil, nil, nil, nil, nil;
	db.meterPos, db.reachPos, db.splitsPos = nil, nil, nil;
	db.nextElitePos, db.nextCursedPos = nil, nil;
	if LW.meter then
		LW.meter.Place();
	end
	if LW.splits then
		LW.splits.Place();
	end
	if LW.reach and LW.reach.Place then
		LW.reach.Place();
	end
	db.icons = nil;
	if LW.chests then
		LW.chests.Place();
	end
	if LW.icons then
		LW.icons.Test(false);
		LW.icons.Load();
	end
	if LW.portals then
		LW.portals.Place();
	end
	if TL() then
		TL().ResetAll();
	end
	if LW.Sounds then
		db.sounds = nil;
		LW.Sounds.Refresh();
	end
	if LW.PlacePanel then
		LW.PlacePanel();
	end
	if LW.PlacePointer then
		LW.PlacePointer();
	end
	if LW.PlaceTimer then
		LW.PlaceTimer();
	end
	if LW.gameUI then
		db.gameUI = nil;
		LW.gameUI.Apply();
	end
	LW.Print("every setting is back to its defaults.");
end
O.ResetEverything = ResetEverything;

-- What the drawing costs, from LairWatch's own timing (Draw.lua), since the last look.
local lastT = {};
local function Cost()
	local t = LW.draw and LW.draw.timing;
	if not t then
		return "not measured";
	end
	local n = t.n - (lastT.n or 0);
	if not lastT.n or n <= 0 or n > 100000 then
		lastT.n, lastT.sum, lastT.calls, lastT.pieces = t.n, t.sum, t.calls or 0, t.pieces or 0;
		return lastT.text or "nothing drawn yet";
	end
	lastT.text = string.format("%.2f ms a frame, %.0f client calls, %.0f pieces on screen",
		(t.sum - lastT.sum) / n, ((t.calls or 0) - lastT.calls) / n, ((t.pieces or 0) - lastT.pieces) / n);
	lastT.n, lastT.sum, lastT.calls, lastT.pieces = t.n, t.sum, t.calls or 0, t.pieces or 0;
	return lastT.text;
end

-- ─── the game's cursors, to pick one by sight ────────────────────────────────────────────────

local PICK_COLS, PICK_CELL = 10, 46;
local function CursorPicker()
	local c = ui.cursors;
	if not c then
		local list = LW.cursor.GAME;
		c = CreateFrame("Frame", "LairWatchCursorPicker", win);
		c:SetAllPoints(win);
		c:SetFrameLevel((win:GetFrameLevel() or 1) + 40);
		c:EnableMouse(true);
		c.shade = Piece(c:CreateTexture(nil, "BACKGROUND"));
		c.shade:SetAllPoints(c);
		c.shade:SetVertexColor(0, 0, 0, 0.65);
		local rows = math.ceil(getn(list) / PICK_COLS);
		local box = CreateFrame("Frame", nil, c);
		box:SetWidth(PICK_COLS * PICK_CELL + 28);
		box:SetHeight(rows * PICK_CELL + 96);
		box:SetPoint("CENTER", c, "CENTER", 0, 10);
		box:SetBackdrop(FLAT);
		box:SetBackdropColor(0.07, 0.07, 0.09, 0.98);
		box:SetBackdropBorderColor(0.75, 0.55, 1, 1);
		c.title = Label(box, "Pick a cursor", "GameFontNormalLarge");
		c.title:SetPoint("TOP", box, "TOP", 0, -12);
		c.name = Label(box, "");
		c.name:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 16, 18);
		c.cells = {};
		for i = 1, getn(list) do
			local name = list[i];
			local col, row = (i - 1) % PICK_COLS, floor((i - 1) / PICK_COLS);
			local b = Button(box, "", PICK_CELL - 4, PICK_CELL - 4, function()
				Cfg().cursorGame = name;
				Done();
			end);
			b:SetPoint("TOPLEFT", box, "TOPLEFT", 14 + col * PICK_CELL, -40 - row * PICK_CELL);
			b.icon = b:CreateTexture(nil, "ARTWORK");
			b.icon:SetWidth(PICK_CELL - 10);
			b.icon:SetHeight(PICK_CELL - 10);
			b.icon:SetPoint("CENTER", b, "CENTER", 0, 0);
			b.icon:SetTexture(LW.cursor.GamePath(name));
			b.icon:Show();
			b.cursor = name;
			b:SetScript("OnEnter", function()
				b:SetBackdropBorderColor(0.88, 0.76, 1, 1);
				c.name:SetText(name);
			end);
			b:SetScript("OnLeave", function()
				SetActive(b, b.active);
				c.name:SetText(Cfg().cursorGame or "Point");
			end);
			c.cells[i] = b;
		end
		c.done = Button(box, "Done", 90, 22, function() c:Hide(); end);
		c.done:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -14, 14);
		c.Mark = function()
			local now = Cfg().cursorGame or "Point";
			for i = 1, getn(c.cells) do
				SetActive(c.cells[i], c.cells[i].cursor == now);
			end
			c.name:SetText(now);
		end;
		table.insert(refreshers, function()
			if c:IsShown() then
				c.Mark();
			end
		end);
		ui.cursors = c;
	end
	c:Show();
	c.Mark();
end
O.CursorPicker = CursorPicker;

-- The row with the picked cursor: its picture, its name, and Choose.
local function CursorRow(panel, when)
	local row = Row(panel, "Cursor", when, 40);
	row.key = "cursorGame";
	row.icon = row:CreateTexture(nil, "ARTWORK");
	row.icon:SetWidth(32);
	row.icon:SetHeight(32);
	row.icon:SetPoint("LEFT", row, "LEFT", CX, 0);
	row.icon:Show();
	row.name = Label(row, "");
	row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0);
	row.choose = Button(row, "Choose...", 90, 20, CursorPicker);
	row.choose:SetPoint("LEFT", row, "LEFT", CX + 150, 0);
	table.insert(panel.refreshers, function()
		local name = Cfg().cursorGame or "Point";
		row.icon:SetTexture(LW.cursor.GamePath(name));
		row.name:SetText(name);
	end);
	return row;
end

local function BuildGeneral()
	local g = Page("general");
	ui.general = g;

	Section(g, "Lair Watch");
	CCheck(g, "Lair Watch on", "enabled", "Everything it draws and shows (off: nothing at all)");
	CCheck(g, "Telegraphs", "tele", "Rings and cones for your own skills, sets and jewelry");
	CCheck(g, "Minimap button", "minimap", "Left-click opens this window, right-click turns it all off");

	-- the numbers on each level-up and jewelry card (CardPreview.lua)
	Section(g, "Level-up cards");
	CCheck(g, "Numbers on the cards", "cardLines", "What each card changes, on the card: 8 » 7.3s");
	local function CL() return Cfg().cardLines; end
	local function CN() return Cfg().cardLines or Cfg().cardPreview; end
	CCheck(g, "Cooldown", "cardCooldown", "8 » 7.3s", CN);
	CCheck(g, "Cooldown left", "cardRoom", "How much more cooldown cut counts: 40% to max", CN);
	CCheck(g, "Size", "cardSize", "Radius or length: 8 » 10 yd", CN);
	CCheck(g, "Duration", "cardDuration", "4 » 5s", CN);
	CCheck(g, "Targets", "cardTargets", "5 » 6", CN);
	CCheck(g, "Damage", "cardDamage", "+30% » +48%", CN);
	CCheck(g, "Crit, healing, absorb", "cardBoosts", "+10% » +20%", CN);
	CCheck(g, "Jewelry", "cardJewelry", "Your spells a piece changes: Divine Storm 4 » 3.2s", CL);
	CStep(g, "Jewelry lines", "cardJewelryLines", 1, 1, 6, function(v) return string.format("%d", v); end,
		function() return Cfg().cardLines and Cfg().cardJewelry; end);
	CCheck(g, "Window beside the card", "cardPreview", "The skill's numbers beside the card you're on");
	CCheck(g, "Unchanged numbers", "cardUnchanged", "In the window, the numbers the card doesn't change too",
		function() return Cfg().cardPreview; end);

	-- moving and resizing the frames (Edit.lua)
	Section(g, "Edit mode");
	Text(g, "", nil, function()
		return "A grid over the screen and a box over each of Lair Watch's frames: drag a box to move it, drag a window's corner"
			.. " to resize it. Boxes snap to the grid, the screen's middle and each other (hold Shift not to). Done or Esc leaves it."
			.. " /lairs edit, or a key in Key Bindings > Lair Watch, does the same.";
	end, 44, true);
	Actions(g, "Move frames", nil, { { "Open edit mode", function()
		if LW.edit then
			LW.edit.Start();
		end
	end } });
	CCheck(g, "Grid", "editGrid", "The grid over the screen in edit mode");
	CCheck(g, "Snap", "editSnap", "Boxes snap to the grid's lines, the screen's middle and edges, and each other");
	CStep(g, "Grid size", "editGridSize", 8, 16, 128, function(v) return string.format("%d", v); end);

	Section(g, "Drawing");
	CStep(g, "Opacity", "alpha", 0.05, 0.1, 1, Pct);
	CStep(g, "Line width", "width", 0.5, 1, 8, Px);
	CStep(g, "Draw distance", "view", 10, 40, 400, Yd);
	Text(g, "Now", nil, Cost);
	Text(g, "", nil, function()
		return "What the drawing takes each frame. /lairs perf prints it over a stretch of play.";
	end, 30, true);

	-- the outline round the mouse cursor (Cursor.lua)
	Section(g, "Cursor");
	Text(g, "", nil, function()
		return "Game puts one of the game's own cursors in place of the pointer: pick it by sight with Choose. The game sets"
			.. " its cursor back often, so LairWatch sets it again each frame. Outline draws a white outline with a black edge"
			.. " beneath the real pointer instead: it trails a little when the mouse moves fast, and Size and the nudges line it"
			.. " up. Your own cursor picture can't be swapped in: the game only takes its own cursor files.";
	end, 58, true);
	local function CurOn() return Cfg().cursor; end
	local function CurGame() local c = Cfg(); return c.cursor and c.cursorMode == "game"; end
	local function CurUnder() local c = Cfg(); return c.cursor and c.cursorMode == "under"; end
	CCheck(g, "Cursor", "cursor", "A cursor of your choice in place of the pointer, or an outline round it");
	CChoice(g, "How", "cursorMode", { { "game", "Game cursor", 100 }, { "under", "Outline", 80 } }, CurOn);
	CursorRow(g, CurGame);
	CCheck(g, "Keep the game's other cursors", "cursorKeep",
		"The game's own cursor over a unit, while a spell waits for a target, and while you hold something", CurGame);
	CChoice(g, "Picture", "cursorShape", { { "outline", "Outline", 70 }, { "whole", "Whole", 60 } }, CurUnder);
	CStep(g, "Size", "cursorSize", 1, 16, 128, Px, CurUnder);
	CStep(g, "Nudge right", "cursorX", 1, -32, 32, Px, CurUnder);
	CStep(g, "Nudge down", "cursorY", 1, -32, 32, Px, CurUnder);
	CStep(g, "Opacity", "cursorAlpha", 0.05, 0.1, 1, Pct, CurUnder);
	CCheck(g, "Hide while turning", "cursorTurn", "Hidden while you turn the camera with a mouse button", CurUnder);
	CColor(g, "Outline tint", "cursorTint");

	-- the buttons that flip the game's own settings (Toggles.lua)
	Section(g, "Minimap toggles");
	local function MmOn() return Cfg().mmButtons; end
	CCheck(g, "Toggle buttons", "mmButtons", "Buttons on the minimap's edge that turn the game's spell effects and damage numbers off and on");
	CCheck(g, "Spell effects", "mmFx", "Flips the game's Spell Effects setting (Video > Screen & Effects)", MmOn);
	CChoice(g, "Turns them", "mmFxOff", { { "off", "Off", 50 }, { "low", "Down to Low", 100 } },
		function() local c = Cfg(); return c.mmButtons and c.mmFx; end);
	CCheck(g, "Damage numbers", "mmNums", "Flips the game's Show damage setting (Floating Combat Text)", MmOn);
	CChoice(g, "Turns off", "mmNumsWhat", { { "damage", "Damage numbers", 120 }, { "all", "All combat text", 110 } },
		function() local c = Cfg(); return c.mmButtons and c.mmNums; end);
	CChoice(g, "Where", "mmStyle", { { "ring", "On the edge", 90 }, { "side", "Beside it", 80 } }, MmOn);
	local function MmRing() local c = Cfg(); return c.mmButtons and c.mmStyle ~= "side"; end
	local function MmSide() local c = Cfg(); return c.mmButtons and c.mmStyle == "side"; end
	local function Deg(v) return string.format("%d degrees", v); end
	CStep(g, "Effects button at", "mmFxAngle", 5, 0, 355, Deg, function() return MmRing() and Cfg().mmFx; end);
	CStep(g, "Numbers button at", "mmNumsAngle", 5, 0, 355, Deg, function() return MmRing() and Cfg().mmNums; end);
	CChoice(g, "Side", "mmSide", { { "left", "Left", 50 }, { "right", "Right", 50 }, { "below", "Below", 55 } }, MmSide);
	CStep(g, "Size", "mmSize", 2, 14, 48, Px, MmSide);
	CStep(g, "Spacing", "mmGap", 1, 0, 20, Px, MmSide);
	CStep(g, "Move right", "mmX", 1, -400, 400, Px, MmSide);
	CStep(g, "Move up", "mmY", 1, -400, 400, Px, MmSide);
	CStep(g, "Opacity", "mmAlpha", 0.05, 0.1, 1, Pct, MmOn);
	CCheck(g, "Labels", "mmLabels", "FX and 123 written on them", MmOn);
	CCheck(g, "Tooltips", "mmTips", "What each one does, and whether it's on", MmOn);
	CCheck(g, "Lock", "mmLock", "No moving them by dragging", MmOn);

	-- the worn gear as a code to copy (Gear.lua)
	Section(g, "Gear export");
	local gear = Actions(g, "Your gear", nil, { { "Show the code", function()
		if LW.gear then
			LW.gear.Show();
		end
	end } });
	gear.tip = "Everything your hero wears, your talents, and the run's abilities and jewelry, as one line of text, to copy into a gear planner";

	Section(g, "Try it");
	Actions(g, "Preview", nil, { { "Made-up lairs round you (45 sec)", function()
		if LW.StartTest and not (LW.state and LW.state.test) then
			LW.StartTest();
		elseif LW.EndTest then
			LW.EndTest();
		end
	end } });

	-- everything as it came, asked first
	Section(g, "Start over");
	Actions(g, "Defaults", nil, { { "Reset everything to defaults", function()
		Confirm("Every setting on every page, every telegraph and every colour go back to their defaults. /lairs restore brings back the ones you have now.",
			"Reset everything", function()
				ResetEverything();
				Done();
			end);
	end } });

	Section(g, "Commands");
	Text(g, "/lairs", nil, function() return "opens this window"; end);
	Text(g, "/lairs tele", nil, function() return "opens it on your class's telegraphs"; end);
	Text(g, "/lairs tele status", nil, function() return "the telegraphs your hero has, their sizes and cooldowns"; end);
	Text(g, "/lairs tele feed", nil, function() return "the last hits the game sent for your watched spells, as it told them"; end);
	Text(g, "/lairs cards", nil, function() return "what the card preview reads from the cards up now, card by card"; end);
	Text(g, "/lairs sound status", nil, function() return "the skills you gave a sound, and the last one played"; end);
	Text(g, "/lairs perf", nil, function() return "what the drawing has cost since you last asked"; end);
	Text(g, "/lairs test", nil, function() return "made-up lairs round you, anywhere"; end);
	Text(g, "/lairs cursor", nil, function() return "tries swapping the cursor a few ways, to see which works"; end);
	Text(g, "/lairs gear", nil, function() return "your worn gear and talents as a code to copy (/lairs gear debug: the game's lines it's made from)"; end);
	Text(g, "/lairs edit", nil, function() return "edit mode: move and resize Lair Watch's frames"; end);
	Text(g, "/lairs restore", nil, function() return "the copies kept of your settings, to bring one back"; end);
	Text(g, "/lairs help", nil, function() return "every command"; end);
	Scrolls(g, -(H - TOP - 10 - 10), 6);
	table.insert(g.refreshers, function() Layout(g); end);
end

-- ─── the All telegraphs page: one change to many telegraphs at a time ────────────────────────

-- A colour to give many telegraphs: its swatch, the presets, Pick, and Apply.
local function BulkColor(panel, label, key, apply)
	local function C()
		local b = BulkDB().bulk;
		b[key] = type(b[key]) == "table" and b[key] or { 1, 1, 1 };
		return b[key];
	end
	local row = Color(panel, label, nil, C, function() return { 1, 1, 1 }; end, nil, nil);
	local go = Button(row, "Apply", 50, 18, function() apply(C()); end);
	go:SetPoint("LEFT", row.pick, "RIGHT", 6, 0);
	row.apply = go;
	return row;
end

local function BuildAll()
	local a = Page("all");
	ui.all = a;
	local function Scope() return BulkDB().bulkScope or "mine"; end
	-- fn(def, settings) on every telegraph the page reaches (false: not that one)
	local function Each(key, fn) Bulk(Reach(Scope()), key, fn); end
	local function Set(key, v) return function() Each(key, function(_, s) s[key] = v; end); end; end

	Section(a, "Which telegraphs");
	Choice(a, "Change", nil, { { "mine", "Your class", 90 }, { "all", "Every class", 90 } },
		Scope, function(v) BulkDB().bulkScope = v; end);
	Check(a, "Keep my own", nil, function() return BulkDB().bulkLeave ~= false; end, function(v) BulkDB().bulkLeave = v; end,
		"Leave what I changed on a telegraph's own page");
	Actions(a, "Set by hand", nil, { { "Forget which ones I set by hand", function()
		Bulk(Reach(Scope()), "", function(_, s) s.hand = nil; end);
	end } });
	Text(a, "Done", nil, function() return ui.said or "Nothing changed yet."; end);

	Section(a, "For every telegraph");
	Check(a, "Hide them all", nil, function() return TeleSaved().hidden; end, function(v) TeleSaved().hidden = v and true or false; end,
		"Hidden for now, their settings kept (Hide all at the top)", "hidden");
	Choice(a, "Cones point", nil, { { "auto", "Where casts land", 112 }, { "facing", "Where you face", 104 }, { "nearest", "Nearest enemy", 104 } },
		function() return TeleSaved().aim; end, function(v) TeleSaved().aim = v; end, "aim");
	Check(a, "Area stat", nil, function() return TeleSaved().areaStat; end, function(v) TeleSaved().areaStat = v and true or false; end,
		"Sizes grow with your run's area stat", "areaStat");
	Actions(a, "Test", nil, { { "Every one your hero has", function()
		local t = TL();
		if t.Refresh then
			t.Refresh(GetTime());
		end
		for i = 1, getn(t.owned) do
			t.Test(t.owned[i]);
		end
		Said(string.format("Testing %d telegraphs for 3 seconds.", getn(t.owned)));
		Refresh();
	end } });

	Section(a, "Quick changes");
	Actions(a, "Every one", nil, { { "Turn on", Set("enabled", true) }, { "Turn off", Set("enabled", false) } });
	-- a mode only where the telegraph has it (a ring or cone round you)
	local function Mode(m)
		return function()
			Each("mode", function(d, s)
				if not Round(d) then
					return false;
				end
				s.mode = m;
			end);
		end;
	end
	Actions(a, "When", nil, { { "Briefly on cast", Mode("cast") }, { "Always", Mode("cooldown") } });
	Actions(a, "Plain look", nil, { { "Outline only, no fills or pulses", function()
		Each("", function(_, s)
			s.lineOn, s.glow, s.fillOn, s.areaOn, s.frontOn, s.pulseOn = true, false, false, false, false, false;
			s.cdFill, s.durFill, s.uptime = false, false, false;
		end);
	end } });

	-- each part on or off everywhere
	Section(a, "Parts");
	local PARTS = { { "Outline", "lineOn" }, { "Glow", "glow" }, { "Fill", "fillOn" }, { "Background area", "areaOn" },
		{ "Front line", "frontOn" }, { "Cast pulse", "pulseOn" }, { "Cooldown fill", "cdFill" },
		{ "Duration fill", "durFill" }, { "Uptime look", "uptime" } };
	for i = 1, getn(PARTS) do
		local part = PARTS[i];
		Actions(a, part[1], nil, { { "On", Set(part[2], true) }, { "Off", Set(part[2], false) } });
	end

	-- a number for every one: set it, then Apply
	Section(a, "Numbers");
	local function Number(label, key, step, lo, hi, fmt, start, apply)
		local row = Stepper(a, label, nil, function()
				local b = BulkDB().bulk;
				if b[key] == nil then
					b[key] = start;
				end
				return b[key];
			end,
			function(v) BulkDB().bulk[key] = v; end, step, lo, hi, fmt);
		local go = Button(row, "Apply", 50, 18, function()
			local v = BulkDB().bulk[key] or start;
			Each(key, function(d, s) return apply(d, s, v); end);
		end);
		go:SetPoint("LEFT", row, "LEFT", CX + 160, 0);
		row.apply = go;
	end
	local function Plain(key) return function(_, s, v) s[key] = v; end; end
	Number("Outline width", "width", 0.5, 1, 12, Px, 2, Plain("width"));
	Number("Outline opacity", "lineA", 0.05, 0, 1, Pct, 0.85, function(d, _, v) TL().Color(d, "line")[4] = v; end);
	Number("Fill opacity", "fillA", 0.05, 0, 1, Pct, 0.15, function(d, _, v) TL().Color(d, "fill")[4] = v; end);
	Number("Flash length", "flash", 0.1, 0.1, 5, Sec, 0.6, Plain("flash"));
	Number("Fill detail", "strip", 1, 1, 8, function(v) return string.format("%g px strips", v); end, 3, Plain("strip"));
	Number("Size override", "length", 0.5, 0, 100, function(v) return v <= 0 and "off (automatic)" or Yd(v); end, 0, Plain("length"));
	Number("Cone width", "angle", 5, 20, 180, function(v) return string.format("%d degrees", v); end, 90,
		function(d, s, v) if d.shape ~= "cone" then return false; end s.angle = v; end);
	Number("Most at once", "most", 1, 0, 40, function(v) return v <= 0 and "no limit" or string.format("%d rings", v); end, 0,
		function(d, s, v) if not Many(d) then return false; end s.most = v; end);

	Section(a, "Colours");
	BulkColor(a, "Outline colour", "line", function(c)
		Each("line", function(d) local x = TL().Color(d, "line"); x[1], x[2], x[3] = c[1], c[2], c[3]; end);
	end);
	BulkColor(a, "Fill colour", "fill", function(c)
		Each("fill", function(d) local x = TL().Color(d, "fill"); x[1], x[2], x[3] = c[1], c[2], c[3]; end);
	end);
	-- back to each one's own colours (their opacity stays)
	local function Own(key)
		return function(d)
			local c, x = TL().Defaults(d)[key], TL().Color(d, key);
			x[1], x[2], x[3] = c[1], c[2], c[3];
		end;
	end
	Actions(a, "Own colours", nil, { { "Each one's own outline", function() Each("line", Own("line")); end },
		{ "Each one's own fill", function() Each("fill", Own("fill")); end } });

	-- the ones it reaches back as they came, asked first (everything: the General page)
	Section(a, "Start over");
	Actions(a, "Defaults", nil, { { "Reset every one to its defaults", function()
		local defs = Reach(Scope());
		Confirm(string.format("The %d telegraphs chosen above go back to their defaults, the settings you changed on their own pages too. This can't be undone.",
			getn(defs)), "Reset them", function()
				for i = 1, getn(defs) do
					TL().Reset(defs[i]);
				end
				Said(string.format("Reset %d telegraphs to their defaults.", getn(defs)));
				Refresh();
			end);
	end } });

	Scrolls(a, -(H - TOP - 10 - 10), 6);
	table.insert(a.refreshers, function() Layout(a); end);
end

-- ─── the Guardians page: the timers, the pointer and the next guardian ───────────────────────

local function BuildGuardians()
	local g = Page("guardians");
	ui.guardians = g;
	local function Put(key, place)
		return function()
			local _, db = LW.Settings();
			if db then
				db[key] = nil;
				if place then
					place();
				end
			end
		end;
	end

	Section(g, "Timers box");
	CCheck(g, "Timers box", "panel", "The next guardian, elites and cursed chest, each lair, the goblin portal and the rift, in one box");
	local function Box() return Cfg().panel; end
	CCheck(g, "Lock it", "locked", "Can't be dragged, clicks pass through", Box);
	CCheck(g, "Title", "boxTitle", "\"Timers\" at its top, in small type", Box);
	CCheck(g, "Next guardian", "boxNext", "Its countdown in large type at the top", Box);
	CCheck(g, "Next elites", "boxNextElite", "Theirs beside it (~ until it's sure of their time)", Box);
	CCheck(g, "Next cursed chest", "boxNextCursed", "Its countdown; while one stands, the time before it crumbles", Box);
	local function Heads() local c = Cfg(); return c.panel and (c.boxNext or c.boxNextElite or c.boxNextCursed); end
	CChoice(g, "Countdowns", "boxNextLook", { { "side", "Side by side", 90 }, { "lines", "One per line", 90 } }, Heads);
	CStep(g, "Soon colour", "boxSoon", 1, 0, 60, function(v) return v <= 0 and "never" or string.format("last %d sec", v); end, Heads);
	CCheck(g, "Pulse when soon", "boxPulse", "A soft beat in those last seconds", Heads);
	CCheck(g, "Bars", "boxBars", "A bar under each timer, filling as it runs out", Box);
	CCheck(g, "Sleeping guardians", "boxAsleep", "A row for each", Box);
	CCheck(g, "Awake guardians", "boxAwake", "A row for each", Box);
	CCheck(g, "Empty lairs", "boxEmpty", "A row for each, with its timer", Box);
	CCheck(g, "Distance", "boxDist", "How far each guardian is", Box);
	CCheck(g, "Health", "boxHP", "An awake guardian's health (and its bar)", Box);
	CCheck(g, "Wake warning", "boxWakeWarn", "\"wakes in N yd\" as you near a sleeping one", Box);
	CCheck(g, "Say where it comes", "panelHint", "On the next lair's row, whether its spot is marked", Box);
	CCheck(g, "Goblin portal", "boxPortal", "The portal's time left, then the treasury's", Box);
	CCheck(g, "Rift", "boxRift", "The rift crystals gathered, and its portal", Box);
	CCheck(g, "Hide when done", "boxRiftHide", "The rift's row goes once you've gone through its portal and killed its boss",
		function() return Box() and Cfg().boxRift; end);
	CCheck(g, "Cursed chest", "boxCursed", "One that stands: the time before it crumbles, and how far it is", Box);
	CCheck(g, "Goblins caught", "boxGoblins", "Each goblin treasury's goblins caught this run", Box);
	CCheck(g, "Boss chests", "boxBoss", "Where they stand; after a victory, the time left to claim the victory chests", Box);
	CCheck(g, "Caches", "boxCache", "How many stand, their price and the nearest's distance", Box);
	CChoice(g, "Order", "boxSort", { { "lair", "By lair", 70 }, { "time", "What comes first", 120 } }, Box);
	CStep(g, "Size", "panelScale", 0.05, 0.5, 2, Pct, Box);
	CStep(g, "Width", "boxWidth", 10, 160, 500, function(v) return string.format("%d", v); end, Box);
	CStep(g, "Name size", "boxFontSize", 1, 8, 24, function(v) return string.format("%d", v); end, Box);
	CStep(g, "Timer size", "boxTimeSize", 1, 8, 32, function(v) return string.format("%d", v); end, Box);
	CStep(g, "Countdown size", "boxHeadSize", 1, 10, 48, function(v) return string.format("%d", v); end, Heads);
	CStep(g, "Bar height", "boxBarHeight", 1, 1, 12, Px, Box);
	CStep(g, "Background", "panelAlpha", 0.05, 0, 1, Pct, Box);
	CCheck(g, "Border", "boxBorder", "A thin gold edge", Box);
	CStep(g, "Padding", "boxPad", 1, 0, 20, Px, Box);
	CColor(g, "Asleep", "asleep");
	CColor(g, "Awake", "awake");
	CColor(g, "Empty lair", "empty");
	CColor(g, "Next to come", "new");
	CColor(g, "Bars", "bar");
	CColor(g, "Next elites", "elite");
	CColor(g, "Rift", "rift");
	Actions(g, "Place", nil, { { "Put it back in its place", Put("panelPos", function() LW.PlacePanel(); end) } });

	Section(g, "Movable timers");
	CCheck(g, "Next guardian", "nextTimer", "When the next empty lair fills, where the pointer stands");
	CCheck(g, "Next elites", "nextTimerElite", "When they come (~ until it's sure of their time)");
	CCheck(g, "Next cursed chest", "nextTimerCursed", "When it comes");
	local function Guard() return Cfg().nextTimer; end
	local function Elite() return Cfg().nextTimerElite; end
	local function Curse() return Cfg().nextTimerCursed; end
	local function Timer() local c = Cfg(); return c.nextTimer or c.nextTimerElite or c.nextTimerCursed; end
	local function Others() local c = Cfg(); return c.nextTimerElite or c.nextTimerCursed; end
	local function Whole(v) return string.format("%d", v); end
	CChoice(g, "Layout", "nextTimerLook", { { "side", "Side by side", 90 }, { "lines", "One per line", 90 }, { "split", "Split: each on its own", 140 } }, Others);
	CStep(g, "Spacing", "nextTimerGap", 5, 50, 300, Px, function() return Others() and Cfg().nextTimerLook == "side"; end);
	CCheck(g, "Standing chest", "nextTimerStands", "While a cursed chest stands, the time before it crumbles and how far it is", Curse);
	CChoice(g, "Guardian shows", "nextTimerWhen", { { "hidden", "Without the pointer", 124 }, { "off", "Only with the pointer off", 150 }, { "always", "Always", 56 } }, Guard);
	CCheck(g, "Headings", "nextTimerLabel", "What each one is, in small type over it", Timer);
	CCheck(g, "Lair name", "nextTimerName", "\"Next lair\" over the guardian's time", Guard);
	CStep(g, "Guardian size", "nextTimerSize", 1, 12, 64, Whole, Guard);
	CStep(g, "Elites size", "nextEliteSize", 1, 10, 64, Whole, Elite);
	CStep(g, "Chest size", "nextCursedSize", 1, 10, 64, Whole, Curse);
	CStep(g, "Soon colour", "nextTimerSoon", 1, 0, 60, function(v) return v <= 0 and "never" or string.format("last %d sec", v); end, Timer);
	CStep(g, "Opacity", "nextTimerAlpha", 0.05, 0.1, 1, Pct, Timer);
	CCheck(g, "Lock it", "nextTimerLocked", "Can't be dragged, clicks pass through", Timer);
	CColor(g, "Colour", "timer");
	CColor(g, "Soon", "timerSoon");
	Actions(g, "Place", Timer, { { "Back on the pointer", Put("timerPos", function() LW.PlaceTimer(); end) },
		{ "Elites and chest back beside it", function()
			local _, db = LW.Settings();
			if db then
				db.nextElitePos, db.nextCursedPos = nil, nil;
				LW.PlaceTimer();
			end
		end } });

	Section(g, "Pointer");
	CCheck(g, "Pointer", "pointer", "A 3D arrow turning toward the nearest guardian");
	local function Ptr() return Cfg().pointer; end
	CCheck(g, "Sleeping ones", "pointerAsleep", "It may point at a sleeping guardian", Ptr);
	CCheck(g, "Awake ones", "pointerAwake", "And at an awake one, as it moves", Ptr);
	CCheck(g, "Name", "pointerName", "The guardian's name under it", Ptr);
	CCheck(g, "Distance", "pointerDist", "How far it is, under that", Ptr);
	CCheck(g, "Bob", "pointerBob", "A gentle bob", Ptr);
	CCheck(g, "Lock it", "pointerLocked", "Can't be dragged, clicks pass through", Ptr);
	CChoice(g, "Arrow", "pointerStyle", { { "gold", "Gold", 60 }, { "steel", "Steel", 60 } }, Ptr);
	CStep(g, "Size", "pointerSize", 4, 32, 200, function(v) return string.format("%d", v); end, Ptr);
	CStep(g, "Opacity", "pointerAlpha", 0.05, 0.1, 1, Pct, Ptr);
	CStep(g, "Hidden within", "pointerHideYd", 1, 0, 60, function(v) return v <= 0 and "never" or Yd(v); end, Ptr);
	CColor(g, "Tint", "pointer");
	Actions(g, "Place", nil, { { "Put it back in its place", Put("pointerPos", function()
		if LW.PlacePointer then
			LW.PlacePointer();
		end
	end) } });

	-- the next guardian's marks on the ground (off by default, and not turned on by any all-on button)
	Section(g, "Next guardian marks");
	CCheck(g, "Where it comes", "band", "A mark where it will (or may) come");
	CStep(g, "Shown from", "bandSoon", 5, 5, 180, function(v) return string.format("%d sec before", v); end);
	CCheck(g, "Best spot", "best", "Where to stand for it to come nearest");
	CCheck(g, "Labels", "text", "Each mark's name and countdown");
	CCheck(g, "Explain them", "markExplain", "Under the label: how far it comes and why", function() return Cfg().text; end);
	CChoice(g, "Ring look", "markLook", { { "soft", "Soft", 70 }, { "sharp", "Sharp", 70 } });
	CCheck(g, "Edge arrows", "predArrow", "An arrow to a mark off the screen");
	CCheck(g, "Lair ring arcs", "arcs", "The lair ring, lit where it may come");
	CColor(g, "Best spot", "wait");
	Actions(g, "Learned", nil, { { "Forget the lair spots learned", function()
		local _, db = LW.Settings();
		if db then
			db.spots = {};
			LW.Print("forgot where lairs have come in every arena.");
		end
	end } });

	-- the arrival line (off by default, and not turned on by any all-on button)
	Section(g, "Arrival line");
	CCheck(g, "Line on the ground", "path", "Dots from you to a guardian that has just come");
	CCheck(g, "Edge arrow", "arrow", "An arrow to it while it's off the screen");
	CStep(g, "Shown for", "pathTime", 1, 3, 60, function(v) return string.format("%d sec at most", v); end);
	CStep(g, "Gone within", "pathStopYd", 1, 5, 80, Yd);
	CStep(g, "Dot spacing", "pathGap", 0.5, 1, 10, Yd);
	CStep(g, "Dot size", "pathSize", 0.05, 0.2, 2, Yd);
	CColor(g, "Colour", "path");

	PageColours(g);
	Text(g, "", nil, function()
		return "The rings round the guardians are shelved for now; their settings are kept for when they come back.";
	end, 30, true);

	Scrolls(g, -(H - TOP - 10 - 10), 6);
	table.insert(g.refreshers, function() Layout(g); end);
end

-- ─── the Arena page: what turns up in a run (portals, goblins, orbs, chests) and the pull back ──

-- Bosses: what's for one boss's mechanics (the Lich King's Frostfall first; more to come here).
local function BuildBosses()
	local g = Page("bosses");
	ui.bosses = g;
	-- the Lich King's Frostfall (Frostfall.lua)
	Section(g, "Lich King's Frostfall");
	Text(g, "", nil, function()
		return "On the Frozen Throne, each Frostfall meteor's spot marked so you see it from anywhere on the platform: a raid icon"
			.. " over it, a shaft of light up into the sky, the time to its impact, and an arrow at the screen's edge while it's off the"
			.. " screen. The spots and times come from the game's own telegraphs; the marks go when the boss dies."
			.. " /lairs frostfall shows the last ones.";
	end, 44, true);
	CCheck(g, "Mark them", "frostfall", "Each Frostfall meteor's spot while it's coming (Double Frostfall: one, then the other)");
	local function FFon() return Cfg().frostfall; end
	CCheck(g, "Raid icon", "frostfallIcon", "Over each spot", FFon);
	CIcon(g, "Which icon", "frostfallIconWhich", function() return Cfg().frostfall and Cfg().frostfallIcon; end);
	CStep(g, "Icon size", "frostfallIconSize", 2, 12, 64, function(v) return string.format("%d", v); end,
		function() return Cfg().frostfall and Cfg().frostfallIcon; end);
	CCheck(g, "Light shaft", "frostfallBeam", "A shaft of light from each spot up into the sky", FFon);
	CStep(g, "Shaft width", "frostfallBeamWidth", 1, 2, 16, Yd, function() return Cfg().frostfall and Cfg().frostfallBeam; end);
	CCheck(g, "Timer", "frostfallTimer", "The seconds to each impact, under its icon", FFon);
	CStep(g, "Text size", "frostfallTextSize", 1, 10, 40, function(v) return string.format("%d", v); end,
		function() return Cfg().frostfall and Cfg().frostfallTimer; end);
	CCheck(g, "Edge arrow", "frostfallArrow", "An arrow at the screen's edge to a spot off it", FFon);
	CColor(g, "Colour", "frostfall");

	PageColours(g);
	Scrolls(g, -(H - TOP - 10 - 10), 6);
	table.insert(g.refreshers, function() Layout(g); end); -- (1.29: missing since 1.28.15, its rows lay in a heap)
end

-- The Hero bar page (HeroBar.lua): every part of the bar, on four tabs as the original's (Bar,
-- Health & mana, Shields, Icons), and the game's frames it can hide.

-- These three can be off on the Game settings page too (GameUI.lua): a box here says so, and
-- taking it off brings the frame back from there as well.
function O.GameOff(setting)
	return LW.gameUI ~= nil and LW.gameUI.HeroOff(setting);
end
function O.GameBack(setting, hidden)
	if LW.gameUI and not hidden then
		LW.gameUI.HeroBack(setting);
	end
end

local BuildTargetBar;

-- The target bar's rows (on the Bars page, under its Target bar button), as the original's page:
-- its four tabs, every setting.
BuildTargetBar = function(g)
	local T = LW.targetBar;
	local HB = LW.heroBar;
	if not T then
		return;
	end
	local SUBS = { { "frame", "Bar", 50 }, { "health", "Health & mana", 104 }, { "text", "Name & numbers", 112 },
		{ "auras", "Debuffs & buffs", 112 } };
	ui.targetTab = ui.targetTab or "frame";
	local function Picked() return ui.barsTab == "target"; end
	Choice(g, "", Picked, SUBS, function() return ui.targetTab; end, function(v) ui.targetTab, g.offset = v, 0; end);
	local function S() return T.S() or {}; end
	local function Get(key) return function() return S()[key]; end; end
	local function Set(key) return function(v) S()[key] = v; end; end
	local tab = "frame";
	local function On(extra)
		local t = tab;
		return function()
			return ui.barsTab == "target" and ui.targetTab == t and (not extra or extra()) and true or false;
		end;
	end
	local function Is(key, v) return function() return S()[key] == v; end; end
	local function Yes(key) return function() return S()[key] and true or false; end; end
	local function Times(v) return string.format("%d%%", floor(v * 100 + 0.5)); end
	local function Count(v) return tostring(v); end
	local function NotNone() return S().text ~= "none"; end
	local function ByKind() return S().healthColor == "kind"; end
	local function TCheck(label, key, hint, when, set)
		return Check(g, label, On(when), Get(key), set or Set(key), hint, "targetBar." .. key);
	end
	local function TStep(label, key, step, lo, hi, fmt, when)
		return Stepper(g, label, On(when), Get(key), Set(key), step, lo, hi, fmt, "targetBar." .. key);
	end
	local function TChoice(label, key, choices, when, set)
		return Choice(g, label, On(when), choices, Get(key), set or Set(key), "targetBar." .. key);
	end
	local function TColor(label, key, when)
		return Color(g, label, On(when), function() return S()[key]; end, function() return T.Defaults()[key]; end, nil, "targetBar." .. key);
	end
	local SIDES = { { "above", "Above", 60 }, { "below", "Below", 60 } };
	local ALIGN = { { "left", "Left", 50 }, { "center", "Middle", 60 }, { "right", "Right", 50 } };

	tab = "frame";
	Section(g, "Target bar");
	TCheck("Show it", "on", "The enemy you target: its health, name, debuffs and buffs.");
	TCheck("Locked", "locked", "Unlock it to drag it; right-click it to lock it again.");
	TChoice("Place", "anchor", { { "screen", "Where you put it", 120 }, { "bar", "By the hero bar", 120 } });
	TChoice("Side", "side", { { "right", "Right", 54 }, { "left", "Left", 50 }, { "above", "Above", 56 }, { "below", "Below", 56 } },
		Is("anchor", "bar"));
	TStep("Gap", "gap", 1, 0, 200, Px, Is("anchor", "bar"));
	Text(g, "", On(function() return S().anchor == "bar" and not (HB and HB.S() and HB.S().on); end),
		function() return "The hero bar is off: it stays where you put it until the bar is on."; end, nil, true);
	TChoice("Look", "look", { { "subdued", "Subdued", 80 }, { "sleek", "Sleek", 70 }, { "bold", "Bold", 60 } }, nil,
		function(v) T.ApplyLook(v); end);
	Actions(g, "Position", On(), { { "Reset position", function()
		local d, s = T.Defaults(), S();
		s.anchor, s.point, s.rel, s.x, s.y = "screen", d.point, d.rel, d.x, d.y;
		Done();
	end } });
	-- the demo (shown even while it's off; your settings stay as they are); again to stop it
	local try = Row(g, "Try it", On());
	local test = Button(try, "Test", 80, 18, function() T.Test(); Done(); end);
	test:SetPoint("LEFT", try, "LEFT", CX, 0);
	try.button = test;
	ui.targetTest = test;
	table.insert(g.live, function() test.text:SetText(T.Testing() and "Stop test" or "Test"); end);

	Section(g, "Size");
	TStep("Width", "width", 10, 60, 700, Px);
	TStep("Height", "height", 1, 3, 60, Px);
	TStep("Scale", "scale", 0.05, 0.5, 3, Times);
	TStep("Opacity", "alpha", 0.05, 0.1, 1, Pct);

	Section(g, "Game frames");
	Check(g, "Hide enemy frame", On(), function() return HB and HB.S() and (HB.S().hideTarget or O.GameOff("hideTarget")); end,
		function(v) if HB and HB.S() then HB.S().hideTarget = v; HB.Park(); O.GameBack("hideTarget", v); end end,
		"The frame of the enemy you target.", "targetBar.hideTarget");

	Section(g, "Start over");
	Actions(g, "Target bar", On(), { { "Reset the target bar", function()
		Confirm("Every target bar setting goes back to its default, its place too. This can't be undone.",
			"Reset", function() T.Reset(); Done(); end);
	end } });
	Text(g, "/lairs target", On(), function() return "shows or hides it (lock, unlock, test, reset)"; end);

	tab = "health";
	Section(g, "Health");
	TChoice("Colour", "healthColor", { { "kind", "By kind", 70 }, { "health", "By health", 80 }, { "custom", "Your own", 80 } });
	TColor("Your colour", "healthRGB", Is("healthColor", "custom"));
	TColor("Enemies", "kindNormal", ByKind);
	TColor("Elites", "kindElite", ByKind);
	TColor("Guardians", "kindGuardian", ByKind);
	TColor("Bosses", "kindBoss", ByKind);
	TColor("Friends", "kindFriend", ByKind);
	TChoice("Bar", "texture", { { "shaded", "Shaded", 70 }, { "flat", "Flat", 60 } });
	TStep("Background", "bgAlpha", 0.05, 0, 1, Pct);
	TCheck("Border", "border", "A thin dark line round it, in the execute colour while in range.");
	TCheck("Gloss", "gloss", "Light along its top.");
	TCheck("Light sweep", "sheen", "A soft light runs across it now and then.");
	TCheck("Smooth", "smooth", "It slides to new values instead of jumping.");
	TCheck("Damage trail", "trail", "What a hit took lingers a moment, then drains away.");

	Section(g, "Execute range");
	TStep("Execute below", "execAt", 1, 0, 90, function(v) return v > 0 and string.format("%d%%", v) or "Off"; end);
	TColor("Execute colour", "execRGB", function() return (S().execAt or 0) > 0; end);

	Section(g, "Mana");
	TCheck("Show mana", "power", "Or rage, energy or runic power: a thin bar under its health.");
	TStep("Mana height", "powerHeight", 1, 1, 20, Px, Yes("power"));

	tab = "text";
	Section(g, "Health");
	TChoice("Numbers", "text", { { "none", "None", 50 }, { "percent", "%", 36 }, { "current", "Health", 60 },
		{ "both", "Health / max", 90 }, { "full", "All", 40 } });
	TChoice("Numbers at", "textPos", { { "center", "Middle", 60 }, { "left", "Left", 50 }, { "right", "Right", 50 } }, NotNone);
	TStep("Number size", "textSize", 1, 7, 24, Px, NotNone);
	Section(g, "Name");
	TCheck("Show name", "name", "Its name, and what it is: an elite, a guardian or a boss.");
	TChoice("Name at", "namePos", { { "above", "Above", 60 }, { "inside", "Inside", 60 }, { "below", "Below", 60 } }, Yes("name"));
	TStep("Name size", "nameSize", 1, 7, 24, Px, Yes("name"));
	TChoice("Name colour", "nameColor", { { "kind", "By kind", 70 }, { "white", "White", 60 } }, Yes("name"));
	TCheck("Its kind", "kindTag", "Elite, Guardian or Boss: on a row of its own, or after its name.", Yes("name"));
	local function Lined() return S().name and S().namePos ~= "inside"; end
	TChoice("Its kind at", "kindAt", { { "row", "Second row", 90 }, { "name", "By the name", 100 } },
		function() return Lined() and S().kindTag; end);
	TCheck("Its target", "tot", "Whom it's after, at the right of its name.");
	TChoice("Its target at", "totAt", { { "name", "Name's row", 90 }, { "row", "Second row", 90 }, { "auto", "Moves up if needed", 130 } },
		function() return Lined() and S().tot; end);
	TChoice("Target mark", "totMark", { { "sword", "Sword", 64 }, { "arrow", "Arrow", 60 }, { "word", "Word", 60 }, { "none", "None", 56 } },
		Yes("tot"));
	TCheck("Class colours", "totClass", "A teammate's name in their class's colour.", Yes("tot"));
	TCheck("Warn when it's you", "totYou", "\"You\" in the warning colour when it's after you.", Yes("tot"));
	TColor("Warning colour", "totYouRGB", function() return S().tot and S().totYou; end);
	Section(g, "Level");
	TCheck("Show level", "level", "Its level, with its name or by the bar.");
	TChoice("Level at", "levelPos", { { "name", "Before the name", 110 }, { "after", "After the name", 100 },
		{ "row", "Second row", 90 }, { "left", "Left", 50 }, { "inside", "Inside", 60 } }, Yes("level"));
	TStep("Level size", "levelSize", 1, 7, 24, Px, function()
		return S().level and ((S().levelPos ~= "name" and S().levelPos ~= "after") or not S().name);
	end);
	TColor("Level colour", "levelRGB", Yes("level"));

	tab = "auras";
	Section(g, "Debuffs");
	TCheck("Show debuffs", "debuffs", "What's on it, yours and your team's.");
	TStep("Most debuffs", "debuffsMax", 1, 1, 40, Count, Yes("debuffs"));
	TStep("Icon size", "debuffSize", 1, 8, 64, Px, Yes("debuffs"));
	TChoice("Side", "debuffSide", SIDES, Yes("debuffs"));
	TChoice("Line up", "debuffAlign", ALIGN, Yes("debuffs"));
	Section(g, "Buffs");
	TCheck("Show buffs", "buffs", "What helps it, when it has any.");
	TStep("Most buffs", "buffsMax", 1, 1, 32, Count, Yes("buffs"));
	TStep("Icon size", "buffSize", 1, 8, 64, Px, Yes("buffs"));
	TChoice("Side", "buffSide", SIDES, Yes("buffs"));
	TChoice("Line up", "buffAlign", ALIGN, Yes("buffs"));
	Section(g, "Both");
	TStep("Per row", "perRow", 1, 1, 40, Count);
	TStep("Gap", "auraGap", 1, 0, 20, Px);
	TCheck("Stacks", "stacks", "How many, on the icon.");
	TCheck("Seconds left", "timers", "Where the game tells it: a guardian's and a boss's, and any the client times.");
	TCheck("Time shade", "shade", "Dark over the time that's gone.");
	TCheck("Colour by type", "typeColor", "A debuff's edge by what takes it off: magic, curse, disease, poison.");
	TCheck("Tooltips", "tips", "What it is when you point at it.");
end

local function BuildHeroBar()
	local g = Page("herobar");
	ui.herobar = g;
	local HB = LW.heroBar;
	local SUBS = { { "bar", "Bar", 50 }, { "health", "Health & mana", 104 }, { "shields", "Shields", 64 }, { "xp", "Experience", 84 },
		{ "icons", "Icons", 50 } };
	ui.heroTab = ui.heroTab or "bar";
	local function S() return HB.S() or {}; end
	local function Get(key) return function() return S()[key]; end; end
	local function Set(key) return function(v) S()[key] = v; HB.dirty = true; end; end
	local tab = "bar";
	-- each row on its tab only (and its own `when`)
	local function On(extra)
		local t = tab;
		return function()
			return (ui.barsTab or "hero") == "hero" and ui.heroTab == t and (not extra or extra()) and true or false;
		end;
	end
	local function Is(key, v) return function() return S()[key] == v; end; end
	local function Yes(key) return function() return S()[key] and true or false; end; end
	local function Times(v) return string.format("%d%%", floor(v * 100 + 0.5)); end
	local function Count(v) return tostring(v); end
	local function NotNone() return S().text ~= "none"; end
	local function HCheck(label, key, hint, when, set)
		return Check(g, label, On(when), Get(key), set or Set(key), hint, "heroBar." .. key);
	end
	local function HStep(label, key, step, lo, hi, fmt, when)
		return Stepper(g, label, On(when), Get(key), Set(key), step, lo, hi, fmt, "heroBar." .. key);
	end
	local function HChoice(label, key, choices, when, set)
		return Choice(g, label, On(when), choices, Get(key), set or Set(key), "heroBar." .. key);
	end
	local function HColor(label, key, when)
		return Color(g, label, On(when), function() return S()[key]; end, function() return HB.Defaults()[key]; end, nil, "heroBar." .. key);
	end
	-- which bar (the original's Bars page: the hero bar and the target bar), then its own tabs
	ui.barsTab = ui.barsTab or "hero";
	Choice(g, "", nil, { { "hero", "Hero bar", 90 }, { "target", "Target bar", 96 } }, function() return ui.barsTab; end,
		function(v) ui.barsTab, g.offset = v, 0; end);
	local function HeroPicked() return (ui.barsTab or "hero") == "hero"; end
	Choice(g, "", HeroPicked, SUBS, function() return ui.heroTab; end, function(v) ui.heroTab, g.offset = v, 0; end);
	-- the page's heading: the bar picked
	table.insert(g.refreshers, function()
		if page ~= "herobar" then
			return;
		end
		if ui.barsTab == "target" then
			ui.pageIcon:SetTexture(ICONS.targetbar);
			ui.pageTitle:SetText("Target bar");
			ui.pageSub:SetText("The enemy you target: its health, name, debuffs and buffs on a bar of their own.");
		else
			ui.pageIcon:SetTexture(ICONS.herobar);
			ui.pageTitle:SetText("Hero bar");
			ui.pageSub:SetText("Your health, shields, mana, level and icons as a bar of your own; the game's frames it can hide.");
		end
	end);

	tab = "bar";
	Section(g, "Hero bar");
	HCheck("Show it", "on", "Your health, shields, mana and icons, where you want them.");
	HCheck("Locked", "locked", "Unlock it to drag it; right-click it to lock it again.");
	HChoice("Place", "anchor", { { "screen", "Where you put it", 120 }, { "hero", "Above your hero", 120 },
		{ "under", "Under your hero", 120 } });
	HStep("Height above you", "above", 0.2, 0, 8, Yd, Is("anchor", "hero"));
	HStep("Gap under you", "below", 1, 0, 200, Px, Is("anchor", "under"));
	HChoice("Look", "look", { { "subdued", "Subdued", 80 }, { "sleek", "Sleek", 70 }, { "bold", "Bold", 60 } }, nil,
		function(v) HB.ApplyLook(v); end);
	Actions(g, "Position", On(), { { "Reset position", function()
		local d, s = HB.Defaults(), S();
		s.anchor, s.point, s.rel, s.x, s.y = "screen", d.point, d.rel, d.x, d.y;
		Done();
	end } });
	-- the demo (shown even while it's off; your settings stay as they are); again to stop it
	local try = Row(g, "Try it", On());
	local test = Button(try, "Test", 80, 18, function() HB.Test(); Done(); end);
	test:SetPoint("LEFT", try, "LEFT", CX, 0);
	try.button = test;
	table.insert(g.live, function() test.text:SetText(HB.Testing() and "Stop test" or "Test"); end);

	Section(g, "Size");
	HStep("Width", "width", 10, 60, 700, Px);
	HStep("Height", "height", 1, 3, 60, Px);
	HStep("Scale", "scale", 0.05, 0.5, 3, Times);
	HStep("Opacity", "alpha", 0.05, 0.1, 1, Pct);
	HCheck("Fade when full", "fadeFull", "Fainter while your health is full and you have no shield.");
	HStep("Faded to", "fadeAlpha", 0.05, 0, 1, Pct, Yes("fadeFull"));

	Section(g, "Game frames");
	Check(g, "Hide your frame", On(), function() return S().hidePlayer or O.GameOff("hidePlayer"); end,
		function(v) S().hidePlayer = v; HB.Park(); O.GameBack("hidePlayer", v); end, "The game's player frame.", "heroBar.hidePlayer");
	-- the skill and jewelry icons under your frame: the game's own "build" part (AZS_SetHudShown)
	local function HasBuild() return HB.HasBuild(); end
	Check(g, "Hide your skill icons", On(HasBuild), function()
			return HasBuild() and not AZS_IsHudShown("build");
		end,
		function(v)
			-- (kept as ours too, put on again each session)
			S().hideBuild = v and true or false;
			if HasBuild() then
				AZS_SetHudShown("build", not v);
			end
		end, "The game's skill and jewelry icons under your frame (its build row).", "heroBar.hideBuild");
	Check(g, "Hide your buffs", On(), function() return S().hideBuffs or O.GameOff("hideBuffs"); end,
		function(v) S().hideBuffs = v; HB.Park(); O.GameBack("hideBuffs", v); end,
		"The game's buff icons by the minimap (the hero bar can show them instead).", "heroBar.hideBuffs");
	-- (the enemy's frame: on the target bar's page, the bar that takes its place; one box for it, as
	-- the original)
	Text(g, "/lairs what", On(), function() return "names the frame under the mouse, and what these hide"; end);

	Section(g, "Start over");
	Actions(g, "Hero bar", On(), { { "Reset the hero bar", function()
		Confirm("Every hero bar setting goes back to its default, its place too. This can't be undone.",
			"Reset", function() HB.Reset(); Done(); end);
	end } });
	Text(g, "/lairs bar", On(), function() return "shows or hides it (lock, unlock, test, reset, shield, xp)"; end);

	tab = "health";
	Section(g, "Health");
	HChoice("Colour", "healthColor", { { "health", "By health", 80 }, { "class", "Class", 60 }, { "custom", "Your own", 80 } });
	HColor("Your colour", "healthRGB", Is("healthColor", "custom"));
	HChoice("Bar", "texture", { { "shaded", "Shaded", 70 }, { "flat", "Flat", 60 } });
	HChoice("Fills from", "hpFrom", { { "left", "Left", 50 }, { "right", "Right", 50 } });
	HChoice("Numbers", "text", { { "none", "None", 50 }, { "percent", "%", 36 }, { "current", "Health", 60 },
		{ "both", "Health / max", 90 }, { "full", "All", 40 } });
	HCheck("Shield in the numbers", "textShield", "Health + shield: with Health / max, (health + shield) / max.", NotNone);
	HChoice("Numbers at", "textPos", { { "center", "Middle", 60 }, { "left", "Left", 50 }, { "right", "Right", 50 },
		{ "above", "Above", 56 } }, NotNone);
	HStep("Number size", "textSize", 1, 7, 24, Px, NotNone);
	HStep("Background", "bgAlpha", 0.05, 0, 1, Pct);
	HCheck("Border", "border", "A thin dark line round it, red and pulsing at low health.");
	HCheck("Gloss", "gloss", "Light along its top.");
	HCheck("Light sweep", "sheen", "A soft light runs across it now and then.");
	HCheck("Smooth", "smooth", "It slides to new values instead of jumping.");
	HCheck("Damage trail", "trail", "What a hit took lingers a moment, then drains away.");
	HStep("Warn below", "lowAt", 5, 0, 80, function(v) return v > 0 and string.format("%d%%", v) or "Off"; end);

	Section(g, "Mana");
	HCheck("Show mana", "power", "Or rage, or energy: a thin bar under your health.");
	HStep("Mana height", "powerHeight", 1, 1, 20, Px, Yes("power"));

	Section(g, "Level");
	HCheck("Show level", "level", "Your level in this run, by the bar.");
	HChoice("Level at", "levelPos", { { "left", "Left", 50 }, { "inside", "Inside", 60 }, { "above", "Above", 56 } }, Yes("level"));
	HStep("Level size", "levelSize", 1, 7, 24, Px, Yes("level"));
	HColor("Level colour", "levelRGB", Yes("level"));

	tab = "shields";
	Section(g, "Shields");
	HCheck("Show shields", "shield", "Laid over your health: past 100% another layer goes over the first.");
	HChoice("Shows", "shieldStyle", { { "amount", "How much", 80 }, { "marker", "That you have one", 130 } }, Yes("shield"));
	local function Amount() return S().shield and S().shieldStyle ~= "marker"; end
	HChoice("Fills from", "shieldFrom", { { "left", "Left", 50 }, { "right", "Right", 50 } }, Amount);
	HStep("Mark size", "shieldMark", 5, 5, 100, function(v) return string.format("%d%% of the bar", v); end,
		function() return S().shield and S().shieldStyle == "marker"; end);
	HChoice("Shield look", "shieldLook", { { "energy", "Energy", 70 }, { "flat", "Flat", 60 } }, Yes("shield"));
	HCheck("Light sweep", "shieldSheen", "A soft light runs across it now and then.",
		function() return S().shield and S().shieldLook == "energy"; end);
	HColor("First layer", "shield1", Yes("shield"));
	HColor("Second layer", "shield2", Amount);
	HColor("Third layer", "shield3", Amount);
	HStep("Shield opacity", "shieldAlpha", 0.05, 0.1, 1, Pct, Yes("shield"));
	HCheck("Shield number", "shieldText", "How much it holds, at the bar's end.", Yes("shield"));
	HCheck("Hits and breaks", "shieldFx", "A flicker when it's hit, a flash when it breaks.", Yes("shield"));
	HCheck("Bell shield", "bell", "A priest's Mythic set's bell shield: a gold band along the bar's lower part, as the game's own frame shows it.", Yes("shield"));
	HColor("Bell colour", "bellRGB", function() return S().shield and S().bell; end);

	-- the experience bar (1.35)
	tab = "xp";
	local XpOn = Yes("xp");
	local function Pct100(v) return string.format("%d%%", v); end
	local function XpText() return S().xp and S().xpText ~= "none"; end
	local function XColor(label, key, when)
		return Color(g, label, On(when), function() return S()[key]; end, function() return HB.Defaults()[key]; end,
			function() S().xpStyle = "custom"; HB.dirty = true; end, "heroBar." .. key);
	end
	local function OnBar() return S().xp and not S().xpDetach; end
	local function Own() return S().xp and S().xpDetach; end
	Section(g, "Experience bar");
	HCheck("Show it", "xp", "How far you are to your next level: on the hero bar, or on its own anywhere on the screen.");
	HChoice("Goes", "xpDetach", { { false, "On the hero bar", 116 }, { true, "On its own", 90 } }, XpOn,
		function(v)
			-- on its own: unlocked at first, so it can be placed
			S().xpDetach = v;
			S().xpLocked = not v;
			HB.dirty = true;
		end);
	HChoice("Where", "xpPos", { { "below", "Below", 60 }, { "above", "Above", 60 }, { "inside", "Inside the health", 120 } }, OnBar);
	HStep("Height", "xpHeight", 1, 1, 30, Px, XpOn);
	HStep("Gap", "xpGap", 1, 0, 20, Px, function() return OnBar() and S().xpPos ~= "inside"; end);
	HStep("Width", "xpWidth", 5, 10, 100, Pct100, OnBar);
	HChoice("Line up", "xpAlign", { { "left", "Left", 50 }, { "center", "Middle", 60 }, { "right", "Right", 50 } },
		function() return OnBar() and (S().xpWidth or 100) < 100; end);
	-- on its own: its own place, size and opacity
	HCheck("Locked", "xpLocked", "Unlock it to drag it anywhere; right-click it to lock it again. Edit mode moves it too.", Own);
	HStep("Its width", "xpBarWidth", 10, 40, 1600, Px, Own);
	HStep("Scale", "xpScale", 0.05, 0.5, 3, Times, Own);
	HStep("Opacity", "xpAlpha", 0.05, 0.1, 1, Pct, Own);
	Actions(g, "Its place", On(Own), { { "Reset position", function()
		HB.SaveXPPlace(nil);
		Done();
	end } });
	local xtry = Row(g, "Try it", On(XpOn));
	local xtest = Button(xtry, "Test", 80, 18, function() HB.Test(); Done(); end);
	xtest:SetPoint("LEFT", xtry, "LEFT", CX, 0);
	xtry.button = xtest;
	xtry.tip = "Runs the bar's demo: the experience fills and levels up.";
	table.insert(g.live, function() xtest.text:SetText(HB.Testing() and "Stop test" or "Test"); end);

	Section(g, "Look");
	HChoice("Colours", "xpStyle", { { "game", "Game", 56 }, { "gold", "Gold", 50 }, { "frost", "Frost", 52 },
		{ "fel", "Fel", 40 }, { "ember", "Ember", 58 }, { "mono", "Mono", 52 }, { "custom", "Own", 46 } }, XpOn,
		function(v)
			if v == "custom" then
				S().xpStyle = "custom";
				HB.dirty = true;
			else
				HB.ApplyXPStyle(v);
			end
		end);
	XColor("Fill", "xpRGB", XpOn);
	HCheck("Gradient", "xpGradient", "The fill turns from its colour to a second one as it grows.", XpOn);
	XColor("Fill's far end", "xpRGB2", function() return S().xp and S().xpGradient; end);
	HChoice("Bar", "xpTexture", { { "shaded", "Shaded", 70 }, { "flat", "Flat", 60 } }, XpOn);
	XColor("Background", "xpBgRGB", XpOn);
	HStep("Background opacity", "xpBgAlpha", 0.05, 0, 1, Pct, XpOn);
	HCheck("Border", "xpBorder", "A thin dark line round it.", XpOn);
	HStep("Marks", "xpTicks", 1, 0, 20, function(v) return v > 1 and string.format("%d parts", v) or "None"; end, XpOn);

	Section(g, "Numbers");
	HChoice("Show", "xpText", { { "none", "None", 50 }, { "percent", "%", 36 }, { "value", "XP / needed", 90 },
		{ "left", "To go", 54 }, { "both", "Both", 46 }, { "level", "Level + %", 76 } }, XpOn);
	HChoice("At", "xpTextPos", { { "on", "Middle", 60 }, { "left", "Left", 50 }, { "right", "Right", 50 },
		{ "outside", "Past its end", 90 }, { "above", "Above", 56 } }, XpText);
	HStep("Size", "xpTextSize", 1, 6, 24, Px, XpText);
	XColor("Colour", "xpTextRGB", XpText);

	Section(g, "Rate");
	local function Rate() return S().xp and S().xpRate ~= "none"; end
	HChoice("Show", "xpRate", { { "none", "None", 50 }, { "min", "Per minute", 84 }, { "sec", "Per second", 84 }, { "both", "Both", 46 } }, XpOn);
	HChoice("Over", "xpRateOver", { { "run", "The whole run", 104 }, { "recent", "The last minute", 116 } }, Rate);
	HChoice("At", "xpRatePos", { { "with", "With the numbers", 124 }, { "left", "Left", 50 }, { "right", "Right", 50 },
		{ "outside", "Past its end", 90 }, { "above", "Above", 56 }, { "below", "Below", 56 } }, Rate);
	Text(g, "", On(Rate), function() return "On the run's clock: pauses and the level-up cards don't count."; end, nil, true);

	Section(g, "Motion");
	HCheck("Smooth", "xpSmooth", "It slides to new values instead of jumping.", XpOn);
	HCheck("Light sweep", "xpSheen", "A soft light runs along the fill now and then.", XpOn);
	HCheck("Level-up flash", "xpFlash", "A flash along it each time you level up.", XpOn);
	HCheck("Level-ups waiting", "xpPending", "The level-ups you haven't picked yet, in gold beside it (+2).", XpOn);

	tab = "icons";
	Section(g, "Icons");
	HCheck("Skills", "skills", "Your spells, with their cooldowns from the game's spell list.");
	HCheck("Only on cooldown", "skillsCooling", "A skill shows from its cast until it's ready again.", Yes("skills"));
	HCheck("Jewelry", "jewelry", "What you wear, with its own clock where it has one.");
	HCheck("Buffs", "buffs", "What's on you, with the time left.");
	HStep("Most buffs", "buffsMax", 1, 1, 24, Count, Yes("buffs"));
	HChoice("Side", "iconSide", { { "below", "Below", 60 }, { "above", "Above", 60 } });
	HChoice("Rows", "iconRows", { { "each", "A row each", 90 }, { "one", "All in one", 90 } });
	HChoice("Line up", "iconAlign", { { "left", "Left", 50 }, { "center", "Middle", 60 }, { "right", "Right", 50 } });
	HStep("Icon size", "iconSize", 1, 10, 64, Px);
	HStep("Gap", "iconGap", 1, 0, 20, Px);
	HCheck("Cooldowns", "cooldowns", "When each comes back, on its icon. Off: just what you have.");
	HCheck("Cooldown shade", "sweep", "Dark over what's left of a cooldown.", Yes("cooldowns"));
	HCheck("Seconds left", "timers", nil, Yes("cooldowns"));
	HCheck("Glow when ready", "glow", nil, Yes("cooldowns"));
	HCheck("Grey while waiting", "grey", "A skill on cooldown in grey.", Yes("cooldowns"));

	-- which icons, class by class: pick a class and a group, and everything it can hold is listed
	local CLASSES = { "warrior", "paladin", "hunter", "rogue", "priest", "shaman", "mage", "warlock", "druid",
		"deathknight", "monk", "demonhunter" };
	local NAMES = { warrior = "Warrior", paladin = "Paladin", hunter = "Hunter", rogue = "Rogue", priest = "Priest", shaman = "Shaman",
		mage = "Mage", warlock = "Warlock", druid = "Druid", deathknight = "Death Knight", monk = "Monk", demonhunter = "Demon Hunter" };
	local GROUPS = { { "skills", "Skills", 56 }, { "jewelry", "Jewelry", 64 }, { "buffs", "Buffs", 50 } };
	-- (this game's jewelry has 78 different icons; and up to 40 more that have been on your bar)
	local ROWS = 120;
	local function Class() return ui.barClass or HB.Class() or "warrior"; end
	local function Group() return ui.barGroup or "skills"; end
	local kept, keptPass, keptClass, keptGroup;
	local function Items()
		local class, group, pass = Class(), Group(), Pass();
		if pass and keptPass == pass and keptClass == class and keptGroup == group then
			return kept;
		end
		local items = HB.Choices(class, group);
		kept, keptPass, keptClass, keptGroup = items, pass, class, group;
		return items;
	end
	local function IsOff(it) return it.e ~= nil and it.e.off == true; end
	local function All(off)
		local items = Items();
		for i = 1, getn(items) do
			HB.SetChoice(Class(), Group(), items[i], off);
		end
		Done();
	end
	Section(g, "Which icons");
	Choice(g, "Of", On(), GROUPS, Group, function(v) ui.barGroup = v; end);
	local classItems = {};
	for i = 1, getn(CLASSES) do
		table.insert(classItems, { CLASSES[i], NAMES[CLASSES[i]] });
	end
	local classRow = ListDrop(g, "Class", On(function() return Group() == "skills"; end), function() return classItems; end,
		Class, function(v) ui.barClass = v; end);
	ui.heroClassRow = classRow;
	Text(g, "", On(), function()
		local items, on = Items(), 0;
		for i = 1, getn(items) do
			if not IsOff(items[i]) then
				on = on + 1;
			end
		end
		if getn(items) == 0 then
			return "Nothing yet: what shows on your bar is listed here.";
		end
		return string.format("%d of %d shown", on, getn(items));
	end);
	Actions(g, "All of them", On(), { { "Show all", function() All(nil); end }, { "Hide all", function() All(true); end } });
	ui.heroPickRows = {};
	for i = 1, ROWS do
		local index = i;
		local row = Row(g, "", On(function() return Items()[index] ~= nil; end));
		local b = Button(row, "", 16, 16, function()
			local it = Items()[index];
			if it then
				HB.SetChoice(Class(), Group(), it, not IsOff(it));
				Done();
			end
		end);
		b:SetPoint("LEFT", row, "LEFT", CX, 0);
		local mark = Piece(b:CreateTexture(nil, "OVERLAY"));
		mark:SetVertexColor(0.75, 0.55, 1, 1);
		mark:SetWidth(8);
		mark:SetHeight(8);
		mark:SetPoint("CENTER", b, "CENTER", 0, 0);
		local icon = row:CreateTexture(nil, "ARTWORK");
		icon:SetWidth(16);
		icon:SetHeight(16);
		icon:SetPoint("LEFT", row, "LEFT", CX + 24, 0);
		local name = Label(row, "");
		name:SetPoint("LEFT", row, "LEFT", CX + 46, 0);
		row.box, row.mark, row.icon, row.name = b, mark, icon, name;
		table.insert(ui.heroPickRows, row);
		table.insert(g.refreshers, function()
			local it = Items()[index];
			if not it then
				return;
			end
			local off = IsOff(it);
			if off then
				mark:Hide();
			else
				mark:Show();
			end
			icon:SetTexture(it.icon);
			icon:SetVertexColor(1, 1, 1, off and 0.35 or 1);
			name:SetText(it.name);
			name:SetTextColor(off and 0.5 or 0.9, off and 0.5 or 0.9, off and 0.55 or 0.9);
		end);
	end
	-- something new on the bar while this is open: listed at once
	local seen = HB.seenV;
	table.insert(g.live, function()
		if HB.seenV ~= seen then
			seen = HB.seenV;
			Refresh();
		end
	end);
	tab = nil;
	BuildTargetBar(g);
	Scrolls(g, -(H - TOP - 10 - 10), 6);
	table.insert(g.refreshers, function() Layout(g); end);
end

local function BuildArena()
	local g = Page("arena");
	ui.arena = g;
	local function Put(key, place)
		return function()
			local _, db = LW.Settings();
			if db then
				db[key] = nil;
				if place then
					place();
				end
			end
		end;
	end

	-- the goblin portal (Portals.lua)
	Section(g, "Goblin portal");
	Text(g, "", nil, function()
		return "The goblin treasury's portal stays open 25 seconds. Its time left shows when it came while LairWatch watched"
			.. " (not after a /reload with it already open). There's no timer for the next portal: the game rolls whether one"
			.. " comes and when, so no timer could be exact. The rift crystals aren't marked by the game, so only how many are"
			.. " gathered shows (in the timers box).";
	end, 58, true);
	CCheck(g, "Ring on the ground", "portalRing", "Round the portal, its fill draining as the time runs out");
	local function Ring() return Cfg().portalRing; end
	CStep(g, "Ring size", "portalRingYd", 0.5, 1, 15, Yd, Ring);
	CStep(g, "Fill", "portalRingFill", 0.05, 0, 1, function(v) return v <= 0 and "none" or Pct(v); end, Ring);
	CCheck(g, "Time over it", "portalRingText", "The seconds left, over the portal", Ring);
	CCheck(g, "Timer", "portalTimer", "A movable timer for it");
	CCheck(g, "Arrow", "portalArrow", "A 3D arrow to it, over the timer (off: the timer alone)");
	local function PT() return Cfg().portalTimer or Cfg().portalArrow; end
	CCheck(g, "Rift portal too", "portalArrowRift", "The arrow points at the rift's open portal when no goblin portal stands", function() return Cfg().portalArrow; end);
	CCheck(g, "Heading", "portalLabel", "\"Goblin portal\" over the time", PT);
	CCheck(g, "Distance", "portalDist", "How far it is, under the time", PT);
	CChoice(g, "Arrow look", "portalStyle", { { "gold", "Gold", 60 }, { "steel", "Steel", 60 } }, function() return Cfg().portalArrow; end);
	CStep(g, "Arrow size", "portalSize", 4, 24, 200, function(v) return string.format("%d", v); end, function() return Cfg().portalArrow; end);
	CStep(g, "Text size", "portalTextSize", 1, 8, 48, function(v) return string.format("%d", v); end, PT);
	CStep(g, "Opacity", "portalAlpha", 0.05, 0.1, 1, Pct, PT);
	CCheck(g, "Lock it", "portalLocked", "Can't be dragged, clicks pass through", PT);
	CCheck(g, "Entry overlay", "goblinVeil", "The game's dark gold \"THE GOBLIN TREASURY\" screen as you step in (off: hidden)");
	CCheck(g, "Entry loading bar", "goblinVeilBar", "The loading bar as you step in, with or without the overlay (off: hidden)");
	CColor(g, "Colour", "portal");
	CColor(g, "Last seconds", "portalSoon");
	Actions(g, "Place", nil, { { "Put it back in its place", Put("portalPos", function()
		if LW.portals then
			LW.portals.Place();
		end
	end) } });

	-- teleport portals (Portals.lua)
	Section(g, "Teleport portals");
	Text(g, "", nil, function()
		return "A teleport portal (to a wing, or a tower's next floor) moves everyone about 42 seconds after it opens."
			.. " Each one open gets its own ring and time. Its time shows when it opened while LairWatch watched."
			.. " The last seconds and the timer's look are the goblin portal's.";
	end, 44, true);
	CCheck(g, "Ring on the ground", "teleRing", "Round each teleport portal, its fill draining to the move");
	local function TRing() return Cfg().teleRing; end
	CStep(g, "Ring size", "teleRingYd", 0.5, 1, 15, Yd, TRing);
	CStep(g, "Fill", "teleRingFill", 0.05, 0, 1, function(v) return v <= 0 and "none" or Pct(v); end, TRing);
	CCheck(g, "Time over it", "teleRingText", "The seconds until it moves you, over the portal", TRing);
	CCheck(g, "In the timer", "teleTimer", "The movable timer (and arrow) shows the soonest teleport portal when no goblin portal stands");
	CColor(g, "Colour", "teleport");

	-- the treasury's goblins (Goblins.lua)
	Section(g, "Treasury goblins");
	Text(g, "", nil, function()
		return "In the goblin treasury, a skull over every treasure goblin (drawn by LairWatch: the game's raid marks need"
			.. " a unit you can target, and there are only 8), or a ring under each. The timers box shows the goblins caught"
			.. " out of how many, and after each treasury what it came to.";
	end, 44, true);
	CCheck(g, "Mark the goblins", "goblinMark", "A mark on every treasure goblin while the treasury stands");
	local function GM() return Cfg().goblinMark; end
	CChoice(g, "Mark", "goblinMarkHow", { { "skull", "Skull", 60 }, { "ring", "Ring", 60 }, { "both", "Both", 60 } }, GM);
	CStep(g, "Skull size", "goblinMarkSize", 2, 12, 64, function(v) return string.format("%d", v); end,
		function() return Cfg().goblinMark and Cfg().goblinMarkHow ~= "ring"; end);
	CStep(g, "Ring size", "goblinRingYd", 0.5, 0.5, 6, Yd, function() return Cfg().goblinMark and Cfg().goblinMarkHow ~= "skull"; end);
	CStep(g, "Opacity", "goblinMarkAlpha", 0.05, 0.1, 1, Pct, GM);
	CStep(g, "Only when left", "goblinMarkLeft", 1, 0, 96, function(v) return v <= 0 and "always" or string.format("%d or fewer", v); end, GM);
	CCheck(g, "Bodyguards too", "goblinGuards", "A cross over each goblin bodyguard", GM);
	CCheck(g, "In the timer", "goblinArrow", "The movable timer (and arrow) points at the nearest goblin, with how many are left");
	CColor(g, "Colour", "goblin");
	CColor(g, "Bodyguards", "goblinGuard");

	-- the rift orbs (Orbs.lua)
	Section(g, "Rift orbs");
	Text(g, "", nil, function()
		return "The purple orbs elites and guardians drop, which fill the rift bar: a raid icon over each, a ring under each,"
			.. " or both. /lairs orbs tells what it has learned.";
	end, 30, true);
	CCheck(g, "Icon over each", "orbIcon", "A raid icon over every rift orb on the ground");
	local function OI() return Cfg().orbIcon; end
	CStep(g, "Which icon", "orbIconWhich", 1, 1, 8, function(v) return LW.orbs and LW.orbs.ICONS[v] or tostring(v); end, OI);
	CStep(g, "Icon size", "orbIconSize", 2, 12, 64, function(v) return string.format("%d", v); end, OI);
	CStep(g, "Icon opacity", "orbIconAlpha", 0.05, 0.1, 1, Pct, OI);
	CCheck(g, "Ring under each", "orbRing", "A ring on the ground under every rift orb");
	local function OR() return Cfg().orbRing; end
	CStep(g, "Ring size", "orbRingYd", 0.5, 0.5, 6, Yd, OR);
	CColor(g, "Ring colour", "orb");
	Text(g, "", nil, function() return "The sound as you pick orbs up is on the Sounds page."; end, nil, true);

	-- the chests (Chests.lua)
	Section(g, "Chests");
	Text(g, "", nil, function()
		return "The game gives each chest's exact place, so the rings sit right on them. A cursed chest crumbles 40 seconds"
			.. " after it comes (its time shows when it came while LairWatch watched). Caches and boss chests don't crumble, so"
			.. " they have no timer; after a victory the victory chests' claim time shows. There's no timer for the next chest:"
			.. " caches come sooner in a group and stop at three, and a cursed chest waits while a boss is up, so no timer could be exact.";
	end, 58, true);
	CCheck(g, "Cache rings", "chestCacheRing", "A ring round each cache");
	CCheck(g, "Cache arrow", "chestCacheArrow", "A movable 3D arrow to the nearest cache, with its price");
	CCheck(g, "Boss chest rings", "chestBossRing", "A ring round each boss chest");
	CCheck(g, "Boss chest arrow", "chestBossArrow", "A movable 3D arrow to the nearest boss chest");
	CCheck(g, "Victory claim timer", "chestBossTimer", "After a victory, the time left to claim the victory chests (movable)");
	CCheck(g, "Cursed chest ring", "chestCursedRing", "Round it, its fill draining as its 40 seconds run out");
	CCheck(g, "Cursed chest timer", "chestCursedTimer", "A movable timer for it");
	CCheck(g, "Cursed chest arrow", "chestCursedArrow", "A 3D arrow to it, over its timer (off: the timer alone)");
	local function CRing() local c = Cfg(); return c.chestCacheRing or c.chestBossRing or c.chestCursedRing; end
	local function CArrow() local c = Cfg(); return c.chestCacheArrow or c.chestBossArrow or c.chestCursedArrow; end
	local function CFrame() local c = Cfg(); return CArrow() or c.chestCursedTimer or c.chestBossTimer; end
	CStep(g, "Ring size", "chestRingYd", 0.5, 1, 10, Yd, CRing);
	CStep(g, "Fill", "chestRingFill", 0.05, 0, 1, function(v) return v <= 0 and "none" or Pct(v); end, CRing);
	CCheck(g, "Cursed chest's time over it", "chestRingText", "Its seconds left over its ring", function() return Cfg().chestCursedRing; end);
	CCheck(g, "Cache price over it", "chestCachePrice", "Each cache's price over its ring (the timers box shows it too)", function() return Cfg().chestCacheRing; end);
	CCheck(g, "Heading", "chestLabel", "The chest's name over its timer or arrow", CFrame);
	CCheck(g, "Distance", "chestDist", "How far it is, under that", CFrame);
	CChoice(g, "Arrow look", "chestStyle", { { "gold", "Gold", 60 }, { "steel", "Steel", 60 } }, CArrow);
	CStep(g, "Arrow size", "chestSize", 4, 24, 200, function(v) return string.format("%d", v); end, CArrow);
	CStep(g, "Text size", "chestTextSize", 1, 8, 48, function(v) return string.format("%d", v); end);
	CStep(g, "Opacity", "chestAlpha", 0.05, 0.1, 1, Pct, CFrame);
	CCheck(g, "Lock them", "chestLocked", "Can't be dragged, clicks pass through", CFrame);
	CColor(g, "Cache", "chestCache");
	CColor(g, "Boss chest", "chestBoss");
	CColor(g, "Cursed chest", "chestCursed");
	CColor(g, "Last seconds", "chestSoon");
	Actions(g, "Place", nil, { { "Put them back in their places", Put("chestPos", function()
		if LW.chests then
			LW.chests.Place();
		end
	end) } });

	-- the "enemies cannot reach you" warning (Reach.lua)
	Section(g, "Out of reach");
	Text(g, "", nil, function()
		return "When the game warns that the enemies can't reach you, a countdown to when it pulls you back (or down)."
			.. " The game pulls you 3 seconds of play after the warning (a pause holds it), so it counts down from 3."
			.. " /lairs pull tells how long your pulls took.";
	end, 44, true);
	CCheck(g, "Countdown", "reachTimer", "A countdown to the pull while the warning stands");
	local function RT() return Cfg().reachTimer; end
	CStep(g, "Pull after", "reachSecs", 0.5, 0, 30, function(v) return v <= 0 and "the game's 3 s" or string.format("%g s", v); end, RT);
	CStep(g, "Type size", "reachSize", 1, 12, 48, function(v) return string.format("%d", v); end, RT);

	PageColours(g);
	Scrolls(g, -(H - TOP - 10 - 10), 6);
	table.insert(g.refreshers, function() Layout(g); end);
end

-- ─── the Damage meter page: the damage log, the meter window and the splits window ───────────

local function BuildMeter()
	local g = Page("meter");
	ui.meter = g;

	-- the damage log (Collect.lua)
	Section(g, "Damage log");
	Text(g, "", nil, function()
		return "Every run's damage, healing, skills, hits, bosses, targets, build and the game's own lines, kept in a"
			.. " file apart from your settings. After a /reload or logging out, load WTF\\Account\\(your account)\\(realm)\\(character)\\SavedVariables\\"
			.. "LairWatch.lua into the LairWatch damage log page. /lairs dps shows what this run has so far.";
	end, 44, true);
	CCheck(g, "Record runs", "dpsCollect", "Keep each run for the damage log page (the newest 20 at most, for each character). When long runs fill the file, the oldest go first");
	local function DL() return Cfg().dpsCollect; end
	CStep(g, "Runs kept", "dpsRuns", 5, 5, LW.saved.MAX_RUNS, function(v) return string.format("%d", v); end, DL);
	CCheck(g, "Game's own lines", "dpsJournal", "Keep the game's lines of each run too, word for word, for anything not worked out yet", DL);
	CCheck(g, "Every hit", "dpsHits", "Keep every hit too, with buffs, debuffs, casts and blows taken, for the page's filters", DL);
	CStep(g, "For the newest", "dpsJournalRuns", 1, 1, LW.saved.MAX_DETAIL, function(v) return string.format(v == 1 and "%d run" or "%d runs", v); end,
		function() return Cfg().dpsCollect and (Cfg().dpsJournal or Cfg().dpsHits); end);
	Actions(g, "Clear", DL, { { "Forget every recorded run", function()
		if LW.collect then
			LW.collect.Clear();
		end
	end } });

	-- the meter window (Meter.lua)
	Section(g, "Damage meter");
	CCheck(g, "Meter window", "meterShow", "Damage, boss fights, healing and damage taken, from the damage log (/lairs meter)", DL);
	local function MW() return Cfg().dpsCollect and Cfg().meterShow; end
	CCheck(g, "Lock it", "meterLocked", "Can't be dragged (/lairs meter lock, /lairs meter unlock)", MW);
	CCheck(g, "Border", "meterBorder", "The border round the window", MW);
	CChoice(g, "Opens on", "meterTab", { { "damage", "Damage", 60 }, { "bosses", "Bosses", 55 }, { "healing", "Healing", 55 }, { "taken", "Taken", 50 }, { "overkill", "Overkill", 60 } }, MW);
	CChoice(g, "Pets, items", "meterPets", { { "pet", "By name", 70 }, { "spell", "By spell", 70 } }, MW);
	Text(g, "", MW, function()
		return "A pet's, summon's or item's damage is one line: named as the game's meter names it (Treant), or as the spell its hits come as (Force of Nature).";
	end, 30, true);
	CStep(g, "Lines", "meterRows", 1, 3, 20, function(v) return string.format("%d", v); end, MW);
	CStep(g, "Width", "meterWidth", 10, 220, 600, function(v) return string.format("%d", v); end, MW);
	CStep(g, "Size", "meterScale", 0.05, 0.5, 2, function(v) return string.format("%d%%", floor(v * 100 + 0.5)); end, MW);

	Scrolls(g, -(H - TOP - 10 - 10), 6);
	table.insert(g.refreshers, function() Layout(g); end);
end

-- ─── the window ──────────────────────────────────────────────────────────────────────────────

-- ─── search: any setting by its name, its section, its page or what its tip says ─────────────

-- Whether the search finds a row: one its page shows now, or would on its sub-tab (a page whose rows
-- say which they're on: Game settings).
local function Findable(row)
	if row.subTab then
		return not row.own or (row.own(nil) and true or false);
	end
	return not row.when or row.when(nil);
end

-- Every setting a page shows now, and every telegraph: what to look in and where it goes.
local function SearchIndex()
	local out = {};
	for _, p in ipairs(O.panels) do
		if p.name and HEADINGS_REF[p.name] then
			local section, pageTitle = nil, HEADINGS_REF[p.name][2];
			for _, row in ipairs(p.rows) do
				if row.section then
					section = row.tipTitle;
				elseif not row.noteOnly and row.label and Findable(row) then
					local label = row.label:GetText();
					if label and label ~= "" then
						local tip = row.tip;
						if type(tip) == "function" then
							tip = tip();
						end
						local under = row.subTab and (" > " .. row.subTab[2]) or "";
						table.insert(out, { text = label, where = pageTitle .. under .. (section and (" > " .. section) or ""), page = p.name,
							row = row, hay = string.lower(label .. " " .. (section or "") .. under .. " " .. pageTitle), tip = string.lower(tip or "") });
					end
				end
			end
		end
	end
	for _, class in ipairs(CLASSES) do
		for _, def in ipairs(PageDefs(class)) do
			table.insert(out, { text = def.name, where = "Telegraphs > " .. CLASS_NAMES[class], page = class, def = def,
				hay = string.lower(def.name .. " " .. CLASS_NAMES[class] .. " telegraph"), tip = string.lower(def.text or "") });
		end
	end
	return out;
end

-- The matches for `text`, best first: a name that starts with it, then one that has it, then its
-- section or page, then its tip. Each word typed must match.
function O.Search(text)
	text = string.lower(string.gsub(text or "", "^%s+", ""));
	if string.len(text) < 2 then
		return {};
	end
	local words = {};
	for w in string.gmatch(text, "%S+") do
		table.insert(words, w);
	end
	local found = {};
	for _, e in ipairs(SearchIndex()) do
		local score = 0;
		local name = string.lower(e.text);
		for _, w in ipairs(words) do
			if string.sub(name, 1, string.len(w)) == w then
				score = score + 30;
			elseif string.find(name, w, 1, true) then
				score = score + 20;
			elseif string.find(e.hay, w, 1, true) then
				score = score + 8;
			elseif string.find(e.tip, w, 1, true) then
				score = score + 3;
			else
				score = -1;
				break;
			end
		end
		if score > 0 then
			e.score = score;
			table.insert(found, e);
		end
	end
	table.sort(found, function(a, b)
		if a.score ~= b.score then
			return a.score > b.score;
		end
		return a.text < b.text;
	end);
	return found;
end

-- Goes to a match: its page, scrolled to its row (lit up for a moment), or its telegraph.
function O.Go(e)
	if not e then
		return;
	end
	ShowPage(e.page);
	if e.def then
		Select(e.def);
		return;
	end
	local panel = ui[e.page];
	if not (panel and e.row) then
		return;
	end
	if e.row.subTab and panel.PickSub then
		panel.PickSub(e.row.subTab[1]);
		Refresh();
	end
	panel.offset = 0;
	Layout(panel);
	local y = panel.top - (e.row.ly or panel.top);
	local most = max(0, (panel.total or 0) - (panel.top - Floor(panel)));
	panel.offset = max(0, min(most, y - 40));
	Layout(panel);
	O.flash = { row = e.row, untilT = GetTime() + 1.6 };
	if e.row.hl then
		e.row.hl:SetVertexColor(0.75, 0.55, 1, 0.22);
		e.row.hl:Show();
	end
end

local RESULTS = 9;
local function BuildSearch()
	local box = CreateFrame("EditBox", "LairWatchSearch", win);
	ui.search = box;
	if box.SetAutoFocus then
		box:SetAutoFocus(false);
	end
	if box.SetFontObject and GameFontHighlightSmall then
		box:SetFontObject(GameFontHighlightSmall);
	end
	box:SetWidth(200);
	box:SetHeight(22);
	box:SetBackdrop(FLAT);
	box:SetBackdropColor(0.03, 0.032, 0.045, 1);
	box:SetBackdropBorderColor(0.23, 0.24, 0.3, 1);
	if box.SetTextInsets then
		box:SetTextInsets(24, 8, 0, 0);
	end
	box.glass = box:CreateTexture(nil, "OVERLAY");
	box.glass:SetTexture("Interface\\Icons\\INV_Misc_Spyglass_02");
	box.glass:SetTexCoord(0.1, 0.9, 0.1, 0.9);
	box.glass:SetWidth(14);
	box.glass:SetHeight(14);
	box.glass:SetPoint("LEFT", box, "LEFT", 6, -1);
	box.glass:SetVertexColor(0.7, 0.7, 0.76, 1);
	box.hint = Label(box, "Search settings");
	box.hint:SetTextColor(0.45, 0.46, 0.53);
	box.hint:SetPoint("LEFT", box, "LEFT", 24, 0);
	local list = CreateFrame("Frame", nil, box);
	ui.results = list;
	list:SetBackdrop(FLAT);
	list:SetBackdropColor(0.06, 0.062, 0.08, 0.99);
	list:SetBackdropBorderColor(0.75, 0.55, 1, 1);
	list:SetFrameStrata("FULLSCREEN_DIALOG");
	list:SetWidth(320);
	list:SetPoint("TOPRIGHT", box, "BOTTOMRIGHT", 0, -2);
	list:Hide();
	list.items = {};
	for i = 1, RESULTS do
		local b = Button(list, "", 314, 32, function(self)
			box:SetText("");
			if box.ClearFocus then
				box:ClearFocus();
			end
			list:Hide();
			O.Go(self.entry);
		end);
		b:SetBackdropColor(0, 0, 0, 0);
		b:SetBackdropBorderColor(0, 0, 0, 0);
		b:SetPoint("TOPLEFT", list, "TOPLEFT", 3, -3 - (i - 1) * 32);
		b.text:ClearAllPoints();
		b.text:SetPoint("TOPLEFT", b, "TOPLEFT", 8, -4);
		b.where = Label(b, "");
		b.where:SetTextColor(0.5, 0.51, 0.58);
		b.where:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 8, 4);
		b:SetScript("OnEnter", function() b:SetBackdropColor(0.75, 0.55, 1, 0.16); end);
		b:SetScript("OnLeave", function() b:SetBackdropColor(0, 0, 0, 0); end);
		b:Hide();
		list.items[i] = b;
	end
	list.none = Label(list, "Nothing matches.");
	list.none:SetTextColor(0.5, 0.51, 0.58);
	list.none:SetPoint("TOPLEFT", list, "TOPLEFT", 11, -10);
	local function Fill()
		local text = box:GetText() or "";
		if text == "" then
			box.hint:Show();
		else
			box.hint:Hide();
		end
		local found = O.Search(text);
		ui.found = found;
		if string.len(string.gsub(text, "%s", "")) < 2 then
			list:Hide();
			return;
		end
		local n = min(RESULTS, getn(found));
		for i = 1, RESULTS do
			local b, e = list.items[i], found[i];
			if e then
				b.entry = e;
				b.text:SetText(e.text);
				b.where:SetText(e.where);
				b:Show();
			else
				b:Hide();
			end
		end
		if n == 0 then
			list.none:Show();
			list:SetHeight(32);
		else
			list.none:Hide();
			list:SetHeight(n * 32 + 6);
		end
		list:Show();
	end
	box:SetScript("OnTextChanged", Fill);
	box:SetScript("OnEnterPressed", function()
		local e = ui.found and ui.found[1];
		box:SetText("");
		if box.ClearFocus then
			box:ClearFocus();
		end
		list:Hide();
		O.Go(e);
	end);
	box:SetScript("OnEscapePressed", function()
		box:SetText("");
		if box.ClearFocus then
			box:ClearFocus();
		end
		list:Hide();
	end);
	box:SetScript("OnEditFocusGained", function() box:SetBackdropBorderColor(0.75, 0.55, 1, 1); end);
	box:SetScript("OnEditFocusLost", function() box:SetBackdropBorderColor(0.23, 0.24, 0.3, 1); end);
	return box;
end

local function BuildHeader()
	local icon = win:CreateTexture(nil, "ARTWORK");
	icon:SetTexture(ICONS.addon);
	icon:SetWidth(26);
	icon:SetHeight(26);
	icon:SetPoint("TOPLEFT", win, "TOPLEFT", 16, -13);
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
	local title = Label(win, "Lair Watch", "GameFontNormalLarge");
	title:SetTextColor(1, 1, 1);
	title:SetPoint("TOPLEFT", win, "TOPLEFT", 50, -13);
	local sub = Label(win, "");
	sub:SetTextColor(0.6, 0.6, 0.65);
	sub:SetPoint("TOPLEFT", win, "TOPLEFT", 50, -31);
	ui.close = Button(win, "x", 22, 22, function() win:Hide(); end);
	ui.close:SetPoint("TOPRIGHT", win, "TOPRIGHT", -12, -14);
	-- every telegraph off and on again
	ui.hideAll = Button(win, "", 96, 22, function()
		local sv = TeleSaved();
		sv.hidden = not sv.hidden;
		Refresh();
	end);
	ui.hideAll:SetPoint("RIGHT", ui.close, "LEFT", -6, 0);
	-- made-up lairs round you
	ui.preview = Button(win, "Preview lairs", 96, 22, function()
		if LW.StartTest and not (LW.state and LW.state.test) then
			LW.StartTest();
		elseif LW.EndTest then
			LW.EndTest();
		end
		Refresh();
	end);
	ui.preview:SetPoint("RIGHT", ui.hideAll, "LEFT", -6, 0);
	BuildSearch();
	ui.search:SetPoint("RIGHT", ui.preview, "LEFT", -12, 0);
	local rule = Rule(win, 0.1);
	rule:SetPoint("TOPLEFT", win, "TOPLEFT", 0, -48);
	rule:SetPoint("TOPRIGHT", win, "TOPRIGHT", 0, -48);
	-- the tabs' side apart from the page
	local side = Piece(win:CreateTexture(nil, "BACKGROUND"));
	side:SetVertexColor(1, 1, 1, 0.025);
	side:SetPoint("TOPLEFT", win, "TOPLEFT", 1, -49);
	side:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 1, 1);
	side:SetWidth(NAV_W + 12);

	-- the page's own heading, above its list
	ui.pageIcon = win:CreateTexture(nil, "ARTWORK");
	ui.pageIcon:SetWidth(32);
	ui.pageIcon:SetHeight(32);
	ui.pageIcon:SetPoint("TOPLEFT", win, "TOPLEFT", NAV_W + 18, -58);
	ui.pageTitle = Label(win, "", "GameFontNormalLarge");
	ui.pageTitle:SetPoint("TOPLEFT", win, "TOPLEFT", NAV_W + 58, -58);
	ui.pageSub = Label(win, "");
	ui.pageSub:SetTextColor(0.7, 0.7, 0.75);
	ui.pageSub:SetPoint("TOPLEFT", win, "TOPLEFT", NAV_W + 58, -77);
	ui.pageNote = Label(win, "");
	ui.pageNote:SetTextColor(1, 0.6, 0.2);
	ui.pageNote:SetPoint("TOPLEFT", win, "TOPLEFT", NAV_W + 58, -92);

	table.insert(refreshers, function()
		local sv = TeleSaved();
		local cfg = Cfg();
		ui.hideAll.text:SetText(sv.hidden and "Show all" or "Hide all");
		ui.preview.text:SetText((LW.state and LW.state.test) and "Stop preview" or "Preview lairs");
		local myClass = HeroClass();
		local text = myClass and string.format("Playing %s", CLASS_NAMES[myClass] or myClass) or "Your class isn't known yet";
		if cfg and not cfg.enabled then
			sub:SetText(text .. ". Lair Watch is off: turn it on on the General page.");
			sub:SetTextColor(1, 0.6, 0.2);
		elseif sv.hidden then
			sub:SetText(text .. ". Every telegraph is hidden: Show all brings them back.");
			sub:SetTextColor(1, 0.6, 0.2);
		else
			sub:SetText(text);
			sub:SetTextColor(0.6, 0.6, 0.65);
		end
	end);
end

-- ─── the Sounds page: a sound file of your own for any skill ─────────────────────────────────

local SOUND_ROWS = 32;  -- the most skills a class has (Monk)

local function BuildSounds()
	local g = Page("sounds");
	ui.sounds = g;
	local function S() return LW.Sounds; end
	local function SDB() return S().DB(); end

	Section(g, "Your sounds");
	Check(g, "Play my sounds", nil, function() return SDB().on; end, function(v) SDB().on = v and true or false; end,
		"The sounds you set below, as each skill goes off", "soundsOn");
	Choice(g, "Channel", nil, { { "Master", "Master", 70 }, { "SFX", "Effects", 70 }, { "Ambience", "Ambience", 80 }, { "Music", "Music", 64 } },
		function() return SDB().channel; end, function(v) SDB().channel = v; end, "soundChannel");
	Stepper(g, "Least gap", nil, function() return SDB().gap; end, function(v) SDB().gap = v; end, 0.05, 0, 2, Sec, "soundGap");
	Text(g, "", nil, function()
		return "Put sound files (.ogg, .mp3 or .wav) in Interface\\AddOns\\LairWatch\\Sounds, then type a file's name by its skill"
			.. " (or several split by commas: one is picked at random each time, never the same twice in a row)"
			.. " (a path with a folder in it, like Sound\\Spells\\..., plays a game sound). The channel's volume in the game's sound"
			.. " settings is its volume. The skill's own sound still plays too: an addon can't mute it.";
	end, 72, true);
	Text(g, "Set", nil, function()
		local n = S().Count();
		local last = S().last;
		local said = n == 0 and "No skill has a sound yet." or string.format("%d skill%s with a sound.", n, n == 1 and "" or "s");
		if last then
			said = said .. string.format(" Last played: %s%s.", S().NameOf(last.key or "?"), last.ok and "" or " (the game didn't take the file)");
		end
		return said;
	end);
	Actions(g, "Clear", nil, { { "Clear every skill's sound", function()
		Confirm("Every skill's sound file name is cleared. This can't be undone.", "Clear them all", function()
			S().ClearAll();
			Done();
		end);
	end } });

	-- the purple rift orbs: a sound as you pick them up (Orbs.lua)
	Section(g, "Rift orbs");
	CCheck(g, "Sound on pickup", "orbSound", "A sound as you pick up the purple rift orbs");
	local function OS() return Cfg().orbSound; end
	CChoice(g, "Play it", "orbSoundEach", { { false, "Once per handful", 120 }, { true, "For every orb", 110 } }, OS);
	local OSOUNDS = {};
	for _, s in ipairs(LW.orbs and LW.orbs.SOUNDS or {}) do
		table.insert(OSOUNDS, { s[1], s[2], s[1] == "ready" and 96 or (s[1] == "warning" and 100 or 70) });
	end
	CChoice(g, "Which sound", "orbSoundWhich", OSOUNDS, OS);
	local function Own() return Cfg().orbSound and Cfg().orbSoundWhich == "own"; end
	local orow = Row(g, "Your file", Own, 22);
	local obox = CreateFrame("EditBox", nil, orow);
	if obox.SetAutoFocus then
		obox:SetAutoFocus(false);
	end
	if obox.SetMaxLetters then
		obox:SetMaxLetters(255);
	end
	if obox.SetFontObject and GameFontHighlightSmall then
		obox:SetFontObject(GameFontHighlightSmall);
	end
	obox:SetWidth(230);
	obox:SetHeight(18);
	obox:SetPoint("LEFT", orow, "LEFT", CX, 0);
	obox:SetBackdrop(FLAT);
	obox:SetBackdropColor(0.05, 0.05, 0.08, 0.95);
	obox:SetBackdropBorderColor(0.23, 0.24, 0.3, 1);
	if obox.SetTextInsets then
		obox:SetTextInsets(5, 5, 0, 0);
	end
	local function OSave()
		if obox.dirty then
			obox.dirty = false;
			Cfg().orbSoundFile = obox:GetText() or "";
			Done();
		end
	end
	obox:SetScript("OnTextChanged", function() if obox.typing then obox.dirty = true; end end);
	obox:SetScript("OnEditFocusGained", function() obox.typing = true; obox:SetBackdropBorderColor(0.75, 0.55, 1, 1); end);
	obox:SetScript("OnEditFocusLost", function() obox.typing = false; obox:SetBackdropBorderColor(0.23, 0.24, 0.3, 1); OSave(); end);
	obox:SetScript("OnEnterPressed", function()
		if obox.ClearFocus then
			obox:ClearFocus();
		end
		obox.typing = false;
		OSave();
	end);
	obox:SetScript("OnEscapePressed", function()
		obox.dirty, obox.typing = false, false;
		obox:SetText(Cfg().orbSoundFile or "");
		if obox.ClearFocus then
			obox:ClearFocus();
		end
	end);
	orow.box, orow.key = obox, "orbSoundFile";
	ui.orbSoundBox = obox;
	table.insert(g.refreshers, function()
		if not obox.typing then
			obox:SetText(Cfg().orbSoundFile or "");
			obox.dirty = false;
		end
	end);
	local tryRow = Row(g, "Hear it", OS);
	local tryB = Button(tryRow, "Play", 60, 18, function() OSave(); if LW.orbs then LW.orbs.PlayPickup(); end end);
	tryB:SetPoint("LEFT", tryRow, "LEFT", CX, 0);
	ui.orbSoundPlay = tryB;

	-- one class at a time (yours first), its skills in the game's order
	Section(g, "Skills");
	local classRow = Row(g, "Class", nil, 22);
	local function Classes() return ClassOrder(); end
	local function Current()
		local list = Classes();
		for i = 1, getn(list) do
			if list[i] == ui.soundClass then
				return i, list;
			end
		end
		ui.soundClass = list[1];
		return 1, list;
	end
	local function Step(n)
		local i, list = Current();
		ui.soundClass = list[(i - 1 + n) % getn(list) + 1];
		Done();
		Layout(g);
	end
	classRow.prev = Button(classRow, "<", 20, 18, function() Step(-1); end);
	classRow.prev:SetPoint("LEFT", classRow, "LEFT", CX, 0);
	classRow.name = Label(classRow, "", "GameFontHighlight");
	classRow.name:SetPoint("LEFT", classRow, "LEFT", CX + 28, 0);
	classRow.name:SetWidth(150);
	classRow.next = Button(classRow, ">", 20, 18, function() Step(1); end);
	classRow.next:SetPoint("LEFT", classRow, "LEFT", CX + 182, 0);
	classRow.count = Label(classRow, "");
	classRow.count:SetTextColor(0.55, 0.55, 0.6);
	classRow.count:SetPoint("LEFT", classRow, "LEFT", CX + 212, 0);
	table.insert(g.refreshers, function()
		local _, list = Current();
		local class = ui.soundClass;
		local c = ClassColor(class);
		classRow.name:SetText(CLASS_NAMES[class] or class);
		classRow.name:SetTextColor(c[1], c[2], c[3]);
		local skills, n = S().Skills(class), 0;
		for i = 1, getn(skills) do
			if S().Get(skills[i][1]) then
				n = n + 1;
			end
		end
		classRow.count:SetText(string.format("%d skills, %d with a sound%s", getn(skills), n,
			class == HeroClass() and " · your class" or ""));
	end);
	ui.soundClassRow = classRow;

	ui.soundRows = {};
	local function SkillAt(i)
		Current();
		local skills = S().Skills(ui.soundClass);
		return skills[i];
	end
	for i = 1, SOUND_ROWS do
		local row = Row(g, "", function() return SkillAt(i) ~= nil; end, 22);
		row.icon = row:CreateTexture(nil, "ARTWORK");
		row.icon:SetWidth(16);
		row.icon:SetHeight(16);
		row.icon:SetPoint("LEFT", row, "LEFT", 0, 0);
		row.label:ClearAllPoints();
		row.label:SetPoint("LEFT", row, "LEFT", 22, 0);
		row.label:SetWidth(150);
		local box = CreateFrame("EditBox", nil, row);
		if box.SetAutoFocus then
			box:SetAutoFocus(false);
		end
		if box.SetMaxLetters then
			box:SetMaxLetters(255);
		end
		if box.SetFontObject and GameFontHighlightSmall then
			box:SetFontObject(GameFontHighlightSmall);
		end
		box:SetWidth(230);
		box:SetHeight(18);
		box:SetPoint("LEFT", row, "LEFT", 178, 0);
		box:SetBackdrop(FLAT);
		box:SetBackdropColor(0.05, 0.05, 0.08, 0.95);
		box:SetBackdropBorderColor(0.23, 0.24, 0.3, 1);
		if box.SetTextInsets then
			box:SetTextInsets(5, 5, 0, 0);
		end
		local function Save()
			local sk = SkillAt(i);
			if sk and box.dirty then
				box.dirty = false;
				S().Set(sk[1], box:GetText() or "");
				Done();
			end
		end
		box:SetScript("OnTextChanged", function() if box.typing then box.dirty = true; end end);
		box:SetScript("OnEditFocusGained", function() box.typing = true; box:SetBackdropBorderColor(0.75, 0.55, 1, 1); end);
		box:SetScript("OnEditFocusLost", function() box.typing = false; box:SetBackdropBorderColor(0.23, 0.24, 0.3, 1); Save(); end);
		box:SetScript("OnEnterPressed", function()
			if box.ClearFocus then
				box:ClearFocus();
			end
			box.typing = false;
			Save();
		end);
		box:SetScript("OnEscapePressed", function()
			box.dirty, box.typing = false, false;
			local sk = SkillAt(i);
			box:SetText(sk and S().Get(sk[1]) or "");
			if box.ClearFocus then
				box:ClearFocus();
			end
		end);
		box:EnableMouseWheel(true);
		box:SetScript("OnMouseWheel", function(_, delta) g.Scroll(delta); end);
		row.box = box;
		row.test = Button(row, "Test", 40, 18, function()
			Save();
			local sk = SkillAt(i);
			local file = sk and (box:GetText() or "");
			if file and file ~= "" then
				local ok = S().Play(sk[1], file, true);
				ui.soundSaid = ok and nil or "the game didn't play it";
				Done();
			end
		end);
		row.test:SetPoint("LEFT", row, "LEFT", 414, 0);
		row.clear = Button(row, "Clear", 44, 18, function()
			local sk = SkillAt(i);
			if sk then
				box.dirty, box.typing = false, false;
				S().Set(sk[1], "");
				Done();
			end
		end);
		row.clear:SetPoint("LEFT", row, "LEFT", 460, 0);
		row:EnableMouseWheel(true);
		row:SetScript("OnMouseWheel", function(_, delta) g.Scroll(delta); end);
		table.insert(g.refreshers, function()
			local sk = SkillAt(i);
			if not sk then
				return;
			end
			local has = S().Owned(sk[1]);
			row.label:SetText(sk[2]);
			if has then
				row.label:SetTextColor(0.4, 1, 0.4);
			else
				row.label:SetTextColor(0.8, 0.8, 0.85);
			end
			row.icon:SetTexture(sk[3] and ("Interface\\Icons\\" .. sk[3]) or ICONS.class);
			if not box.typing then
				box:SetText(S().Get(sk[1]) or "");
				box.dirty = false;
			end
		end);
		ui.soundRows[i] = row;
	end
	Scrolls(g, -(H - TOP - 10 - 10), 6);
	table.insert(g.refreshers, function() Layout(g); end);
end

-- ─── the Video per map page: the game's live video settings, set for one map (Video.lua) ───────

-- ─── map spots (Spots.lua, 1.36) ─────────────────────────────────────────────────────────────

-- A box to type in, one line or many (`h` over 24: many). get() gives its text; set(text) on Enter or a
-- click away.
local function Input(panel, label, when, get, set, width, h)
	local multi = h and h > 24;
	local row = Row(panel, label, when, h or 22);
	local box = CreateFrame("EditBox", nil, row);
	if box.SetAutoFocus then
		box:SetAutoFocus(false);
	end
	if box.SetMaxLetters then
		box:SetMaxLetters(multi and 0 or 60);
	end
	if multi and box.SetMultiLine then
		box:SetMultiLine(true);
	end
	if box.SetFontObject and GameFontHighlightSmall then
		box:SetFontObject(GameFontHighlightSmall);
	end
	box:SetWidth(width or 230);
	box:SetHeight((h or 22) - 4);
	box:SetPoint("TOPLEFT", row, "TOPLEFT", multi and 0 or CX, -2);
	box:SetBackdrop(FLAT);
	box:SetBackdropColor(0.05, 0.05, 0.08, 0.95);
	box:SetBackdropBorderColor(0.23, 0.24, 0.3, 1);
	if box.SetTextInsets then
		box:SetTextInsets(5, 5, multi and 4 or 0, multi and 4 or 0);
	end
	local function Save()
		if box.dirty then
			box.dirty = false;
			set(box:GetText() or "");
			Done();
		end
	end
	box:SetScript("OnTextChanged", function() if box.typing then box.dirty = true; end end);
	box:SetScript("OnEditFocusGained", function() box.typing = true; box:SetBackdropBorderColor(0.75, 0.55, 1, 1); end);
	box:SetScript("OnEditFocusLost", function() box.typing = false; box:SetBackdropBorderColor(0.23, 0.24, 0.3, 1); Save(); end);
	box:SetScript("OnEscapePressed", function()
		box.dirty = false;
		if box.ClearFocus then
			box:ClearFocus();
		end
	end);
	if not multi then
		box:SetScript("OnEnterPressed", function()
			if box.ClearFocus then
				box:ClearFocus();
			end
			box.typing = false;
			Save();
		end);
	end
	table.insert(panel.refreshers, function()
		if not box.typing then
			local t = get() or "";
			if box:GetText() ~= t then
				box:SetText(t);
			end
		end
	end);
	row.box = box;
	-- (a typed text: as if typed, then a click away)
	row.Type = function(text)
		box.typing = true;
		box:SetText(text);
		box.typing = false;
		box.dirty = true;
		Save();
	end;
	return row;
end
O.Input = Input;

-- The Speedrun page (1.36): the splits window, and map spots.
local function BuildSpots()
	local g = Page("speedrun");
	ui.speedrun = g;
	ui.spots = g;
	-- the splits window (Splits.lua; it times kills from the damage log)
	local function DL() return Cfg().dpsCollect; end
	Section(g, "Splits window");
	CCheck(g, "Splits window", "splitsShow", "Each boss's kill time against your best run, there from the start of the run (/lairs splits). Needs the damage log on (Damage meter page).", DL);
	local function SW() return Cfg().dpsCollect and Cfg().splitsShow; end
	CCheck(g, "Lock it", "splitsLocked", "Can't be dragged (/lairs splits lock, /lairs splits unlock)", SW);
	CCheck(g, "Border", "splitsBorder", "The border round the window", SW);
	CCheck(g, "Goblin portals", "splitsPortals", "A gold coin by each boss whose stretch had a goblin portal gone through (silver: one that closed untaken), your best run's by its times, and the count beside the title", SW);
	CStep(g, "Lines", "splitsRows", 1, 3, 20, function(v) return string.format("%d", v); end, SW);
	CStep(g, "Width", "splitsWidth", 10, 160, 500, function(v) return string.format("%d", v); end, SW);
	CStep(g, "Size", "splitsScale", 0.05, 0.5, 2, function(v) return string.format("%d%%", floor(v * 100 + 0.5)); end, SW);
	Text(g, "", function() return not DL(); end, function() return "|cff8c8c99The splits come from the damage log: turn it on on the Damage meter page.|r"; end);

	local SPT = LW.spots;
	local function Maps()
		-- the maps with spots, and the one you're on
		local out, seen = {}, {};
		local here = SPT.Here();
		if here then
			table.insert(out, here);
			seen[here] = true;
		end
		for _, m in ipairs(SPT.Maps()) do
			if not seen[m.key] then
				table.insert(out, m.key);
				seen[m.key] = true;
			end
		end
		return out;
	end
	local function MapKey()
		local maps = Maps();
		local k = ui.spotMap;
		for i = 1, getn(maps) do
			if maps[i] == k then
				return k, i, maps;
			end
		end
		return maps[1], 1, maps;
	end
	local function Sel()
		if not SPT.selected then
			return nil;
		end
		local s, key = SPT.Find(SPT.selected);
		if s and key == MapKey() then
			return s;
		end
		return nil;
	end
	local function HasSel() return Sel() ~= nil; end
	O.SpotSel = Sel;
	table.insert(g.live, function()
		SPT.editingAt = GetTime();
	end);

	Section(g, "Map spots");
	CCheck(g, "Show them", "spots", "Spots you marked where the horde funnels or bunches up, drawn on their map");
	local function On() return Cfg().spots ~= false; end
	CCheck(g, "Names", "spotsNames", "Each spot's name over it", On);
	CCheck(g, "Icons", "spotsIcons", "Its icon over it", On);
	CCheck(g, "Rings", "spotsRings", "A ring on the ground round it", On);
	CCheck(g, "Beams", "spotsBeams", "A beam of light up from it, seen from far off", On);
	CCheck(g, "Distance", "spotsDist", "How far each spot is from you, by its name (each spot can say otherwise)", On);
	CCheck(g, "Arrows", "spotsArrow", "An arrow at the screen's edge to each spot off the screen", On);
	local ICON_ITEMS = {};
	for _, k in ipairs(SPT.ICONS) do
		table.insert(ICON_ITEMS, { k, SPT.ICON_NAMES[k] });
	end
	ListDrop(g, "New spot's icon", On, function() return ICON_ITEMS; end, CGet("spotsIcon"), CSet("spotsIcon"), "spotsIcon");
	local sc = CColor(g, "Colour", "spot");
	sc.when = On;
	sc.tip = "Every spot's colour, but those you give a colour of their own";

	Section(g, "Look");
	CStep(g, "Shown within", "spotsView", 10, 10, 1000, Yd, On);
	CStep(g, "Ring size", "spotsRingYd", 0.5, 0.5, 30, Yd, On);
	CStep(g, "Ring fill", "spotsFill", 0.05, 0, 1, Pct, On);
	CStep(g, "Icon size", "spotsIconSize", 1, 8, 64, Px, On);
	CStep(g, "Icon height", "spotsIconUp", 0.5, 0, 20, Yd, On);
	CStep(g, "Name size", "spotsNameSize", 1, 8, 32, Px, On);
	CStep(g, "Beam width", "spotsBeamWidth", 0.5, 0.5, 10, Yd, On);
	CStep(g, "Opacity", "spotsAlpha", 0.05, 0.1, 1, Pct, On);

	Section(g, "Minimap");
	CCheck(g, "Pins", "spotsMinimap", "A pin on the minimap for each spot (the one you edit here, larger)", On);
	CCheck(g, "Keep at the edge", "spotsPinEdge", "Spots past the minimap's edge stay at its edge, faded", function() return On() and Cfg().spotsMinimap ~= false; end);
	CStep(g, "Pin size", "spotsPinSize", 1, 6, 32, Px, function() return On() and Cfg().spotsMinimap ~= false; end);
	CCheck(g, "Alt-click to mark", "spotsAltClick", "Alt-click the minimap to mark a spot there (at your height; nudge it here after)");

	Section(g, "Mark one");
	Actions(g, "Where you stand", nil, { { "Mark a spot here", function()
		local s, why = SPT.MarkHere();
		if s then
			ui.spotMap = SPT.Here();
			ui.spotFit = true;
		else
			LW.Print("can't mark a spot: " .. tostring(why) .. ".");
		end
		Done();
	end } });
	Text(g, "Key Bindings", nil, function() return "Lair Watch: mark a spot where you stand, remove the nearest, show or hide them"; end, nil, true);
	Text(g, "/lairs spot add", nil, function() return "marks one where you stand (with a name after it if you like); remove, list, maps, on, off"; end);

	-- ── the map: every spot of one map from above, to pick, drag, or add from scratch ──
	Section(g, "Edit");
	local mrow = Row(g, "Map", nil, 22);
	mrow.prev = Button(mrow, "<", 20, 18, function()
		local _, i, maps = MapKey();
		if getn(maps) > 0 then
			ui.spotMap, ui.spotFit = maps[(i - 2) % getn(maps) + 1], true;
		end
		Done();
	end);
	mrow.prev:SetPoint("LEFT", mrow, "LEFT", CX, 0);
	mrow.name = Label(mrow, "", "GameFontHighlight");
	mrow.name:SetPoint("LEFT", mrow, "LEFT", CX + 26, 0);
	mrow.name:SetWidth(190);
	mrow.name:SetJustifyH("LEFT");
	mrow.next = Button(mrow, ">", 20, 18, function()
		local _, i, maps = MapKey();
		if getn(maps) > 0 then
			ui.spotMap, ui.spotFit = maps[i % getn(maps) + 1], true;
		end
		Done();
	end);
	mrow.next:SetPoint("LEFT", mrow, "LEFT", CX + 220, 0);
	mrow.here = Button(mrow, "This map", 70, 18, function()
		ui.spotMap, ui.spotFit = SPT.Here(), true;
		Done();
	end);
	mrow.here:SetPoint("LEFT", mrow, "LEFT", CX + 246, 0);
	table.insert(g.refreshers, function()
		local k = MapKey();
		local n = k and getn(SPT.List(k)) or 0;
		mrow.name:SetText(k and (SPT.MapName(k) .. string.format("  |cffbf8cff(%d)|r", n)) or "|cff8c8c99No map yet: enter a run|r");
	end);

	local MH = 260;
	-- the part of the map on the page (it's cut as the page scrolls): its own units from its bottom, lo to hi
	local CL = { lo = 0, hi = MH };
	O.spotClip = CL;
	local crow = Row(g, "", function() return MapKey() ~= nil; end, MH + 8);
	local cv = CreateFrame("Frame", nil, crow);
	cv:SetPoint("TOPLEFT", crow, "TOPLEFT", 0, -4);
	cv:SetHeight(MH);
	cv:SetWidth(400);
	cv:SetBackdrop(FLAT);
	cv:SetBackdropColor(0.035, 0.04, 0.055, 1);
	cv:SetBackdropBorderColor(0.23, 0.24, 0.3, 1);
	cv:EnableMouse(true);
	cv:EnableMouseWheel(true);
	ui.spotCanvas = cv;
	-- (Layout: `cutTop` of the row above the page, `cutBot` below it; the map follows)
	crow.partial = function(cutTop, cutBot)
		local hi = MH - max(0, cutTop - 4);
		local lo = max(0, cutBot - 4);
		if CL.hi == hi and CL.lo == lo then
			return;
		end
		CL.hi, CL.lo = hi, lo;
		cv:ClearAllPoints();
		cv:SetPoint("TOPLEFT", crow, "TOPLEFT", 0, -(max(4, cutTop) - cutTop));
		if hi - lo >= 6 then
			cv:SetHeight(hi - lo);
			cv:Show();
			if crow.repaint then
				crow.repaint();
			end
		else
			cv:Hide();
		end
	end;
	local V = { cx = 0, cy = 0, ypp = 0.5 };   -- world x, y at its middle; yards a pixel
	O.spotView = V;
	local lines, marks, texts, tiles = {}, {}, {}, {};
	local function CW() return cv.w or 400; end
	local function Line(i)
		local t = lines[i];
		if not t then
			t = Piece(cv:CreateTexture(nil, "BORDER"));
			lines[i] = t;
		end
		return t;
	end
	local function Tile(i)
		local t = tiles[i];
		if not t then
			t = cv:CreateTexture(nil, "BACKGROUND");
			if t.SetDrawLayer then
				t:SetDrawLayer("BACKGROUND", 1);
			end
			tiles[i] = t;
		end
		return t;
	end
	local function Mark(i)
		local m = marks[i];
		if not m then
			m = CreateFrame("Frame", nil, cv);
			m:SetWidth(16);
			m:SetHeight(16);
			m.ring = m:CreateTexture(nil, "BACKGROUND");
			m.ring:SetTexture(ROUND);
			m.ring:SetPoint("CENTER", m, "CENTER", 0, 0);
			m.icon = m:CreateTexture(nil, "ARTWORK");
			m.icon:SetAllPoints(m);
			m.label = Label(m, "");
			m.label:SetPoint("TOP", m, "BOTTOM", 0, -1);
			marks[i] = m;
		end
		return m;
	end
	local function Txt(i)
		local t = texts[i];
		if not t then
			t = Label(cv, "");
			texts[i] = t;
		end
		return t;
	end
	-- world to the map's own units (from its bottom left), and back; north is up
	local function ToCv(x, y)
		return CW() / 2 - (y - V.cy) / V.ypp, MH / 2 + (x - V.cx) / V.ypp;
	end
	local function FromCv(lx, ly)
		return V.cx + (ly - MH / 2) * V.ypp, V.cy - (lx - CW() / 2) * V.ypp;
	end
	O.SpotToCv, O.SpotFromCv = ToCv, FromCv;
	-- The game's world map of this map, under it all: its 12 pieces placed in the world as learnt
	-- (Spots.lua: SP.LearnFrame), each cut to the frame (the game draws no part of a texture outside
	-- its frame for it).
	local function PaintTiles(key)
		local n = 0;
		local f = key and SPT.Frame0(key);
		for _, tl in ipairs(SPT.Tiles(f)) do
			local l, top = ToCv(tl.x0, tl.y0);
			local r, bot = ToCv(tl.x1, tl.y1);
			local cl, cr, ct, cb = max(0, l), min(CW(), r), min(CL.hi, top), max(CL.lo, bot);
			if cr > cl + 0.5 and ct > cb + 0.5 then
				n = n + 1;
				local t = Tile(n);
				t:SetTexture(tl.path);
				t:SetTexCoord((cl - l) / (r - l), (cr - l) / (r - l), (top - ct) / (top - bot), (top - cb) / (top - bot));
				t:ClearAllPoints();
				t:SetPoint("BOTTOMLEFT", cv, "BOTTOMLEFT", cl, cb - CL.lo);
				t:SetWidth(cr - cl);
				t:SetHeight(ct - cb);
				t:SetVertexColor(0.8, 0.8, 0.8, 1);
				t.tile = tl;
				t:Show();
			end
		end
		for i = n + 1, getn(tiles) do
			tiles[i]:Hide();
			tiles[i].tile = nil;
		end
		ui.spotTiles = n;
		return f ~= nil;
	end
	-- the whole map's spots in view (and you, on it), at least 60 yd across
	local function Fit()
		local key = MapKey();
		local xs, ys = {}, {};
		for _, s in ipairs(key and SPT.List(key) or {}) do
			table.insert(xs, s.x);
			table.insert(ys, s.y);
		end
		local hx, hy = SPT.Hero();
		if hx and key == SPT.Here() then
			table.insert(xs, hx);
			table.insert(ys, hy);
		end
		-- with no spots, the whole of the game's map
		local f = key and SPT.Frame0(key);
		if getn(xs) == 0 and f then
			xs = { f.top, f.top - f.height };
			ys = { f.left, f.left - f.width };
		end
		if getn(xs) == 0 then
			return;
		end
		local x0, x1, y0, y1 = xs[1], xs[1], ys[1], ys[1];
		for i = 2, getn(xs) do
			x0, x1, y0, y1 = min(x0, xs[i]), max(x1, xs[i]), min(y0, ys[i]), max(y1, ys[i]);
		end
		V.cx, V.cy = (x0 + x1) / 2, (y0 + y1) / 2;
		V.ypp = max(60 / min(CW(), MH), (x1 - x0 + 30) / MH, (y1 - y0 + 30) / CW());
	end
	O.SpotFit = Fit;
	local function Paint()
		local w = max(300, g.wide - 30 + DW());
		if cv.w ~= w then
			cv:SetWidth(w);
			cv.w = w;
		end
		-- a map first shown here (or its game map first known): the whole of it, centred
		local k0 = MapKey();
		local fr0 = k0 and SPT.Frame0(k0);
		if V.key ~= k0 or (fr0 and not V.framed) then
			V.key, V.framed = k0, fr0 and true or false;
			ui.spotFit = false;
			if fr0 then
				V.cx, V.cy = fr0.top - fr0.height / 2, fr0.left - fr0.width / 2;
				V.ypp = max(fr0.height / MH, fr0.width / CW());
			else
				Fit();
			end
		elseif ui.spotFit then
			ui.spotFit = false;
			Fit();
		end
		local w = max(300, g.wide - 30 + DW());
		if cv.w ~= w then
			cv:SetWidth(w);
			cv.w = w;
		end
		local key = MapKey();
		local hasMap = PaintTiles(key);
		-- the grid: lines every so many yards (10, 25, 50, 100...), as the zoom has it
		local span = V.ypp * 60;
		local stepYd = 10;
		for _, st in ipairs({ 10, 25, 50, 100, 250, 500, 1000 }) do
			stepYd = st;
			if st >= span then
				break;
			end
		end
		local nl, nt = 0, 0;
		local x0w, y0w = FromCv(0, 0);
		local x1w, y1w = FromCv(CW(), MH);
		for gx = math.ceil(x0w / stepYd) * stepYd, x1w, stepYd do
			local _, ly = ToCv(gx, V.cy);
			if ly >= CL.lo + 1 and ly <= CL.hi - 1 then
			nl = nl + 1;
			local t = Line(nl);
			t:ClearAllPoints();
			t:SetPoint("BOTTOMLEFT", cv, "BOTTOMLEFT", 1, ly - CL.lo);
			t:SetWidth(CW() - 2);
			t:SetHeight(1);
			t:SetVertexColor(1, 1, 1, hasMap and 0.04 or 0.06);
			t:Show();
			end
		end
		for gy = math.ceil(y1w / stepYd) * stepYd, y0w, stepYd do
			local lx = ToCv(V.cx, gy);
			nl = nl + 1;
			local t = Line(nl);
			t:ClearAllPoints();
			t:SetPoint("BOTTOMLEFT", cv, "BOTTOMLEFT", lx, 1);
			t:SetWidth(1);
			t:SetHeight(max(1, CL.hi - CL.lo - 2));
			t:SetVertexColor(1, 1, 1, hasMap and 0.04 or 0.06);
			t:Show();
		end
		for i = nl + 1, getn(lines) do
			lines[i]:Hide();
		end
		nt = nt + 1;
		local sc = Txt(nt);
		sc:ClearAllPoints();
		sc:SetPoint("BOTTOMLEFT", cv, "BOTTOMLEFT", 6, 4);
		sc:SetText(string.format("|cff8c8c99grid %d yd|r", stepYd));
		sc:Show();
		nt = nt + 1;
		local nn = Txt(nt);
		nn:ClearAllPoints();
		nn:SetPoint("TOP", cv, "TOP", 0, -4);
		nn:SetText("|cffbf8cffN|r");
		nn:Show();
		if not hasMap then
			nt = nt + 1;
			local nm = Txt(nt);
			nm:ClearAllPoints();
			nm:SetPoint("BOTTOMRIGHT", cv, "BOTTOMRIGHT", -6, 4);
			nm:SetText("|cff8c8c99The game's map shows here once you've stood on this map|r");
			nm:Show();
		end
		if ui.spotAdd then
			nt = nt + 1;
			local hint = Txt(nt);
			hint:ClearAllPoints();
			hint:SetPoint("TOPLEFT", cv, "TOPLEFT", 6, -4);
			hint:SetText("|cffffd24dClick where the new spot goes (right-click: cancel)|r");
			hint:Show();
		end
		for i = nt + 1, getn(texts) do
			texts[i]:Hide();
		end
		-- the spots, and you on this map
		local n = 0;
		local sel = Sel();
		for _, s in ipairs(key and SPT.List(key) or {}) do
			local lx, ly = ToCv(s.x, s.y);
			-- (room under it for its name when the map is cut at the page's foot)
			if lx >= 4 and lx <= CW() - 4 and ly >= CL.lo + (CL.lo > 0 and 20 or 4) and ly <= CL.hi - 4 then
				n = n + 1;
				local m = Mark(n);
				m.spot = s;
				local big = sel == s;
				local sz = big and 22 or 16;
				m:SetWidth(sz);
				m:SetHeight(sz);
				m:ClearAllPoints();
				m:SetPoint("CENTER", cv, "BOTTOMLEFT", lx, ly - CL.lo);
				m.icon:SetTexture(SPT.IconPath(s.icon or "skull") or SOLID);
				local c = SPT.Color(s);
				-- its ring at its own size, when that's more than a few pixels
				local rp = max(sz + 6, 2 * SPT.Radius(s) / V.ypp);
				m.ring:SetWidth(rp);
				m.ring:SetHeight(rp);
				m.ring:SetVertexColor(c[1], c[2], c[3], big and 0.55 or 0.3);
				m.label:SetText(s.name or "");
				m.label:SetTextColor(big and 1 or 0.8, big and 0.85 or 0.8, big and 0.4 or 0.85);
				m:SetAlpha(s.on == false and 0.4 or 1);
				m:Show();
			end
		end
		for i = n + 1, getn(marks) do
			marks[i]:Hide();
			marks[i].spot = nil;
		end
		if not cv.you then
			cv.you = cv:CreateTexture(nil, "OVERLAY");
			cv.you:SetTexture("Interface\\Minimap\\MinimapArrow");
			cv.you:SetWidth(20);
			cv.you:SetHeight(20);
		end
		local hx, hy = SPT.Hero();
		local yx, yy;
		if hx and key == SPT.Here() then
			yx, yy = ToCv(hx, hy);
		end
		if yx and yx >= 4 and yx <= CW() - 4 and yy >= CL.lo + 4 and yy <= CL.hi - 4 then
			cv.you:ClearAllPoints();
			cv.you:SetPoint("CENTER", cv, "BOTTOMLEFT", yx, yy - CL.lo);
			cv.you:Show();
		else
			cv.you:Hide();
		end
	end
	table.insert(g.refreshers, Paint);
	table.insert(g.live, Paint);
	crow.repaint = Paint;
	-- the mouse: a press on a spot picks it (and drags it); elsewhere it drags the map; in add mode it
	-- adds a spot there. Local units, from the map's bottom left.
	local function Hit(lx, ly)
		local best, bd;
		for _, m in ipairs(marks) do
			if m.spot and m.shown ~= false then
				local sx, sy = ToCv(m.spot.x, m.spot.y);
				local d = math.sqrt((sx - lx) ^ 2 + (sy - ly) ^ 2);
				if d <= 11 and (not bd or d < bd) then
					best, bd = m.spot, d;
				end
			end
		end
		return best;
	end
	function O.SpotPress(lx, ly, button)
		local key = MapKey();
		if not key then
			return;
		end
		if button == "RightButton" then
			ui.spotAdd = false;
			Done();
			return;
		end
		if ui.spotAdd then
			local x, y = FromCv(lx, ly);
			-- its height: yours on this map, else the spots' there, else 0
			local z;
			local hx, hy, hz = SPT.Hero();
			if hx and key == SPT.Here() then
				z = hz;
			else
				local list, sum = SPT.List(key), 0;
				for _, s in ipairs(list) do
					sum = sum + (tonumber(s.z) or 0);
				end
				z = getn(list) > 0 and sum / getn(list) or 0;
			end
			local s = SPT.Add(key, x, y, z);
			if s then
				SPT.selected = s.id;
			end
			ui.spotAdd = false;
			Done();
			return;
		end
		local s = Hit(lx, ly);
		if s then
			SPT.selected = s.id;
			cv.drag = { spot = s, lx = lx, ly = ly, x = s.x, y = s.y, moved = false };
		else
			cv.drag = { pan = true, lx = lx, ly = ly, cx = V.cx, cy = V.cy };
		end
		Done();
	end
	function O.SpotMove(lx, ly)
		local d = cv.drag;
		if not d then
			return;
		end
		if d.spot then
			if math.abs(lx - d.lx) + math.abs(ly - d.ly) >= 3 then
				d.moved = true;
			end
			if d.moved then
				d.spot.x = d.x + (ly - d.ly) * V.ypp;
				d.spot.y = d.y - (lx - d.lx) * V.ypp;
			end
		else
			V.cx = d.cx - (ly - d.ly) * V.ypp;
			V.cy = d.cy + (lx - d.lx) * V.ypp;
		end
		Paint();
	end
	function O.SpotRelease()
		cv.drag = nil;
		Done();
	end
	function O.SpotZoom(delta, lx, ly)
		lx, ly = lx or CW() / 2, ly or MH / 2;
		local x, y = FromCv(lx, ly);
		V.ypp = max(0.02, min(20, V.ypp * (delta > 0 and 0.8 or 1.25)));
		-- the point under the cursor stays there
		local x2, y2 = FromCv(lx, ly);
		V.cx, V.cy = V.cx + (x - x2), V.cy + (y - y2);
		Paint();
	end
	local function Local()
		local x, y = GetCursorPosition();
		local sc = (cv.GetEffectiveScale and cv:GetEffectiveScale()) or 1;
		local left = cv:GetLeft() or 0;
		local bottom = cv.GetBottom and cv:GetBottom() or ((cv:GetTop() or 0) - (CL.hi - CL.lo));
		return x / sc - left, y / sc - bottom + CL.lo;
	end
	cv:SetScript("OnMouseDown", function(_, button)
		local lx, ly = Local();
		O.SpotPress(lx, ly, button);
		if cv.drag then
			cv:SetScript("OnUpdate", function()
				O.SpotMove(Local());
			end);
		end
	end);
	cv:SetScript("OnMouseUp", function()
		cv:SetScript("OnUpdate", nil);
		if cv.drag then
			O.SpotRelease();
		end
	end);
	-- the wheel scrolls the page as over any other row (1.36.03: it caught the page's scrolling); with Ctrl
	-- held it zooms the map
	cv:SetScript("OnMouseWheel", function(_, delta)
		if IsControlKeyDown and IsControlKeyDown() then
			local lx, ly = Local();
			O.SpotZoom(delta, lx, ly);
		elseif g.Scroll then
			g.Scroll(delta);
		end
	end);
	cv:SetScript("OnHide", function()
		cv:SetScript("OnUpdate", nil);
		cv.drag = nil;
		ui.spotAdd = false;
	end);
	-- under it: add from scratch, fit, zoom
	local brow = Row(g, "", function() return MapKey() ~= nil; end, 22);
	brow.add = Button(brow, "Add on the map", 110, 18, function()
		ui.spotAdd = not ui.spotAdd;
		Done();
	end);
	brow.add:SetPoint("LEFT", brow, "LEFT", 0, 0);
	brow.fit = Button(brow, "Fit", 40, 18, function() Fit(); Done(); end);
	brow.fit:SetPoint("LEFT", brow.add, "RIGHT", 6, 0);
	brow.whole = Button(brow, "Whole map", 76, 18, function()
		local f = SPT.Frame0(MapKey());
		if f then
			V.cx, V.cy = f.top - f.height / 2, f.left - f.width / 2;
			V.ypp = max(f.height / MH, f.width / CW());
		else
			Fit();
		end
		Done();
	end);
	brow.whole:SetPoint("LEFT", brow.fit, "RIGHT", 2, 0);
	brow.zin = Button(brow, "+", 22, 18, function() O.SpotZoom(1); end);
	brow.zin:SetPoint("LEFT", brow.whole, "RIGHT", 6, 0);
	brow.zout = Button(brow, "-", 22, 18, function() O.SpotZoom(-1); end);
	brow.zout:SetPoint("LEFT", brow.zin, "RIGHT", 2, 0);
	brow.all = Button(brow, "Show all", 70, 18, function()
		for _, s in ipairs(SPT.List(MapKey())) do
			s.on = true;
		end
		Done();
	end);
	brow.all:SetPoint("LEFT", brow.zout, "RIGHT", 12, 0);
	brow.none = Button(brow, "Hide all", 64, 18, function()
		for _, s in ipairs(SPT.List(MapKey())) do
			s.on = false;
		end
		Done();
	end);
	brow.none:SetPoint("LEFT", brow.all, "RIGHT", 2, 0);
	table.insert(g.refreshers, function()
		SetActive(brow.add, ui.spotAdd and true or false);
	end);
	ui.spotButtons = brow;
	Text(g, "", function() return MapKey() ~= nil; end, function()
		return "|cff8c8c99Click a spot to edit or drag it. Drag the map to look round; Ctrl and the wheel zoom.|r";
	end);

	-- the spot picked: < its name >, everything about it
	local prow = Row(g, "Spot", function() return MapKey() ~= nil and getn(SPT.List(MapKey())) > 0; end, 22);
	local function Step(n)
		local list = SPT.List(MapKey());
		if getn(list) == 0 then
			return;
		end
		local i = 0;
		for k, s in ipairs(list) do
			if s.id == SPT.selected then
				i = k;
			end
		end
		i = (i - 1 + n) % getn(list) + 1;
		SPT.selected = list[i].id;
		Done();
	end
	prow.prev = Button(prow, "<", 20, 18, function() Step(-1); end);
	prow.prev:SetPoint("LEFT", prow, "LEFT", CX, 0);
	prow.name = Label(prow, "", "GameFontHighlight");
	prow.name:SetPoint("LEFT", prow, "LEFT", CX + 26, 0);
	prow.name:SetWidth(260);
	prow.name:SetJustifyH("LEFT");
	prow.next = Button(prow, ">", 20, 18, function() Step(1); end);
	prow.next:SetPoint("LEFT", prow, "LEFT", CX + 290, 0);
	table.insert(g.refreshers, function()
		local s = Sel();
		local list = SPT.List(MapKey());
		local i = 0;
		for k, e in ipairs(list) do
			if s and e.id == s.id then
				i = k;
			end
		end
		prow.name:SetText(s and string.format("%s  |cff8c8c99%d of %d|r", s.name, i, getn(list)) or "|cff8c8c99None picked: click one on the map|r");
	end);
	Input(g, "Name", HasSel, function() local s = Sel(); return s and s.name or ""; end, function(t)
		local s = Sel();
		if s then
			local c = SPT.Clean(t, SPT.NAME_LEN);
			if c ~= "" then
				s.name = c;
			end
		end
	end);
	Check(g, "Shown", HasSel, function() local s = Sel(); return s and s.on ~= false; end, function(v)
		local s = Sel();
		if s then
			s.on = v and true or false;
		end
	end, "Off: it isn't drawn or pinned (it stays here to turn on again)", "spot.on");
	ListDrop(g, "Icon", HasSel, function() return ICON_ITEMS; end, function() local s = Sel(); return s and s.icon or "skull"; end, function(v)
		local s = Sel();
		if s then
			s.icon = v;
		end
	end, "spot.icon");
	local crow2 = Color(g, "Colour", HasSel, function()
		local s = Sel();
		if not s then
			return { 1, 1, 1 };
		end
		if type(s.color) ~= "table" then
			local k = SPT.Color(s);
			s.color = { k[1], k[2], k[3] };
		end
		return s.color;
	end, function()
		local k = SPT.Color({});
		return { k[1], k[2], k[3] };
	end, nil, "spot.color");
	crow2.tip = "Its own colour (the one for all spots, above, until you pick one)";
	Stepper(g, "Its ring", HasSel, function() local s = Sel(); return s and tonumber(s.radius) or 0; end, function(v)
		local s = Sel();
		if s then
			s.radius = v > 0 and v or nil;
		end
	end, 0.5, 0, 30, function(v) return v > 0 and Yd(v) or "As above"; end, "spot.radius");
	local PARTN = { name = "Its name", icon = "Its icon", ring = "Its ring", beam = "Its beam", dist = "Its distance" };
	for _, part in ipairs(SPT.PARTS) do
		local p = part;
		Choice(g, PARTN[p] .. " shows", HasSel, { { "default", "As above", 70 }, { "on", "Always", 60 }, { "off", "Never", 56 } },
			function()
				local s = Sel();
				if not (s and type(s.show) == "table") or s.show[p] == nil then
					return "default";
				end
				return s.show[p] and "on" or "off";
			end,
			function(v)
				local s = Sel();
				if not s then
					return;
				end
				if v == "default" then
					if type(s.show) == "table" then
						s.show[p] = nil;
						if not next(s.show) then
							s.show = nil;
						end
					end
				else
					s.show = type(s.show) == "table" and s.show or {};
					s.show[p] = v == "on";
				end
			end, "spot.show." .. p);
	end
	-- where it is: x north, y west, z up (yards), nudged or typed
	for _, axis in ipairs({ { "x", "X (north)" }, { "y", "Y (west)" }, { "z", "Z (height)" } }) do
		local a = axis[1];
		local r = Stepper(g, axis[2], HasSel, function() local s = Sel(); return s and tonumber(s[a]) or 0; end, function(v)
			local s = Sel();
			if s then
				s[a] = v;
			end
		end, 0.25, -100000, 100000, function(v) return string.format("%.2f", v); end, "spot." .. a);
		r.tip = "Shift: a yard and a quarter at a time; click the number to type it";
		if r.track then
			r.track:Hide();
			r.track.Show = function() end;
		end
	end
	Actions(g, "This spot", HasSel, { { "Move it to where I stand", function()
		local s = Sel();
		local hx, hy, hz = SPT.Hero();
		if s and hx and MapKey() == SPT.Here() then
			s.x, s.y, s.z = hx, hy, hz;
		end
		Done();
	end }, { "Delete it", function()
		local s = Sel();
		if s then
			Confirm("Delete the spot \"" .. s.name .. "\"? This can't be undone (unless you exported it).", "Delete", function()
				SPT.Remove(s.id);
				Done();
			end);
		end
	end } });
	Input(g, "Note", HasSel, function() local s = Sel(); return s and s.note or ""; end, function(t)
		local s = Sel();
		if s then
			local c = SPT.Clean(t, SPT.NOTE_LEN);
			s.note = c ~= "" and c or nil;
		end
	end, 300);
	Input(g, "Tags", HasSel, function()
		local s = Sel();
		return s and type(s.tags) == "table" and table.concat(s.tags, ", ") or "";
	end, function(t)
		local s = Sel();
		if not s then
			return;
		end
		local tags = {};
		for w in string.gmatch(t, "[^,]+") do
			local c = SPT.Clean(w, SPT.TAG_LEN);
			if c ~= "" and getn(tags) < SPT.TAGS then
				table.insert(tags, c);
			end
		end
		s.tags = getn(tags) > 0 and tags or nil;
	end, 300);
	Actions(g, "This map", function() return MapKey() ~= nil and getn(SPT.List(MapKey())) > 0; end, { { "Delete every spot on this map", function()
		local key = MapKey();
		Confirm(string.format("Delete all %d spots on %s? This can't be undone (unless you exported them).", getn(SPT.List(key)), SPT.MapName(key)),
			"Delete", function()
				local d = SPT.DB();
				-- (its map's place kept: it isn't a spot)
				d.maps[key].list = {};
				SPT.selected = nil;
				Done();
			end);
	end } });

	-- ── sharing: as text (JSON), to paste here or into a page outside the game ──
	Section(g, "Share");
	ui.spotWhat = ui.spotWhat or "map";
	ui.spotHow = ui.spotHow or "add";
	Choice(g, "Export", nil, { { "map", "This map", 70 }, { "all", "Every map", 80 } }, function() return ui.spotWhat; end,
		function(v) ui.spotWhat = v; end);
	local xrow = Row(g, "", nil, 22);
	xrow.go = Button(xrow, "Export", 70, 18, function()
		local text, n = SPT.Export(ui.spotWhat == "map" and MapKey() or nil, true);
		ui.spotText = text;
		ui.spotSaid = n > 0 and string.format("Exported %d map%s: select all (Ctrl+A) and copy (Ctrl+C).", n, n == 1 and "" or "s") or "Nothing to export yet.";
		if ui.spotBox then
			ui.spotBox.box:SetText(text);
			if ui.spotBox.box.SetFocus then
				ui.spotBox.box:SetFocus();
			end
			if ui.spotBox.box.HighlightText then
				ui.spotBox.box:HighlightText();
			end
		end
		Done();
	end);
	xrow.go:SetPoint("LEFT", xrow, "LEFT", CX, 0);
	xrow.clear = Button(xrow, "Clear", 56, 18, function()
		ui.spotText, ui.spotSaid = "", nil;
		if ui.spotBox then
			ui.spotBox.box:SetText("");
		end
		Done();
	end);
	xrow.clear:SetPoint("LEFT", xrow.go, "RIGHT", 6, 0);
	ui.spotExport = xrow;
	local box = Input(g, "", nil, function() return ui.spotText or ""; end, function(t) ui.spotText = t; end, max(300, g.wide - 30), 130);
	box.tip = "Paste spots here to import them, or export yours into it to copy";
	ui.spotBox = box;
	table.insert(g.refreshers, function()
		box.box:SetWidth(max(300, g.wide - 30 + DW()));
	end);
	Choice(g, "Import as", nil, { { "add", "Add to mine", 90 }, { "maps", "Replace those maps", 132 }, { "all", "Replace all of mine", 136 } },
		function() return ui.spotHow; end, function(v) ui.spotHow = v; end);
	local irow = Row(g, "", nil, 22);
	irow.go = Button(irow, "Import", 70, 18, function()
		local text = ui.spotBox and ui.spotBox.box:GetText() or ui.spotText;
		local function Run()
			local sum, why = SPT.Import(text, ui.spotHow);
			if sum then
				ui.spotSaid = string.format("Imported %d spot%s on %d map%s%s%s.", sum.added, sum.added == 1 and "" or "s", sum.maps, sum.maps == 1 and "" or "s",
					sum.skipped > 0 and string.format(", %d you already had passed over", sum.skipped) or "",
					sum.bad > 0 and string.format(", %d that couldn't be read left out", sum.bad) or "");
				ui.spotFit = true;
			else
				ui.spotSaid = "Not imported: " .. tostring(why) .. ".";
			end
			Done();
		end
		if ui.spotHow == "all" and SPT.Count() > 0 then
			Confirm(string.format("Replace all %d of your spots with the ones pasted? This can't be undone.", SPT.Count()), "Replace", Run);
		else
			Run();
		end
	end);
	irow.go:SetPoint("LEFT", irow, "LEFT", CX, 0);
	ui.spotImport = irow;
	local said = Text(g, "", function() return ui.spotSaid ~= nil; end, function() return ui.spotSaid or ""; end);
	ui.spotSaidRow = said;
	Text(g, "", nil, function()
		return "The text is JSON (format \"lairwatch-spots\", version 1): x, y, z in the game's yards, with each spot's name, icon, colour, note and tags, and where its map lies, so other tools and pages can read it too.";
	end, nil, true);
	Scrolls(g, -(H - TOP - 10 - 10), 6);
	table.insert(g.refreshers, function() Layout(g); end);
end

-- ─── the Game settings page: the game's own settings, on sub-tabs ────────────────────────────

-- Its sub-tabs: { id, name, the button's width, what the page says of it }.
local GAME_SUBS = {
	{ "video", "Video per map", 104, "The game's video settings, such as time of day and brightness, set for one map." },
	{ "units", "Unit frames", 90, "The game's interface, piece by piece: your frame, your target's and your group's." },
	{ "bars", "Action bars", 86, "The game's interface, piece by piece: the action bars and the buttons by them." },
	{ "screen", "On the screen", 100, "The game's interface, piece by piece: the minimap, the run's bars, buffs, chat and the rest." },
};
O.GAME_SUBS = GAME_SUBS;

-- Puts the page's rows from number `from` on, on sub-tab `id`, each with its own `when` kept.
local function OnSub(g, id, from)
	local sub;
	for i = 1, getn(GAME_SUBS) do
		if GAME_SUBS[i][1] == id then
			sub = GAME_SUBS[i];
		end
	end
	for i = from, getn(g.rows) do
		local row = g.rows[i];
		if not row.section then
			local own = row.when;
			row.own, row.subTab = own, sub;
			row.when = function(def)
				return ui.gameTab == id and (not own or own(def)) and true or false;
			end;
		end
	end
end

-- The game's interface: a sub-tab's switches (GameUI.lua).
local function BuildGameUI(g, id)
	local GU = LW.gameUI;
	local last;
	for i = 1, getn(GU.LIST) do
		local e = GU.LIST[i];
		if e.sub == id then
			if e.section ~= last then
				Section(g, e.section);
				if not last then
					Text(g, "", nil, function()
						return "On: it shows. Off: it's put out of sight, and the game keeps running it, so it's back just as it was when you"
							.. " switch it on or turn Lair Watch off. The game's own settings aren't touched. Your frames and action bars can't"
							.. " change in a fight: they wait for its end. /lairs ui show brings every piece back.";
					end, nil, true);
				end
				last = e.section;
			end
			local row = Check(g, e.label, function() return GU.Has(e.key); end, function() return GU.Shown(e.key); end,
				function(v) GU.Set(e.key, v); end, e.tip, "gameUI." .. e.key);
			if e.own then
				row.tip = function()
					if GU.OwnOff(e.key) and not GU.Off(e.key) then
						return e.tip .. " The game's interface has it off by its own settings (/az): on here switches it on there.";
					end
					return e.tip;
				end;
			end
		end
	end
	Section(g, "All of them");
	Text(g, "Now", nil, GU.Say, 58);
	Actions(g, "Start over", GU.Ready, { { "Show every piece", function()
		Confirm("Every piece you switched off on these sub-tabs shows again.", "Show them", function()
			GU.ShowAll();
			Done();
		end);
	end } });
end

local BuildVideo;
local function BuildGame()
	local g = Page("game");
	ui.game = g;
	ui.gameTab = ui.gameTab or (LW.video and "video") or "units";
	g.PickSub = function(id)
		ui.gameTab, g.offset = id, 0;
	end;
	local list = {};
	for i = 1, getn(GAME_SUBS) do
		local id = GAME_SUBS[i][1];
		if id == "video" and LW.video or id ~= "video" and LW.gameUI then
			table.insert(list, GAME_SUBS[i]);
		end
	end
	Choice(g, "", nil, list, function() return ui.gameTab; end, g.PickSub);
	for i = 1, getn(list) do
		local id, from = list[i][1], getn(g.rows) + 1;
		if id == "video" then
			BuildVideo(g);
		else
			BuildGameUI(g, id);
		end
		OnSub(g, id, from);
	end
	-- the page's heading: the sub-tab picked
	table.insert(g.refreshers, function()
		if page ~= "game" then
			return;
		end
		for i = 1, getn(list) do
			if list[i][1] == ui.gameTab then
				ui.pageIcon:SetTexture(ui.gameTab == "video" and ICONS.video or ICONS.game);
				ui.pageTitle:SetText(list[i][2]);
				ui.pageSub:SetText(list[i][4]);
			end
		end
	end);
	Scrolls(g, -(H - TOP - 10 - 10), 6);
	table.insert(g.refreshers, function() Layout(g); end);
end

-- The Video per map sub-tab's rows (Video.lua).
BuildVideo = function(g)
	local function VD() return LW.video; end
	-- the map whose settings show: picked here, the map you're on until then
	local kept, keptPass;
	local function Maps()
		local pass = Pass();
		if not pass or keptPass ~= pass then
			kept, keptPass = VD().Maps(), pass;
		end
		return kept;
	end
	local function Pick()
		local d = VD().DB();
		local maps = Maps();
		local k = ui.videoMap or (d and d.pick) or VD().Here() or "hub";
		for i = 1, getn(maps) do
			if maps[i] == k then
				return k, i, maps;
			end
		end
		return maps[1], 1, maps;
	end
	local function SetPick(k)
		ui.videoMap = k;
		local d = VD().DB();
		if d then
			d.pick = k;
		end
	end

	Section(g, "Per-map video");
	Check(g, "Use them", nil, function() local d = VD().DB(); return d and d.on; end, function(v) VD().SetOn(v); end,
		"Each map's own settings on that map; your own everywhere else", "videoOn");
	local row = Row(g, "Map", nil, 22);
	row.prev = Button(row, "<", 20, 18, function()
		local _, i, maps = Pick();
		SetPick(maps[(i - 2) % getn(maps) + 1]);
		Done();
	end);
	row.prev:SetPoint("LEFT", row, "LEFT", CX, 0);
	row.name = Label(row, "", "GameFontHighlight");
	row.name:SetPoint("LEFT", row, "LEFT", CX + 26, 0);
	row.name:SetWidth(190);
	row.name:SetJustifyH("LEFT");
	row.next = Button(row, ">", 20, 18, function()
		local _, i, maps = Pick();
		SetPick(maps[i % getn(maps) + 1]);
		Done();
	end);
	row.next:SetPoint("LEFT", row, "LEFT", CX + 220, 0);
	row.here = Button(row, "This map", 70, 18, function()
		SetPick(VD().Here() or "hub");
		Done();
	end);
	row.here:SetPoint("LEFT", row, "LEFT", CX + 246, 0);
	g.mapRow = row;
	table.insert(g.refreshers, function()
		local k = Pick();
		local n = VD().Count(k);
		row.name:SetText(VD().Name(k) .. (n > 0 and string.format("  |cffbf8cff(%d)|r", n) or ""));
	end);
	Text(g, "Now", nil, function()
		local here = VD().Here();
		local d = VD().DB();
		local said = here and ("On " .. VD().Name(here)) or "The game hasn't said which map you're on yet";
		if d and not d.on then
			return said .. "; per-map video is off.";
		elseif here and VD().Count(here) > 0 then
			return said .. string.format(", %d setting%s of its own.", VD().Count(here), VD().Count(here) == 1 and "" or "s");
		end
		return said .. ", with your own settings.";
	end);
	Text(g, "", nil, function()
		return "White: set for the map picked above. Grey: your own setting, from the game's Video window."
			.. " Step a setting back to yours and the map leaves it to you again."
			.. " On that map Lair Watch writes them as the game's Video window does; anywhere else your own come back.";
	end, 44, true);
	Actions(g, "This map", nil, {
		{ "Clear this map", function()
			local k = Pick();
			if VD().Count(k) == 0 then
				return;
			end
			Confirm(VD().Name(k) .. "'s own video settings are cleared: your own show there again.", "Clear them", function()
				VD().Clear(k);
				Done();
			end);
		end },
	});
	local last;
	for _, st in ipairs(VD().SETTINGS) do
		local section, cvar, label, lo, hi, step, fmt = st[1], st[2], st[3], st[4], st[5], st[6], st[7];
		if section ~= last then
			Section(g, section);
			last = section;
		end
		local function Show(v)
			local k = Pick();
			local text = fmt(v);
			if VD().MapValue(k, cvar) == nil then
				return "|cff8c8c99" .. text .. "|r";
			end
			return text;
		end
		local r;
		local function Has() return VD().Has(cvar); end
		if lo == 0 and hi == 1 and step == 1 then
			-- an on/off setting: a switch
			r = Check(g, label, Has, function() return (VD().Value(Pick(), cvar) or 0) >= 0.5; end,
				function(v) VD().SetValue(Pick(), cvar, v and 1 or 0); end, nil, "video." .. cvar);
		else
			r = Stepper(g, label, Has, function() return VD().Value(Pick(), cvar) or lo; end,
				function(v) VD().SetValue(Pick(), cvar, v); end, step, lo, hi, Show, "video." .. cvar);
		end
		r.cvar = cvar;
		r.tip = st[9];
	end
end

local function BuildIcons()
	local g = Page("icons");
	ui.icons = g;
	local function IC() return LW.icons; end
	local function All() return IC().List(); end
	local function Sel()
		local list = All();
		local i = ui.iconSel or 1;
		if i > getn(list) then
			i = getn(list);
		end
		if i < 1 then
			i = nil;
		end
		ui.iconSel = i;
		return i and list[i], i;
	end
	local function Has() return Sel() ~= nil; end
	local function Relay(i)
		local f = IC().frames[i or ui.iconSel or 0];
		if f then
			f.laid = nil;
		end
	end
	-- a row for the chosen icon's own setting
	local function IGet(key) return function() local ic = Sel(); return ic and ic[key]; end; end
	local function ISet(key) return function(v) local ic = Sel(); if ic then ic[key] = v; Relay(); end; end; end
	local function ICheck(label, key, hint, when)
		return Check(g, label, when or Has, IGet(key), ISet(key), hint, "icon." .. key);
	end
	local function IStep(label, key, step, lo, hi, fmt, when)
		return Stepper(g, label, when or Has, function() local ic = Sel(); return ic and ic[key] or lo; end, ISet(key), step, lo, hi, fmt, "icon." .. key);
	end
	local function IChoice(label, key, choices, when)
		return Choice(g, label, when or Has, choices, IGet(key), ISet(key), "icon." .. key);
	end
	local function IColor(label, key)
		return Color(g, label, Has, function() local ic = Sel(); return ic and ic[key] or { 1, 1, 1 }; end,
			function() return IC().COLOR_DEFAULTS[key]; end, nil, "icon." .. key);
	end
	local function Int(v) return string.format("%d", v); end

	Section(g, "Icons");
	CCheck(g, "Show my icons", "icons", "Each icon below, on the screen during a run");
	CCheck(g, "Lock them", "iconsLocked", "Can't be dragged, clicks pass through");
	Check(g, "Test", nil, function() return IC().testing; end, function(v) IC().Test(v); end,
		"Every icon shows with a made-up cooldown and duration, anywhere", "iconsTest");
	Text(g, "", nil, function()
		return "Add an icon for any skill or racial, then set what it shows (its cooldown, its duration or both), when it shows,"
			.. " and its look. Drag an icon to move it. A skill's duration comes from its buff; for a skill with none, set how long"
			.. " it lasts and it's counted from each cast. A racial's clock comes from its aura and what its text says.";
	end, 58, true);

	-- adding: a skill of a class (yours first), or a racial
	Section(g, "Add an icon");
	local function Stepper3(label, list, getI, setI, onAdd, info)
		local row = Row(g, label, nil, 22);
		row.prev = Button(row, "<", 20, 18, function()
			local l = list();
			if getn(l) > 0 then
				setI((getI() - 2) % getn(l) + 1);
				Done();
			end
		end);
		row.prev:SetPoint("LEFT", row, "LEFT", CX, 0);
		row.icon = row:CreateTexture(nil, "ARTWORK");
		row.icon:SetWidth(16);
		row.icon:SetHeight(16);
		row.icon:SetPoint("LEFT", row, "LEFT", CX + 26, 0);
		row.name = Label(row, "", "GameFontHighlight");
		row.name:SetPoint("LEFT", row, "LEFT", CX + 46, 0);
		row.name:SetWidth(180);
		row.name:SetJustifyH("LEFT");
		row.next = Button(row, ">", 20, 18, function()
			local l = list();
			if getn(l) > 0 then
				setI(getI() % getn(l) + 1);
				Done();
			end
		end);
		row.next:SetPoint("LEFT", row, "LEFT", CX + 230, 0);
		row.add = Button(row, "Add", 44, 18, function()
			local l = list();
			local e = l[getI()];
			if e then
				onAdd(e);
				Done();
				Layout(g);
			end
		end);
		row.add:SetPoint("LEFT", row, "LEFT", CX + 256, 0);
		table.insert(g.refreshers, function()
			local l = list();
			local i = getI();
			if i > getn(l) then
				i = 1;
				setI(1);
			end
			local e = l[i];
			row.name:SetText(e and (e[2] .. (info and info(e) or "")) or "none");
			row.icon:SetTexture(e and e[3] and ("Interface\\Icons\\" .. e[3]) or ICONS.class);
		end);
		return row;
	end
	local classRow = Row(g, "Class", nil, 22);
	local function Classes() return ClassOrder(); end
	local function ClassI()
		local list = Classes();
		for i = 1, getn(list) do
			if list[i] == ui.iconClass then
				return i, list;
			end
		end
		ui.iconClass = list[1];
		return 1, list;
	end
	classRow.prev = Button(classRow, "<", 20, 18, function()
		local i, list = ClassI();
		ui.iconClass, ui.iconSkill = list[(i - 2) % getn(list) + 1], 1;
		Done();
	end);
	classRow.prev:SetPoint("LEFT", classRow, "LEFT", CX, 0);
	classRow.name = Label(classRow, "", "GameFontHighlight");
	classRow.name:SetPoint("LEFT", classRow, "LEFT", CX + 28, 0);
	classRow.name:SetWidth(150);
	classRow.next = Button(classRow, ">", 20, 18, function()
		local i, list = ClassI();
		ui.iconClass, ui.iconSkill = list[i % getn(list) + 1], 1;
		Done();
	end);
	classRow.next:SetPoint("LEFT", classRow, "LEFT", CX + 182, 0);
	table.insert(g.refreshers, function()
		ClassI();
		local c = ClassColor(ui.iconClass);
		classRow.name:SetText((CLASS_NAMES[ui.iconClass] or ui.iconClass) .. (ui.iconClass == HeroClass() and " (you)" or ""));
		classRow.name:SetTextColor(c[1], c[2], c[3]);
	end);
	ui.iconClassRow = classRow;
	local function Skills()
		ClassI();
		return LW.Sounds and LW.Sounds.Skills(ui.iconClass) or {};
	end
	ui.iconSkillRow = Stepper3("Skill", Skills, function() return ui.iconSkill or 1; end, function(i) ui.iconSkill = i; end,
		function(e)
			local i = IC().Add("skill", e[1]);
			if i then
				ui.iconSel = i;
			else
				LW.Print("there's room for " .. IC().MAX .. " icons.");
			end
		end);
	local function Racials() return IC().Racials(); end
	local function RacialI()
		if not ui.iconRacial then
			local mine = IC().HeroRace();
			local l = Racials();
			ui.iconRacial = 1;
			for i = 1, getn(l) do
				if mine and l[i][4] == mine.key then
					ui.iconRacial = i;
				end
			end
		end
		return ui.iconRacial;
	end
	ui.iconRacialRow = Stepper3("Racial", Racials, RacialI, function(i) ui.iconRacial = i; end,
		function(e)
			local i = IC().Add("racial", e[1], e[4]);
			if i then
				ui.iconSel = i;
			else
				LW.Print("there's room for " .. IC().MAX .. " icons.");
			end
		end,
		function(e)
			local mine = IC().HeroRace();
			return mine and mine.key == e[4] and " (yours)" or "";
		end);

	-- the chosen icon
	Section(g, "Your icons");
	local pick = Row(g, "Icon", nil, 22);
	pick.prev = Button(pick, "<", 20, 18, function()
		local n = getn(All());
		if n > 0 then
			ui.iconSel = ((ui.iconSel or 1) - 2) % n + 1;
			Done();
		end
	end);
	pick.prev:SetPoint("LEFT", pick, "LEFT", CX, 0);
	pick.icon = pick:CreateTexture(nil, "ARTWORK");
	pick.icon:SetWidth(16);
	pick.icon:SetHeight(16);
	pick.icon:SetPoint("LEFT", pick, "LEFT", CX + 26, 0);
	pick.name = Label(pick, "", "GameFontHighlight");
	pick.name:SetPoint("LEFT", pick, "LEFT", CX + 46, 0);
	pick.name:SetWidth(180);
	pick.name:SetJustifyH("LEFT");
	pick.next = Button(pick, ">", 20, 18, function()
		local n = getn(All());
		if n > 0 then
			ui.iconSel = (ui.iconSel or 1) % n + 1;
			Done();
		end
	end);
	pick.next:SetPoint("LEFT", pick, "LEFT", CX + 230, 0);
	pick.remove = Button(pick, "Remove", 60, 18, function()
		local _, i = Sel();
		if i then
			IC().Remove(i);
			Done();
			Layout(g);
		end
	end);
	pick.remove:SetPoint("LEFT", pick, "LEFT", CX + 256, 0);
	table.insert(g.refreshers, function()
		local ic, i = Sel();
		if ic then
			local kind = ic.kind == "racial" and "racial" or "skill";
			pick.name:SetText(string.format("%s (%s, %d of %d)", ic.name or ic.key or "?", kind, i, getn(All())));
			pick.icon:SetTexture(ic.icon and ("Interface\\Icons\\" .. ic.icon) or ICONS.class);
			pick.remove:Show();
		else
			pick.name:SetText("none yet: add one above");
			pick.icon:SetTexture(ICONS.class);
			pick.remove:Hide();
		end
	end);
	ui.iconPick = pick;

	Section(g, "What it shows");
	ICheck("Shown", "enabled", "This icon on the screen");
	IChoice("Shows", "show", { { "both", "Both", 60 }, { "cd", "Cooldown", 80 }, { "dur", "Duration", 80 } });
	IChoice("When", "when", { { "always", "Always", 60 }, { "ready", "Ready", 56 }, { "cooldown", "On cooldown", 90 },
		{ "active", "While up", 70 }, { "inactive", "While down", 80 } });
	IStep("Duration", "manualDur", 0.5, 0, 120, function(v) return v <= 0 and "from its buff" or Sec(v) .. " a cast"; end,
		function() local ic = Sel(); return ic and ic.kind ~= "racial"; end);
	IStep("Cooldown", "manualCd", 1, 0, 600, function(v) return v <= 0 and "as the game tells" or Sec(v); end,
		function() local ic = Sel(); return ic and ic.kind == "racial"; end);

	Section(g, "Look");
	IStep("Size", "size", 2, 16, 128, Int);
	IStep("Opacity", "alpha", 0.05, 0.1, 1, Pct);
	IStep("On cooldown", "waitAlpha", 0.05, 0, 1, function(v) return Pct(v) .. " of that"; end);
	ICheck("Grey on cooldown", "desat", "Its picture in grey while it comes back");
	ICheck("Shade", "sweep", "A dark shade over it, shrinking as it comes back");
	ICheck("Cooldown text", "cdText", "The seconds until it's ready");
	ICheck("Duration text", "durText", "The seconds it has left while it's up");
	ICheck("Duration bar", "durBar", "A bar under it, emptying as it runs out");
	ICheck("Lit while up", "activeGlow", "Its border in the glow colour while it's up");
	ICheck("Flash when ready", "readyFlash", "A flash as it comes off cooldown");
	ICheck("Border", "border", "A thin edge round it");
	ICheck("Name", "label", "Its name under it");
	ICheck("Tenths", "decimals", "Tenths of a second under 3 seconds");
	IStep("Text size", "textSize", 1, 8, 48, Int);
	IChoice("Text at", "textAt", { { "center", "Middle", 60 }, { "bottom", "Bottom", 60 }, { "top", "Above", 60 } });
	IColor("Cooldown text", "cdColor");
	IColor("Duration text", "durColor");
	IColor("Duration bar", "barColor");
	IColor("Glow", "glowColor");
	IColor("Border", "borderColor");

	-- its sound as it comes off cooldown: file names as on the Sounds page
	local srow = Row(g, "Ready sound", Has, 22);
	local box = CreateFrame("EditBox", nil, srow);
	if box.SetAutoFocus then
		box:SetAutoFocus(false);
	end
	if box.SetMaxLetters then
		box:SetMaxLetters(255);
	end
	if box.SetFontObject and GameFontHighlightSmall then
		box:SetFontObject(GameFontHighlightSmall);
	end
	box:SetWidth(230);
	box:SetHeight(18);
	box:SetPoint("LEFT", srow, "LEFT", CX, 0);
	box:SetBackdrop(FLAT);
	box:SetBackdropColor(0.05, 0.05, 0.08, 0.95);
	box:SetBackdropBorderColor(0.23, 0.24, 0.3, 1);
	if box.SetTextInsets then
		box:SetTextInsets(5, 5, 0, 0);
	end
	local function SaveSound()
		local ic = Sel();
		if ic and box.dirty then
			box.dirty = false;
			ic.sound = string.gsub(box:GetText() or "", "^%s*(.-)%s*$", "%1");
			Done();
		end
	end
	box:SetScript("OnTextChanged", function() if box.typing then box.dirty = true; end end);
	box:SetScript("OnEditFocusGained", function() box.typing = true; box:SetBackdropBorderColor(0.75, 0.55, 1, 1); end);
	box:SetScript("OnEditFocusLost", function() box.typing = false; box:SetBackdropBorderColor(0.23, 0.24, 0.3, 1); SaveSound(); end);
	box:SetScript("OnEnterPressed", function()
		if box.ClearFocus then
			box:ClearFocus();
		end
		box.typing = false;
		SaveSound();
	end);
	box:SetScript("OnEscapePressed", function()
		box.dirty, box.typing = false, false;
		local ic = Sel();
		box:SetText(ic and ic.sound or "");
		if box.ClearFocus then
			box:ClearFocus();
		end
	end);
	srow.box = box;
	srow.test = Button(srow, "Test", 40, 18, function()
		SaveSound();
		local ic = Sel();
		if ic and ic.sound and ic.sound ~= "" and LW.Sounds then
			LW.Sounds.Play("icon:" .. tostring(ic.key), ic.sound, true);
		end
	end);
	srow.test:SetPoint("LEFT", srow, "LEFT", CX + 236, 0);
	table.insert(g.refreshers, function()
		local ic = Sel();
		if not box.typing then
			box:SetText(ic and ic.sound or "");
			box.dirty = false;
		end
	end);
	ui.iconSound = srow;

	Actions(g, "This icon", Has, {
		{ "Put it back in its place", function()
			local ic, i = Sel();
			if ic then
				ic.pos = nil;
				IC().Place(i);
			end
		end },
		{ "Its look as it came", function()
			local _, i = Sel();
			if i then
				IC().ResetLook(i);
				Done();
			end
		end },
		{ "Copy its look to every icon", function()
			local _, i = Sel();
			if i then
				IC().CopyLook(i);
				Done();
			end
		end },
	});
	Actions(g, "Every icon", function() return getn(All()) > 0; end, { { "Remove every icon", function()
		Confirm("Every icon is removed. This can't be undone.", "Remove them all", function()
			for i = getn(All()), 1, -1 do
				IC().Remove(i);
			end
			Done();
			Layout(g);
		end);
	end } });

	Scrolls(g, -(H - TOP - 10 - 10), 6);
	table.insert(g.refreshers, function() Layout(g); end);
end

-- The window's size: kept (LairWatchDB.optionsSize), its pages laid out again to fit.
function O.Resize(w, h, save)
	w = max(O.MIN_SIZE[1], min(O.MAX_SIZE[1], floor((tonumber(w) or W) + 0.5)));
	h = max(O.MIN_SIZE[2], min(O.MAX_SIZE[2], floor((tonumber(h) or H) + 0.5)));
	O.size = { w, h };
	if win and (win:GetWidth() ~= w or win:GetHeight() ~= h) then
		win:SetWidth(w);
		win:SetHeight(h);
	end
	if save then
		local _, db = LW.Settings();
		if db then
			if w == W and h == H then
				db.optionsSize = nil;
			else
				db.optionsSize = { w, h };
			end
		end
	end
	for _, panel in ipairs(O.panels) do
		if panel:IsShown() then
			Layout(panel);
		end
	end
	if ui.panel and ui.panel:IsShown() then
		Layout(ui.panel);
	end
	if ui.list and ui.list:IsShown() then
		LayoutList();
	end
end

-- A grip in the window's corner: drag it to resize the window; right-click it for the first size.
local function BuildGrip()
	if win.SetResizable then
		win:SetResizable(true);
	end
	if win.SetMinResize then
		win:SetMinResize(O.MIN_SIZE[1], O.MIN_SIZE[2]);
	end
	if win.SetMaxResize then
		win:SetMaxResize(O.MAX_SIZE[1], O.MAX_SIZE[2]);
	end
	local g = CreateFrame("Button", nil, win);
	ui.grip = g;
	g:SetWidth(16);
	g:SetHeight(16);
	g:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -2, 2);
	g:SetFrameLevel((win:GetFrameLevel() or 1) + 20);
	g:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up");
	g:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight");
	g:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down");
	if g.RegisterForClicks then
		g:RegisterForClicks("LeftButtonUp", "RightButtonUp");
	end
	-- Dragging it: the window's size follows the mouse, worked out here each frame (1.36.01: not the
	-- game's own StartSizing, which fought the layout as the window changed under it and jittered). The
	-- window is held by its top left corner first, so it grows right and down from where it stands.
	local function Cursor()
		local x, y = GetCursorPosition();
		local sc = (win.GetEffectiveScale and win:GetEffectiveScale()) or 1;
		return (x or 0) / sc, (y or 0) / sc;
	end
	local function Stop(save)
		local d = g.sizing;
		g.sizing = nil;
		g:SetScript("OnUpdate", nil);
		if d then
			O.Resize(d.w or O.size[1], d.h or O.size[2], save);
			local _, db = LW.Settings();
			if db and save then
				local point, _, rel, x, y = win:GetPoint(1);
				db.optionsPos = { point, rel, x, y };
			end
		end
	end
	g.Stop = Stop;
	g:SetScript("OnMouseDown", function(_, button)
		if button == "RightButton" then
			return;
		end
		local l, t = win:GetLeft(), win:GetTop();
		if l and t then
			win:ClearAllPoints();
			win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t);
		end
		local x, y = Cursor();
		g.sizing = { x = x, y = y, w0 = O.size[1] or W, h0 = O.size[2] or H, acc = 1 };
		g:SetScript("OnUpdate", function(_, elapsed)
			local d = g.sizing;
			if not d then
				return;
			end
			local cx, cy = Cursor();
			d.w = max(O.MIN_SIZE[1], min(O.MAX_SIZE[1], d.w0 + (cx - d.x)));
			d.h = max(O.MIN_SIZE[2], min(O.MAX_SIZE[2], d.h0 + (d.y - cy)));
			-- the window itself every frame; its pages laid out again twenty times a second
			d.acc = d.acc + (elapsed or 0);
			if d.acc >= 0.05 then
				d.acc = 0;
				O.Resize(d.w, d.h);
			elseif win:GetWidth() ~= floor(d.w + 0.5) or win:GetHeight() ~= floor(d.h + 0.5) then
				win:SetWidth(floor(d.w + 0.5));
				win:SetHeight(floor(d.h + 0.5));
			end
		end);
	end);
	g:SetScript("OnMouseUp", function(_, button)
		if g.sizing then
			Stop(true);
		elseif button == "RightButton" then
			O.Resize(W, H, true);
		end
	end);
	g:SetScript("OnHide", function()
		if g.sizing then
			Stop(true);
		end
	end);
	g:SetScript("OnEnter", function()
		GameTooltip:SetOwner(g, "ANCHOR_RIGHT");
		GameTooltip:AddLine("Resize", 1, 1, 1);
		GameTooltip:AddLine("Drag to resize the window. Right-click for its first size.", 0.78, 0.79, 0.85, true);
		GameTooltip:Show();
	end);
	g:SetScript("OnLeave", function() GameTooltip:Hide(); end);
end

local function Build()
	win = CreateFrame("Frame", "LairWatchSettings", UIParent);
	O.window = win;
	do
		local _, db0 = LW.Settings();
		local sz = db0 and type(db0.optionsSize) == "table" and db0.optionsSize;
		if sz and tonumber(sz[1]) and tonumber(sz[2]) then
			O.size = { max(O.MIN_SIZE[1], min(O.MAX_SIZE[1], tonumber(sz[1]))), max(O.MIN_SIZE[2], min(O.MAX_SIZE[2], tonumber(sz[2]))) };
		end
	end
	win:SetWidth(O.size[1]);
	win:SetHeight(O.size[2]);
	-- (1.36.03: over the game's own menu, which is DIALOG too and came up over it now and then)
	win:SetFrameStrata("FULLSCREEN");
	win:SetBackdrop(FLAT);
	win:SetBackdropColor(0.043, 0.045, 0.058, 0.97);
	win:SetBackdropBorderColor(0.2, 0.21, 0.27, 1);
	win:EnableMouse(true);
	win:SetMovable(true);
	win:SetClampedToScreen(true);
	win:RegisterForDrag("LeftButton");
	win:SetScript("OnDragStart", function(self) self:StartMoving(); end);
	win:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing();
		local _, db = LW.Settings();
		if db then
			local point, _, rel, x, y = self:GetPoint(1);
			db.optionsPos = { point, rel, x, y };
		end
	end);
	local _, db = LW.Settings();
	local p = db and db.optionsPos;
	if p and p[1] then
		win:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0);
	else
		win:SetPoint("CENTER", UIParent, "CENTER", 0, 30);
	end
	if UISpecialFrames then
		table.insert(UISpecialFrames, "LairWatchSettings");
	end
	-- over the game's own screens (the level-up cards), where the game can
	if type(AZS_SetOnTopOfScreens) == "function" then
		pcall(AZS_SetOnTopOfScreens, "LairWatchSettings", true);
	end
	BuildHeader();
	BuildGrip();
	BuildNav();
	BuildList();
	BuildPanel();
	BuildGeneral();
	BuildAll();
	BuildGuardians();
	BuildArena();
	BuildBosses();
	BuildMeter();
	if LW.heroBar then
		BuildHeroBar();
	end
	BuildSounds();
	BuildIcons();
	if LW.video or LW.gameUI then
		BuildGame();
	end
	if LW.spots then
		BuildSpots();
	end
	-- the texts that change on their own, four times a second
	local acc = 0;
	win:SetScript("OnUpdate", function(_, elapsed)
		acc = acc + (elapsed or 0);
		if acc < 0.25 then
			return;
		end
		acc = 0;
		O.Live();
	end);
end

function O.Live()
	-- a setting the search went to: lit for a moment
	if O.flash and GetTime() >= O.flash.untilT then
		local row = O.flash.row;
		O.flash = nil;
		if row and row.hl then
			row.hl:SetVertexColor(1, 1, 1, 0.035);
			row.hl:Hide();
		end
	end
	local live = (page == "general" and ui.general.live) or (page == "all" and ui.all.live)
		or (page == "guardians" and ui.guardians.live) or (page == "arena" and ui.arena.live)
		or (page == "bosses" and ui.bosses.live)
		or (page == "herobar" and ui.herobar and ui.herobar.live)
		or (page == "meter" and ui.meter.live) or (page == "sounds" and ui.sounds.live)
		or (page == "icons" and ui.icons.live) or (page == "game" and ui.game and ui.game.live)
		or (page == "speedrun" and ui.speedrun and ui.speedrun.live)
		or (selected and ui.panel.live) or {};
	for i = 1, getn(live) do
		live[i]();
	end
	if ui.list:IsShown() and ui.paint then
		ui.paint();
	end
end

local HEADINGS = {
	general = { ICONS.general, "General", "Settings for the addon as a whole." },
	all = { ICONS.all, "All telegraphs", "Change many at once; then set any one differently on its own page." },
	guardians = { ICONS.guardians, "Guardians", "The spawn timers, the next guardian's timer, the pointer, its marks and the arrival line." },
	arena = { ICONS.arena, "Arena", "The goblin and teleport portals, the treasury goblins, rift orbs, chests, and the out-of-reach countdown." },
	bosses = { ICONS.bosses, "Bosses", "Marks for one boss's mechanics, like the Lich King's Frostfall." },
	herobar = { ICONS.herobar, "Hero bar", "Your health, shields, mana, level and icons as a bar of your own; the game's frames it can hide." },
	meter = { ICONS.meter, "Damage meter", "The damage log and the meter window (the splits window: on the Speedrun page)." },
	sounds = { ICONS.sounds, "Sounds", "A sound of your own for any skill, every class's, played as it goes off." },
	icons = { ICONS.icons, "GhettoAuras", "Icons on the screen for your skills' and racials' cooldowns and durations." },
	game = { ICONS.game, "Game settings", "The game's video settings per map, and a switch for each piece of its interface." },
	speedrun = { ICONS.speedrun, "Speedrun", "The splits window, and map spots: where the horde funnels or bunches up, marked, drawn and shared." },
};

HEADINGS_REF = HEADINGS;

-- Shows page `p`: General, All telegraphs, Guardians, or a class's telegraphs with the one chosen
-- there last selected.
ShowPage = function(p)
	local _, db = LW.Settings();
	db = db or {};
	db.ui = type(db.ui) == "table" and db.ui or {};
	db.ui.sel = type(db.ui.sel) == "table" and db.ui.sel or {};
	-- a sub-tab of Game settings by its own name (/lairs video, /lairs ui)
	for i = 1, getn(GAME_SUBS) do
		if p == GAME_SUBS[i][1] then
			p = "game";
			if ui.game then
				ui.game.PickSub(GAME_SUBS[i][1]);
			end
			break;
		end
	end
	if not (HEADINGS[p] or CLASS_NAMES[p]) or (p == "game" and not ui.game) then
		p = "general";
	end
	page = p;
	O.current = p;
	db.ui.page = p;
	for _, panel in ipairs(O.panels) do
		panel:Hide();
	end
	if HEADINGS[p] then
		ui.list:Hide();
		ui.panel:Hide();
		local h = HEADINGS[p];
		ui.pageIcon:SetTexture(h[1]);
		ui.pageTitle:SetText(h[2]);
		ui.pageTitle:SetTextColor(1, 1, 1);
		ui.pageSub:SetText(h[3]);
		ui.pageNote:SetText("");
		selected = nil;
		local panel = ui[p];
		panel.offset = 0;
		panel:Show();
		Layout(panel);
	else
		ui.list:Show();
		local defs = PageDefs(p);
		local c = ClassColor(p);
		local myClass = HeroClass();
		ui.pageIcon:SetTexture(ClassIcon(p));
		ui.pageTitle:SetText(CLASS_NAMES[p]);
		ui.pageTitle:SetTextColor(c[1], c[2], c[3]);
		local sub = string.format("%d telegraphs.", getn(defs));
		if p == myClass then
			sub = sub .. " You're playing this class.";
		else
			sub = sub .. string.format(" They show when you play %s.", CLASS_NAMES[p]);
		end
		ui.pageSub:SetText(sub);
		ui.pageNote:SetText(Cfg() and not Cfg().tele and "Telegraphs are off: turn them on on the General page." or "");
		Populate();
		local want = db.ui.sel[p];
		selected = defs[1];
		for i = 1, getn(defs) do
			if defs[i].id == want then
				selected = defs[i];
			end
		end
		if selected then
			ui.panel:Show();
			ui.panel.offset = 0;
			Layout(ui.panel);
		else
			ui.panel:Hide();
		end
	end
	Refresh();
	O.Live();
end
O.Show = function(p)
	if not win then
		Build();
	end
	win:Show();
	ShowPage(p);
end

-- The page it opens on: the one you had open, while this game runs.
local function StartPage()
	return page or "general";
end

function LW.ToggleOptions()
	if not win then
		Build();
		win:Show();
		if TL() and TL().Refresh then
			TL().Refresh(GetTime());
		end
		ShowPage(StartPage());
	elseif win:IsShown() then
		win:Hide();
	else
		-- a question left open when the window closed isn't asked again
		if ui.confirm then
			ui.confirm:Hide();
		end
		win:Show();
		ShowPage(StartPage());
	end
end

-- Opens the window on your class's telegraphs (/lairs tele).
function LW.OpenTelegraphs()
	if TL() and TL().Refresh then
		TL().Refresh(GetTime());
	end
	O.Show(HeroClass() or "WARRIOR");
end

-- ─── the minimap button: a compass ───────────────────────────────────────────────────────────

function O.PlaceButton()
	local b = O.button;
	local cfg = Cfg();
	if not (b and cfg) then
		return;
	end
	if cfg.minimap then
		b:Show();
	else
		b:Hide();
	end
	local a = (cfg.minimapAngle or 205) * PI / 180;
	local r = (Minimap:GetWidth() or 140) / 2 + 10;
	b:ClearAllPoints();
	b:SetPoint("CENTER", Minimap, "CENTER", r * math.cos(a), r * math.sin(a));
end

local function MakeButton()
	if O.button or not Minimap then
		return;
	end
	local b = CreateFrame("Button", "LairWatchMinimapButton", Minimap);
	O.button = b;
	b:SetWidth(31);
	b:SetHeight(31);
	b:SetFrameStrata("MEDIUM");
	b:SetFrameLevel((Minimap:GetFrameLevel() or 0) + 10);
	b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight");
	local ic = b:CreateTexture(nil, "BACKGROUND");
	ic:SetTexture(ICONS.addon);
	ic:SetWidth(20);
	ic:SetHeight(20);
	ic:SetPoint("TOPLEFT", b, "TOPLEFT", 6, -5);
	local border = b:CreateTexture(nil, "OVERLAY");
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder");
	border:SetWidth(53);
	border:SetHeight(53);
	border:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0);
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp");
	b:RegisterForDrag("LeftButton");
	b:SetScript("OnClick", function(_, which)
		if which == "RightButton" then
			local cfg = Cfg();
			if cfg then
				cfg.enabled = not cfg.enabled;
				LW.Print(cfg.enabled and "on." or "off: right-click the compass again to turn it back on.");
				O.Refresh();
			end
		else
			LW.ToggleOptions();
		end
	end);
	b:SetScript("OnDragStart", function()
		b:SetScript("OnUpdate", function()
			local cfg = Cfg();
			local x, y = GetCursorPosition();
			local sc = Minimap:GetEffectiveScale() or 1;
			local cx, cy = Minimap:GetCenter();
			if cfg and x and cx then
				cfg.minimapAngle = math.atan2(y / sc - cy, x / sc - cx) * 180 / PI;
				O.PlaceButton();
			end
		end);
	end);
	b:SetScript("OnDragStop", function()
		b:SetScript("OnUpdate", nil);
	end);
	b:SetScript("OnEnter", function()
		GameTooltip:SetOwner(b, "ANCHOR_LEFT");
		GameTooltip:AddLine("Lair Watch");
		GameTooltip:AddLine("Left-click: settings", 1, 1, 1);
		GameTooltip:AddLine("Right-click: everything on or off", 1, 1, 1);
		GameTooltip:AddLine("Drag: move this button", 1, 1, 1);
		GameTooltip:Show();
	end);
	b:SetScript("OnLeave", function()
		GameTooltip:Hide();
	end);
	O.PlaceButton();
end

-- LairWatch.lua calls this once the saved settings are in.
function LW.OnSettingsLoaded()
	MakeButton();
	if LW.toggles then
		LW.toggles.Refresh();
	end
	if LW.PlacePointer then
		LW.PlacePointer();
	end
	if LW.PlaceTimer then
		LW.PlaceTimer();
	end
	if LW.portals then
		LW.portals.Place();
	end
	if LW.chests then
		LW.chests.Place();
	end
	if LW.icons then
		LW.icons.Load();
	end
	Changed();
end
