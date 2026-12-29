-- LairWatch: icons on the screen for your skills' and racials' cooldowns and durations.
--
-- Each icon is its own frame, moved by dragging (unless locked), with its own look and when it
-- shows. What the game tells an addon, and what each icon reads:
--   * a skill's cooldown: AZS_SPELLS (key, spell, rank, cd, cdmax), its `cd` the seconds left as of
--     AZS_SPELLS_AT (the telegraphs' own reading of it, LW.tele.cds, when that is fresh);
--   * a skill's duration: its buff, by its spell id (AZS_BUFFS, or the client's own auras) or by
--     its key (AZS_PLAYER_BUFFS), else the seconds you set, from each cast;
--   * a racial (AZS_GEN.races, the active one, racials[1]): its clock in AZS_TIMERS when the game
--     keeps one by its name; else its aura (the race's `spell`), and the cooldown and duration its
--     text names ("every 30 sec, ... for 10 sec", "(60 sec cooldown)"), counted from each time its
--     aura comes. Before its aura first comes in a run, a racial that goes off "every N sec" is
--     counted from the run's start.
-- Every clock here runs on the run clock (AZS_GetRunTime), so it stands still in pauses and on the
-- level-up cards, as the game's own do.

LairWatch = LairWatch or {};
local LW = LairWatch;
local IC = {};
LW.icons = IC;
local Say, Tint, Shade, SeenOn, Pin = LW.Say, LW.Tint, LW.Shade, LW.Seen, LW.Pin; -- (Draw.lua: only what changed is sent)

local floor, ceil, max, min, abs = math.floor, math.ceil, math.max, math.min, math.abs;
local getn = table.getn;
local FONT = "Fonts\\FRIZQT__.TTF";
local WHITE = "Interface\\Buttons\\WHITE8X8";
local ICON_DIR = "Interface\\Icons\\";
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark";
IC.MAX = 24;

-- Every icon setting, and its default.
local ICON_DEFAULTS = {
	enabled = true,
	show = "both",        -- "cd", "dur" or "both"
	when = "always",      -- "always", "ready", "cooldown", "active", "inactive"
	size = 44,
	alpha = 1,
	waitAlpha = 0.6,      -- its opacity while on cooldown
	desat = true,         -- grey while on cooldown
	sweep = true,         -- a dark shade over it while on cooldown, shrinking as it comes back
	cdText = true,        -- the cooldown's seconds on it
	durText = true,       -- the duration's seconds on it, while it's up
	durBar = true,        -- a bar under it, emptying as the duration runs out
	activeGlow = true,    -- its border lit while the duration is up
	readyFlash = true,    -- a flash as it comes off cooldown
	label = false,        -- its name under it
	border = true,
	textSize = 16,
	textAt = "center",    -- "center", "bottom" or "top"
	decimals = true,      -- tenths under 3 seconds
	manualDur = 0,        -- seconds a skill's duration lasts from each cast, when no buff tells (0: the buff only)
	manualCd = 0,         -- a racial's cooldown, when its text doesn't say (0: as the game tells)
	sound = "",           -- a sound as it comes off cooldown (file names as for the skills' sounds)
};
IC.DEFAULTS = ICON_DEFAULTS;
local COLOR_DEFAULTS = {
	cdColor = { 1, 1, 1 },
	durColor = { 0.4, 1, 0.45 },
	barColor = { 0.4, 1, 0.45 },
	glowColor = { 1, 0.85, 0.3 },
	borderColor = { 0, 0, 0 },
};
IC.COLOR_DEFAULTS = COLOR_DEFAULTS;

local function Cfg()
	local cfg = LW.Settings();
	return cfg;
end

local function List()
	local _, db = LW.Settings();
	if not db then
		return {};
	end
	if type(db.icons) ~= "table" then
		db.icons = {};
	end
	return db.icons;
end
IC.List = List;

-- An icon's settings, its missing ones filled from the defaults.
local function Fill(ic)
	for k, v in pairs(ICON_DEFAULTS) do
		if ic[k] == nil then
			ic[k] = v;
		end
	end
	for k, v in pairs(COLOR_DEFAULTS) do
		local c = ic[k];
		if type(c) ~= "table" or not (tonumber(c[1]) and tonumber(c[2]) and tonumber(c[3])) then
			ic[k] = { v[1], v[2], v[3] };
		end
	end
	return ic;
end
IC.Fill = Fill;

local function RunNow()
	local t = LW.RunClock and LW.RunClock();
	return t or GetTime();
end

local function Playing()
	local ph = type(AZS_GetPhase) == "function" and AZS_GetPhase();
	return ph == nil or ph == "playing";
end

-- ─── what there is to show ────────────────────────────────────────────────────────────────────

local function HeroClass()
	if LW.tele and LW.tele.HeroClass then
		local c = LW.tele.HeroClass();
		if c then
			return c;
		end
	end
	if type(UnitClass) == "function" then
		local _, token = UnitClass("player");
		return token;
	end
	return nil;
end
IC.HeroClass = HeroClass;

-- Your race in AZS_GEN.races (by the client's token, the side breaking a tie).
local function HeroRace()
	local races = type(AZS_GEN) == "table" and AZS_GEN.races;
	if type(races) ~= "table" or type(UnitRace) ~= "function" then
		return nil;
	end
	local _, token = UnitRace("player");
	token = string.upper(tostring(token or ""));
	local side = type(UnitFactionGroup) == "function" and UnitFactionGroup("player") or nil;
	local found;
	for i = 1, getn(races) do
		local r = races[i];
		if type(r) == "table" and string.upper(tostring(r.token or "")) == token then
			if not found or (side and r.side == side) then
				found = r;
			end
		end
	end
	return found;
end
IC.HeroRace = HeroRace;

local function RaceByKey(key)
	local races = type(AZS_GEN) == "table" and AZS_GEN.races;
	for i = 1, getn(type(races) == "table" and races or {}) do
		if races[i].key == key then
			return races[i];
		end
	end
	return nil;
end

-- Every race's racial that goes off by itself (the first, the active one): { key, name, icon, race }.
function IC.Racials()
	local out = {};
	local races = type(AZS_GEN) == "table" and AZS_GEN.races;
	local seen = {};
	for i = 1, getn(type(races) == "table" and races or {}) do
		local r = races[i];
		local a = type(r.racials) == "table" and r.racials[1];
		if a and a.key and not seen[a.key] then
			seen[a.key] = true;
			table.insert(out, { a.key, a.name or a.key, a.icon, r.key });
		end
	end
	return out;
end

-- The numbers a racial's text names: its cooldown ("every N sec", "(N sec cooldown)") and how long
-- it lasts ("for N sec", "N sec of immunity", "over N sec").
-- (each text read once and kept)
local parsed = {};
local function ParseEffect(text)
	text = tostring(text or "");
	local p = parsed[text];
	if p then
		return p.cd, p.dur, p.every;
	end
	local every = tonumber(string.match(text, "every ([%d%.]+) sec"));
	local cd = tonumber(string.match(text, "%(([%d%.]+) sec cooldown%)"));
	local dur = tonumber(string.match(text, "for ([%d%.]+) sec"))
		or tonumber(string.match(text, "([%d%.]+) sec of"))
		or tonumber(string.match(text, "over ([%d%.]+) sec"));
	parsed[text] = { cd = every or cd, dur = dur, every = every ~= nil };
	return every or cd, dur, every ~= nil;
end
IC.ParseEffect = ParseEffect;

local function SkillRow(key)
	local list = type(AZS_SPELLS) == "table" and AZS_SPELLS or {};
	for i = 1, getn(list) do
		local e = list[i];
		if tostring(e.key) == key then
			return e;
		end
	end
	return nil;
end

-- A skill's name and icon (the game's list for any class).
local function SkillInfo(key)
	local SND = LW.Sounds;
	if SND and SND.Skills then
		for class in pairs(LW.SKILLS or {}) do
			local list = SND.Skills(class);
			for i = 1, getn(list) do
				if list[i][1] == key then
					return list[i][2], list[i][3];
				end
			end
		end
	end
	return key, nil;
end
IC.SkillInfo = SkillInfo;

-- ─── the clocks ───────────────────────────────────────────────────────────────────────────────

local skillState = {};   -- key -> { stamp, ready (run), max, cast (run) }
local racialState = {};  -- key -> { seen (aura up last look), start (run), run }
IC.skillState, IC.racialState = skillState, racialState;

-- A buff of yours: its seconds left and its full length (either may be nil), by spell id, key or name.
local function Buff(id, key, name)
	id = tonumber(id);
	if type(AZS_PLAYER_BUFFS) == "table" then
		for i = 1, getn(AZS_PLAYER_BUFFS) do
			local b = AZS_PLAYER_BUFFS[i];
			if (key and b.key == key) or (name and b.name == name) then
				local ends = tonumber(b.ends);
				local left = ends and max(0, ends - RunNow());
				return left, tonumber(b.duration);
			end
		end
	end
	if id and type(AZS_BUFFS) == "table" then
		for i = 1, getn(AZS_BUFFS) do
			local b = AZS_BUFFS[i];
			if tonumber(b.spell) == id then
				local left = tonumber(b.left);
				if left and AZS_BUFFS_UPDATED and Playing() then
					left = max(0, left - (GetTime() - AZS_BUFFS_UPDATED));
				end
				return left or 0, nil;
			end
		end
	end
	if id and type(UnitAura) == "function" then
		for i = 1, 40 do
			local n, _, _, _, _, duration, expires, _, _, _, spellId = UnitAura("player", i, "HELPFUL");
			if not n then
				break;
			end
			if tonumber(spellId) == id then
				local left = expires and tonumber(expires) and tonumber(expires) > 0 and max(0, expires - GetTime()) or 0;
				return left, tonumber(duration) and duration > 0 and duration or nil;
			end
		end
	end
	return nil;
end
IC.Buff = Buff;

-- A skill: cdLeft, cdMax, durLeft, durMax (nil where not known).
local function SkillClock(ic, now)
	local key = ic.key;
	local row = SkillRow(key);
	local st = skillState[key];
	if not st then
		st = {};
		skillState[key] = st;
	end
	local run = RunNow();
	local cdLeft, cdMax;
	local tc = LW.tele and LW.tele.cds and LW.tele.cds[key];
	if tc and tc.left and tc.seen and now - tc.seen < 10 then
		cdLeft, cdMax = max(0, tc.left), tc.max;
		if st.lastLeft and cdLeft > st.lastLeft + 0.25 and cdMax and cdLeft >= 0.5 * cdMax then
			st.cast = run - max(0, cdMax - cdLeft);
		end
		st.lastLeft = cdLeft;
	elseif row then
		local stamp = AZS_SPELLS_AT or AZS_SPELLS_UPDATED;
		local cd, mx = tonumber(row.cd), tonumber(row.cdmax);
		if stamp and stamp ~= st.stamp and cd and mx and mx > 0 then
			st.stamp = stamp;
			local came = tonumber(stamp) or now;
			if came > now + 1 or came < now - 30 then
				came = now;
			end
			local left = max(0, cd - max(0, now - came));
			local before = st.ready and max(0, st.ready - run);
			if before and left > before + 0.25 and left >= 0.5 * mx then
				st.cast = run - max(0, mx - left);
			end
			st.ready, st.max = run + left, mx;
		end
		if st.ready then
			cdLeft, cdMax = max(0, st.ready - run), st.max;
		end
	end
	local durLeft, durMax = Buff(row and row.spell, key, nil);
	if durLeft and durLeft > 0 then
		if not durMax then
			st.durMax = max(st.durMax or 0, durLeft);
			durMax = st.durMax;
		end
	elseif (ic.manualDur or 0) > 0 and st.cast then
		durMax = ic.manualDur;
		durLeft = max(0, st.cast + durMax - run);
	else
		durLeft = nil;
	end
	return cdLeft, cdMax, durLeft, durMax;
end

-- A racial: cdLeft, cdMax, durLeft, durMax.
local function RacialClock(ic, now)
	local race = RaceByKey(ic.race) or HeroRace();
	local active;
	if race and type(race.racials) == "table" then
		for i = 1, getn(race.racials) do
			if race.racials[i].key == ic.key then
				active = race.racials[i];
			end
		end
	end
	local name = active and active.name or ic.name;
	local every, durText, periodic = ParseEffect(active and active.effect);
	local cdMax = (ic.manualCd or 0) > 0 and ic.manualCd or every;
	local run = RunNow();
	-- the game's own clock for it, by its name
	if type(AZS_GetTimers) == "function" and name then
		local ok, t = pcall(AZS_GetTimers, name);
		if ok and type(t) == "table" and t[1] then
			local e = t[1];
			local mx = tonumber(e.duration) or cdMax;
			local dl, dm = Buff(race and race.spell, ic.key, name);
			return max(0, tonumber(e.remaining) or 0), mx, dl and dl > 0 and dl or nil, dm or durText;
		end
	end
	local st = racialState[ic.key];
	if not st then
		st = {};
		racialState[ic.key] = st;
	end
	if st.run and run < st.run - 1 then
		st.start, st.seen = nil, nil;   -- a new run
	end
	st.run = run;
	local durLeft, durMax = Buff(race and race.spell, ic.key, name);
	durMax = durMax or durText;
	local up = durLeft and durLeft > 0;
	if up and not st.seen then
		local gone = (durMax and durLeft) and max(0, durMax - durLeft) or 0;
		st.start = run - gone;
	end
	st.seen = up;
	local cdLeft;
	if cdMax then
		if st.start then
			local since = run - st.start;
			if periodic then
				since = since - cdMax * floor(since / cdMax);
			end
			cdLeft = max(0, cdMax - since);
		elseif periodic and LW.RunClock and LW.RunClock() then
			local since = run - cdMax * floor(run / cdMax);
			cdLeft = max(0, cdMax - since);
		else
			cdLeft = 0;
		end
	end
	if not up then
		durLeft = nil;
	end
	return cdLeft, cdMax, durLeft, durMax;
end

-- The test: a made-up clock for every icon.
local function TestClock(i, now)
	local cycle = 14 + (i % 4) * 3;
	local t = (now + i * 2.3) % cycle;
	local dur = 6;
	local cdLeft = max(0, cycle * 0.8 - t);
	local durLeft = t < dur and dur - t or nil;
	return cdLeft, cycle * 0.8, durLeft, dur;
end

function IC.Clock(ic, i, now)
	if IC.testing then
		return TestClock(i, now);
	end
	if ic.kind == "racial" then
		return RacialClock(ic, now);
	end
	return SkillClock(ic, now);
end

-- ─── the frames ───────────────────────────────────────────────────────────────────────────────

local frames = {};
IC.frames = frames;

local function Seconds(s, decimals)
	if s >= 60 then
		return string.format("%d:%02d", floor(s / 60), floor(s) % 60);
	end
	if decimals and s < 3 then
		return string.format("%.1f", s);
	end
	return tostring(ceil(s));
end
IC.Seconds = Seconds;

local function Make(i)
	local f = frames[i];
	if f then
		return f;
	end
	f = CreateFrame("Frame", "LairWatchIcon" .. i, UIParent);
	f:SetFrameStrata("MEDIUM");
	f:SetMovable(true);
	f:SetClampedToScreen(true);
	f:RegisterForDrag("LeftButton");
	f:Hide();
	f.index = i;
	f.border = f:CreateTexture(nil, "BACKGROUND");
	f.border:SetTexture(WHITE);
	f.icon = f:CreateTexture(nil, "ARTWORK");
	f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93);
	f.shade = f:CreateTexture(nil, "OVERLAY");
	f.shade:SetTexture(WHITE);
	f.shade:SetVertexColor(0, 0, 0, 0.6);
	f.flash = f:CreateTexture(nil, "OVERLAY");
	f.flash:SetTexture(WHITE);
	f.flash:SetBlendMode("ADD");
	f.barBg = f:CreateTexture(nil, "BACKGROUND");
	f.barBg:SetTexture(WHITE);
	f.barBg:SetVertexColor(0, 0, 0, 0.6);
	f.bar = f:CreateTexture(nil, "ARTWORK");
	f.bar:SetTexture(WHITE);
	f.text = f:CreateFontString(nil, "OVERLAY");
	f.small = f:CreateFontString(nil, "OVERLAY");
	f.name = f:CreateFontString(nil, "OVERLAY");
	f.name:SetFont(FONT, 10, "OUTLINE");
	f:SetScript("OnDragStart", function(self)
		local cfg = Cfg();
		if cfg and not cfg.iconsLocked then
			self:StartMoving();
		end
	end);
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing();
		local ic = List()[self.index];
		if ic then
			local point, _, rel, x, y = self:GetPoint(1);
			ic.pos = { point, rel, x, y };
		end
	end);
	f:SetScript("OnEnter", function(self)
		local ic = List()[self.index];
		if not ic then
			return;
		end
		GameTooltip:SetOwner(self, "ANCHOR_TOP");
		GameTooltip:AddLine(ic.name or ic.key or "Icon");
		GameTooltip:AddLine("Drag to move it. Lock the icons, or change this one, in /lairs > Icons.", 1, 1, 1, true);
		GameTooltip:Show();
	end);
	f:SetScript("OnLeave", function()
		GameTooltip:Hide();
	end);
	frames[i] = f;
	return f;
