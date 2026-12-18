-- LairWatch: two buttons on the minimap's edge (round, like the compass; or squares beside it, a
-- setting) that flip the game's own settings without opening them.
--
--   * Spell effects: the Video window's Screen & Effects > Spell Effects slider (the CVar
--     azsCombatFxLimit, AzerothSurvivors\Graphics.lua: Off 4, Low 3, Medium 2, Full 0, Auto 5).
--     A click turns them off (or down to Low, a setting), and the next puts back the level it had.
--   * Damage numbers: the Interface > Floating Combat Text window's "Show damage" box (the CVar
--     CombatDamage: "Display damage numbers over hostile creatures when damaged"), with the pet's
--     damage numbers beside it; a setting takes the heal numbers and your own floating combat text
--     along too. A click turns them off, the next puts back what they were.
-- Both write the game's own settings with SetCVar, as its windows do, so the windows show the change
-- and it is kept as the game keeps it. Each button shows the setting as it stands, whoever changed it.

LairWatch = LairWatch or {};
local LW = LairWatch;
local TG = {};
LW.toggles = TG;

local function Cfg()
	return (LW.Settings and LW.Settings()) or nil;
end

local FX = "azsCombatFxLimit";
TG.FX_OFF = { off = 4, low = 3 };
-- What the damage-numbers button turns off: "damage" (the numbers over enemies, yours and your
-- pet's) or "all" (the heal numbers and your own floating combat text too).
TG.NUMS = {
	damage = { "CombatDamage", "PetMeleeDamage", "PetSpellDamage" },
	all = { "CombatDamage", "PetMeleeDamage", "PetSpellDamage", "CombatHealing", "enableCombatText" },
};
local ICON = {
	fx = "Interface\\Icons\\Spell_Fire_Fireball02",
	nums = "Interface\\Icons\\Ability_Warrior_DecisiveStrike",
};
local OFF_MARK = "Interface\\Buttons\\UI-GroupLoot-Pass-Up";

local function Get(cvar)
	local ok, v = pcall(GetCVar, cvar);
	if ok then
		return v;
	end
	return nil;
end
local function Set(cvar, v)
	if type(SetCVar) == "function" then
		pcall(SetCVar, cvar, v);
	end
end

-- Whether the game has the setting at all (nil when this client doesn't know the CVar).
function TG.Has(which)
	if which == "fx" then
		return Get(FX) ~= nil;
	end
	return Get("CombatDamage") ~= nil;
end

-- Whether the effects or the numbers show now.
function TG.On(which)
	if which == "fx" then
		local v = tonumber(Get(FX) or "");
		local cfg = Cfg();
		local off = TG.FX_OFF[cfg and cfg.mmFxOff or "off"] or 4;
		return not (v == 4 or v == off);
	end
	return Get("CombatDamage") ~= "0";
end

-- Flip one; returns whether it shows now.
function TG.Toggle(which)
	local cfg = Cfg();
	if not cfg or not TG.Has(which) then
		return nil;
	end
	if which == "fx" then
		if TG.On("fx") then
			cfg.mmFxWas = Get(FX);
			Set(FX, string.format("%.2f", TG.FX_OFF[cfg.mmFxOff] or 4));
		else
			local was = tonumber(cfg.mmFxWas or "");
			if not was or was == 4 or was == 3 then
				was = 5;   -- Auto, the game's own default
			end
			Set(FX, string.format("%.2f", was));
		end
	else
		local list = TG.NUMS[cfg.mmNumsWhat] or TG.NUMS.damage;
		if TG.On("nums") then
			local was = {};
			for i = 1, table.getn(list) do
				was[list[i]] = Get(list[i]);
				Set(list[i], "0");
			end
			cfg.mmNumsWas = was;
		else
			local was = cfg.mmNumsWas or {};
			for i = 1, table.getn(list) do
				local v = was[list[i]];
				if v == nil or v == "0" then
					v = "1";
				end
				-- your own floating combat text goes back only if it was on before
				if list[i] == "enableCombatText" and was[list[i]] == "0" then
					v = "0";
				end
				Set(list[i], v);
			end
		end
	end
	TG.Refresh();
	return TG.On(which);
end

-- ─── the buttons ────────────────────────────────────────────────────────────────────────────────

local holder, buttons = nil, {};
local ORDER = { "fx", "nums" };
local LABEL = { fx = "FX", nums = "123" };
local ANGLE = { fx = "mmFxAngle", nums = "mmNumsAngle" };
local ANGLE0 = { fx = 229, nums = 253 };
local TIP = {
	fx = { "Spell effects", "The game's Spell Effects setting (Video > Screen & Effects)" },
	nums = { "Damage numbers", "The game's Show damage setting (Interface > Floating Combat Text)" },
};
local FLAT = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
	insets = { left = 1, right = 1, top = 1, bottom = 1 } };

local function Ring(cfg)
	return (cfg and cfg.mmStyle or "ring") ~= "side";
end
TG.Ring = Ring;

local function Look(b)
	local cfg = Cfg();
	local has = TG.Has(b.which);
	local on = has and TG.On(b.which);
	b.icon:SetDesaturated(not on);
	b.icon:SetVertexColor(on and 1 or 0.55, on and 1 or 0.55, on and 1 or 0.55);
	if on then
		b.mark:Hide();
	else
		b.mark:Show();
	end
	if cfg and cfg.mmLabels then
		b.label:SetText(LABEL[b.which]);
		b.label:Show();
	else
		b.label:Hide();
	end
	b.on = on;
end

-- Its look: round on the ring (the compass's own border, icon and highlight), or a square.
local function Skin(b, ring, size)
	if b.ring == ring and b.size == size then
		return;
	end
	b.ring, b.size = ring, size;
	b.icon:ClearAllPoints();
	b.mark:ClearAllPoints();
	b.label:ClearAllPoints();
	if ring then
		b:SetWidth(31);
		b:SetHeight(31);
		b:SetBackdrop(nil);
		b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight");
		b.icon:SetTexCoord(0.05, 0.95, 0.05, 0.95);
		b.icon:SetWidth(20);
		b.icon:SetHeight(20);
		b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 6, -5);
		b.mark:SetWidth(16);
		b.mark:SetHeight(16);
		b.mark:SetPoint("CENTER", b.icon, "CENTER", 0, 0);
		b.label:SetPoint("CENTER", b.icon, "CENTER", 0, 0);
		b.border:Show();
	else
		b:SetWidth(size);
		b:SetHeight(size);
		b:SetBackdrop(FLAT);
		b:SetBackdropColor(0, 0, 0, 0.6);
		b:SetBackdropBorderColor(0, 0, 0, 1);
		b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square");
		b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
		b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1);
		b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1);
		b.mark:SetPoint("TOPLEFT", b, "TOPLEFT", 3, -3);
		b.mark:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 3);
		b.label:SetPoint("BOTTOM", b, "BOTTOM", 0, 2);
		b.border:Hide();
	end
