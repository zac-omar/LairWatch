-- LairWatch: the goblin portal's time left, and the rift's crystals.
--
-- What the game tells an addon (AzerothSurvivors' Rift.lua and Vault.lua, the server's lines):
--   * AZSRIFT (AZS_RIFT): st, got, need and m, the minimap's marks as `kind:mx:my` split by "/":
--     `v` the goblin treasury's portal, `p` the rift's sealed portal, `o` the rift's open one. The
--     map place is the zone map's (0 to 1, as GetPlayerMapPosition gives it).
--   * AZSVAULT (AZS_VAULT): st "enter" (the countdown once a hero steps in) or "open" (the
--     treasury), with `left` seconds at the line's arrival.
-- The goblin portal stays open 25 seconds (campaign.toml, [vault] open_seconds), on the run clock.
-- Its time left is counted from the moment its mark first comes, so it is only given when this
-- addon saw the mark come (not after a /reload with the portal already open).
--
-- Left out, and why:
--   * A next goblin portal timer: the game rolls it. Each stretch between two bosses brings a portal
--     only 60% of the time, at a random 30% to 70% of the stretch (campaign.toml, [vault] chance and
--     stretch_share), so no timer for it could be exact.
--   * The rift crystals' places: the server marks none (Rift.lua: "the crystals are to be found,
--     the server marks none"), and no addon call lists them. Only how many are gathered (got of
--     need) is told, and that is shown.

LairWatch = LairWatch or {};
local LW = LairWatch;
local PR = {};
LW.portals = PR;

local floor, max, min, abs, sqrt, sin = math.floor, math.max, math.min, math.abs, math.sqrt, math.sin;
local PI = math.pi;
local FONT = "Fonts\\FRIZQT__.TTF";

PR.OPEN_SECONDS = 25;   -- [vault] open_seconds
PR.SOON = 5;            -- its last seconds, in the "soon" colour

local vault = nil;      -- the goblin portal standing: { mx, my, run, at, timed }
local rift = { got = 0, need = 0, open = false, sealed = false, boss = false, done = false };
local lastLine, lastM;
local seenLine = false; -- a line came this run without the goblin portal (so its next mark is new)
PR.rift = rift;

local function RunNow()
	return (LW.RunClock and LW.RunClock()) or nil;
end

local function Parse(m)
	local out = {};
	for entry in string.gmatch(tostring(m or ""), "[^/]+") do
		local kind, mx, my = string.match(entry, "^(%a):([%d%.%-]+):([%d%.%-]+)$");
		if kind then
			table.insert(out, { kind = kind, mx = tonumber(mx), my = tonumber(my) });
		end
	end
	return out;
end

-- A map place (0 to 1) in world yards, from the arena's centre or your own map place.
function PR.MapToWorld(mx, my)
	local z = AZS_ZONE;
	if type(z) ~= "table" or not (mx and my) then
		return nil;
	end
	local mw, mh = tonumber(z.mw), tonumber(z.mh);
	if not (mw and mh and mw > 0 and mh > 0) then
		return nil;
	end
	local acx, acy = tonumber(z.acx), tonumber(z.acy);
	if acx and acy and LW.ArenaCentre then
		local cx, cy = LW.ArenaCentre();
		if cx and cy then
			return cx + (acy - my) * mh, cy + (acx - mx) * mw;
		end
	end
	local h = LW.state and LW.state.hero;
	if type(GetPlayerMapPosition) == "function" and h and h.x then
		local px, py = GetPlayerMapPosition("player");
		px, py = tonumber(px), tonumber(py);
		if px and py and (px ~= 0 or py ~= 0) then
			return h.x + (py - my) * mh, h.y + (px - mx) * mw;
		end
	end
	return nil;
end