end

-- Where icon i stands: its saved place, else in a row low in the middle of the screen.
function IC.Place(i)
	local ic = List()[i];
	local f = Make(i);
	f:ClearAllPoints();
	local p = ic and ic.pos;
	if p and p[1] then
		f:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0);
	else
		f:SetPoint("CENTER", UIParent, "CENTER", (i - 1) * 50 - 100, -160);
	end
	f.laid = nil;
end

local function Lay(f, ic)
	if f.laid and f.laidSize == ic.size and f.laidText == ic.textSize and f.laidAt == ic.textAt and f.laidBorder == ic.border then
		return;
	end
	f.laid, f.laidSize, f.laidText, f.laidAt, f.laidBorder = true, ic.size, ic.textSize, ic.textAt, ic.border;
	local s = max(12, min(160, ic.size));
	f:SetWidth(s);
	f:SetHeight(s);
	local b = ic.border and max(1, floor(s / 22)) or 0;
	f.border:ClearAllPoints();
	f.border:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0);
	f.border:SetWidth(s);
	f.border:SetHeight(s);
	f.icon:ClearAllPoints();
	f.icon:SetPoint("TOPLEFT", f, "TOPLEFT", b, -b);
	f.icon:SetWidth(s - 2 * b);
	f.icon:SetHeight(s - 2 * b);
	f.inner, f.edge = s - 2 * b, b;
	f.flash:ClearAllPoints();
	f.flash:SetPoint("TOPLEFT", f, "TOPLEFT", b, -b);
	f.flash:SetWidth(s - 2 * b);
	f.flash:SetHeight(s - 2 * b);
	f.text:SetFont(FONT, ic.textSize, "OUTLINE");
	f.small:SetFont(FONT, max(8, floor(ic.textSize * 0.6)), "OUTLINE");
	f.text:ClearAllPoints();
	if ic.textAt == "bottom" then
		f.text:SetPoint("BOTTOM", f, "BOTTOM", 0, 2);
	elseif ic.textAt == "top" then
		f.text:SetPoint("BOTTOM", f, "TOP", 0, 2);
	else
		f.text:SetPoint("CENTER", f, "CENTER", 0, 0);
	end
	f.small:ClearAllPoints();
	f.small:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 2);
	f.barBg:ClearAllPoints();
	f.barBg:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -2);
	f.barBg:SetWidth(s);
	f.barBg:SetHeight(max(3, floor(s / 9)));
	f.bar:ClearAllPoints();
	f.bar:SetPoint("TOPLEFT", f.barBg, "TOPLEFT", 0, 0);
	f.bar:SetHeight(max(3, floor(s / 9)));
	f.name:ClearAllPoints();
	f.name:SetPoint("TOP", f.barBg, "BOTTOM", 0, -1);