end

-- On the ring: at its angle, as far out as the compass.
local function PlaceOnRing(b, cfg)
	local mm = Minimap or UIParent;
	local a = (tonumber(cfg[ANGLE[b.which]]) or ANGLE0[b.which]) * math.pi / 180;
	local r = (mm:GetWidth() or 140) / 2 + 10;
	b:ClearAllPoints();
	b:SetPoint("CENTER", mm, "CENTER", r * math.cos(a), r * math.sin(a));
end
TG.PlaceOnRing = PlaceOnRing;

-- On the ring, a drag takes it round the edge with the cursor.
local function DragRound(b)
	local cfg = Cfg();
	local mm = Minimap;
	if not (cfg and mm) then
		return;
	end
	local x, y = GetCursorPosition();
	local sc = mm:GetEffectiveScale() or 1;
	local cx, cy = mm:GetCenter();
	if x and cx then
		cfg[ANGLE[b.which]] = math.floor(math.atan2(y / sc - cy, x / sc - cx) * 180 / math.pi + 0.5) % 360;
		PlaceOnRing(b, cfg);
	end
end
TG.DragRound = DragRound;

local function Make(which)
	local b = CreateFrame("Button", "LairWatchToggle_" .. which, holder);
	b.which = which;
	b:SetFrameStrata("MEDIUM");
	b:SetFrameLevel(((Minimap and Minimap:GetFrameLevel()) or 0) + 10);
	local ic = b:CreateTexture(nil, "ARTWORK");
	ic:SetTexture(ICON[which]);
	b.icon = ic;
	local mk = b:CreateTexture(nil, "OVERLAY");
	mk:SetTexture(OFF_MARK);
	mk:SetAlpha(0.85);
	b.mark = mk;
	local bd = b:CreateTexture(nil, "OVERLAY");
	bd:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder");
	bd:SetWidth(53);
	bd:SetHeight(53);
	bd:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0);
	b.border = bd;
	local lb = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall");
	lb:SetTextColor(1, 1, 1);
	b.label = lb;
	b:RegisterForClicks("LeftButtonUp");
	b:RegisterForDrag("LeftButton");
	b:SetScript("OnClick", function(self)
		local on = TG.Toggle(self.which);
		if on == nil then
			LW.Print(TIP[self.which][1] .. ": this game doesn't have that setting.");
		end
		if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(self) then
			self:GetScript("OnEnter")(self);
		end
	end);
	b:SetScript("OnDragStart", function(self)
		local cfg = Cfg();
		if not cfg or cfg.mmLock then
			return;
		end
		if Ring(cfg) then
			self:SetScript("OnUpdate", function() DragRound(self); end);
		elseif IsShiftKeyDown() then
			holder:StartMoving();
			self.moving = true;
		end
	end);
	b:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil);
		if self.moving then
			self.moving = nil;
			holder:StopMovingOrSizing();
			TG.SaveSpot();
		elseif LW.OnSettingsChanged then
			LW.OnSettingsChanged();
		end
	end);
	b:SetScript("OnEnter", function(self)
		local cfg = Cfg();
		if not (cfg and cfg.mmTips) then
			return;
		end
		GameTooltip:SetOwner(self, "ANCHOR_LEFT");
		GameTooltip:AddLine(TIP[self.which][1] .. ": " .. (not TG.Has(self.which) and "not in this game"
			or (TG.On(self.which) and "|cff40ff40on|r" or "|cffff4040off|r")));
		GameTooltip:AddLine(TIP[self.which][2], 1, 1, 1, true);
		GameTooltip:AddLine("Click: turn " .. (TG.On(self.which) and "off" or "on"), 1, 1, 1);
		if not cfg.mmLock then
			GameTooltip:AddLine(Ring(cfg) and "Drag: move it round the minimap" or "Shift-drag: move these buttons", 1, 1, 1);
		end
		GameTooltip:Show();
	end);
	b:SetScript("OnLeave", function()
		GameTooltip:Hide();
	end);
	buttons[which] = b;
	return b;
