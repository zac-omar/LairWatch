-- A quick restart (1.28.01): one key (Key Bindings > Lair Watch, or the meter's Restart button, or
-- /lairs again) ends the run under way and starts it over.
--
-- What the game lets an addon do (AzerothSurvivors GameMenu.lua and Spoils.lua, and the addon API
-- guide): "giveup" is the Game Menu's End Run (offered when AZSRUN quit=1: solo, or a co-op run's
-- host, never in a hub or the Proving Grounds); it ends the run as a loss, with everything it earned
-- kept, and brings the end screen. "again" is the end screen's Try again. The game takes "again" as
-- the player's own only within 3 seconds of a key, click, pad button or touch, so it's sent once,
-- within 2.7 seconds of your press, when the end screen comes; if it comes later, a second press
-- (now on the end screen) sends it. Nothing is sent without your press.

LairWatch = LairWatch or {};
local LW = LairWatch;
local RS = {};
LW.reset = RS;

RS.WINDOW = 2.7; -- seconds after your press that "again" may still go with it

-- Store Level-Ups after Try again: the game keeps the setting on its side (AZS_IsStoringLevels) and
-- tells the server ("store on") when it changes and on each loading screen; Try again starts the new
-- run with storing off on the server while the setting still reads on. So once the new run has
-- started (a new run name, a second on), a setting that was on at the press is turned off and on
-- again, which sends it once more.
RS.STORE_DELAY = 1;
local store = nil; -- { was, from (the run pressed in), at (the press), seen (when the new run came) }

local function RunName(r)
	return type(r) == "string" and (string.gsub(r, "^azs:", "")) or r;
end

local pending = nil;
local say = function(msg)
	if DEFAULT_CHAT_FRAME then
		DEFAULT_CHAT_FRAME:AddMessage("|cffffa040Lair Watch:|r " .. msg);
	end
end

local function Send(cmd)
	local f = (type(AZS) == "table" and AZS.SendCommand) or AZS_SendCommand;
	if type(f) == "function" then
		f(cmd);
		return true;
	end
	if type(SendAddonMessage) == "function" then
		SendAddonMessage("AZSCMD", cmd, "PARTY");
		return true;
	end
	return false;
end
RS.Send = Send;

-- The press. Returns what it did: "again", "giveup", or why nothing.
function RS.Press(print)
	print = print or say;
	local z, r = AZS_ZONE or {}, AZS_RUN or {};
	local ph = r.ph;
	local was = type(AZS_IsStoringLevels) == "function" and AZS_IsStoringLevels() or false;
	if ph == "dead" or ph == "victory" then
		pending = nil;
		store = { was = was, from = RunName(z.run), at = GetTime() };
		Send("again");
		return "again";
	end
	if not z.run or z.run == "" or tonumber(z.hub) == 1 or not ph then
		print("no run to restart.");
		return "none";
	end
	if tonumber(r.quit) ~= 1 then
		print("the game doesn't let this run be ended here (a co-op run you don't host, a hub or the Proving Grounds).");
		return "not offered";
	end
	local cur = LW.collect and LW.collect.current and LW.collect.current();
	if cur then
		cur.reset = true; -- ended by a restart: the damage log page can leave it out
	end
	pending = GetTime();
	store = { was = was, from = RunName(z.run), at = pending };
	Send("giveup");
	return "giveup";
end

-- The end screen after a press: Try again, still within the press's few seconds.
local function FixStore()
	if not store then
		return;
	end
	local now = GetTime();
	if now - store.at > 120 then
		store = nil; -- no new run came
		return;
	end
	local z = AZS_ZONE or {};
	local run = RunName(z.run);
	if not run or run == "" or run == store.from or tonumber(z.hub) == 1 or not (z.zone or z.map or z.zname) then
		return;
	end
	store.seen = store.seen or now;
	if now - store.seen < RS.STORE_DELAY then
		return;
	end
	local was = store.was;
	store = nil;
	if was and type(AZS_SetStoringLevels) == "function" then
		AZS_SetStoringLevels(false);
		AZS_SetStoringLevels(true);
		RS.storeFixed = (RS.storeFixed or 0) + 1;
	end
end
RS.FixStore = FixStore;

local f = CreateFrame("Frame");
f:SetScript("OnUpdate", function()
	if store then
		pcall(FixStore);
	end
	if not pending then
		return;
	end
	local ph = AZS_RUN and AZS_RUN.ph;
	local waited = GetTime() - pending;
	if ph == "dead" or ph == "victory" then
		pending = nil;
		if waited <= RS.WINDOW then
			Send("again");
		else
			say("the run ended; press the restart key again to start it over.");
		end
	elseif waited > RS.WINDOW + 5 then
		pending = nil;
		say("the game didn't end the run.");
	end
end);

-- Key Bindings > Lair Watch (Bindings.xml)
BINDING_HEADER_LAIRWATCH = "Lair Watch";
BINDING_NAME_LAIRWATCH_RESET = "Restart the run (ends it as a loss)";
function LairWatch_QuickReset()
	RS.Press();
end