end

local function Hide(f)
	if f and f:IsShown() then
		f:Hide();
	end
end

-- One icon, now.
local function Show(i, ic, now, cfg)
	local f = Make(i);
	Fill(ic);
	if not ic.enabled then
		Hide(f);
		return;
	end
	local cdLeft, cdMax, durLeft, durMax = IC.Clock(ic, i, now);
	local cooling = cdLeft and cdLeft > 0.05;
	local active = durLeft and durLeft > 0.05;
	-- off its cooldown: a flash and its sound (not on the first look)
	if f.wasCooling and not cooling and f.looked then
		f.flashAt = now;
		if not IC.testing and ic.sound and ic.sound ~= "" and LW.Sounds and LW.Sounds.Play then
			LW.Sounds.Play("icon:" .. (ic.key or i), ic.sound, true);
		end
	end
	f.wasCooling, f.looked = cooling, true;
	local w = ic.when;
	local wanted = IC.testing or w == "always" or (w == "ready" and not cooling) or (w == "cooldown" and cooling)
		or (w == "active" and active) or (w == "inactive" and not active);
	if not wanted then
		Hide(f);
		return;
	end
	Lay(f, ic);
	local tex = ic.icon and (string.find(ic.icon, "\\") and ic.icon or ICON_DIR .. ic.icon) or QUESTION;
	if f.tex ~= tex then
		f.icon:SetTexture(tex);
		f.tex = tex;
	end
	local showCd = ic.show ~= "dur";
	local showDur = ic.show ~= "cd";
	-- grey and faded while on cooldown
	local grey = showCd and cooling and ic.desat;
	if f.icon.SetDesaturated and f.grey ~= grey then
		f.icon:SetDesaturated(grey and true or false);
		f.grey = grey;
	end
	LW.Look(f, (showCd and cooling) and ic.alpha * ic.waitAlpha or ic.alpha, not cfg.iconsLocked);
	-- the shade: covering what is left of the cooldown, from the top
	if showCd and cooling and ic.sweep and cdMax and cdMax > 0 then
		local h = max(1, f.inner * min(1, cdLeft / cdMax));
		Pin(f.shade, "TOPLEFT", f, "TOPLEFT", f.edge, -f.edge);
		if f.shadeW ~= f.inner then
			f.shade:SetWidth(f.inner);
			f.shadeW = f.inner;
		end
		f.shade:SetHeight(h);
		SeenOn(f.shade, true);
	else
		SeenOn(f.shade, false);
	end
	-- the border: lit while it's up
	if ic.border then
		local c = (showDur and active and ic.activeGlow) and ic.glowColor or ic.borderColor;
		Shade(f.border, c[1], c[2], c[3], 1);
		SeenOn(f.border, true);
	else
		SeenOn(f.border, false);
	end
	-- the texts: the duration while it's up, else the cooldown; with both, the cooldown small in the corner
	local main, mainC, small;
	if showDur and active and ic.durText then
		main, mainC = Seconds(durLeft, ic.decimals), ic.durColor;
		if showCd and cooling and ic.cdText then
			small = Seconds(cdLeft, false);
		end
	elseif showCd and cooling and ic.cdText then
		main, mainC = Seconds(cdLeft, ic.decimals), ic.cdColor;
	end
	if main then
		Say(f.text, main);
		Tint(f.text, mainC[1], mainC[2], mainC[3], 1);
		SeenOn(f.text, true);
	else
		SeenOn(f.text, false);
	end
	if small then
		Say(f.small, small);
		Tint(f.small, ic.cdColor[1], ic.cdColor[2], ic.cdColor[3], 1);
		SeenOn(f.small, true);
	else
		SeenOn(f.small, false);
	end
	-- the duration's bar
	if showDur and active and ic.durBar and durMax and durMax > 0 then
		SeenOn(f.barBg, true);
		f.bar:SetWidth(max(1, ic.size * min(1, durLeft / durMax)));
		Shade(f.bar, ic.barColor[1], ic.barColor[2], ic.barColor[3], 1);
		SeenOn(f.bar, true);
	else
		SeenOn(f.barBg, false);
		SeenOn(f.bar, false);
	end
	-- the flash off cooldown
	if ic.readyFlash and f.flashAt and now - f.flashAt < 0.6 then
		local a = 0.7 * (1 - (now - f.flashAt) / 0.6);
		Shade(f.flash, ic.glowColor[1], ic.glowColor[2], ic.glowColor[3], a);
		SeenOn(f.flash, true);
	else
		SeenOn(f.flash, false);
	end
	if ic.label then
		Say(f.name, ic.name or ic.key or "");
		SeenOn(f.name, true);
	else
		SeenOn(f.name, false);
	end
	if not f:IsShown() then
		f:Show();
	end
