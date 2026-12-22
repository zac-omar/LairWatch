-- LairWatch (1.28.05, 1.28.07): a countdown for the game's "Enemies cannot walk up to you. Come
-- down, or you will be pulled down!" (and "... to where you are standing. Move back, or you will be
-- pulled back!", and the older wordings).
--
-- What the game tells an addon: the warning comes as a banner or raid warning (its text, in the run's
-- language). How long until the pull is not told, but the game's code has it: the warning comes once
-- you've been out of reach 2 s, and the pull 3 s after the warning, for both kinds, on the run's own
-- clock (a pause holds it). So the countdown runs 3 s from the warning, on the play time (it holds
-- while the game is paused); a time you set yourself overrides it. It ends at the game's "You were
-- pulled back/down", at a jump in your place, or a while after it should have (you went back).
-- Each pull's time is still kept in LairWatchDB.reach, for /lairs pull.

LairWatch = LairWatch or {};
local LW = LairWatch;
local RC = {};
LW.reach = RC;

local floor, max, sqrt = math.floor, math.max, math.sqrt;
local getn = table.getn;

RC.PULL_YD = 12;     -- a jump this long between two looks is the pull
RC.DELAY = 3;       -- the game's own: the pull comes 3 s of play after the warning
RC.WAIT = 20;        -- unused now (the delay is known); kept for older saved settings
RC.GRACE = 3;        -- past the expected pull, how long before it takes it that you went back

-- The warning in each language (base/phrases), "here" and "up there".
local HERE = {
	-- the game's own wording now (its code, English and German), then the older phrases' wording
	"Enemies cannot walk to where you are standing. Move back, or you will be pulled back!",
	"Die Gegner können deinen Standort nicht zu Fuß erreichen. Geh zurück, sonst wirst du zurückgeholt!",
	"The enemies cannot reach you here. Go back to them, or you will be pulled back!",
	"Les ennemis ne peuvent pas t'atteindre ici. Retourne vers eux, ou tu seras ramené !",
	"Los enemigos no pueden alcanzarte aquí. ¡Vuelve con ellos o te devolverán a la fuerza!",
	"I nemici non possono raggiungerti qui. Torna da loro, o verrai riportato indietro!",
	"Os inimigos não conseguem te alcançar aqui. Volte até eles, ou você será puxado de volta!",
	"Wrogowie nie mogą cię tu dosięgnąć. Wróć do nich, albo zostaniesz ściągnięty z powrotem!",
	"Здесь враги не могут до тебя добраться. Вернись к ним, иначе тебя перенесут обратно!",
	"Düşmanlar sana burada ulaşamıyor. Onlara geri dön, yoksa geri çekileceksin!",
	"ここには敵が届きません。敵のもとへ戻らないと、引き戻されます！",
	"敌人无法在这里接近你。回到它们身边，否则你会被拉回去！",
	"여기서는 적이 닿지 못합니다. 적에게 돌아가지 않으면 끌려갑니다!",
};
local UP = {
	"Enemies cannot walk up to you. Come down, or you will be pulled down!",
	"Die Gegner können nicht zu dir hinaufgehen. Komm herunter, sonst wirst du heruntergeholt!",
	"The enemies cannot reach you up there. Come down, or you will be pulled down!",
	"Les ennemis ne peuvent pas t'atteindre là-haut. Descends, ou tu seras tiré vers le bas !",
	"Los enemigos no pueden alcanzarte ahí arriba. ¡Baja o te bajarán a la fuerza!",
	"I nemici non possono raggiungerti lassù. Scendi, o verrai tirato giù!",
	"Os inimigos não conseguem te alcançar aí em cima. Desça, ou você será puxado para baixo!",
	"Wrogowie nie mogą cię tam dosięgnąć. Zejdź na dół, albo zostaniesz ściągnięty!",
	"Враги не могут достать тебя там наверху. Спускайся, иначе тебя стащат вниз!",
	"Düşmanlar sana orada ulaşamıyor. Aşağı in, yoksa aşağı çekileceksin!",
	"そこには敵が届きません。降りてこないと、引きずり下ろされます！",
	"敌人够不到上面的你。快下来，否则你会被拉下来！",
	"적이 그 위로는 닿지 못합니다. 내려오지 않으면 끌어내려집니다!",
};
local KIND = {};
for _, t in ipairs(HERE) do
	KIND[t] = "here";
