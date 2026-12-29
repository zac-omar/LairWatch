-- LairWatch: the 3D pointer to the nearest guardian, and the next guardian's timer in its place.
--
-- The arrow is a 3D model (an extruded arrow wearing the art in the repository's assets/: the gold one,
-- arrow_atlas_gold.jpg, by default, or the steel one, arrow_atlas.jpg) rendered at 64 headings, as it lies on the
-- ground under the game's camera, into Textures\ArrowGold.tga and Textures\Arrow3D.tga (8 x 8 frames of 128 px;
-- tools/render_arrow.py). Frame k's tip points k * 360/64 degrees clockwise from straight up on the screen. Each frame the pointer works out which way the nearest guardian lies on the screen (a point a few
-- yards from you toward it, through the camera) and shows the frame nearest that way, turning smoothly; under it,
-- the guardian's name and how far it is.

LairWatch = LairWatch or {};
local LW = LairWatch;
local Say, Tint, Shade, SeenOn = LW.Say, LW.Tint, LW.Shade, LW.Seen; -- (Draw.lua: only what changed is sent)
local sqrt, floor, min, max, abs, sin, cos, atan2 = math.sqrt, math.floor, math.min, math.max, math.abs, math.sin,
	math.cos, math.atan2;
local PI = math.pi;

local TEXTURES = {
	gold = "Interface\\AddOns\\LairWatch\\Textures\\ArrowGold",
	steel = "Interface\\AddOns\\LairWatch\\Textures\\Arrow3D",
};
LW.POINTER_TEXTURES = TEXTURES;
local FRAMES, GRID = 64, 8;
local FONT = "Fonts\\FRIZQT__.TTF";

local P = CreateFrame("Frame", "LairWatchPointer", UIParent);
LW.pointer = P;
P:SetWidth(72);
P:SetHeight(72);
P:SetPoint("TOP", UIParent, "TOP", 0, -150);
P:SetFrameStrata("MEDIUM");
P:SetMovable(true);
P:SetClampedToScreen(true);
P:RegisterForDrag("LeftButton");
P:Hide();

P.arrow = P:CreateTexture(nil, "ARTWORK");
P.arrow:SetAllPoints(P);

-- The arrow's art for the style set (unknown styles: the gold one).
local function SetStyle(style)
	local tex = TEXTURES[style] or TEXTURES.gold;
	if P.tex ~= tex then
		P.arrow:SetTexture(tex);
		P.arrow.vr = nil; -- (its colour sent again on a new image)
		P.tex = tex;
		P.k = nil;   -- set the frame's coordinates again on the new sheet
	end
end
SetStyle("gold");
P.name = P:CreateFontString(nil, "OVERLAY");
P.name:SetFont(FONT, 13, "OUTLINE");
P.name:SetPoint("TOP", P, "BOTTOM", 0, 6);
P.dist = P:CreateFontString(nil, "OVERLAY");
P.dist:SetFont(FONT, 12, "OUTLINE");
P.dist:SetPoint("TOP", P.name, "BOTTOM", 0, -1);
P.distUnder = "name";
P.dist:SetTextColor(1, 1, 1, 1);

local function Dist(ax, ay, bx, by)
	local dx, dy = ax - bx, ay - by;
	return sqrt(dx * dx + dy * dy);
end

-- The frame k on the sheet.
local function ShowFrame(k)
	if P.k == k then
		return;
	end
	P.k = k;
	local col, row = k % GRID, floor(k / GRID);
	P.arrow:SetTexCoord(col / GRID, (col + 1) / GRID, row / GRID, (row + 1) / GRID);
end
LW.PointerFrame = function()
	return P.k;
end

-- Which way (x, y, z) lies from you on the screen: radians clockwise from straight up, or nil.
local function ScreenAngle(hx, hy, hz, tx, ty, tz)
	local d = Dist(hx, hy, tx, ty);
	if d < 0.5 then
		return nil;
	end
	if type(AZS_ProjectWorldPoint) == "function" then
		local ax, ay = AZS_ProjectWorldPoint(hx, hy, hz or tz);
		local step = min(6, d);
		local bx, by = AZS_ProjectWorldPoint(hx + (tx - hx) / d * step, hy + (ty - hy) / d * step, hz or tz);
		if ax and bx and (abs(bx - ax) > 1e-3 or abs(by - ay) > 1e-3) then
			return atan2(bx - ax, by - ay);
		end
	end
	-- no camera to ask: by your facing (radians from north, counter-clockwise), north being ahead
	local pos = type(AZS_GetPlayerPosition) == "function" and AZS_GetPlayerPosition();
	local facing = type(pos) == "table" and tonumber(pos.facing);
	if facing then
		local bearing = atan2(ty - hy, tx - hx);   -- from north (x), counter-clockwise (toward y, west)
		return -(bearing - facing);
	end
	return nil;
end

LW.ScreenAngle = ScreenAngle;
LW.POINTER_FRAMES, LW.POINTER_GRID = FRAMES, GRID;

