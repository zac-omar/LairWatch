-- LairWatch (1.28.09): the splits in a window of their own, apart from the damage meter. Each boss
-- of your best run in this arena and difficulty, as this class (1.31), with its kill time, there from the start of the run;
-- as you kill a boss its line shows your time and the + or - against your best; the boss up now and
-- the next one coming. The lines are worked out in Meter.lua (ME.Lines("splits")), from the damage
-- log's record of the run (Collect.lua). Its own settings (splits*), place (splitsPos), lock, border,
-- size, width and lines; its corner resizes it, and it moves in edit mode like the rest.

LairWatch = LairWatch or {};
local LW = LairWatch;
local SP = {};
LW.splits = SP;

local floor, max, min = math.floor, math.max, math.min;
local getn = table.getn;

local function Cfg()
	return LW.Settings and LW.Settings() or {};
end

local FONT = "Fonts\\FRIZQT__.TTF";
local BAR = "Interface\\TargetingFrame\\UI-StatusBar";
local ROW_H = 15;
local W = 230;            -- its width to begin with
SP.WIDTH_LO, SP.WIDTH_HI = 160, 500;
SP.TOP, SP.BOTTOM = 38, 6; -- its height above the lines (title, heading) and below them
SP.PAD = SP.TOP + SP.BOTTOM;
SP.ROW_H = ROW_H;

local function Width()
	return max(SP.WIDTH_LO, min(SP.WIDTH_HI, floor(tonumber(Cfg().splitsWidth) or W)));
end
-- the most lines it shows (the mouse wheel scrolls the rest); it fits itself to fewer
local function Rows()
	return max(3, min(20, floor(tonumber(Cfg().splitsRows) or 8)));
end

local win = CreateFrame("Frame", "LairWatchSplits", UIParent);
win:SetWidth(W);
win:SetHeight(SP.PAD + 8 * ROW_H);
win:SetPoint("RIGHT", UIParent, "RIGHT", -40, 160);
win:SetFrameStrata("LOW");
win:SetMovable(true);
win:SetClampedToScreen(true);
win:EnableMouse(true);
win:RegisterForDrag("LeftButton");
win:Hide();
SP.frame = win;
SP.scroll = 0;

-- its look: the border on or off (splitsBorder)
local look;
local function Look()
	local border = Cfg().splitsBorder ~= false;
	if look == border then
		return;
	end
	look = border;
	win:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = border and "Interface\\Tooltips\\UI-Tooltip-Border" or nil,
		edgeSize = 12, tile = true, tileSize = 16,
		insets = border and { left = 3, right = 3, top = 3, bottom = 3 } or { left = 0, right = 0, top = 0, bottom = 0 } });
	win:SetBackdropColor(0.05, 0.04, 0.03, 0.8);
	win:SetBackdropBorderColor(1, 0.66, 0.2, 0.9);
	SP.border = border;
end
Look();

win.title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall");
win.title:SetFont(FONT, 11);
win.title:SetPoint("TOPLEFT", win, "TOPLEFT", 8, -7);
win.title:SetText("Splits");
win.title:SetTextColor(1, 0.82, 0);
-- (1.41) the run's goblin portals gone through, and your best run's, beside the title
win.portals = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
win.portals:SetFont(FONT, 10);
win.portals:SetJustifyH("LEFT");
win.portals:SetPoint("LEFT", win.title, "RIGHT", 8, 0);
win.portals:SetTextColor(0.85, 0.85, 0.85);
win.portalsHit = CreateFrame("Frame", nil, win);
win.portalsHit:SetPoint("TOPLEFT", win.portals, "TOPLEFT", -2, 2);
win.portalsHit:SetPoint("BOTTOMRIGHT", win.portals, "BOTTOMRIGHT", 2, -2);
win.portalsHit:EnableMouse(true);
win.portalsHit:SetScript("OnEnter", function(self)
	local t = SP.tally;
	if not (t and GameTooltip) then
		return;
	end
	GameTooltip:SetOwner(self, "ANCHOR_LEFT");
	GameTooltip:AddLine("Goblin portals", 1, 0.82, 0);
	if t.got then
		GameTooltip:AddLine(string.format("This run: %d gone through%s", t.got,
			(t.missed or 0) > 0 and string.format(", %d came and closed untaken", t.missed) or ""), 1, 1, 1);
	end
	if t.best then
		GameTooltip:AddLine(string.format("Your best run: %d", t.best), 1, 1, 1);
	end
	GameTooltip:AddLine("A gold coin by a boss: a portal gone through before that kill (a silver one: one that closed untaken). By your best run's time: that run's.", 0.7, 0.7, 0.7, true);
	GameTooltip:Show();
end);
win.portalsHit:SetScript("OnLeave", function()
	if GameTooltip then
		GameTooltip:Hide();
	end
end);