end
for _, t in ipairs(UP) do
	KIND[t] = "up";
end
RC.KIND = KIND;
-- the game's word that the pull happened (its code, English and German): the pull's own moment
local DONE = {
	["You were pulled back to the enemies."] = "here", ["You were pulled down to the enemies."] = "up",
	["Du wurdest zu den Gegnern zurückgeholt."] = "here", ["Du wurdest zu den Gegnern heruntergeholt."] = "up",
};
RC.DONE = DONE;

-- A wording not in the lists (a newer one, another language): the English one's words still tell it.
local function Loose(text)
	local t = string.lower(text);
	if string.find(t, "pulled down", 1, true) and (string.find(t, "enem", 1, true) or string.find(t, "come down", 1, true)) then
		return string.find(t, "you were pulled", 1, true) and "done-up" or "up";
	elseif string.find(t, "pulled back", 1, true) and string.find(t, "enem", 1, true) then
		return string.find(t, "you were pulled", 1, true) and "done-here" or "here";
	end
	return nil;
end

local function Cfg()
	return LW.Settings and LW.Settings() or {};
end

local function Store()
	LairWatchDB = LairWatchDB or {};
	LairWatchDB.reach = LairWatchDB.reach or {};
	return LairWatchDB.reach;
end
RC.Store = Store;

-- How long the pull takes: your own setting, else the latest learned for this kind, else nil.
function RC.Expected(kind)
	local own = tonumber(Cfg().reachSecs) or 0;
	if own > 0 then
		return own;
	end
	return RC.DELAY;
end

local warn = nil; -- { kind, at, spent, last }
local Pulled; -- below
RC.Current = function() return warn; end

-- The warning's seconds run only while the game plays: a pause, or a card to choose, holds them
-- (the game holds the pull too).
local function Playing()
	local ph = AZS_RUN and AZS_RUN.ph;
	return not ph or ph == "playing";
end
local function Since(now)
	if not warn then
		return 0;
	end
	warn.last = warn.last or warn.at;
	if Playing() then
		warn.spent = (warn.spent or 0) + max(0, now - warn.last);
	end
	warn.last = now;
	return warn.spent or 0;
end
RC.Since = Since;

local function Place()
	if type(AZS_UnitWorldPosition) == "function" then
		local x, y, z = AZS_UnitWorldPosition("player");
		if tonumber(x) and tonumber(y) then
			return tonumber(x), tonumber(y), tonumber(z) or 0;
		end
	end
	return nil;
end

-- A banner came: the warning starts (or goes on: a repeat doesn't start it over).
function RC.OnBanner(b)
	local text = type(b) == "table" and b.text or b;
	if type(text) ~= "string" then
		return;
	end
	text = string.gsub(string.gsub(text, "|c%x%x%x%x%x%x%x%x", ""), "|r", "");
	local now = GetTime();
	local kind = KIND[text];
	local done = DONE[text];
	if not kind and not done then
		local l = Loose(text);
		if l == "done-up" or l == "done-here" then
			done = string.sub(l, 6);
		else
			kind = l;
		end
	end
	if done then
		if warn then
			Pulled(now);
		end
		return;
	end
	if not kind then
		return;
	end
	if warn and warn.kind == kind and Since(now) < (RC.Expected(kind) or RC.WAIT) + RC.GRACE then
		return;
	end
	warn = { kind = kind, at = now, last = now, spent = 0 };
	RC.lastX, RC.lastY, RC.lastZ = Place();
end

-- The pull: a jump in your place while the warning stands. Learned, then the countdown ends.
Pulled = function(now)
	local secs = Since(now);
	local s = Store();
	local e = s[warn.kind] or { n = 0 };
	s[warn.kind] = e;
	e.n, e.last = (e.n or 0) + 1, floor(secs * 10 + 0.5) / 10;
	e.min = e.min and math.min(e.min, e.last) or e.last;
	e.max = e.max and math.max(e.max, e.last) or e.last;
	warn = nil;
end

-- ─── the countdown on screen ──────────────────────────────────────────────────────────────────

local FONT = "Fonts\\FRIZQT__.TTF";
local f = CreateFrame("Frame", "LairWatchReach", UIParent);
f:SetWidth(320);
f:SetHeight(40);
f:SetPoint("TOP", UIParent, "TOP", 0, -170);
f:Hide();
f.text = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge");
f.text:SetPoint("CENTER", f, "CENTER", 0, 0);
RC.frame = f;

-- Where it stands: where you put it in edit mode (reachPos), else the top of the screen.
function RC.Place()
	local db;
	if LW.Settings then
		local _;
		_, db = LW.Settings();
	end
	local p = db and db.reachPos;
	f:ClearAllPoints();
	if p and p[1] then
		f:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0);
	else
		f:SetPoint("TOP", UIParent, "TOP", 0, -170);
	end