-- The lines: called on each update; cheap when nothing came.
local function Read()
	local r = AZS_RIFT;
	if type(r) ~= "table" then
		return;
	end
	local m = tostring(r.m or "");
	if r == lastLine and m == lastM then
		return;
	end
	local first = lastLine == nil;
	lastLine, lastM = r, m;
	rift.got, rift.need = tonumber(r.got) or 0, tonumber(r.need) or 0;
	rift.open, rift.sealed, rift.mark = false, false, nil;
	local v;
	for _, mk in ipairs(Parse(m)) do
		if mk.kind == "v" then
			v = mk;
		elseif mk.kind == "o" then
			rift.open, rift.mark = true, mk;
		elseif mk.kind == "p" then
			rift.sealed = true;
			rift.mark = rift.mark or mk;
		end
	end
	-- a new rift sealed again after the last one was done: that one counts afresh
	if rift.done and rift.sealed and not rift.open and rift.got < rift.need then
		rift.done, rift.boss = false, false;
	end
	if v then
		if not vault then
			-- timed only when it came while this addon watched (a line without it came before)
			vault = { mx = v.mx, my = v.my, run = RunNow(), at = GetTime(), timed = seenLine and not first };
		else
			vault.mx, vault.my = v.mx, v.my;
		end
	else
		vault = nil;
		-- a line from the server (the game's own empty table from its load is none)
		if next(r) ~= nil then
			seenLine = true;
		end
	end
end
PR.Read = Read;

-- A new run: what was seen is old.
function PR.NewRun()
	vault, lastLine, lastM, seenLine = nil, nil, nil, false;
	rift.got, rift.need, rift.open, rift.sealed, rift.mark = 0, 0, false, false, nil;
	rift.boss, rift.done = false, false;
end

-- The rift's boss (AZS_UNITS' rows of kind "rift", the boss the open portal brings): seen alive,
-- then gone (or at 0 health), the rift is done.
local function RiftBoss()
	local units = AZS_UNITS;
	if type(units) ~= "table" then
		return;
	end
	local alive = false;
	for i = 1, table.getn(units) do
		local u = units[i];
		if type(u) == "table" and u.kind == "rift" and (tonumber(u.hp) or 1) > 0 then
			alive = true;
		end
	end
	if alive then
		rift.boss, rift.done = true, false;
	elseif rift.boss then
		rift.boss, rift.done = false, true;
	end
end
PR.RiftBoss = RiftBoss;

-- A portal's height on the ground: the ground under you (LW.GroundZ: kept through a jump) when it
-- is first seen, and again when you stand within 3 yd of it on the ground. `rec.z` keeps it.
local function Height(rec, x, y)
	local h = LW.state and LW.state.hero;
	local g = h and (h.gz or h.z);
	if g and x then
		local dx, dy = (h.x or x) - x, (h.y or y) - y;
		local grounded = not LW.Grounded or LW.Grounded();
		if not rec.z or (grounded and dx * dx + dy * dy < 9) then
			rec.z = g;
		end
	end
	return rec.z or 0;
end
PR.Height = Height;

-- The goblin portal: its world place (x, y, z), its seconds left (nil: not known) and whether a
-- hero has stepped in (the treasury's countdown or the treasury itself).
function PR.Vault()
	Read();
	local test = LW.state and LW.state.test;
	if not vault and test and test.cx then
		-- /lairs test: a made-up portal near you, its 25 seconds over and over
		local h = LW.state.hero;
		local left = PR.OPEN_SECONDS - ((GetTime() - (test.start or 0)) % PR.OPEN_SECONDS);
		return { x = test.cx + 18, y = test.cy - 14, z = h and (h.gz or h.z) or 0, left = left, test = true };
	end
	if not vault then
		return nil;
	end
	local x, y = PR.MapToWorld(vault.mx, vault.my);
	-- its height: the ground's is not told, so it takes the ground under you (not your height in a
	-- jump) when it is first seen and again when you stand on it, and stays put in between
	local z = Height(vault, x, y);
	local left;
	if vault.timed then
		local now = RunNow();
		local spent = (now and vault.run) and (now - vault.run) or (GetTime() - vault.at);
		left = max(0, PR.OPEN_SECONDS - spent);
	end
	return { x = x, y = y, z = z, left = left, mx = vault.mx, my = vault.my };
end

-- The treasury's seconds left (the game's own line), while it stands.
function PR.Treasury()
	local v = AZS_VAULT;
	if type(v) ~= "table" or not (v.st == "enter" or v.st == "open") then
		return nil;
	end
	local left = tonumber(v.left) or 0;
	local at = tonumber(v.at);
	local ph = AZS_RUN and AZS_RUN.ph;
	if at and ph == "playing" then
		left = left - (GetTime() - at);
	end
	return v.st, max(0, left);
end

-- The rift portal's world place, when it stands (and its rift isn't done).
function PR.RiftPortal()
	Read();
	local mk = not rift.done and rift.mark;
	if not mk then
		return nil;
	end
	local x, y = PR.MapToWorld(mk.mx, mk.my);
	if mk.wx ~= x or mk.wy ~= y then
		mk.wx, mk.wy, mk.z = x, y, nil; -- moved: its height again
	end
	return { x = x, y = y, z = Height(mk, x, y), open = rift.open };