-- The title's tally: "coin 2 · best 3" (nothing for what isn't known, never a 0 for it).
function SP.TallyText(t)
	if not t or (not t.got and not t.best) then
		return "";
	end
	local COIN = LW.meter and LW.meter.COIN or "";
	local s = "";
	if t.got then
		s = COIN .. " " .. tostring(t.got);
	end
	if t.best then
		s = s .. (s ~= "" and "  " or "") .. "|cff808080best " .. tostring(t.best) .. "|r";
	end
	return s;
end
win.head = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
win.head:SetFont(FONT, 10);
win.head:SetJustifyH("LEFT");
win.head:SetPoint("TOPLEFT", win, "TOPLEFT", 8, -24);
-- the boss up, or the next one coming, at the heading's right end
win.next = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
win.next:SetFont(FONT, 10);
win.next:SetJustifyH("RIGHT");
win.next:SetPoint("TOPRIGHT", win, "TOPRIGHT", -8, -24);

-- Restart: the quick restart (Reset.lua), the same as its key
win.restart = CreateFrame("Button", nil, win);
win.restart:SetHeight(14);
win.restart:SetWidth(44);
win.restart:SetPoint("TOPRIGHT", win, "TOPRIGHT", -6, -6);
win.restart.text = win.restart:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall");
win.restart.text:SetFont(FONT, 9);
win.restart.text:SetPoint("CENTER", win.restart, "CENTER", 0, 0);
win.restart.text:SetText("Restart");
win.restart.text:SetTextColor(0.9, 0.45, 0.3);
win.restart:SetScript("OnClick", function()
	if LW.reset then
		LW.reset.Press();
	end
end);
win.restart:SetScript("OnEnter", function(self)
	if GameTooltip then
		GameTooltip:SetOwner(self, "ANCHOR_LEFT");
		GameTooltip:AddLine("Restart the run", 1, 0.82, 0);
		GameTooltip:AddLine("Ends it as a loss (everything it earned is kept) and starts it over.", 1, 1, 1);
		GameTooltip:AddLine("A key for it: Key Bindings > Lair Watch.", 1, 1, 1);
		GameTooltip:Show();
	end
end);
win.restart:SetScript("OnLeave", function()
	if GameTooltip then
		GameTooltip:Hide();
	end
end);

win.rows = {};
local function Row(i)
	local row = win.rows[i];
	if not row then
		row = CreateFrame("Button", nil, win);
		row:SetHeight(ROW_H - 1);
		row:SetWidth(Width() - 14);
		row:SetPoint("TOPLEFT", win, "TOPLEFT", 7, -38 - (i - 1) * ROW_H);
		row.bar = row:CreateTexture(nil, "ARTWORK");
		row.bar:SetTexture(BAR);
		row.bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0);
		row.bar:SetHeight(ROW_H - 1);
		row.left = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
		row.left:SetFont(FONT, 10, "OUTLINE");
		row.left:SetJustifyH("LEFT");
		row.left:SetPoint("LEFT", row, "LEFT", 3, 0);
		row.right = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
		row.right:SetFont(FONT, 10, "OUTLINE");
		row.right:SetJustifyH("RIGHT");
		row.right:SetPoint("RIGHT", row, "RIGHT", -3, 0);
		row:EnableMouse(true);
		row:SetScript("OnEnter", function(self)
			if not self.line or not GameTooltip then
				return;
			end
			GameTooltip:SetOwner(self, "ANCHOR_LEFT");
			GameTooltip:AddLine(self.line.name, 1, 0.82, 0);
			for _, t in ipairs(self.line.tip or {}) do
				GameTooltip:AddLine(t, 1, 1, 1);
			end
			GameTooltip:Show();
		end);
		row:SetScript("OnLeave", function()
			if GameTooltip then
				GameTooltip:Hide();
			end
		end);
		win.rows[i] = row;
	end
	return row;