end

function RC.Text(now)
	if not warn then
		return nil;
	end
	local exp = RC.Expected(warn.kind);
	local since = Since(now);
	local what = warn.kind == "up" and "Pulled down" or "Pulled back";
	if exp then
		return string.format("%s in %.1f", what, max(0, exp - since)), max(0, exp - since);
	end
	return string.format("%s soon (%.1f s so far)", what, since), nil;
end

local acc = 0;
local tick = CreateFrame("Frame");
tick:SetScript("OnUpdate", function(_, elapsed)
	acc = acc + (elapsed or 0);
	if acc < 0.05 then
		return;
	end
	acc = 0;
	local cfg = Cfg();
	local now = GetTime();
	if warn then
		local x, y, z = Place();
		if x and RC.lastX then
			local dx, dy, dz = x - RC.lastX, y - RC.lastY, (z or 0) - (RC.lastZ or 0);
			if sqrt(dx * dx + dy * dy + dz * dz) > RC.PULL_YD then
				Pulled(now);
			end
		end
		RC.lastX, RC.lastY, RC.lastZ = x, y, z;
	end
	if warn then
		local exp = RC.Expected(warn.kind);
		if Since(now) > (exp or RC.WAIT) + RC.GRACE then
			warn = nil; -- no pull came: you went back in time
		end
	end
	local text, left = RC.Text(now);
	if text and cfg.enabled ~= false and cfg.reachTimer ~= false then
		f.text:SetFont(FONT, tonumber(cfg.reachSize) or 22, "OUTLINE");
		f.text:SetText(text);
		if left and left <= 1.5 then
			f.text:SetTextColor(1, 0.3, 0.2);
		else
			f.text:SetTextColor(1, 0.82, 0.2);
		end
		f:Show();
	elseif f:IsShown() then
		f:Hide();
	end
end);

if type(AZS_RegisterBannerHandler) == "function" then
	AZS_RegisterBannerHandler(function(b)
		pcall(RC.OnBanner, b);
	end);
end
-- and any raid warning on the screen (the warning shows as one), in case it comes another way than
-- a banner; the same text twice in a row is the one warning
if type(hooksecurefunc) == "function" and type(RaidNotice_AddMessage) == "function" then
	hooksecurefunc("RaidNotice_AddMessage", function(_, text)
		pcall(RC.OnBanner, text);
	end);
end

-- /lairs pull: how long your pulls took, and what the countdown uses.
function RC.Status(print)
	local s = Store();
	local own = tonumber(Cfg().reachSecs) or 0;
	for _, k in ipairs({ "here", "up" }) do
		local e = s[k];
		print(string.format("%s: %s", k == "up" and "up there (pulled down)" or "out of reach (pulled back)",
			e and string.format("pulled after %.1f s last time (%d seen, %.1f to %.1f s)", e.last, e.n or 0, e.min or e.last, e.max or e.last)
			or "not seen yet"));
	end
	if own > 0 then
		print(string.format("you set it to %g s, which the countdown uses.", own));
	else
		print(string.format("the countdown uses the game's %g s from the warning.", RC.DELAY));
	end
end