-- The nearest guardian the settings let it point at: its place, name and whether it's awake (one
-- table, filled again each time).
local target = {};
local function Nearest(cfg, hx, hy, now)
	local S = LW.state;
	local best, bx, by, bz, bd;
	for _, index in ipairs(S.order) do
		local rec = S.lairs[index];
		if rec then
			local x, y, z;
			if rec.state == "asleep" and cfg.pointerAsleep and rec.home then
				x, y, z = rec.home.x, rec.home.y, rec.home.z;
			elseif rec.state == "awake" and cfg.pointerAwake and LW.GuardianAt then
				x, y, z = LW.GuardianAt(rec, now);
			end
			if x and y then
				local d = Dist(hx, hy, x, y);
				if not bd or d < bd then
					best, bx, by, bz, bd = rec, x, y, z, d;
				end
			end
		end
	end
	if not best then
		return nil;
	end
	local t = target;
	t.x, t.y, t.z, t.name, t.awake = bx, by, bz or 0, best.name, best.state == "awake";
	return t, bd;
end
LW.PointerTarget = Nearest;

local function Wrap(a)
	return a - 2 * PI * floor((a + PI) / (2 * PI));
end

-- ─── the next guardian's timer, in the pointer's place while the pointer isn't showing ─────────

local T = CreateFrame("Frame", "LairWatchNextTimer", UIParent);
LW.nextTimer = T;
T:SetWidth(160);
T:SetHeight(60);
T:SetPoint("CENTER", P, "CENTER", 0, 0);
T:SetFrameStrata("MEDIUM");
T:SetMovable(true);
T:SetClampedToScreen(true);
T:RegisterForDrag("LeftButton");
T:Hide();
T.label = T:CreateFontString(nil, "OVERLAY");
T.label:SetFont(FONT, 11, "OUTLINE");
T.label:SetTextColor(0.85, 0.85, 0.85, 1);
T.label:SetText("Next guardian");
T.name = T:CreateFontString(nil, "OVERLAY");
T.name:SetFont(FONT, 13, "OUTLINE");
T.time = T:CreateFontString(nil, "OVERLAY");
T.time:SetPoint("CENTER", T, "CENTER", 0, -6);

-- What sits over the time: the label, then the name, as their settings say (laid out on a change).
local function LayTimer(cfg)
	local key = (cfg.nextTimerLabel and 1 or 0) + (cfg.nextTimerName and 2 or 0);
	local size = cfg.nextTimerSize or 26;
	if T.key == key and T.size == size then
		return;
	end
	T.key, T.size = key, size;
	T.time:SetFont(FONT, size, "OUTLINE");
	T.name:ClearAllPoints();
	T.label:ClearAllPoints();
	T.name:SetPoint("BOTTOM", T.time, "TOP", 0, 1);
	T.label:SetPoint("BOTTOM", cfg.nextTimerName and T.name or T.time, "TOP", 0, 1);
	T:SetWidth(max(160, size * 5));
	T:SetHeight(size + 40);
end

-- Where it stands: dragged somewhere of its own, else on the pointer.
function LW.PlaceTimer()
	local _, db = LW.Settings();
	T:ClearAllPoints();
	local p = db and db.timerPos;
	if p and p[1] then
		T:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0);
	else
		T:SetPoint("CENTER", P, "CENTER", 0, 0);
	end
end

local lastSecs;
local function UpdateTimer(cfg, pointerShown)
	local want = cfg and cfg.enabled and cfg.nextTimer and LW.Active and LW.Active()
		and (cfg.nextTimerWhen == "hidden" and not pointerShown or not cfg.pointer);
	local rec, left;
	if want and LW.Soonest then
		rec, left = LW.Soonest();
	end
	if not left then
		if T:IsShown() then
			T:Hide();
		end
		return;
	end
	LayTimer(cfg);
	local secs = floor(left + 0.5);
	if secs ~= lastSecs then
		T.time:SetText(secs >= 60 and string.format("%d:%02d", floor(secs / 60), secs % 60) or string.format("%d", secs));
		lastSecs = secs;
	end
	local soon = (cfg.nextTimerSoon or 0) > 0 and left <= cfg.nextTimerSoon;
	local c = soon and LW.COLOR.timerSoon or LW.COLOR.timer or { 1, 0.85, 0.45 };
	Tint(T.time, c[1], c[2], c[3], 1);
	if cfg.nextTimerName then
		Say(T.name, rec.name or "Next lair");
		Tint(T.name, c[1], c[2], c[3], 1);
		SeenOn(T.name, true);
	else
		SeenOn(T.name, false);
	end
	SeenOn(T.label, cfg.nextTimerLabel);
	LW.Look(T, cfg.nextTimerAlpha or 1, not cfg.nextTimerLocked);
	if not T:IsShown() then
		T:Show();
	end
end
LW.UpdateTimer = UpdateTimer;