end

-- Rows for the timers box: { name, status, colour key } each, as its settings say.
function PR.Rows(cfg)
	local out = {};
	if not (cfg and cfg.enabled) then
		return out;
	end
	Read();
	local Clock = LW.Clock;
	if cfg.boxPortal then
		local st, tl = PR.Treasury();
		if st then
			table.insert(out, { "Goblin treasury", st == "enter" and "stepping in" or Clock(tl) .. " left", "portal" });
		else
			local v = PR.Vault();
			if v then
				local soon = v.left and v.left <= PR.SOON;
				table.insert(out, { "Goblin portal", v.left and (Clock(v.left) .. " left") or "open", soon and "portalSoon" or "portal",
					v.left and v.left / PR.OPEN_SECONDS or nil });
			end
		end
	end
	RiftBoss();
	if cfg.boxRift and rift.need > 0 and not (rift.done and cfg.boxRiftHide) then
		local status;
		if rift.boss then
			status = "boss up";
		elseif rift.open then
			status = "portal open";
		elseif rift.got >= rift.need then
			status = string.format("%d / %d crystals", rift.got, rift.need);
		else
			status = string.format("%d / %d crystals", rift.got, rift.need);
		end
		table.insert(out, { "Rift", status, "rift", rift.need > 0 and min(1, rift.got / rift.need) or nil });
	end
	return out;
end

-- ─── the ground telegraph: a ring round the goblin portal, its fill draining, the time over it ──

local FH = {};
function PR.Frame()
	local cfg = LW.Settings();
	if not (cfg and cfg.enabled and cfg.portalRing and LW.Active and LW.Active()) then
		return;
	end
	local v = PR.Vault();
	if not (v and v.x) then
		return;
	end
	local D = LW.draw;
	local R = cfg.portalRingYd or 4;
	local soon = v.left and v.left <= PR.SOON;
	local c = soon and LW.COLOR.portalSoon or LW.COLOR.portal;
	local p = v.left and v.left / PR.OPEN_SECONDS or nil;
	local st = PR.style or { line = {}, fill = {}, width = 2.5, glow = false, pulseOn = false, frontOn = true, fillOn = true, areaOn = true };
	PR.style = st;
	st.line[1], st.line[2], st.line[3], st.line[4] = c[1], c[2], c[3], 1;
	st.fill[1], st.fill[2], st.fill[3], st.fill[4] = c[1], c[2], c[3], cfg.portalRingFill or 0.25;
	st.width = cfg.width or 2.5;
	if D.KeepRing("lairwatch-portal", nil, v.x, v.y, v.z, R, cfg.alpha or 1, st, cfg.portalRingFill and cfg.portalRingFill > 0 and p or nil,
			nil, soon and 1 or 0) == false then
		if D.Frame(FH, v.x, v.y, v.z, 6) then
			D.TelCircle(FH, 0, 0, R, st, 1, cfg.portalRingFill and cfg.portalRingFill > 0 and p or nil, nil);
		end
		D.Done();
	end
	if cfg.portalRingText then
		local sx, sy = D.Screen(v.x, v.y, v.z + 3);
		if sx then
			D.Label(sx, sy, v.left and LW.Clock(v.left) or "Goblin portal", c[1], c[2], c[3], 1, cfg.portalTextSize or 16);
		end
	end
end

-- ─── the arrow and timer: movable, the arrow optional ─────────────────────────────────────────

local F = CreateFrame("Frame", "LairWatchPortal", UIParent);
PR.frame = F;
F:SetWidth(72);
F:SetHeight(72);
F:SetPoint("TOP", UIParent, "TOP", 0, -260);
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

local function Wrap(a)
	return a - 2 * PI * floor((a + PI) / (2 * PI));
end

local function ShowFrame(k)
	if F.k == k then
		return;
	end
	F.k = k;
	local grid = LW.POINTER_GRID or 8;
	local col, row = k % grid, floor(k / grid);
	F.arrow:SetTexCoord(col / grid, (col + 1) / grid, row / grid, (row + 1) / grid);
end

-- What it points at: the goblin portal, else (if set) the rift's open portal.
local function Target(cfg)
	local v = PR.Vault();
	if v and v.x then
		return v, "Goblin portal", v.left;
	end
	if cfg.portalArrowRift then
		local rp = PR.RiftPortal();
		if rp and rp.x and rp.open then
			return rp, "Rift portal", nil;
		end
	end
	return nil;