end

-- Where the holder sits beside the minimap: by its side (mmSide) and moved by (mmX, mmY) from there.
-- On the ring it's only a point at the minimap's middle that the buttons hang from.
local function Anchor(cfg)
	local mm = Minimap or UIParent;
	local side = cfg.mmSide or "left";
	holder:ClearAllPoints();
	if Ring(cfg) then
		holder:SetPoint("CENTER", mm, "CENTER", 0, 0);
	elseif side == "right" then
		holder:SetPoint("TOPLEFT", mm, "TOPRIGHT", 4 + (cfg.mmX or 0), cfg.mmY or 0);
	elseif side == "below" then
		holder:SetPoint("TOPLEFT", mm, "BOTTOMLEFT", cfg.mmX or 0, -4 + (cfg.mmY or 0));
	else
		holder:SetPoint("TOPRIGHT", mm, "TOPLEFT", -4 + (cfg.mmX or 0), cfg.mmY or 0);
	end
end

-- After a shift-drag (beside it): the move kept as the nudge from the side's own spot.
function TG.SaveSpot()
	local cfg = Cfg();
	if not (cfg and holder) or Ring(cfg) then
		return;
	end
	local hx, hy = holder:GetLeft(), holder:GetTop();
	cfg.mmX, cfg.mmY = 0, 0;
	Anchor(cfg);
	local ax, ay = holder:GetLeft(), holder:GetTop();
	if hx and ax then
		cfg.mmX, cfg.mmY = math.floor(hx - ax + 0.5), math.floor(hy - ay + 0.5);
	end
	Anchor(cfg);
	if LW.OnSettingsChanged then
		LW.OnSettingsChanged();
	end
end

function TG.Refresh()
	local cfg = Cfg();
	if not cfg then
		return;
	end
	if not holder then
		holder = CreateFrame("Frame", "LairWatchToggles", Minimap or UIParent);
		holder:SetMovable(true);
		holder:SetClampedToScreen(true);
		holder:SetFrameStrata("MEDIUM");
		holder:SetScript("OnEvent", function()
			for _, b in pairs(buttons) do
				Look(b);
			end
		end);
		holder:RegisterEvent("CVAR_UPDATE");
		holder:RegisterEvent("PLAYER_ENTERING_WORLD");
		TG.holder = holder;
	end
	local ring = Ring(cfg);
	local size = math.max(14, math.min(48, cfg.mmSize or 24));
	local gap = math.max(0, math.min(20, cfg.mmGap or 4));
	local across = cfg.mmSide == "below";
	local shown = 0;
	for i = 1, table.getn(ORDER) do
		local which = ORDER[i];
		local b = buttons[which] or Make(which);
		local want = cfg.mmButtons and cfg[which == "fx" and "mmFx" or "mmNums"];
		if want then
			Skin(b, ring, size);
			if ring then
				PlaceOnRing(b, cfg);
			else
				b:ClearAllPoints();
				if across then
					b:SetPoint("TOPLEFT", holder, "TOPLEFT", shown * (size + gap), 0);
				else
					b:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -shown * (size + gap));
				end
			end
			b:SetAlpha(cfg.mmAlpha or 1);
			b:Show();
			Look(b);
			shown = shown + 1;
		else
			b:Hide();
		end
	end
	if shown == 0 then
		holder:Hide();
		return;
	end
	if ring then
		holder:SetWidth(1);
		holder:SetHeight(1);
		holder:SetClampedToScreen(false);
	else
		holder:SetWidth(across and (shown * size + (shown - 1) * gap) or size);
		holder:SetHeight(across and size or (shown * size + (shown - 1) * gap));
		holder:SetClampedToScreen(true);
	end
	Anchor(cfg);
	holder:Show();
end

TG.buttons = buttons;
