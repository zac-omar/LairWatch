-- LairWatch: the game's own interface, piece by piece: a switch for each part that the game's UI
-- addon (AzerothSurvivorsUI) draws, on the Game settings page. Everything shows until you say so.
--
--   * A piece switched off is moved into a frame that never shows, under the same parent. Nothing is
--     hidden, disabled or overridden, so the game's code keeps running it as always (it may show,
--     hide or move it) and back on it's just as it would be. What's anchored to it stays in place.
--   * Which pieces are off is kept in LairWatchDB.gameUI.off, and none of it in the game's own
--     settings: with Lair Watch off, or gone, everything's back.
--   * Unit frames, action bars and buffs are never touched in combat: they wait for its end.
--   * The hero bar's page can hide three of these too (your frame, the enemy's, your buffs), in its
--     own way (HeroBar.lua): here they read as off, and switching one on takes that back as well.
--   * What the game's UI keeps off by its own options (action bars 2 to 5) reads as off; switching
--     it on sets that option, as the UI's own window does.
--   * Nameplates are the client's: that switch is the client's own setting, the one V flips.

LairWatch = LairWatch or {};
local LW = LairWatch;
local GU = {};
LW.gameUI = GU;
local getn = table.getn;

---------------------------------------------------------------------------------------------
-- The game's UI addon and its pieces

local function UI()
	local ui = AzerothSurvivorsUI;
	if type(ui) == "table" and type(ui.GetModule) == "function" then
		return ui;
	end
	return nil;