end

-- Every icon, about twenty times a second.
local acc = 0;
function IC.Update(elapsed, force)
	acc = acc + (elapsed or 0);
	if acc < 0.05 and not force then
		return;
	end
	acc = 0;
	local cfg = Cfg();
	local list = List();
	local on = cfg and cfg.enabled and cfg.icons and (IC.testing or (LW.Active and LW.Active()));
	local now = GetTime();
	for i = 1, max(getn(list), getn(frames)) do
		local ic = list[i];
		if on and ic then
			Show(i, ic, now, cfg);
		else
			Hide(frames[i]);
		end
	end
end

-- ─── the list ─────────────────────────────────────────────────────────────────────────────────

-- Adds an icon (kind "skill" or "racial"), placed after the last; its index, or nil when full.
function IC.Add(kind, key, race)
	local list = List();
	if getn(list) >= IC.MAX then
		return nil;
	end
	local ic = { kind = kind, key = key, race = race };
	if kind == "racial" then
		local r = RaceByKey(race) or HeroRace();
		for _, a in ipairs(r and r.racials or {}) do
			if a.key == key then
				ic.name, ic.icon = a.name, a.icon;
			end
		end
		ic.race = r and r.key or race;
	else
		ic.name, ic.icon = SkillInfo(key);
	end
	Fill(ic);
	table.insert(list, ic);
	local i = getn(list);
	IC.Place(i);
	IC.Update(0, true);
	return i;