end

local lastKey;
local function Lay(cfg, arrowOn)
	local size = cfg.portalSize or 64;
	local ts = cfg.portalTextSize or 16;
	local key = (arrowOn and 1 or 0) .. ":" .. size .. ":" .. ts .. ":" .. tostring(cfg.portalLabel) .. ":" .. tostring(cfg.portalDist);
	if key == lastKey then
		return;
	end
	lastKey = key;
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

local function Update(elapsed)
	local cfg = LW.Settings();
	local on = cfg and cfg.enabled and (cfg.portalArrow or cfg.portalTimer) and LW.Active and LW.Active();
	local t, name, left;
	if on then
		t, name, left = Target(cfg);
	end
	if not t then
		if F:IsShown() then
			F:Hide();
		end
		return;
	end
	local hero = LW.ReadHero and LW.ReadHero() and LW.state.hero;
	local arrowOn = cfg.portalArrow and hero and t.x and true or false;
	if not arrowOn and not (cfg.portalTimer and left) then
		if F:IsShown() then
			F:Hide();
		end
		return;
	end
	Lay(cfg, arrowOn);
	if arrowOn then
		local tex = (LW.POINTER_TEXTURES and LW.POINTER_TEXTURES[cfg.portalStyle or "gold"]) or (LW.POINTER_TEXTURES and LW.POINTER_TEXTURES.gold);
		if tex and F.tex ~= tex then
			F.arrow:SetTexture(tex);
			F.tex, F.k = tex, nil;
		end
		local want = LW.ScreenAngle and LW.ScreenAngle(hero.x, hero.y, hero.z, t.x, t.y, t.z);
		if want then
			if not F.phi then
				F.phi = want;
			else
				F.phi = Wrap(F.phi + Wrap(want - F.phi) * min(1, (elapsed or 0.016) * 12));
			end
		end
		if F.phi then
			local frames = LW.POINTER_FRAMES or 64;
			ShowFrame(floor((F.phi % (2 * PI)) / (2 * PI) * frames + 0.5) % frames);
		end
	end
	local soon = left and left <= PR.SOON;
	local c = soon and LW.COLOR.portalSoon or LW.COLOR.portal;
	F.arrow:SetVertexColor(c[1], c[2], c[3], 1);
	if cfg.portalLabel then
		F.label:SetText(name);
		F.label:SetTextColor(c[1], c[2], c[3], 1);
		F.label:Show();
	else
		F.label:Hide();
	end
	if cfg.portalTimer and left then
		F.time:SetText(LW.Clock(left));
		F.time:SetTextColor(c[1], c[2], c[3], 1);
		F.time:Show();
	else
		F.time:SetText("");
		F.time:Hide();
	end
	if cfg.portalDist and hero and t.x then
		local dx, dy = hero.x - t.x, hero.y - t.y;
		F.dist:SetText(string.format("%d yd", floor(sqrt(dx * dx + dy * dy) + 0.5)));
		F.dist:Show();
	else
		F.dist:Hide();
	end
	F:SetAlpha(cfg.portalAlpha or 1);
	F:EnableMouse(not cfg.portalLocked);
	if not F:IsShown() then
		F:Show();
	end
end
PR.Update = Update;

function PR.Place()
	local _, db = LW.Settings();
	F:ClearAllPoints();
	local p = db and db.portalPos;
	if p and p[1] then
		F:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0);
	else
		F:SetPoint("TOP", UIParent, "TOP", 0, -260);
	end
end

F:SetScript("OnDragStart", function(self)
	local cfg = LW.Settings();
	if cfg and not cfg.portalLocked then
		self:StartMoving();
	end
end);
F:SetScript("OnDragStop", function(self)
	self:StopMovingOrSizing();
	local _, db = LW.Settings();
	if db then
		local point, _, rel, x, y = self:GetPoint(1);
		db.portalPos = { point, rel, x, y };
	end
end);
F:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOM");
	GameTooltip:AddLine("Goblin portal");
	GameTooltip:AddLine("Points to the goblin treasury's portal while it stands, with the time left before it closes (25 seconds on the run clock). Drag to move it (lock it in the settings).", 1, 1, 1, true);
	GameTooltip:Show();
end);
F:SetScript("OnLeave", function()
	GameTooltip:Hide();
end);

local driver = CreateFrame("Frame");
driver:SetScript("OnUpdate", function(_, elapsed)
	Update(elapsed);
end);
