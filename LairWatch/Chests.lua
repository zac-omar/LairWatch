-- LairWatch: the chests (caches, boss chests, cursed chests): a ring on each where it stands, the
-- cursed chest's time left, and a movable timer with an optional arrow for each kind.
--
-- What the game tells an addon (AzerothSurvivors' Chests.lua and Units.lua, the server's lines):
--   * AZSCHESTS (AZS_CHESTS): one entry per chest standing, { id, x, y, z, mx, my, boss }: its
--     exact place in the world (x, y, z, as the hero's), and its kind (`boss`: 0 a cache, 1 the
--     boss chest, 2 the cursed chest). The whole list comes again with each change.
--   * AZSEND (AZS_END): after a victory, `claimleft` (seconds left to claim the victory chests, at
--     the line's arrival) and `rewardchests`.
-- The cursed chest crumbles 40 seconds after it comes if nobody opens it (campaign.toml,
-- [cursed_chest] lasts_seconds; the only mode that has it), on the run clock. Its time left is
-- counted from the moment it first comes, so it is only given when this addon saw it come (a list
-- came before it without it; not after a /reload with it already standing).
--
-- Left out, and why:
--   * Caches and boss chests don't crumble, so they have no timer (a cache shows its price).
--   * A next cache timer: they come every 70 seconds but sooner in a group and never more than three
--     at once, so none could be exact. The next cursed chest's is in Spawns.lua (1.35.06).

LairWatch = LairWatch or {};
local LW = LairWatch;
local Say, Tint, Shade, SeenOn = LW.Say, LW.Tint, LW.Shade, LW.Seen; -- (Draw.lua: only what changed is sent)
local CH = {};
LW.chests = CH;

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt;
local PI = math.pi;
local FONT = "Fonts\\FRIZQT__.TTF";

CH.CURSED_SECONDS = 40; -- [cursed_chest] lasts_seconds
CH.SOON = 10;           -- its last seconds, in the "soon" colour
CH.KINDS = { "cache", "boss", "cursed" };
local KIND_OF = { [0] = "cache", [1] = "boss", [2] = "cursed" };
local CAP = { cache = "Cache", boss = "Boss", cursed = "Cursed" };
-- each kind's settings: its arrow, timer and ring
local ARROW_KEY = { cache = "chestCacheArrow", boss = "chestBossArrow", cursed = "chestCursedArrow" };
local TIMER_KEY = { boss = "chestBossTimer", cursed = "chestCursedTimer" };
local RING_KEY = { cache = "chestCacheRing", boss = "chestBossRing", cursed = "chestCursedRing" };
local NAME = { cache = "Cache", boss = "Boss chest", cursed = "Cursed chest" };
local COLOR_KEY = { cache = "chestCache", boss = "chestBoss", cursed = "chestCursed" };
local HOME = { cache = { "TOP", -120, -260 }, boss = { "TOP", 0, -350 }, cursed = { "TOP", 120, -260 } };
CH.NAME, CH.CAP = NAME, CAP;

local known = {};       -- id -> { run, at, timed }: when each chest was first seen
local firstList;        -- the first list read (perhaps the game's own empty table from its load)
local lastList;
local seenReal = false; -- a list came after the first one (so a chest new in the next is new)

local function RunNow()
	return (LW.RunClock and LW.RunClock()) or nil;
end

local function Read()
	local list = AZS_CHESTS;
	if type(list) ~= "table" or list == lastList then
		return;
	end
	if firstList == nil then
		firstList = list;
	end
	lastList = list;
	local now, t = RunNow(), GetTime();
	local present = {};
	for _, c in ipairs(list) do
		local id = c.id;
		if id ~= nil then
			present[id] = true;
			if not known[id] then
				known[id] = { run = now, at = t, timed = seenReal };
			end
		end
	end
	for id in pairs(known) do
		if not present[id] then
			known[id] = nil;
		end
	end
	if list ~= firstList then
		seenReal = true;
	end
end
CH.Read = Read;

-- A fresh start (a /reload, as far as this addon knows).
function CH.Reset()
	for id in pairs(known) do
		known[id] = nil;
	end
	firstList, lastList, seenReal = nil, nil, false;
end

-- The victory chests' claim window: seconds left and the whole, when the end line came while this
-- addon watched.
local lastEnd, endAt;
function CH.ClaimLeft()
	local e = AZS_END;
	if type(e) ~= "table" then
		return nil;
	end
	if e ~= lastEnd then
		endAt = lastEnd ~= nil and GetTime() or nil;
		lastEnd = e;
	end
	local cl = tonumber(e.claimleft);
	local ph = AZS_RUN and AZS_RUN.ph;
	if not (endAt and cl and cl > 0 and ph == "victory") then
		return nil;
	end
	if e.rewardchests ~= nil and (tonumber(e.rewardchests) or 0) <= 0 then
		return nil;
	end
	return max(0, cl - (GetTime() - endAt)), cl;
end

-- The chests standing, each { id, kind, x, y, z, left, whole }: made once per frame.
local list, ents = {}, {};
local listAt;
local testEnts = {};
local function TestList(test)
	local h = LW.state.hero;
	local z = h and h.z or 0;
	local t = GetTime() - (test.start or 0);
	local function E(i, kind, x, y, left, whole)
		local e = testEnts[i] or {};
		testEnts[i] = e;
		e.id, e.kind, e.x, e.y, e.z, e.left, e.whole, e.test = "test" .. i, kind, x, y, z, left, whole, true;
		list[#list + 1] = e;
	end
	E(1, "cache", test.cx - 16, test.cy + 12);
	E(2, "cursed", test.cx + 12, test.cy + 20, CH.CURSED_SECONDS - (t % CH.CURSED_SECONDS), CH.CURSED_SECONDS);
	E(3, "boss", test.cx - 22, test.cy - 10);
end

function CH.List()
	local t = GetTime();
	if listAt == t then
		return list;
	end
	listAt = t;
	for i = #list, 1, -1 do
		list[i] = nil;
	end
	local test = LW.state and LW.state.test;
	if test and test.cx then
		TestList(test);
		return list;
	end
	Read();
	local h = LW.state and LW.state.hero;
	local now = RunNow();
	local claim, claimWhole = CH.ClaimLeft();
	for _, c in ipairs(lastList or list) do
		local x, y = tonumber(c.x), tonumber(c.y);
		local id = c.id;
		if x and y and id ~= nil then
			local e = ents[id];
			if not e then
				e = {};
				ents[id] = e;
			end
			e.seen = t;
			e.id, e.x, e.y = id, x, y;
			e.z = tonumber(c.z) or (h and h.z) or 0;
			e.kind = KIND_OF[tonumber(c.boss) or 0] or "cache";
			e.left, e.whole = nil, nil;
			if e.kind == "cursed" then
				local k = known[id];
				if k and k.timed then
					local spent = (now and k.run) and (now - k.run) or (t - k.at);
					e.left, e.whole = max(0, CH.CURSED_SECONDS - spent), CH.CURSED_SECONDS;
				end
			elseif e.kind == "boss" and claim then
				e.left, e.whole = claim, claimWhole;
			end
			list[#list + 1] = e;
		end
	end
	for id, e in pairs(ents) do
		if e.seen ~= t then
			ents[id] = nil;
		end
	end
	return list;
end

local function Dist(h, e)
	if not (h and h.x and e.x) then
		return nil;
	end
	local dx, dy = h.x - e.x, h.y - e.y;
	return sqrt(dx * dx + dy * dy);
end

-- The nearest chest of a kind (or, for a timed kind, the one with the least time left).
function CH.Nearest(kind)
	local h = LW.state and LW.state.hero;
	local best, bestD, count = nil, nil, 0;
	for _, e in ipairs(CH.List()) do
		if e.kind == kind then
			count = count + 1;
			local d = Dist(h, e) or 0;
			if not best or (e.left and best.left and e.left < best.left) or (not (e.left and best.left) and d < bestD) then
				best, bestD = e, d;
			end
		end
	end
	return best, best and Dist(h, best), count;
end

local function Price()
	local cost, gold = tonumber(AZS_RUN and AZS_RUN.cache), tonumber(AZS_RUN and AZS_RUN.gold) or 0;
	return cost, cost and gold >= cost;
end
CH.Price = Price;

local function Colour(kind, left)
	if left and left <= CH.SOON and kind == "cursed" then
		return LW.COLOR.chestSoon;
	end
	return LW.COLOR[COLOR_KEY[kind]];
end
CH.Colour = Colour;

local function Paint(c, s)
	return LW.Hex(c[1], c[2], c[3]) .. s .. "|r";
end

-- Rows for the timers box, added to `out`: { name, status, colour key, bar } each.
function CH.Rows(cfg, out)
	out = out or {};
	if not (cfg and cfg.enabled) then
		return out;
	end
	local Clock = LW.Clock;
	if cfg.boxCursed and not (cfg.boxNextCursed and LW.spawns) then -- (else it stands among the countdowns: Spawns.lua)
		local e, d = CH.Nearest("cursed");
		if e then
			local c = Colour("cursed", e.left);
			local s = e.left and (Clock(e.left) .. " left") or "standing";
			if cfg.boxDist ~= false and d then
				s = s .. string.format(" · %d yd", floor(d + 0.5));
			end
			table.insert(out, { NAME.cursed, Paint(c, s), (e.left and e.left <= CH.SOON) and "chestSoon" or "chestCursed",
				e.left and e.left / CH.CURSED_SECONDS or nil });
		end
	end
	if cfg.boxBoss then
		local claim, whole = CH.ClaimLeft();
		local e, d, n = CH.Nearest("boss");
		if claim then
			table.insert(out, { "Victory chests", Paint(LW.COLOR.chestBoss, Clock(claim) .. " to claim"), "chestBoss", claim / whole });
		elseif e then
			local s = n > 1 and string.format("%d standing", n) or "standing";
			if cfg.boxDist ~= false and d then
				s = s .. string.format(" · %d yd", floor(d + 0.5));
			end
			table.insert(out, { NAME.boss, s, "chestBoss" });
		end
	end
	if cfg.boxCache then
		local e, d, n = CH.Nearest("cache");
		if e then
			local s = string.format("%d", n);
			local cost, afford = Price();
			if cost then
				s = s .. " · " .. (afford and cost or Paint(LW.COLOR.chestSoon, tostring(cost))) .. " gold";
			end
			if cfg.boxDist ~= false and d then
				s = s .. string.format(" · %d yd", floor(d + 0.5));
			end
			table.insert(out, { n > 1 and "Caches" or "Cache", s, "chestCache" });
		end
	end
	return out;
end

-- ─── the ground telegraphs: a ring round each chest, the cursed one's fill draining ───────────

local FH = {};
local styles = {};
function CH.Frame()
	local cfg = LW.Settings();
	if not (cfg and cfg.enabled and LW.Active and LW.Active()) then
		return;
	end
	if not (cfg.chestCacheRing or cfg.chestBossRing or cfg.chestCursedRing) then
		return;
	end
	local D = LW.draw;
	local R = cfg.chestRingYd or 2.5;
	local fill = cfg.chestRingFill or 0.25;
	for _, e in ipairs(CH.List()) do
		if cfg[RING_KEY[e.kind]] then
			local c = Colour(e.kind, e.left);
			local soon = e.left and e.kind == "cursed" and e.left <= CH.SOON;
			local p = e.left and e.whole and fill > 0 and e.left / e.whole or nil;
			local st = styles[e.kind];
			if not st then
				st = { line = {}, fill = {}, width = 2.5, glow = false, pulseOn = false, frontOn = true, fillOn = true, areaOn = true };
				styles[e.kind] = st;
			end
			st.line[1], st.line[2], st.line[3], st.line[4] = c[1], c[2], c[3], 1;
			st.fill[1], st.fill[2], st.fill[3], st.fill[4] = c[1], c[2], c[3], fill;
			st.width = cfg.width or 2.5;
			-- a ring with no time still shows its kind's fill, faintly
			local pf = p or (fill > 0 and 1 or nil);
			local key = e.key;
			if not key or e.keyOf ~= e.id then
				key = "lairwatch-chest-" .. tostring(e.id);
				e.key, e.keyOf = key, e.id;
			end
			if D.KeepRing(key, nil, e.x, e.y, e.z, R, cfg.alpha or 1, st, pf, nil,
					(soon and 1 or 0) + (e.kind == "cursed" and 2 or e.kind == "boss" and 4 or 0)) == false then
				if D.Frame(FH, e.x, e.y, e.z, 6) then
					D.TelCircle(FH, 0, 0, R, st, 1, pf, nil);
				end
				D.Done();
			end
			do
				local text;
				if e.left then
					if cfg.chestRingText then
						text = LW.Clock(e.left);
					end
				elseif e.kind == "cache" and cfg.chestCachePrice then
					local cost, afford = Price();
					if cost then
						text = cost .. " g";
						if not afford then
							c = LW.COLOR.chestSoon;
						end
					end
				end
				if text then
					local sx, sy = D.Screen(e.x, e.y, e.z + 2.5);
					if sx then
						D.Label(sx, sy, text, c[1], c[2], c[3], 1, cfg.chestTextSize or 16);
					end
				end
			end
		end
	end
end

-- ─── a movable timer for each kind, with an optional arrow to the nearest ────────────────────

local function Wrap(a)
	return a - 2 * PI * floor((a + PI) / (2 * PI));
end

local frames = {};
CH.frames = frames;

local function SavedPos(kind)
	if not LW.Settings then
		return nil;
	end
	local _, db = LW.Settings();
	return db and db.chestPos and db.chestPos[kind];
end

local function PlaceOne(F)
	F:ClearAllPoints();
	local p = SavedPos(F.kind);
	if p and p[1] then
		F:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0);
	else
		local h = HOME[F.kind];
		F:SetPoint(h[1], UIParent, h[1], h[2], h[3]);
	end
end

local function NewFrame(kind)
	local F = CreateFrame("Frame", "LairWatchChest" .. CAP[kind], UIParent);
	F.kind = kind;
	F:SetWidth(64);
	F:SetHeight(64);
	F:SetFrameStrata("MEDIUM");
	F:SetMovable(true);
	F:SetClampedToScreen(true);
	F:RegisterForDrag("LeftButton");
	F:Hide();
	F.arrow = F:CreateTexture(nil, "ARTWORK");
	F.arrow:SetAllPoints(F);
	F.label = F:CreateFontString(nil, "OVERLAY");
	F.label:SetFont(FONT, 12, "OUTLINE");
	F.time = F:CreateFontString(nil, "OVERLAY");
	F.dist = F:CreateFontString(nil, "OVERLAY");
	F.dist:SetFont(FONT, 11, "OUTLINE");
	F.dist:SetTextColor(1, 1, 1, 1);
	PlaceOne(F);
	F:SetScript("OnDragStart", function(self)
		local cfg = LW.Settings();
		if cfg and not cfg.chestLocked then
			self:StartMoving();
		end
	end);
	F:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing();
		local _, db = LW.Settings();
		if db then
			local point, _, rel, x, y = self:GetPoint(1);
			db.chestPos = db.chestPos or {};
			db.chestPos[self.kind] = { point, rel, x, y };
		end
	end);
	F:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM");
		GameTooltip:AddLine(NAME[self.kind]);
		local tip = self.kind == "cursed" and "Points to the cursed chest, with the time before it crumbles (40 seconds on the run clock)."
			or self.kind == "boss" and "Points to the nearest boss chest; after a victory, the time left to claim the victory chests."
			or "Points to the nearest cache, with its price.";
		GameTooltip:AddLine(tip .. " Drag to move it (lock it in the settings).", 1, 1, 1, true);
		GameTooltip:Show();
	end);
	F:SetScript("OnLeave", function()
		GameTooltip:Hide();
	end);
	return F;
end

for _, kind in ipairs(CH.KINDS) do
	frames[kind] = NewFrame(kind);
end

local function ShowFrame(F, k)
	if F.k == k then
		return;
	end
	F.k = k;
	local grid = LW.POINTER_GRID or 8;
	local col, row = k % grid, floor(k / grid);
	F.arrow:SetTexCoord(col / grid, (col + 1) / grid, row / grid, (row + 1) / grid);
end

local function Lay(F, cfg, arrowOn)
	local size = cfg.chestSize or 56;
	local ts = cfg.chestTextSize or 16;
	if arrowOn == F.layArrow and size == F.laySize and ts == F.layText then
		return;
	end
	F.layArrow, F.laySize, F.layText = arrowOn, size, ts;
	F.time:SetFont(FONT, ts * (arrowOn and 1 or 1.4), "OUTLINE");
	F.label:ClearAllPoints();
	F.time:ClearAllPoints();
	F.dist:ClearAllPoints();
	if arrowOn then
		F:SetWidth(size);
		F:SetHeight(size);
		F.arrow:Show();
		F.label:SetPoint("BOTTOM", F, "TOP", 0, -2);
		F.time:SetPoint("TOP", F, "BOTTOM", 0, 4);
	else
		F:SetWidth(max(120, ts * 6));
		F:SetHeight(ts * 1.4 + 26);
		F.arrow:Hide();
		F.time:SetPoint("CENTER", F, "CENTER", 0, -4);
		F.label:SetPoint("BOTTOM", F.time, "TOP", 0, 1);
	end
	F.dist:SetPoint("TOP", F.time, "BOTTOM", 0, -1);
end

local function Hide(F)
	if F:IsShown() then
		F:Hide();
	end
end

local function UpdateOne(F, cfg, hero, elapsed)
	local kind = F.kind;
	local arrowWanted = cfg[ARROW_KEY[kind]];
	local timerWanted = kind ~= "cache" and cfg[TIMER_KEY[kind]];
	if not (arrowWanted or timerWanted) then
		return Hide(F);
	end
	local e, d = CH.Nearest(kind);
	local left, name = e and e.left, NAME[kind];
	if kind == "boss" then
		local claim = CH.ClaimLeft();
		if claim then
			left, name = claim, "Victory chests";
		end
	end
	local arrowOn = arrowWanted and e and hero and true or false;
	if not arrowOn and not (timerWanted and left) then
		return Hide(F);
	end
	Lay(F, cfg, arrowOn);
	local c = Colour(kind, left);
	if arrowOn then
		local tex = (LW.POINTER_TEXTURES and LW.POINTER_TEXTURES[cfg.chestStyle or "gold"]) or (LW.POINTER_TEXTURES and LW.POINTER_TEXTURES.gold);
		if tex and F.tex ~= tex then
			F.arrow:SetTexture(tex);
			F.arrow.vr = nil; -- (its colour sent again on a new image)
			F.tex, F.k = tex, nil;
		end
		local want = LW.ScreenAngle and LW.ScreenAngle(hero.x, hero.y, hero.z, e.x, e.y, e.z);
		if want then
			if not F.phi then
				F.phi = want;
			else
				F.phi = Wrap(F.phi + Wrap(want - F.phi) * min(1, (elapsed or 0.016) * 12));
			end
		end
		if F.phi then
			local n = LW.POINTER_FRAMES or 64;
			ShowFrame(F, floor((F.phi % (2 * PI)) / (2 * PI) * n + 0.5) % n);
		end
		Shade(F.arrow, c[1], c[2], c[3], 1);
	end
	if cfg.chestLabel then
		Say(F.label, name);
		Tint(F.label, c[1], c[2], c[3], 1);
		SeenOn(F.label, true);
	else
		SeenOn(F.label, false);
	end
	local text, tc = nil, c;
	if timerWanted and left then
		text = LW.Clock(left);
	elseif kind == "cache" and arrowOn then
		local cost, afford = Price();
		if cost then
			text = cost .. " gold";
			if not afford then
				tc = LW.COLOR.chestSoon;
			end
		end
	end
	if text then
		Say(F.time, text);
		Tint(F.time, tc[1], tc[2], tc[3], 1);
		SeenOn(F.time, true);
	else
		Say(F.time, "");
		SeenOn(F.time, false);
	end
	if cfg.chestDist and d then
		LW.SayYards(F.dist, floor(d + 0.5));
		SeenOn(F.dist, true);
	else
		SeenOn(F.dist, false);
	end
	LW.Look(F, cfg.chestAlpha or 1, not cfg.chestLocked);
	if not F:IsShown() then
		F:Show();
	end
end

local function Update(elapsed)
	local cfg = LW.Settings();
	local on = cfg and cfg.enabled and LW.Active and LW.Active();
	local hero = on and LW.ReadHero and LW.ReadHero() and LW.state.hero;
	for _, kind in ipairs(CH.KINDS) do
		local F = frames[kind];
		if on then
			UpdateOne(F, cfg, hero, elapsed);
		else
			Hide(F);
		end
	end
end
CH.Update = Update;

function CH.Place()
	for _, kind in ipairs(CH.KINDS) do
		PlaceOne(frames[kind]);
	end
end

local driver = CreateFrame("Frame");
driver:SetScript("OnUpdate", function(_, elapsed)
	Update(elapsed);
end);
