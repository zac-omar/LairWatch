-- LairWatch: two buttons by the minimap that flip the game's own settings without opening them.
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
local TIP = {
	fx = { "Spell effects", "The game's Spell Effects setting (Video > Screen & Effects)" },
	nums = { "Damage numbers", "The game's Show damage setting (Interface > Floating Combat Text)" },
};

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

local function Make(which)
	local b = CreateFrame("Button", "LairWatchToggle_" .. which, holder);
	b.which = which;
	b:SetFrameStrata("MEDIUM");
	b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
		insets = { left = 1, right = 1, top = 1, bottom = 1 } });
	b:SetBackdropColor(0, 0, 0, 0.6);
	b:SetBackdropBorderColor(0, 0, 0, 1);
	local ic = b:CreateTexture(nil, "ARTWORK");
	ic:SetTexture(ICON[which]);
	ic:SetTexCoord(0.08, 0.92, 0.08, 0.92);
	ic:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1);
	ic:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1);
	b.icon = ic;
	local mk = b:CreateTexture(nil, "OVERLAY");
	mk:SetTexture(OFF_MARK);
	mk:SetPoint("TOPLEFT", b, "TOPLEFT", 3, -3);
	mk:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 3);
	mk:SetAlpha(0.85);
	b.mark = mk;
	local lb = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall");
	lb:SetPoint("BOTTOM", b, "BOTTOM", 0, 2);
	lb:SetTextColor(1, 1, 1);
	b.label = lb;
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square");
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
	b:SetScript("OnDragStart", function()
		local cfg = Cfg();
		if cfg and not cfg.mmLock and IsShiftKeyDown() then
			holder:StartMoving();
		end
	end);
	b:SetScript("OnDragStop", function()
		holder:StopMovingOrSizing();
		TG.SaveSpot();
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
			GameTooltip:AddLine("Shift-drag: move these buttons", 1, 1, 1);
		end
		GameTooltip:Show();
	end);
	b:SetScript("OnLeave", function()
		GameTooltip:Hide();
	end);
	buttons[which] = b;
	return b;
end

-- Where the holder sits: by the minimap's side (mmSide) and moved by (mmX, mmY) from there.
local function Anchor(cfg)
	local mm = Minimap or UIParent;
	local side = cfg.mmSide or "left";
	holder:ClearAllPoints();
	if side == "right" then
		holder:SetPoint("TOPLEFT", mm, "TOPRIGHT", 4 + (cfg.mmX or 0), cfg.mmY or 0);
	elseif side == "below" then
		holder:SetPoint("TOPLEFT", mm, "BOTTOMLEFT", cfg.mmX or 0, -4 + (cfg.mmY or 0));
	else
		holder:SetPoint("TOPRIGHT", mm, "TOPLEFT", -4 + (cfg.mmX or 0), cfg.mmY or 0);
	end
end

-- After a shift-drag: the move kept as the nudge from the side's own spot.
function TG.SaveSpot()
	local cfg = Cfg();
	if not (cfg and holder) then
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
	local size = math.max(14, math.min(48, cfg.mmSize or 24));
	local gap = math.max(0, math.min(20, cfg.mmGap or 4));
	local across = cfg.mmSide == "below";
	local shown = 0;
	for i = 1, table.getn(ORDER) do
		local which = ORDER[i];
		local b = buttons[which] or Make(which);
		local want = cfg.mmButtons and cfg[which == "fx" and "mmFx" or "mmNums"];
		if want then
			b:SetWidth(size);
			b:SetHeight(size);
			b:ClearAllPoints();
			if across then
				b:SetPoint("TOPLEFT", holder, "TOPLEFT", shown * (size + gap), 0);
			else
				b:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -shown * (size + gap));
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
	holder:SetWidth(across and (shown * size + (shown - 1) * gap) or size);
	holder:SetHeight(across and size or (shown * size + (shown - 1) * gap));
	Anchor(cfg);
	holder:Show();
end

TG.buttons = buttons;