T:SetScript("OnDragStart", function(self)
	local cfg = LW.Settings();
	if cfg and not cfg.nextTimerLocked then
		self:StartMoving();
	end
end);
T:SetScript("OnDragStop", function(self)
	self:StopMovingOrSizing();
	local _, db = LW.Settings();
	if db then
		local point, _, rel, x, y = self:GetPoint(1);
		db.timerPos = { point, rel, x, y };
	end
end);
T:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOM");
	GameTooltip:AddLine("Next guardian");
	GameTooltip:AddLine("When the next empty lair takes its guardian. Drag to move it (lock it in the settings).", 1, 1, 1, true);
	GameTooltip:Show();
end);
T:SetScript("OnLeave", function()
	GameTooltip:Hide();
end);

local function Pointer(elapsed)
	local cfg = LW.Settings();
	if not (cfg and cfg.enabled and cfg.pointer and LW.Active and LW.Active() and LW.ReadHero and LW.ReadHero()) then
		if P:IsShown() then
			P:Hide();
		end
		return false;
	end
	local h = LW.state.hero;
	local now = GetTime();
	local t, d = Nearest(cfg, h.x, h.y, now);
	if not t or (cfg.pointerHideYd and cfg.pointerHideYd > 0 and d <= cfg.pointerHideYd) then
		if P:IsShown() then
			P:Hide();
		end
		return false;
	end
	SetStyle(cfg.pointerStyle);
	local want = ScreenAngle(h.x, h.y, h.z, t.x, t.y, t.z);
	if want then
		if not P.phi then
			P.phi = want;
		else
			-- turn toward it smoothly (a large turn takes about a fifth of a second)
			local diff = Wrap(want - P.phi);
			P.phi = Wrap(P.phi + diff * min(1, (elapsed or 0.016) * 12));
		end
	end
	if P.phi then
		ShowFrame(floor((P.phi % (2 * PI)) / (2 * PI) * FRAMES + 0.5) % FRAMES);
	end
	-- its size, opacity, tint and bob
	local size = cfg.pointerSize or 72;
	if P.size ~= size then
		P:SetWidth(size);
		P:SetHeight(size);
		P.size = size;
	end
	local c = LW.COLOR.pointer or { 1, 1, 1 };
	Shade(P.arrow, c[1], c[2], c[3], 1);
	local bob = cfg.pointerBob and sin(now * 2.6) * size * 0.04 or 0;
	if P.bob == nil or abs(P.bob - bob) > 0.2 then
		P.arrow:ClearAllPoints();
		P.arrow:SetPoint("TOPLEFT", P, "TOPLEFT", 0, bob);
		P.arrow:SetPoint("BOTTOMRIGHT", P, "BOTTOMRIGHT", 0, bob);
		P.bob = bob;
	end
	-- the name and the distance under it, each by its own setting (the distance right under the arrow
	-- when the name is off)
	if cfg.pointerName then
		local col = t.awake and LW.COLOR.awake or LW.COLOR.asleep;
		Say(P.name, t.awake and (t.name or "Guardian") .. " (awake)" or t.name or "Guardian");
		Tint(P.name, col[1], col[2], col[3], 1);
		SeenOn(P.name, true);
	else
		SeenOn(P.name, false);
	end
	if cfg.pointerDist then
		local under = cfg.pointerName and "name" or "arrow";
		if P.distUnder ~= under then
			P.dist:ClearAllPoints();
			if under == "name" then
				P.dist:SetPoint("TOP", P.name, "BOTTOM", 0, -1);
			else
				P.dist:SetPoint("TOP", P, "BOTTOM", 0, 6);
			end
			P.distUnder = under;
		end
		LW.SayYards(P.dist, floor(d + 0.5));
		SeenOn(P.dist, true);
	else
		SeenOn(P.dist, false);
	end
	LW.Look(P, cfg.pointerAlpha or 1, not cfg.pointerLocked);
	if not P:IsShown() then
		P:Show();
	end
	return true;
end

local function Update(elapsed)
	local shown = Pointer(elapsed);
	UpdateTimer(LW.Settings(), shown);
end
LW.UpdatePointer = Update;

-- Where it stands: the saved place, else top centre.
function LW.PlacePointer()
	local _, db = LW.Settings();
	P:ClearAllPoints();
	local p = db and db.pointerPos;
	if p and p[1] then
		P:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0);
	else
		P:SetPoint("TOP", UIParent, "TOP", 0, -150);
	end
end

P:SetScript("OnDragStart", function(self)
	local cfg = LW.Settings();
	if cfg and not cfg.pointerLocked then
		self:StartMoving();
	end
end);
P:SetScript("OnDragStop", function(self)
	self:StopMovingOrSizing();
	local _, db = LW.Settings();
	if db then
		local point, _, rel, x, y = self:GetPoint(1);
		db.pointerPos = { point, rel, x, y };
	end
end);
P:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOM");
	GameTooltip:AddLine("Nearest guardian");
	GameTooltip:AddLine("Drag to move it (lock it in the settings, Guardians page).", 1, 1, 1, true);
	GameTooltip:Show();
end);
P:SetScript("OnLeave", function()
	GameTooltip:Hide();
end);

-- every frame, on its own driver (the pointer shows whether or not anything is drawn on the ground)
local driver = CreateFrame("Frame");
driver:SetScript("OnUpdate", function(_, elapsed)
	Update(elapsed);
end);