end

win:EnableMouseWheel(true);
win:SetScript("OnMouseWheel", function(_, delta)
	SP.scroll = max(0, SP.scroll - (delta or 0));
	SP.Update();
end);
win:SetScript("OnDragStart", function(self)
	if not Cfg().splitsLocked then
		self:StartMoving();
	end
end);
win:SetScript("OnDragStop", function(self)
	self:StopMovingOrSizing();
	local p, _, rp, x, y = self:GetPoint(1);
	if LairWatchDB then
		LairWatchDB.splitsPos = { p, rp, x, y };
	end
end);

function SP.Place()
	win:ClearAllPoints();
	local p = LairWatchDB and LairWatchDB.splitsPos;
	if p and p[1] then
		win:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0);
	else
		win:SetPoint("RIGHT", UIParent, "RIGHT", -40, 160);
	end
	win:SetScale(max(0.5, min(2, tonumber(Cfg().splitsScale) or 1)));
end

-- A new size from its corner (edit mode, or the grip outside it): `w` by `h` in the window's own
-- units; the height sets the most lines it shows (it fits itself to fewer).
function SP.Resize(w, h)
	local cfg = Cfg();
	cfg.splitsWidth = max(SP.WIDTH_LO, min(SP.WIDTH_HI, floor((tonumber(w) or W) + 0.5)));
	-- dragged above its last line: fewer lines (the rest scroll); dragged past the most it shows:
	-- more; anywhere between (it's fitted to fewer lines than its most) the most stays as it was
	local want = floor(((tonumber(h) or 0) - SP.PAD) / ROW_H + 0.5);
	local rows = Rows();
	local shown = max(1, min(rows, getn(SP.lines or {})));
	if want < shown or want > rows then
		cfg.splitsRows = max(3, min(20, want));
	end
	if cfg.splitsShow then
		SP.Update();
	end
end

-- the grip in its corner: drag to resize (not while it's locked)
win.grip = CreateFrame("Button", nil, win);
win.grip:SetWidth(14);
win.grip:SetHeight(14);
win.grip:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -2, 2);
win.grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up");
win.grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down");
win.grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight");
win.grip:EnableMouse(true);
win.grip:SetScript("OnMouseDown", function(_, button)
	if (button == nil or button == "LeftButton") and not Cfg().splitsLocked and LW.edit then
		LW.edit.BeginResize("splits");
	end
end);
win.grip:SetScript("OnMouseUp", function()
	if LW.edit then
		LW.edit.EndDrag();
	end
end);
win.grip:SetScript("OnEnter", function(self)
	if GameTooltip then
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
		GameTooltip:AddLine("Drag to resize", 1, 1, 1);
		GameTooltip:Show();
	end
end);
win.grip:SetScript("OnLeave", function()
	if GameTooltip then
		GameTooltip:Hide();
	end
end);

-- The corner grip: while the mouse is over the window (it would cover the last line's time
-- otherwise), or while it's dragged; never while it's locked.
function SP.Grip()
	local want = not Cfg().splitsLocked;
	if want and type(MouseIsOver) == "function" then
		want = MouseIsOver(win) or (LW.edit and LW.edit.Dragging and LW.edit.Dragging()) and true or false;
	end
	if want then
		if not win.grip:IsShown() then
			win.grip:Show();
		end
	elseif win.grip:IsShown() then
		win.grip:Hide();
	end
end
win:SetScript("OnUpdate", function()
	SP.Grip();
end);

-- The window drawn from the record as it stands.
function SP.Update()
	local cfg = Cfg();
	local ME = LW.meter;
	if not cfg.splitsShow or not ME then
		win:Hide();
		return;
	end
	Look();
	local r, live = ME.Run();
	local head, lines, nxt, tally = ME.Lines("splits", r, live);
	lines = lines or {};
	SP.head, SP.lines, SP.next, SP.tally = head, lines, nxt, tally;
	local tt = cfg.splitsPortals ~= false and SP.TallyText(tally) or "";
	win.portals:SetText(tt);
	if tt ~= "" then
		win.portals:Show();
		win.portalsHit:Show();
	else
		win.portals:Hide();
		win.portalsHit:Hide();
	end
	local rows = Rows();
	local width = Width();
	win.next:SetText(nxt or "");
	if nxt then
		win.next:Show();
	else
		win.next:Hide();
	end
	-- the heading takes what's left of the line (cut short with "..." if need be)
	local nw = nxt and (win.next:GetStringWidth() or 0) + 8 or 0;
	win.head:SetWidth(max(40, width - 16 - nw));
	win.head:SetText(head);
	win:SetWidth(width);
	win:SetScale(max(0.5, min(2, tonumber(cfg.splitsScale) or 1)));
	SP.scroll = min(SP.scroll, max(0, getn(lines) - rows));
	local COL = ME.COL;
	for i = 1, rows do
		local row = Row(i);
		row:SetWidth(width - 14);
		local line = lines[i + SP.scroll];
		if line then
			row.line = line;
			row.left:SetText(line.name);
			row.right:SetText(line.right);
			local c = line.color or COL.plain;
			row.bar:SetVertexColor(c[1], c[2], c[3], 0.85);
			row.bar:SetWidth(max(1, (width - 14) * max(0, min(1, line.frac or 0))));
			if (line.frac or 0) > 0 then
				row.bar:Show();
			else
				row.bar:Hide();
			end
			row.left:Show();
			row.right:Show();
			row:Show();
		else
			row.line = nil;
			row:Hide();
		end
	end
	for i = rows + 1, getn(win.rows) do
		win.rows[i]:Hide();
		win.rows[i].line = nil;
	end
	-- fitted to its lines: no room left under the last one
	local shown = max(1, min(rows, getn(lines) - SP.scroll));
	win:SetHeight(SP.PAD + shown * ROW_H);
	SP.Grip();
	win:Show();
end

local acc = 0;
local tick = CreateFrame("Frame");
tick:SetScript("OnUpdate", function(_, elapsed)
	acc = acc + (elapsed or 0);
	if acc < 0.5 then
		return;
	end
	acc = 0;
	if Cfg().splitsShow then
		pcall(SP.Update);
	elseif win:IsShown() then
		win:Hide();
	end
end);

-- /lairs splits [lock | unlock | reset]: shows or hides the window.
function SP.Slash(arg, print)
	local cfg = Cfg();
	arg = string.lower(arg or "");
	if arg == "lock" or arg == "unlock" then
		cfg.splitsLocked = arg == "lock";
		cfg.splitsShow = true;
	elseif arg == "reset" then
		if LairWatchDB then
			LairWatchDB.splitsPos = nil;
		end
		cfg.splitsShow = true;
	elseif arg == "" then
		cfg.splitsShow = not cfg.splitsShow;
	else
		cfg.splitsShow = true;
	end
	SP.Place();
	SP.Update();
	if print then
		print("splits window " .. (cfg.splitsShow and "shown" or "hidden")
			.. (cfg.splitsLocked and ", locked" or ", unlocked (drag it)") .. ". /lairs splits lock, unlock, reset; /lairs pb for your best runs.");
	end
end