end

function IC.Remove(i)
	local list = List();
	if not list[i] then
		return;
	end
	table.remove(list, i);
	for j = i, getn(list) + 1 do
		Hide(frames[j]);
		if frames[j] then
			frames[j].laid, frames[j].tex, frames[j].looked = nil, nil, nil;
		end
	end
	for j = 1, getn(list) do
		IC.Place(j);
	end
	IC.Update(0, true);
end

-- One icon's look copied to every other (not what it shows, nor where it stands).
function IC.CopyLook(i)
	local list = List();
	local from = list[i];
	if not from then
		return;
	end
	for j = 1, getn(list) do
		if j ~= i then
			local to = list[j];
			for k in pairs(ICON_DEFAULTS) do
				if k ~= "enabled" and k ~= "manualDur" and k ~= "manualCd" and k ~= "sound" then
					to[k] = from[k];
				end
			end
			for k in pairs(COLOR_DEFAULTS) do
				to[k] = { from[k][1], from[k][2], from[k][3] };
			end
			if frames[j] then
				frames[j].laid = nil;
			end
		end
	end
end

-- One icon's look back to the defaults.
function IC.ResetLook(i)
	local ic = List()[i];
	if not ic then
		return;
	end
	for k, v in pairs(ICON_DEFAULTS) do
		ic[k] = v;
	end
	for k, v in pairs(COLOR_DEFAULTS) do
		ic[k] = { v[1], v[2], v[3] };
	end
	if frames[i] then
		frames[i].laid = nil;
	end
end

function IC.Test(on)
	IC.testing = on and true or nil;
	IC.Update(0, true);
end

-- The saved icons in, once the settings load.
function IC.Load()
	local list = List();
	for i = 1, getn(list) do
		Fill(list[i]);
		IC.Place(i);
	end
	for j = getn(list) + 1, getn(frames) do
		Hide(frames[j]);
	end
end

function IC.NewRun()
	for k in pairs(skillState) do
		skillState[k] = nil;
	end
	for k in pairs(racialState) do
		racialState[k] = nil;
	end
end

local driver = CreateFrame("Frame");
driver:SetScript("OnUpdate", function(_, elapsed)
	IC.Update(elapsed);
end);