end
-- One of its modules, or nil (not in this build, or the addon's off or stood aside).
local function Mod(name)
	local ui = UI();
	if not ui then
		return nil;
	end
	local ok, m = pcall(ui.GetModule, ui, name, true);
	return ok and type(m) == "table" and m or nil;
end
local function IsFrame(f)
	return type(f) == "table" and type(f.SetParent) == "function" and type(f.GetParent) == "function";
end
-- Its settings (its profile), or nil.
local function Profile(m)
	local db = m and m.db;
	local p = type(db) == "table" and db.profile;
	return type(p) == "table" and p or nil;
end

-- The frames of modules' fields: { module, field } each.
local function Fields(...)
	local list = { ... };
	return function()
		local out = {};
		for i = 1, getn(list) do
			local m = Mod(list[i][1]);
			local f = m and m[list[i][2]];
			if IsFrame(f) then
				table.insert(out, f);
			end
		end
		return out;
	end;
end
-- A group's frames: what holds its units (`content`), and units that hang on nothing of its own.
local function GroupFrames(name)
	return function()
		local m = Mod(name);
		local f = m and m.frame;
		local out = {};
		if IsFrame(f) then
			table.insert(out, f);
			if IsFrame(f.content) then
				table.insert(out, f.content);
			end
			if type(f.units) == "table" then
				for i = 1, getn(f.units) do
					if IsFrame(f.units[i]) then
						table.insert(out, f.units[i]);
					end
				end
			end
		end
		return out;
	end;
end

-- The game UI's own on/off for a piece: { module }.
local function Own(name)
	return {
		get = function()
			local p = Profile(Mod(name));
			return not p or p.enabled ~= false;
		end,
		on = function()
			local m = Mod(name);
			local p = Profile(m);
			if p then
				p.enabled = true;
				if type(m.UpdateSettings) == "function" then
					m:UpdateSettings();
				end
			end
		end,
	};
end

-- (yours: the UI has a second look for it, in its place when the first is off)
local function OwnPlayer()
	local own = Own("PlayerFrame");
	local first = own.get;
	own.get = function()
		local alt = Mod("PlayerFrameAlternate");
		local p = alt and alt.frame and Profile(alt);
		return first() or (p and p.enabled and true or false);
	end;
	return own;
end

local function BarFrames(i)
	return function()
		local m = Mod("ActionBars");
		local b = m and type(m.bars) == "table" and m.bars[i];
		return { IsFrame(b) and b or nil };
	end;
end
local function OwnBar(i)
	local function P()
		local p = Profile(Mod("ActionBars"));
		local b = p and type(p.bars) == "table" and p.bars[i];
		return type(b) == "table" and b or nil;
	end
	return {
		get = function()
			local b = P();
			return not b or b.enabled ~= false;
		end,
		on = function()
			local b = P();
			if b then
				b.enabled = true;
				Mod("ActionBars"):UpdateSettings();
			end
		end,
	};
end

-- The chat: its windows and their tabs (what's typed goes in a box of its own, below).
local function ChatNames()
	local list = {};
	if type(CHAT_FRAMES) == "table" then
		for i = 1, getn(CHAT_FRAMES) do
			table.insert(list, CHAT_FRAMES[i]);
		end
	end
	if getn(list) == 0 then
		for i = 1, tonumber(NUM_CHAT_WINDOWS) or 10 do
			table.insert(list, "ChatFrame" .. i);
		end
	end
	return list;
end
local function ChatFrames()
	local out = {};
	if not Mod("ChatFrames") then
		return out;
	end
	local names = ChatNames();
	for i = 1, getn(names) do
		for _, part in ipairs({ "", "Tab" }) do
			local f = type(names[i]) == "string" and _G[names[i] .. part];
			if IsFrame(f) then
				table.insert(out, f);
			end
		end
	end
	for _, name in ipairs({ "ChatFrameMenuButton", "FriendsMicroButton" }) do
		if IsFrame(_G[name]) then
			table.insert(out, _G[name]);
		end
	end
	return out;
end
-- A chat window's typing line stays out, so Enter and / still work.
local function KeepEditBox(f)
	local name = f.GetName and f:GetName();
	local box = name and _G[name .. "EditBox"];
	return IsFrame(box) and box or nil;
end

-- Hero bar settings that hide the same pieces (HeroBar.lua): the setting's name, or nil.
local function Hero()
	local HB = LW.heroBar;
	return HB, HB and HB.S and HB.S() or nil;
end

-- Every piece, in the order its sub-tab lists them. `sub`: its sub-tab; `frames`: what's put away;
-- `own`: the game UI's own switch for it; `hero`: the hero bar's setting that hides it too;
-- `hook`: pieces with no frame of their own; `cvar`: a setting of the client.
local U, A, S = "units", "bars", "screen";
GU.LIST = {
	{ "player", U, "You", "Your frame", "Your health and power at the bottom left. The skill and jewelry icons over it are the run's own: Bars > Hide your skill icons.",
		frames = Fields({ "PlayerFrame", "frame" }, { "PlayerFrameAlternate", "frame" }), own = OwnPlayer(), hero = "hidePlayer" },
	{ "castbar", U, "You", "Your cast bar", "The bar while you cast.",
		frames = Fields({ "PlayerCastBarFrame", "frame" }), own = Own("PlayerCastBarFrame") },
	{ "pet", U, "You", "Your pet", "Your pet's frame.", frames = Fields({ "PetFrame", "frame" }), own = Own("PetFrame") },
	{ "target", U, "Others", "Your target", "The frame of the enemy you target, with its debuffs.",
		frames = Fields({ "TargetFrame", "frame" }), own = Own("TargetFrame"), hero = "hideTarget" },
	{ "tot", U, "Others", "Target's target", "Whom your target is after.",
		frames = Fields({ "ToTFrame", "frame" }), own = Own("ToTFrame"), hero = "hideTarget" },
	{ "targetDebuffs", U, "Others", "Target's debuffs", "The run's debuffs on a boss or guardian, by the target's frame. They go with that frame too.",
		hook = "debuffs", module = "SurvivorsTargetDebuffs" },
	{ "focus", U, "Others", "Your focus", "The frame of your focus target.", frames = Fields({ "FocusFrame", "frame" }), own = Own("FocusFrame") },
	{ "party", U, "Groups", "Party frames", "Your friends' frames in a co-op run.",
		frames = Fields({ "PartyFrames", "frame" }), own = Own("PartyFrames") },
	{ "raid5", U, "Groups", "Raid, up to 5", "The frames of a raid group of up to five.", frames = GroupFrames("RaidFrame5"), own = Own("RaidFrame5") },
	{ "raid25", U, "Groups", "Raid, up to 25", "The frames of a raid group of up to 25.", frames = GroupFrames("RaidFrame25"), own = Own("RaidFrame25") },
	{ "raid40", U, "Groups", "Raid, up to 40", "The frames of a raid group of up to 40.", frames = GroupFrames("RaidFrame40"), own = Own("RaidFrame40") },
	{ "boss", U, "Groups", "Boss unit frames", "The client's own boss frames. The run's boss bar at the top has its own switch, under On the screen.",
		frames = GroupFrames("BossFrames"), own = Own("BossFrames") },
	{ "arena", U, "Groups", "Arena enemies", "The frames of enemy players in an arena.", frames = GroupFrames("ArenaFrames"), own = Own("ArenaFrames") },

	{ "bar1", A, "Action bars", "Action bar 1", "Your skills. Its keys work while it's hidden.", frames = BarFrames(1), own = OwnBar(1) },
	{ "bar2", A, "Action bars", "Action bar 2", "The bottom left bar.", frames = BarFrames(2), own = OwnBar(2) },
	{ "bar3", A, "Action bars", "Action bar 3", "The bottom right bar.", frames = BarFrames(3), own = OwnBar(3) },
	{ "bar4", A, "Action bars", "Action bar 4", "The first bar at the right.", frames = BarFrames(4), own = OwnBar(4) },
	{ "bar5", A, "Action bars", "Action bar 5", "The second bar at the right.", frames = BarFrames(5), own = OwnBar(5) },
	{ "petbar", A, "Action bars", "Pet bar", "Your pet's skills.", frames = Fields({ "PetBar", "bar" }), own = Own("PetBar") },
	{ "stance", A, "Action bars", "Stance bar", "Stances, forms and auras.", frames = Fields({ "StanceBar", "bar" }), own = Own("StanceBar") },
	{ "menu", A, "Buttons", "Menu button", "The gear at the bottom right and its menu. Esc still opens the game's menu.",
		frames = Fields({ "MicroMenu", "toggle" }, { "MicroMenu", "bar" }) },
	{ "dismount", A, "Buttons", "Dismount button", "Shown while you're mounted.", frames = Fields({ "VehicleExit", "Button" }) },

	{ "minimap", S, "Map", "Minimap", "The map and all that sits on it: the ring, the clock, chest and lair marks, and Lair Watch's own buttons. /lairs opens this window without them.",
		frames = Fields({ "Minimap", "frame" }) },
	{ "ring", S, "Map", "Horde ring", "The round button on the minimap's edge: your kills, and how full the horde is.",
		frames = Fields({ "PlayerStatusBars", "Button" }) },
	{ "bossBar", S, "The run", "Boss bar", "The bar at the top: a boss's health, or how close the next one is.", frames = Fields({ "SurvivorsBossBar", "frame" }) },
	{ "gold", S, "The run", "Gold and cache", "Your gold and the next cache's price, by the minimap.", frames = Fields({ "SurvivorsResources", "frame" }) },
	{ "revive", S, "The run", "Revive bar", "\"You are down\", and how far a friend has brought you back.", frames = Fields({ "SurvivorsReviveBar", "frame" }) },
	{ "buffs", S, "Yours", "Buffs", "Your buff icons.", frames = Fields({ "Auras", "frame" }), own = Own("Auras"), hero = "hideBuffs" },
	{ "durability", S, "Yours", "Worn gear", "The figure that shows damaged gear.", frames = Fields({ "Durability", "frame" }) },
	{ "timers", S, "Yours", "Breath and fatigue", "The bars under water and far out at sea.", frames = Fields({ "MirrorTimers", "frame" }) },
	{ "questTimers", S, "Yours", "Quest timers", "The clock of a timed quest.",
		frames = function() return { Mod("QuestTimers") and IsFrame(QuestTimerFrame) and QuestTimerFrame or nil }; end },
	{ "chat", S, "Text", "Chat", "The chat windows and their tabs. Enter still opens the line you type in.", frames = ChatFrames, keep = KeepEditBox },
	{ "errors", S, "Text", "Error lines", "The red and yellow lines at the top, like \"Not enough mana\".", frames = Fields({ "ErrorsFrame", "frame" }) },
	{ "warnings", S, "Text", "Raid warnings", "The big text in the middle of the screen.", frames = Fields({ "RaidWarnings", "frame" }) },
	{ "emotes", S, "Text", "Boss emotes", "What a boss says or does, in the middle of the screen.", frames = Fields({ "RaidBossEmotes", "frame" }) },
	{ "tooltips", S, "Pointing at things", "Tooltips", "The box that says what's under the mouse. Lair Watch's own still show.", hook = "tooltips", module = "Tooltips" },
	{ "plates", S, "Pointing at things", "Enemy nameplates", "The same setting as the V key, so it stays as you leave it, with Lair Watch off too. The damage log reads enemies' health from them.",
		cvar = "nameplateShowEnemies", module = "NamePlatesClassic" },
};
GU.BY_KEY = {};
for i = 1, getn(GU.LIST) do
	local e = GU.LIST[i];
	e.key, e.sub, e.section, e.label, e.tip = e[1], e[2], e[3], e[4], e[5];
	-- what the client may lock in combat: unit frames, action bars and buffs (nothing else here is
	-- made of its secure frames, whatever the frame says of itself)
	e.secure = e.sub ~= S or e.key == "buffs";
	GU.BY_KEY[e.key] = e;
end

---------------------------------------------------------------------------------------------
-- What's switched off (saved)

local function Saved()
	local _, db = LW.Settings();
	if not db then
		return nil;
	end
	local d = type(db.gameUI) == "table" and db.gameUI or {};
	db.gameUI = d;
	d.off = type(d.off) == "table" and d.off or {};
	return d;
end
GU.Saved = Saved;

-- Lair Watch on as a whole: off, every piece shows.
local function Working()
	local cfg = LW.Settings();
	return cfg and cfg.enabled and true or false;
end

-- Whether piece `key` is switched off here (not the hero bar's or the game UI's own doing).
function GU.Off(key)
	local d = Saved();
	return d and d.off[key] == true or false;
end
-- ...and put away for it now.
local function Away(key)
	return Working() and GU.Off(key);
end

---------------------------------------------------------------------------------------------
-- Putting a frame away, and back as it was

local parked = {};    -- [frame] = { key, parent, shelf, kept }
local shelves = {};   -- [parent] = the frame under it that never shows
GU.parked = parked;
GU.waiting = {};      -- [key] = true: waits for the end of combat

local function Locked()
	return type(InCombatLockdown) == "function" and InCombatLockdown() and true or false;
end
local function Protected(f)
	return type(f.IsProtected) == "function" and f:IsProtected() and true or false;
end

-- (under the same parent, so its scale and all that's anchored to it stay as they are)
local function Shelf(parent)
	parent = parent or UIParent;
	local s = shelves[parent];
	if not s then
		s = CreateFrame("Frame", nil, parent);
		s:SetAllPoints(parent);
		s:Hide();
		shelves[parent] = s;
	end
	return s;
end

-- A new parent may give a frame, and all in it, that parent's strata and level: what they were.
local MOST = 800;
local function Look(f, list)
	list = list or {};
	if getn(list) < MOST and type(f.GetFrameStrata) == "function" and type(f.GetFrameLevel) == "function" then
		table.insert(list, { f, f:GetFrameStrata(), f:GetFrameLevel() });
		if type(f.GetChildren) == "function" then
			local kids = { f:GetChildren() };
			for i = 1, getn(kids) do
				Look(kids[i], list);
			end
		end
	end
	return list;
end
-- (a frame before what's in it, since setting one can move the others along)
local function PutLook(list)
	for i = 1, getn(list) do
		local f, strata, level = list[i][1], list[i][2], list[i][3];
		if strata and f:GetFrameStrata() ~= strata then
			f:SetFrameStrata(strata);
		end
		if level and f:GetFrameLevel() ~= level then
			f:SetFrameLevel(level);
		end
	end
end

-- The hero bar's hold on a frame, if it has it put away.
local function HeroHold(f)
	local HB = LW.heroBar;
	return HB and type(HB.parked) == "table" and HB.parked[f] or nil;
end

-- Puts frame f away for `e`; false when it has to wait.
local function Park(e, f)
	local hold = HeroHold(f);
	local rec = parked[f];
	if hold then
		-- the hero bar has it: it comes to the shelf when the hero bar lets it go
		if not rec then
			rec = { key = e.key, secure = e.secure, parent = hold.parent, shelf = Shelf(hold.parent) };
			parked[f] = rec;
			hold.parent = rec.shelf;
		end
		return true;
	end
	if rec and f:GetParent() == rec.shelf then
		return true;
	end
	if e.secure and Locked() and Protected(f) then
		return false;
	end
	-- (put away before and moved by something since: put away again from where it is now)
	local parent = f:GetParent();
	local look = Look(f);
	local kept = rec and rec.kept or (e.keep and e.keep(f)) or nil;
	local shelf = Shelf(parent);
	rec = { key = e.key, secure = e.secure, parent = parent, shelf = shelf, kept = kept };
	parked[f] = rec;
	if kept and kept:GetParent() == f then
		local was = Look(kept);
		kept:SetParent(parent or UIParent);
		PutLook(was);
	end
	f:SetParent(shelf);
	PutLook(look);
	return true;
end

-- Puts it back; false when it has to wait.
local function Unpark(f)
	local rec = parked[f];
	if not rec then
		return true;
	end
	local hold = HeroHold(f);
	if hold then
		-- still the hero bar's: it goes back where it was when that lets it go
		if hold.parent == rec.shelf then
			hold.parent = rec.parent or UIParent;
		end
		parked[f] = nil;
		return true;
	end
	if f:GetParent() == rec.shelf then
		if rec.secure and Locked() and Protected(f) then
			return false;
		end
		-- (as it is now: the game, or another addon, may have set it another way meanwhile)
		local look = Look(f);
		f:SetParent(rec.parent);
		PutLook(look);
	end
	local kept = rec.kept;
	if kept and kept:GetParent() == (rec.parent or UIParent) then
		local was = Look(kept);
		kept:SetParent(f);
		PutLook(was);
	end
	parked[f] = nil;
	return true;
end

---------------------------------------------------------------------------------------------
-- Pieces with no frame of their own

-- Whether what a tooltip is for is one of Lair Watch's own frames.
local function Ours(f)
	local guard = 0;
	while type(f) == "table" and guard < 20 do
		local name = type(f.GetName) == "function" and f:GetName();
		if type(name) == "string" and string.sub(name, 1, 9) == "LairWatch" then
			return true;
		end
		f = type(f.GetParent) == "function" and f:GetParent() or nil;
		guard = guard + 1;
	end
	return false;
end

local hooked = {};
local HOOK = {
	-- (the hook stays once made, and does nothing while tooltips are on)
	tooltips = function()
		if not (GameTooltip and type(GameTooltip.HookScript) == "function") then
			return false;
		end
		GameTooltip:HookScript("OnShow", function(tip)
			if Away("tooltips") and not Ours(type(tip.GetOwner) == "function" and tip:GetOwner() or nil) then
				tip:Hide();
			end
		end);
		return true;
	end,
	-- The game redraws its debuff icons ten times a second: hidden right after each time.
	debuffs = function()
		local m = Mod("SurvivorsTargetDebuffs");
		if not (m and type(m.Update) == "function" and type(hooksecurefunc) == "function") then
			return false;
		end
		hooksecurefunc(m, "Update", function()
			if Away("targetDebuffs") and type(m.icons) == "table" then
				for _, icon in pairs(m.icons) do
					if type(icon) == "table" and icon.Hide then
						icon:Hide();
					end
				end
			end
		end);
		return true;
	end,
};

---------------------------------------------------------------------------------------------
-- Keeping the screen as it's set

local function EachFrame(e, fn)
	local ok, list = pcall(e.frames);
	if not ok or type(list) ~= "table" then
		return;
	end
	for _, f in pairs(list) do
		fn(f);
	end
end

local again = false;
function GU.Apply()
	local d = Saved();
	if not d then
		return;
	end
	local on = Working();
	for key in pairs(GU.waiting) do
		GU.waiting[key] = nil;
	end
	-- back first
	local back = {};
	for f, rec in pairs(parked) do
		if not (on and d.off[rec.key] == true) then
			table.insert(back, f);
		end
	end
	for i = 1, getn(back) do
		local ok, done = pcall(Unpark, back[i]);
		if ok and not done then
			GU.waiting[parked[back[i]].key] = true;
		end
	end
	if on then
		for key, v in pairs(d.off) do
			local e = v == true and GU.BY_KEY[key];
			if e and e.frames then
				EachFrame(e, function(f)
					local ok, done = pcall(Park, e, f);
					if ok and not done then
						GU.waiting[key] = true;
					end
				end);
			elseif e and e.hook and not hooked[e.hook] then
				local ok, done = pcall(HOOK[e.hook]);
				hooked[e.hook] = ok and done or nil;
				if key == "tooltips" and GameTooltip and type(GameTooltip.IsShown) == "function" and GameTooltip:IsShown()
					and not Ours(type(GameTooltip.GetOwner) == "function" and GameTooltip:GetOwner() or nil) then
					GameTooltip:Hide();
				end
			end
		end
	end
end

local driver = CreateFrame("Frame", "LairWatchGameUIDriver", UIParent);
local acc = 0;
driver:SetScript("OnUpdate", function(_, elapsed)
	acc = acc + (elapsed or 0);
	if acc < 0.5 and not again then
		return;
	end
	acc, again = 0, false;
	local d = Saved();
	-- (nothing off and nothing put away: nothing to look at)
	if d and (next(d.off) or next(parked)) then
		GU.Apply();
	end
end);
driver:RegisterEvent("PLAYER_ENTERING_WORLD");
driver:RegisterEvent("PLAYER_REGEN_ENABLED");
driver:SetScript("OnEvent", function()
	again = true;
end);

---------------------------------------------------------------------------------------------
-- For the settings page

-- Whether the game's UI addon is there at all.
function GU.Ready()
	return UI() ~= nil;
end

local function CVar(name)
	if type(GetCVar) ~= "function" then
		return nil;
	end
	local ok, v = pcall(GetCVar, name);
	return ok and v or nil;
end

-- Whether this game has the piece.
function GU.Has(key)
	local e = GU.BY_KEY[key];
	if not e or not UI() then
		return false;
	end
	if e.cvar then
		return Mod(e.module) ~= nil and CVar(e.cvar) ~= nil;
	end
	if e.hook then
		return Mod(e.module) ~= nil;
	end
	local any = false;
	EachFrame(e, function() any = true; end);
	return any;
end

-- The game UI's own option has it off.
function GU.OwnOff(key)
	local e = GU.BY_KEY[key];
	if not (e and e.own) then
		return false;
	end
	local ok, on = pcall(e.own.get);
	return ok and not on;
end

-- Whether it shows, as its switch says it: off here, by the hero bar's page or by the game UI's own
-- option all read as off.
function GU.Shown(key)
	local e = GU.BY_KEY[key];
	if not e then
		return false;
	end
	if e.cvar then
		return CVar(e.cvar) == "1";
	end
	local _, hs = Hero();
	return not (GU.Off(key) or (e.hero and hs and hs[e.hero]) or GU.OwnOff(key)) and true or false;
end

function GU.Set(key, on)
	local e = GU.BY_KEY[key];
	local d = Saved();
	if not (e and d) then
		return;
	end
	if e.cvar then
		if type(SetCVar) == "function" then
			pcall(SetCVar, e.cvar, on and "1" or "0");
		end
		return;
	end
	if on then
		d.off[key] = nil;
		local HB, hs = Hero();
		if e.hero and hs and hs[e.hero] then
			-- the hero bar's page hid it: back there too, and what it hid along with it stays off
			for i = 1, getn(GU.LIST) do
				local o = GU.LIST[i];
				if o.hero == e.hero and o ~= e then
					d.off[o.key] = true;
				end
			end
			hs[e.hero] = false;
			HB.Park();
		end
		if e.own and GU.OwnOff(key) then
			pcall(e.own.on);
		end
	else
		d.off[key] = true;
	end
	GU.Apply();
end

-- The hero bar's page has one of its three put back: also what's off here for the same frame.
local HERO = { hidePlayer = "player", hideTarget = "target", hideBuffs = "buffs" };
function GU.HeroBack(setting)
	if HERO[setting] and GU.Off(HERO[setting]) then
		Saved().off[HERO[setting]] = nil;
		GU.Apply();
	end
end
-- ...and whether it's off here (so its box there says so).
function GU.HeroOff(setting)
	return HERO[setting] ~= nil and GU.Off(HERO[setting]);
end

-- Every piece switched off here, or by the hero bar's page, back.
function GU.ShowAll()
	local d = Saved();
	if not d then
		return;
	end
	d.off = {};
	local HB, hs = Hero();
	if hs then
		local was = hs.hidePlayer or hs.hideTarget or hs.hideBuffs;
		hs.hidePlayer, hs.hideTarget, hs.hideBuffs = false, false, false;
		if was then
			HB.Park();
		end
	end
	GU.Apply();
end

-- The pieces switched off here, by name, in the list's order; and those waiting for combat to end.
function GU.Names(waiting)
	local out = {};
	for i = 1, getn(GU.LIST) do
		local e = GU.LIST[i];
		if (waiting and GU.waiting[e.key]) or (not waiting and GU.Off(e.key) and GU.Has(e.key)) then
			table.insert(out, e.label);
		end
	end
	return out;
end

-- One line on how things stand.
function GU.Say()
	if not UI() then
		return "The game's UI addon (AzerothSurvivorsUI) isn't running, so there's nothing to switch here.";
	end
	local off, wait = GU.Names(), GU.Names(true);
	if not Working() then
		return "Lair Watch is off, so " .. (getn(wait) > 0 and "every piece shows once you're out of combat." or "every piece shows.");
	end
	local said = "Nothing is switched off here.";
	if getn(off) > 8 then
		said = string.format("%d pieces are off.", getn(off));
	elseif getn(off) > 0 then
		said = "Off: " .. table.concat(off, ", ") .. ".";
	end
	if getn(wait) > 0 then
		said = said .. " |cffff9e40Once you're out of combat: " .. table.concat(wait, ", ") .. ".|r";
	end
	return said;
end

-- /lairs ui [show | status]
function GU.Slash(arg, print)
	if arg == "show" then
		GU.ShowAll();
		print("every piece of the game's interface is back" .. (next(GU.waiting) and " (some once you're out of combat)." or "."));
	else
		print("the game's interface: " .. GU.Say());
	end
	if LW.options and LW.options.Refresh then
		LW.options.Refresh();
	end
end
