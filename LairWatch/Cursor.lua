-- LairWatch: the mouse cursor. Two ways:
--
-- "Game" (the default): one of the game's own cursors (Interface\Cursor\*.blp: the sword, the
-- gauntlet, the quest mark...) in place of the pointer, picked from a grid in the settings.
-- SetCursor takes the game's own cursor files (an addon's own file doesn't load as a cursor: the
-- 1.18 test in game). The game sets its own cursor back whenever it changes it, so this sets it again
-- each frame, and leaves the game its own cursor over a unit (loot, talk, attack), while a spell
-- waits for a target, and while something is held on the cursor ("Keep the game's other cursors").
-- Over an object the game gives its own cursor for (a chest, a portal) the swap can't tell, and the
-- picked cursor shows. /lairs cursor tries SetCursor a few ways in turn, to see which this client takes.
--
-- "Under": everything an addon draws sits under the game's cursor. So this draws an outline-only
-- picture (Textures\CursorOutline.tga, cut from the game's pointer: only the part outside the
-- game's own gauntlet) under the real cursor, following the mouse every frame. The real cursor
-- covers the middle, so the outline shows round its edge.
--   * It is placed each frame from the mouse's position, so when the mouse moves fast or the frame
--     rate is low it trails a frame behind the cursor.
--   * It fits the pointer shape only.
--   * The game draws its cursor at a fixed size in screen pixels, so the size here is in screen
--     pixels too (the game's own cursor is 32), with nudges to line it up.
-- "Whole" draws the full picture (the gauntlet and the outline) under the cursor instead.

LairWatch = LairWatch or {};
local LW = LairWatch;
local CU = {};
LW.cursor = CU;

-- The settings (nil until they load).
local getn = table.getn;
local function Cfg()
	return (LW.Settings and LW.Settings()) or nil;
end
-- The game's own cursors (Interface\Cursor, as this game ships them; the greyed "Unable" ones left
-- out), the pointer first.
CU.GAME = { "Point", "Attack", "AxeCursor", "Cast", "Interact", "Pickup", "Item", "inspect", "Speak",
	"Directions", "Buy", "Repair", "RepairNPC", "LootAll", "Mail", "Taxi", "Innkeeper", "Trainer",
	"StableMaster", "Quest", "QuestTurnIn", "QuestRepeatableNew", "QuestRepeatableTurnInNew",
	"QuestCursor", "QuestCursorTurnIn", "ImportantQuest", "ImportantQuestTurnIn", "LegendaryQuest",
	"LegendaryQuestTurnIn", "JourneyQuest", "JourneyQuestTurnIn", "Mine", "GatherHerbs", "Skin",
	"SkinAlliance", "SkinHorde", "EngineerSkin", "PickLock", "disarmtrap", "Fishing", "FishingCursor",
	"Track", "Ping", "MappinCursor", "ThumbsUp", "PVP", "Driver", "Gunner", "vehichleCursor", "Ferry",
	"ArgusTeleporter", "BastionTeleporter", "ProgenitorFlightmaster", "DemonRelicIcon", "GearEnchant",
	"Reforge", "Transmogrify", "Architect", "ui-cursor-size" };
local IS_GAME = {};
for i = 1, table.getn(CU.GAME) do
	IS_GAME[CU.GAME[i]] = true;
end
function CU.GamePath(name)
	if not IS_GAME[name] then
		name = "Point";
	end
	return "Interface\\Cursor\\" .. name;
end
local TEX = {
	outline = "Interface\\AddOns\\LairWatch\\Textures\\CursorOutline",
	whole = "Interface\\AddOns\\LairWatch\\Textures\\CursorFull",
};

local frame = CreateFrame("Frame", "LairWatchCursor", UIParent);
frame:SetFrameStrata("TOOLTIP");
frame:EnableMouse(false);
frame:SetWidth(32);
frame:SetHeight(32);
local tex = frame:CreateTexture(nil, "OVERLAY");
tex:SetAllPoints(frame);
CU.frame, CU.tex = frame, tex;

-- The screen's height in pixels, from the resolution the game runs at ("1920x1080").
local function ScreenPixelsHigh()
	if type(GetCVar) == "function" then
		local ok, res = pcall(GetCVar, "gxResolution");
		if ok and type(res) == "string" then
			local h = tonumber(string.match(res, "%d+x(%d+)"));
			if h and h > 0 then
				return h;
			end
		end
	end
	return 768;
end

local lastX, lastY, look = nil, nil, {};
local pixelsHigh = nil;

-- How it looks: picture, size, colour, opacity (again when a setting changes).
function CU.Apply()
	local c = Cfg();
	if not c then
		return;
	end
	pixelsHigh = ScreenPixelsHigh();
	local scale = UIParent:GetEffectiveScale();
	if not scale or scale <= 0 then
		scale = 1;
	end
	-- the UI is 768 units high at scale 1, whatever the screen's pixels
	local units = (c.cursorSize or 32) * 768 / (pixelsHigh * scale);
	local path = TEX[c.cursorShape] or TEX.outline;
	if look.path ~= path then
		tex:SetTexture(path);
		look.path = path;
	end
	if look.units ~= units then
		frame:SetWidth(units);
		frame:SetHeight(units);
		look.units = units;
	end
	local col = LW.COLOR and LW.COLOR.cursorTint or { 1, 1, 1 };
	tex:SetVertexColor(col[1], col[2], col[3], 1);
	frame:SetAlpha(c.cursorAlpha or 1);
	CU.perPixel = 768 / (pixelsHigh * scale);
	lastX = nil;
end

-- Is it on at all?
local function On()
	local c = Cfg();
	return c and c.enabled and c.cursor and true or false;
end

-- Should the drawn outline show now?
local function Wanted()
	local c = Cfg();
	if not On() or c.cursorMode ~= "under" then
		return false;
	end
	-- turning the camera with a mouse button held hides the game's cursor
	if c.cursorTurn ~= false and type(IsMouselooking) == "function" and IsMouselooking() then
		return false;
	end
	return true;
end
CU.Wanted = Wanted;

-- Should the swapped pointer be set now? (else the game keeps its own cursor)
local function Busy()
	if type(SpellIsTargeting) == "function" and SpellIsTargeting() then
		return true;
	end
	if type(CursorHasItem) == "function" and CursorHasItem() then
		return true;
	end
	if type(CursorHasSpell) == "function" and CursorHasSpell() then
		return true;
	end
	if type(UnitExists) == "function" and UnitExists("mouseover") then
		return true;
	end
	return false;
end

local swapped = false;
local test = nil; -- /lairs cursor: { step, at, say }
CU.lastError = nil;

-- SetCursor, kept from stopping the frame if this client refuses what it's given.
local function Set(what)
	local ok, err = pcall(SetCursor, what);
	if not ok then
		CU.lastError = tostring(err);
	end
	return ok;
end

-- /lairs cursor: which ways this client's SetCursor takes, a few seconds each, for the player to watch.
local T = "Interface\\AddOns\\LairWatch\\Textures\\";
local STEPS = {
	{ "Interface\\Cursor\\Attack", "the game's sword cursor, by its file (this one worked)" },
	{ T .. "CursorPoint", "your outlined pointer, its name with no ending" },
	{ "Interface/AddOns/LairWatch/Textures/CursorPoint", "the same with forward slashes" },
	{ T .. "CursorPoint32", "your outlined pointer at 32 px" },
	{ T .. "CursorPointMip", "your outlined pointer with mipmaps" },
};
CU.STEPS = STEPS;
CU.STEP_SECONDS = 4;
function CU.Test(say)
	if type(SetCursor) ~= "function" then
		say("this client has no SetCursor, so Swap can't work: use Under.");
		return;
	end
	test = { step = 0, at = 0, say = say };
	say("cursor test: keep the mouse still over open ground (not over a unit or a window) and watch it. "
		.. getn(STEPS) .. " steps, " .. CU.STEP_SECONDS .. " seconds each.");
end
function CU.Testing() return test ~= nil; end

local function RunTest()
	local now = GetTime();
	if test.step == 0 or now - test.at >= CU.STEP_SECONDS then
		test.step = test.step + 1;
		test.at = now;
		local st = STEPS[test.step];
		if not st then
			test.say("cursor test over. Tell me which steps changed the cursor.");
			test = nil;
			swapped = true; -- give the game its cursor back below
			return false;
		end
		CU.lastError = nil;
		test.say("step " .. test.step .. ": " .. st[2] .. ". Does the cursor change?");
	end
	local st = STEPS[test.step];
	if not Set(st[1]) and not test.told then
		test.say("step " .. test.step .. ": SetCursor refused it (" .. (CU.lastError or "?") .. ").");
		test.told = test.step;
	elseif test.told and test.told ~= test.step then
		test.told = nil;
	end
	return true;
end

local function Swap()
	if test and RunTest() then
		return;
	end
	local c = Cfg();
	local want = On() and c.cursorMode == "game" and type(SetCursor) == "function";
	if want and type(IsMouselooking) == "function" and IsMouselooking() then
		return; -- turning the camera: the game hides its cursor
	end
	if want and (c.cursorKeep == false or not Busy()) then
		Set(CU.GamePath(c.cursorGame));
		swapped = true;
	elseif swapped then
		-- give the game its own cursor back, once
		swapped = false;
		if type(ResetCursor) == "function" then
			ResetCursor();
		end
	end
end
CU.Swap = Swap;

-- Each frame: the swap, or the outline under the mouse (its top left corner on the cursor's tip).
function CU.Update()
	Swap();
	if not Wanted() then
		if tex:IsShown() then
			tex:Hide();
		end
		return;
	end
	if not look.path then
		CU.Apply();
	end
	local x, y = GetCursorPosition();
	local scale = UIParent:GetEffectiveScale();
	if not scale or scale <= 0 then
		scale = 1;
	end
	x, y = x / scale, y / scale;
	if x ~= lastX or y ~= lastY then
		local per = CU.perPixel or 1;
		frame:ClearAllPoints();
		frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT",
			x + (Cfg().cursorX or 0) * per, y - (Cfg().cursorY or 0) * per);
		lastX, lastY = x, y;
	end
	if not tex:IsShown() then
		tex:Show();
	end
end

-- The settings changed (or loaded): look again.
function CU.Refresh()
	look = {};
	CU.Apply();
	CU.Update();
end

frame:SetScript("OnUpdate", function()
	CU.Update();
end);
frame:SetScript("OnEvent", function()
	-- the resolution or the UI's scale changed
	if Cfg() then
		CU.Refresh();
	end
end);
frame:RegisterEvent("DISPLAY_SIZE_CHANGED");
frame:RegisterEvent("UI_SCALE_CHANGED");
