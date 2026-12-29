-- LairWatch: the ground drawing.
--
-- Rings lie flat on the ground as the game's own textures. The screen ellipse a ground circle shows
-- as (exact through a perspective camera) is fitted from four ground points projected round its
-- centre (AZS_ProjectWorldPoint). The ring's LINE keeps one width on the screen whatever the ring's
-- size: a fine ring texture (Spells\Circle) is laid in short arc pieces, each piece's 8 texture
-- coordinates following the ring along it and squeezed across it, so its line is exactly `w` units
-- wide; a small ring whose own line is thinner than that is laid whole, two or three times a little
-- apart. That is how the old game's Azeroth Survivors Telegraphs drew its rings (LabTextures.lua:
-- TexRing, TexArcs, ArcPiece, TexArcsMapped), here built per centre, so a lair's ring lies at the
-- lair's own height rather than the hero's. A ring reaching past the horizon (a low camera and a big
-- ring) is laid point by point, its part in front of the camera only.

LairWatch = LairWatch or {};
local LW = LairWatch;
local D = {};
LW.draw = D;

local abs, sqrt, sin, cos, atan2, acos, min, max, floor, ceil = math.abs, math.sqrt, math.sin, math.cos,
	math.atan2, math.acos, math.min, math.max, math.floor, math.ceil;
local PI = math.pi;

-- ─── what every part shares ───────────────────────────────────────────────────────────────────

-- A name for matching: small letters and digits only ("Thunder Clap" -> "thunderclap"). Worked out
-- once for each name and kept (the same few hundred names come thousands of times in a run).
local norms, normN = {}, 0;
function LW.Norm(s)
	local n = norms[s];
	if n then
		return n;
	end
	n = string.lower((string.gsub(tostring(s or ""), "[^%w]", "")));
	if type(s) == "string" then
		if normN >= 2000 then
			norms, normN = {}, 0;
		end
		norms[s], normN = n, normN + 1;
	end
	return n;
end

-- "|cffrrggbb" for a colour in whole numbers (0 to 255 each), made once for each and kept.
local hexes, hexN = {}, 0;
function LW.HexOf(r, g, b)
	if not (r >= 0 and r < 256 and g >= 0 and g < 256 and b >= 0 and b < 256) then
		return string.format("|cff%02x%02x%02x", r, g, b);
	end
	local k = r * 65536 + g * 256 + b;
	local t = hexes[k];
	if not t then
		if hexN >= 500 then -- (a colour being dragged in the settings makes many)
			hexes, hexN = {}, 0;
		end
		t = string.format("|cff%02x%02x%02x", r, g, b);
		hexes[k], hexN = t, hexN + 1;
	end
	return t;
end

-- The creatures the client knows near you (AZS_WorldUnits(0)), asked for once a frame however many
-- parts want them (a run's list is a hundred rows made anew each time). Not to be changed by its
-- readers. `fresh`: read now whatever this frame has read (marks drawn over moving creatures).
local units, unitsAt, unitsFrom;
function LW.WorldUnits(fresh)
	local read = AZS_WorldUnits;
	if type(read) ~= "function" then
		return nil;
	end
	local now = GetTime();
	if fresh or unitsAt ~= now or unitsFrom ~= read then
		units = read(0);
		unitsAt, unitsFrom = now, read;
	end
	return type(units) == "table" and units or nil;
end

-- The combat text feed's page after `cursor` (AZS_GetCombatTextEvents, 256 hits at most): the parts
-- that read it each frame (the telegraphs, the sounds) stand at the same cursor, so one read does
-- for them all. nil when it fails. Not to be changed by its readers.
local page, pageAt, pageCursor, pageFrom;
function LW.HitsAfter(cursor)
	local read = AZS_GetCombatTextEvents;
	local now = GetTime();
	if cursor ~= nil and page and pageAt == now and pageCursor == cursor and pageFrom == read then
		return page;
	end
	local ok, r = pcall(read, cursor, 256);
	if not ok or type(r) ~= "table" then
		page = nil;
		return nil;
	end
	page, pageAt, pageCursor, pageFrom = r, now, cursor, read;
	return r;
end

-- A widget's text, colours and whether it shows, sent only when they change (each keeps what it was
-- last sent; for widgets nothing else writes to).
function LW.Say(fs, text)
	if fs.said ~= text then
		fs:SetText(text);
		fs.said = text;
	end
end
function LW.Tint(fs, r, g, b, a)
	if fs.tr ~= r or fs.tg ~= g or fs.tb ~= b or fs.ta ~= a then
		fs:SetTextColor(r, g, b, a);
		fs.tr, fs.tg, fs.tb, fs.ta = r, g, b, a;
	end
end
function LW.Shade(t, r, g, b, a)
	if t.vr ~= r or t.vg ~= g or t.vb ~= b or t.va ~= a then
		t:SetVertexColor(r, g, b, a);
		t.vr, t.vg, t.vb, t.va = r, g, b, a;
	end
end
function LW.Seen(w, on)
	on = on and true or false;
	if w.seenOn ~= on then
		if on then
			w:Show();
		else
			w:Hide();
		end
		w.seenOn = on;
	end
end
-- Its one anchor: `point` at (x, y) from `toPoint` of the frame `to`.
function LW.Pin(w, point, to, toPoint, x, y)
	if w.pinX ~= x or w.pinY ~= y or w.pinAt ~= point or w.pinOn ~= toPoint or w.pinTo ~= to then
		w:ClearAllPoints();
		w:SetPoint(point, to, toPoint, x, y);
		w.pinX, w.pinY, w.pinAt, w.pinOn, w.pinTo = x, y, point, toPoint, to;
	end
end
-- "12 yd" under an arrow, made only when the whole number changes.
function LW.SayYards(fs, yd)
	if fs.yd ~= yd then
		fs:SetText(string.format("%d yd", yd));
		fs.yd = yd;
	end
end
-- A frame's opacity and whether it takes the mouse.
function LW.Look(f, alpha, mouse)
	if f.lookA ~= alpha then
		f:SetAlpha(alpha);
		f.lookA = alpha;
	end
	mouse = mouse and true or false;
	if f.lookM ~= mouse then
		f:EnableMouse(mouse);
		f.lookM = mouse;
	end
end

-- The textures, all in the client's base common.MPQ (each checked there, 2026-12-13). K: how far out each one's ring lies, a share of its
-- half width. LINE: how wide a ring texture's own line is, a share of its radius. LIGHT: no alpha of
-- its own, so always blended "ADD" (black adds nothing). Measured for the old addon's Lab.
local T = {
	circle = "Spells\\Circle",                                -- a very fine ring (the lines)
	fill = "Interface\\CharacterFrame\\TempPortraitAlphaMask", -- a white disc (the fills)
	disc = "Spells\\GENERICGLOW2_64",                         -- a soft-edged disc (dots)
	rune = "Spells\\AuraRune8",                               -- a rune circle (a lair's mark)
};
D.T = T;
local K = { [T.circle] = 0.965, [T.fill] = 1, [T.disc] = 0.7, [T.rune] = 0.858 };
local LINE = { [T.circle] = 0.016 };
local LIGHT = { [T.circle] = true };
-- How near the horizon a ring may reach and still be one ellipse (the depth is 1 at its centre).
local WMIN = 0.06;

local canvas = CreateFrame("Frame", "LairWatchCanvas", UIParent);
canvas:SetAllPoints(UIParent);
canvas:SetFrameStrata("BACKGROUND");
D.canvas = canvas;

local screenW, screenH = 1024, 768;

-- ─── the pieces: pools of textures and labels, only what changed sent to the client ──────────

local pools = {};
for _, layer in ipairs({ "BACKGROUND", "BORDER", "ARTWORK", "OVERLAY" }) do
	pools[layer] = { list = {}, used = 0, shown = 0, layer = layer };
end
local labels = { list = {}, used = 0, shown = 0 };
local icons = { list = {}, used = 0, shown = 0 };
D.count = 0;

-- Calls sent to the client this frame (/lairs perf).
D.calls = 0;

-- A shape kept from frame to frame (D.Keep): its own frame holding its pieces, so a shape that
-- only moved is one call (its frame's anchor) and one that only faded is one more (its alpha).
local G, GX, GY = nil, 0, 0;    -- the group being laid, and its origin on the screen
local MARGIN = 50;              -- pieces this far off the screen are still laid

local function Tex(path, blend, layer)
	local pl, holder;
	if G then
		layer = layer or "ARTWORK";
		pl = G.pools[layer];
		if not pl then
			pl = { list = {}, used = 0, shown = 0, layer = layer };
			G.pools[layer] = pl;
		end
		holder = G.f;
	else
		pl = pools[layer] or pools.ARTWORK;
		holder = canvas;
	end
	pl.used = pl.used + 1;
	local t = pl.list[pl.used];
	if not t then
		t = holder:CreateTexture(nil, pl.layer);
		pl.list[pl.used] = t;
	end
	if t.path ~= path then
		t:SetTexture(path);
		D.calls = D.calls + 1;
		-- a new image may come with the default coordinates and colour: send them again
		t.path, t.tc, t.la = path, nil, nil;
	end
	if LIGHT[path] then
		blend = "ADD";
	end
	blend = blend or "BLEND";
	if t.blend ~= blend and t.SetBlendMode then
		t:SetBlendMode(blend);
		t.blend = blend;
		D.calls = D.calls + 1;
	end
	if not t.on then
		t:Show();
		t.on = true;
		D.calls = D.calls + 1;
	end
	D.count = D.count + 1;
	return t;
end

-- Texture t with its bottom left at (x, y), w x h, its 8 texture coordinates (upper left, lower
-- left, upper right, lower right) and colour: a move or resize under `tol` (a third of a unit when
-- left out), a coordinate under 1e-5 or an opacity under 0.004 is let be, so a still scene costs next
-- to nothing. Arc pieces, laid edge to edge, pass a fiftieth (no hairline gaps between them).
local function Place(t, x, y, w, h, c1, c2, c3, c4, c5, c6, c7, c8, r, g, b, a, tol)
	tol = tol or 0.33;
	local holder = canvas;
	if G then
		x, y, holder = x - GX, y - GY, G.f;
	end
	if not t.lx or abs(t.lx - x) > tol or abs(t.ly - y) > tol then
		t:ClearAllPoints();
		t:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", x, y);
		t.lx, t.ly = x, y;
		D.calls = D.calls + 2;
	end
	if not t.lw or abs(t.lw - w) > tol or abs(t.lh - h) > tol then
		t:SetWidth(w);
		t:SetHeight(h);
		t.lw, t.lh = w, h;
		D.calls = D.calls + 2;
	end
	local c = t.tc;
	if not c then
		c = {};
		t.tc = c;
	end
	local e = 1e-5;
	if not c[1] or abs(c[1] - c1) > e or abs(c[2] - c2) > e or abs(c[3] - c3) > e or abs(c[4] - c4) > e
		or abs(c[5] - c5) > e or abs(c[6] - c6) > e or abs(c[7] - c7) > e or abs(c[8] - c8) > e then
		t:SetTexCoord(c1, c2, c3, c4, c5, c6, c7, c8);
		D.calls = D.calls + 1;
		c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8] = c1, c2, c3, c4, c5, c6, c7, c8;
	end
	if a > 1 then
		a = 1;
	end
	if t.lr ~= r or t.lg ~= g or t.lb ~= b or not t.la or abs(t.la - a) > 0.004 then
		t:SetVertexColor(r, g, b, a);
		D.calls = D.calls + 1;
		t.lr, t.lg, t.lb, t.la = r, g, b, a;
	end
end

-- ─── shapes kept from frame to frame ─────────────────────────────────────────────────────────
--
-- A telegraph that looks the same as last frame sends nothing: D.Keep(key, x, y, alpha, n) compares
-- the shape's signature (D.SIG[1..n], screen units relative to its origin x, y, a change under
-- SIGTOL ignored) with the last one laid for `key`. The same: its frame moves to (x, y) and takes the
-- alpha, and Keep returns true. Changed: Keep returns false, and what is drawn until D.Done() goes
-- into the key's own frame, relative to (x, y). A key not kept in a frame is hidden at D.Finish and
-- its frame and pieces go back for another key.

local groups, spare = {}, {};
local SIG = {};
D.SIG = SIG;
local SIGTOL = 0.3;
local MOVE = 96;        -- a kept shape may move this far before it is laid again (its edge pieces)
local frameNo = 0;
D.kept, D.laid = 0, 0;

function D.Keep(key, x, y, alpha, n, tol)
	tol = tol or SIGTOL;
	if alpha <= 0.003 then
		return nil;
	end
	local g = groups[key];
	if not g then
		g = table.remove(spare);
		if not g then
			local f = CreateFrame("Frame", nil, canvas);
			f:SetWidth(1);
			f:SetHeight(1);
			g = { f = f, pools = {}, sig = {} };
		end
		g.n, g.ox, g.a = -1, nil, nil;
		groups[key] = g;
	end
	g.seen = frameNo;
	if not g.on then
		g.f:Show();
		g.on = true;
		D.calls = D.calls + 1;
	end
	if not g.ox or abs(g.ox - x) > 0.05 or abs(g.oy - y) > 0.05 then
		g.f:ClearAllPoints();
		g.f:SetPoint("BOTTOMLEFT", canvas, "BOTTOMLEFT", x, y);
		g.ox, g.oy = x, y;
		D.calls = D.calls + 2;
	end
	if alpha > 1 then
		alpha = 1;
	elseif alpha < 0 then
		alpha = 0;
	end
	if not g.a or abs(g.a - alpha) > 0.004 then
		g.f:SetAlpha(alpha);
		g.a = alpha;
		D.calls = D.calls + 1;
	end
	local same = g.n == n and abs(x - g.rx) <= MOVE and abs(y - g.ry) <= MOVE;
	if same then
		local s = g.sig;
		for i = 1, n do
			local d = s[i] - SIG[i];
			if d > tol or d < -tol then
				same = false;
				break;
			end
		end
	end
	if same then
		D.count = D.count + g.count;
		D.kept = D.kept + 1;
		return true;
	end
	local s = g.sig;
	for i = 1, n do
		s[i] = SIG[i];
	end
	g.n, g.rx, g.ry = n, x, y;
	for _, pl in pairs(g.pools) do
		pl.used = 0;
	end
	G, GX, GY = g, x, y;
	MARGIN = 50 + MOVE;
	g.count = D.count;
	D.laid = D.laid + 1;
	return false;
end

function D.Done()
	local g = G;
	if not g then
		return;
	end
	for _, pl in pairs(g.pools) do
		for i = pl.used + 1, pl.shown do
			local t = pl.list[i];
			if t.on then
				t:Hide();
				t.on = false;
				D.calls = D.calls + 1;
			end
		end
		pl.shown = pl.used;
	end
	g.count = D.count - g.count;
	G, MARGIN = nil, 50;
end

-- Hides and frees the kept shapes not kept this frame.
local function FinishGroups()
	for key, g in pairs(groups) do
		if g.seen ~= frameNo then
			if g.on then
				g.f:Hide();
				g.on = false;
				D.calls = D.calls + 1;
			end
			groups[key] = nil;
			table.insert(spare, g);
		end
	end
end

-- ─── ground to screen ────────────────────────────────────────────────────────────────────────

-- A ground frame H: (u, v), yards along world x (north) and y (west) from a centre on the ground,
-- to the screen in UIParent units from its bottom left (H[1..8], the homography with H[9] = 1).
local CORNERS = { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } };
local M = {};
for i = 1, 8 do
	M[i] = {};
end

-- Solves the 8x8 system in M (its 9th column the right side) into h[1..8]; false if degenerate.
local function Solve(a, h)
	for col = 1, 8 do
		local pivot, best = col, abs(a[col][col]);
		for row = col + 1, 8 do
			if abs(a[row][col]) > best then
				pivot, best = row, abs(a[row][col]);
			end
		end
		if best < 1e-9 then
			return false;
		end
		a[col], a[pivot] = a[pivot], a[col];
		for row = 1, 8 do
			if row ~= col then
				local f = a[row][col] / a[col][col];
				if f ~= 0 then
					local ar, ac = a[row], a[col];
					for k = col, 9 do
						ar[k] = ar[k] - f * ac[k];
					end
				end
			end
		end
	end
	for i = 1, 8 do
		h[i] = a[i][9] / a[i][i];
	end
	return true;
end

-- Builds H round the world point (x, y, z) from four ground points `s` yd round it (a smaller
-- square while one is behind the camera or gets no place). True when it's ready.
-- 1.41.01: the same frame in closed form (the square's four corners to their screen places, as a
-- square-to-quad mapping), a few dozen operations in place of solving the 8 by 8 system; checked to
-- give the same screen points (to 1e-9 px) over thousands of camera places. When a corner has no
-- screen place, or the four lie in a line, the solver below takes over as before.
local frames = 0; -- each frame built gets its own number (H.stamp), so Fit knows it again
local function FrameFast(H, x, y, z, s, project)
	local x0, y0 = project(x - s, y - s, z);
	local x1, y1 = project(x + s, y - s, z);
	local x2, y2 = project(x + s, y + s, z);
	local x3, y3 = project(x - s, y + s, z);
	if not (x0 and y0 and x1 and y1 and x2 and y2 and x3 and y3) then
		return false;
	end
	local dx1, dx2, dy1, dy2 = x1 - x2, x3 - x2, y1 - y2, y3 - y2;
	local sx, sy = x0 - x1 + x2 - x3, y0 - y1 + y2 - y3;
	local den = dx1 * dy2 - dx2 * dy1;
	if abs(den) < 1e-9 then
		return false;
	end
	-- the unit square (0..1) to the four corners, then the ground's own (u, v) in -s..s onto it,
	-- scaled so the centre's depth is 1 (H[9] = 1, as the solver gives it)
	local g, h = (sx * dy2 - dx2 * sy) / den, (dx1 * sy - sx * dy1) / den;
	local a, b = x1 - x0 + g * x1, x3 - x0 + h * x3;
	local c, e = y1 - y0 + g * y1, y3 - y0 + h * y3;
	local w = (g + h) / 2 + 1;
	if abs(w) < 1e-12 then
		return false;
	end
	local k = 1 / (2 * s * w);
	H[1], H[2], H[3] = a * k, b * k, ((a + b) / 2 + x0) / w;
	H[4], H[5], H[6] = c * k, e * k, ((c + e) / 2 + y0) / w;
	H[7], H[8] = g * k, h * k;
	H.x, H.y, H.z = x, y, z;
	frames = frames + 1;
	H.stamp = frames;
	return true;
end

-- The solver's way (kept for the cases FrameFast leaves, and for the tests' check)
local function FrameSolve(H, x, y, z, s, project)
	local span = s or 8;
	for _ = 1, 4 do
		local ok = true;
		for i = 1, 4 do
			local u, v = CORNERS[i][1] * span, CORNERS[i][2] * span;
			local sx, sy = project(x + u, y + v, z);
			if not (sx and sy) then
				ok = false;
				break;
			end
			local r1, r2 = M[2 * i - 1], M[2 * i];
			r1[1], r1[2], r1[3], r1[4], r1[5], r1[6], r1[7], r1[8], r1[9] = u, v, 1, 0, 0, 0, -u * sx, -v * sx, sx;
			r2[1], r2[2], r2[3], r2[4], r2[5], r2[6], r2[7], r2[8], r2[9] = 0, 0, 0, u, v, 1, -u * sy, -v * sy, sy;
		end
		if ok and Solve(M, H) then
			H.x, H.y, H.z = x, y, z;
			frames = frames + 1;
			H.stamp = frames;
			return true;
		end
		span = span / 2;
	end
	return false;
end
D.FrameSolve = function(H, x, y, z, s)
	local project = AZS_ProjectWorldPoint;
	if type(project) ~= "function" or not (x and y and z) then
		return false;
	end
	return FrameSolve(H, x, y, z, s, project);
end

function D.Frame(H, x, y, z, s)
	local project = AZS_ProjectWorldPoint;
	if type(project) ~= "function" or not (x and y and z) then
		return false;
	end
	if FrameFast(H, x, y, z, s or 8, project) then
		return true;
	end
	return FrameSolve(H, x, y, z, s, project);
end

-- The ground point (u, v) of frame H on the screen, and its depth (1 at the centre); nil past the
-- horizon.
local function Map(H, u, v)
	local w = H[7] * u + H[8] * v + 1;
	if w <= 1e-4 then
		return nil;
	end
	return (H[1] * u + H[2] * v + H[3]) / w, (H[4] * u + H[5] * v + H[6]) / w, w;
end
D.Map = Map;

-- The screen ellipse of the ground circle R round (cu, cv): its centre and the two half-diameters
-- a, b that carry the unit circle onto it, of all such pairs the one nearest the ground's own axes
-- there turned by `rot` (so a texture laid on it keeps its way round). Exact: through a perspective
-- camera a circle's image is the conic H^-T C H^-1. nil when it isn't an ellipse wholly in front.
local function FitNew(H, cu, cv, R, rot)
	local m11, m12, m13 = H[1], H[2], H[3];
	local m21, m22, m23 = H[4], H[5], H[6];
	local m31, m32, m33 = H[7], H[8], 1;
	-- a screen point's ground point (homogeneous) is adj(M) (x, y, 1)
	local n11, n12, n13 = m22 * m33 - m23 * m32, m13 * m32 - m12 * m33, m12 * m23 - m13 * m22;
	local n21, n22, n23 = m23 * m31 - m21 * m33, m11 * m33 - m13 * m31, m13 * m21 - m11 * m23;
	local n31, n32, n33 = m21 * m32 - m22 * m31, m12 * m31 - m11 * m32, m11 * m22 - m12 * m21;
	-- (u - cu w)^2 + (v - cv w)^2 - (R w)^2 = 0, each term linear in (x, y, 1)
	local a1, a2, a3 = n11 - cu * n31, n12 - cu * n32, n13 - cu * n33;
	local b1, b2, b3 = n21 - cv * n31, n22 - cv * n32, n23 - cv * n33;
	local c1, c2, c3 = R * n31, R * n32, R * n33;
	local A = a1 * a1 + b1 * b1 - c1 * c1;
	local B = a1 * a2 + b1 * b2 - c1 * c2;
	local C = a2 * a2 + b2 * b2 - c2 * c2;
	local P = a1 * a3 + b1 * b3 - c1 * c3;
	local Q = a2 * a3 + b2 * b3 - c2 * c3;
	local F = a3 * a3 + b3 * b3 - c3 * c3;
	local det = A * C - B * B;
	if det <= 0 then
		return nil;
	end
	local ex, ey = (B * Q - C * P) / det, (B * P - A * Q) / det;
	local k = -(P * ex + Q * ey + F) / det;
	-- its shape G (d' G^-1 d = 1), and G's square root
	local g11, g12, g22 = k * C, -k * B, k * A;
	if g11 <= 0 or g22 <= 0 then
		return nil;
	end
	local s = sqrt(max(0, g11 * g22 - g12 * g12));
	local t = sqrt(g11 + g22 + 2 * s);
	local p11, p12, p22 = (g11 + s) / t, g12 / t, (g22 + s) / t;
	-- the ground's axes there, on the screen
	local cr, sr = cos(rot or 0), sin(rot or 0);
	local xa1, ya1 = Map(H, cu + R * cr, cv + R * sr);
	local xa2, ya2 = Map(H, cu - R * cr, cv - R * sr);
	local xb1, yb1 = Map(H, cu - R * sr, cv + R * cr);
	local xb2, yb2 = Map(H, cu + R * sr, cv - R * cr);
	if not (xa1 and xa2 and xb1 and xb2) then
		return nil;
	end
	local j11, j21, j12, j22 = (xa1 - xa2) / 2, (ya1 - ya2) / 2, (xb1 - xb2) / 2, (yb1 - yb2) / 2;
	-- the turn (or turn and flip) O nearest to P^-1 J; then (a b) = P O
	local pd = p11 * p22 - p12 * p12;
	if abs(pd) < 1e-12 then
		return nil;
	end
	local x11, x12 = (p22 * j11 - p12 * j21) / pd, (p22 * j12 - p12 * j22) / pd;
	local x21, x22 = (p11 * j21 - p12 * j11) / pd, (p11 * j22 - p12 * j12) / pd;
	local o11, o12, o21, o22;
	if x11 * x22 - x12 * x21 >= 0 then
		local th = atan2(x21 - x12, x11 + x22);
		o11, o12, o21, o22 = cos(th), -sin(th), sin(th), cos(th);
	else
		local th = atan2(x21 + x12, x11 - x22);
		o11, o12, o21, o22 = cos(th), sin(th), sin(th), -cos(th);
	end
	return ex, ey, p11 * o11 + p12 * o21, p12 * o11 + p22 * o21, p11 * o12 + p12 * o22, p12 * o12 + p22 * o22;
end

-- The last few circles fitted, kept: a telegraph lays its line, glow and fills on the same circle,
-- one after another. H.stamp (D.Frame) says whether the frame is still the one it was fitted in.
local FITS, fitAt = {}, 0;
for i = 1, 4 do
	FITS[i] = {};
end
local function Fit(H, cu, cv, R, rot)
	local stamp = H.stamp;
	if not stamp then
		return FitNew(H, cu, cv, R, rot);
	end
	for i = 1, 4 do
		local f = FITS[i];
		if f.stamp == stamp and f.R == R and f.cu == cu and f.cv == cv and f.rot == rot then
			return f[1], f[2], f[3], f[4], f[5], f[6];
		end
	end
	fitAt = fitAt % 4 + 1;
	local f = FITS[fitAt];
	f.stamp, f.R, f.cu, f.cv, f.rot = stamp, R, cu, cv, rot;
	f[1], f[2], f[3], f[4], f[5], f[6] = FitNew(H, cu, cv, R, rot);
	return f[1], f[2], f[3], f[4], f[5], f[6];
end
D.Fit = Fit;

-- Texture `path` on the screen as the parallelogram e + s a + q b (s, q from -1 to 1 across it, s to
-- the texture's right, q to its top): the screen's box round it, its 8 coordinates the corners'.
local function Lay(path, blend, layer, ex, ey, ax, ay, bx, by, r, g, b, a)
	if a <= 0.003 then
		return nil;
	end
	local det = ax * by - ay * bx;
	if abs(det) < 1e-6 then
		return nil;
	end
	local hw, hh = abs(ax) + abs(bx), abs(ay) + abs(by);
	if ex + hw < -MARGIN or ex - hw > screenW + MARGIN or ey + hh < -MARGIN or ey - hh > screenH + MARGIN or hw > 8 * screenW then
		return nil;
	end
	local t = Tex(path, blend, layer);
	-- a corner (dx, dy) from the middle: s = (dx by - dy bx) / det, q = (ax dy - ay dx) / det; the
	-- texture's x = 0.5 + s / 2, its y (top to bottom) 0.5 - q / 2
	local ux, uy = 0.5 * by / det * hw, -0.5 * bx / det * hh;
	local vx, vy = 0.5 * ay / det * hw, -0.5 * ax / det * hh;
	Place(t, ex - hw, ey - hh, 2 * hw, 2 * hh, 0.5 - ux + uy, 0.5 - vx + vy, 0.5 - ux - uy, 0.5 - vx - vy,
		0.5 + ux + uy, 0.5 + vx + vy, 0.5 + ux - uy, 0.5 + vx - vy, r, g, b, a);
	return t;
end

-- Texture `path` flat on the ground, its own ring (K) on the circle R round (cu, cv) of frame H,
-- turned `rot`. False when the circle isn't one ellipse in front of the camera.
function D.Ground(H, path, cu, cv, R, rot, r, g, b, a, blend, layer)
	if R <= 0.01 or a <= 0.003 then
		return true;
	end
	local ex, ey, ax, ay, bx, by = Fit(H, cu, cv, R, rot);
	if not ex then
		return false;
	end
	local f = 1 / (K[path] or 1);
	Lay(path, blend, layer, ex, ey, ax * f, ay * f, bx * f, by * f, r, g, b, a);
	return true;
end

-- Whether the whole circle R round (cu, cv) stays clear of the horizon.
local function Whole(H, cu, cv, R)
	local w0 = H[7] * cu + H[8] * cv + 1;
	return w0 - R * sqrt(H[7] * H[7] + H[8] * H[8]) >= WMIN;
end

-- ─── lines of one width: rings in arc pieces ─────────────────────────────────────────────────

-- How long an arc piece may be on the screen: short enough that a piece (straight along the ring's
-- tangent at its middle) strays under a third of a unit from the true curve at its ends.
local function PieceLen(rpx)
	return max(20, min(60, sqrt(2.4 * max(rpx, 1))));
end

-- One piece, in the box xl..xr, yl..yh: the ring's stretch about the angle thc, whose middle is
-- (cx, cy) on the screen, the screen moving (jtx, jty) per radian along the ring and (jrx, jry) per
-- ring's radius out from it. Along the ring the texture follows the whole ring's map; across it, it
-- is squeezed (or stretched) by q so its line is w units wide.
-- (rx, ry: cos and sin of thc, as the caller has them already)
local function ArcPiece(path, k, line, cx, cy, jtx, jty, jrx, jry, rx, ry, w, xl, xr, yl, yh, r, g, b, a)
	if yh <= yl or xr <= xl or xr < -MARGIN or xl > screenW + MARGIN or yh < -MARGIN or yl > screenH + MARGIN then
		return;
	end
	local tx, ty = -ry, rx;
	local jt = sqrt(jtx * jtx + jty * jty);
	if jt < 1e-6 then
		return;
	end
	local across = abs(jrx * jty - jry * jtx) / jt;
	local q = w / max(0.01, line * across);
	local m11, m12 = jtx * tx + q * jrx * rx, jtx * ty + q * jrx * ry;
	local m21, m22 = jty * tx + q * jry * rx, jty * ty + q * jry * ry;
	local det = m11 * m22 - m12 * m21;
	if abs(det) < 1e-9 then
		return;
	end
	local t = Tex(path, "ADD", "ARTWORK");
	-- the box's corners to texture coordinates, back through the map: a corner (dx, dy) from the
	-- arc's middle is z = r + M^-1 (dx, dy); x = 0.5 + k zx / 2, y = 0.5 - k zy / 2
	local ux, uy = 0.5 * k * m22 / det, -0.5 * k * m21 / det;
	local vx, vy = -0.5 * k * m12 / det, 0.5 * k * m11 / det;
	local ox, oy = 0.5 + 0.5 * k * rx, 0.5 - 0.5 * k * ry;
	local dl, dr, dt, db = xl - cx, xr - cx, yh - cy, yl - cy;
	Place(t, xl, yl, xr - xl, yh - yl, ox + ux * dl + vx * dt, oy - uy * dl - vy * dt,
		ox + ux * dl + vx * db, oy - uy * dl - vy * db,
		ox + ux * dr + vx * dt, oy - uy * dr - vy * dt,
		ox + ux * dr + vx * db, oy - uy * dr - vy * db, r, g, b, a, 0.02);
end

-- The whole ellipse e + a cos + b sin in pieces (or, with r0 < r1, only its params r0..r1: a cone's
-- arc). Its four 45-degree points (where the tangent's x and y are equal or opposite) split it into
-- stretches: a flatter one in columns, a steeper one in rows, cut at those points, so the pieces tile
-- the line without doubling it. `dashed`: every other piece. A piece squeezes the ring's line across
-- it to w units, which straightens the ring inside it a little: pieces are as long as keeps that
-- under ARC_TOL units (few for a ring whose own line is near w, more for a big one).
local T4 = {};
local ARC_TOL = 0.4;
-- How far a piece about param th strays per radian squared: the squeeze q there (1: none) times
-- how far one ring radius reaches on the screen.
local function Dev(ax, ay, bx, by, th, w, line, area)
	local c, s = cos(th), sin(th);
	local jtx, jty = -ax * s + bx * c, -ay * s + by * c;
	local jrx, jry = ax * c + bx * s, ay * c + by * s;
	local q = w * sqrt(jtx * jtx + jty * jty) / max(1e-6, line * area);
	return abs(1 - q) * sqrt(jrx * jrx + jry * jry);
end
local function Arcs(path, ex, ey, ax, ay, bx, by, w, r, g, b, a, dashed, r0, r1)
	local k, line = K[path] or 1, LINE[path];
	local area = abs(ax * by - ay * bx);
	if area < 1e-6 then
		return true;
	end
	local h = w + 1;
	T4[1] = atan2(bx - by, ax - ay);
	T4[2] = atan2(bx + by, ax + ay);
	T4[3], T4[4] = T4[1] + PI, T4[2] + PI;
	for i = 2, 4 do
		while T4[i] < T4[1] do
			T4[i] = T4[i] + 2 * PI;
		end
		while T4[i] >= T4[1] + 2 * PI do
			T4[i] = T4[i] - 2 * PI;
		end
	end
	-- in order (four of them, by hand: a few comparisons in place of a sort)
	for i = 2, 4 do
		local v, j = T4[i], i - 1;
		while j >= 1 and T4[j] > v do
			T4[j + 1] = T4[j];
			j = j - 1;
		end
		T4[j + 1] = v;
	end
	if r0 then
		while r0 < T4[1] do
			r0, r1 = r0 + 2 * PI, r1 + 2 * PI;
		end
		while r0 >= T4[1] + 2 * PI do
			r0, r1 = r0 - 2 * PI, r1 - 2 * PI;
		end
	end
	local lastTh, lastDev; -- a stretch's end is the next one's start: its Dev carried on
	for pass = 0, (r0 and 1 or 0) do
		for st = 1, 4 do
			local a0 = T4[st] + pass * 2 * PI;
			local a1 = (st < 4 and T4[st + 1] or T4[1] + 2 * PI) + pass * 2 * PI;
			local s0, s1 = a0, a1;
			if r0 then
				s0, s1 = max(a0, r0), min(a1, r1);
			end
			if s1 > s0 + 1e-6 then
				local mid = (a0 + a1) / 2;
				local tmx, tmy = -ax * sin(mid) + bx * cos(mid), -ay * sin(mid) + by * cos(mid);
				local flat = abs(tmx) >= abs(tmy);
				-- how long a piece may be (in param): the squeeze q at the stretch's middle, and how far
				-- one radian of the ring's radius reaches on the screen there
				local dev0 = s0 == lastTh and lastDev or Dev(ax, ay, bx, by, s0, w, line, area);
				lastTh, lastDev = s1, Dev(ax, ay, bx, by, s1, w, line, area);
				local dev = max(dev0, lastDev, Dev(ax, ay, bx, by, (s0 + s1) / 2, w, line, area));
				local half = dev > 1e-6 and sqrt(2 * ARC_TOL / dev) or PI;
				local m = max(1, min(64, max(ceil((s1 - s0) / (2 * half)), ceil((s1 - s0) / (PI / 6)))));
				local xa, xb, xm;
				if not flat then
					xa = ex + ax * cos(a0) + bx * sin(a0);
					xb = ex + ax * cos(a1) + bx * sin(a1);
					xm = ex + ax * cos(mid) + bx * sin(mid);
				end
				-- (1.41.01) each piece's end is the next one's start: its cos and sin carried on, not worked
				-- out again (the same numbers, half the sines and cosines)
				local thA = s0 + (s1 - s0) * 0 / m;
				local cA, sA = cos(thA), sin(thA);
				for i = 0, m - 1 do
					local th1, th2 = thA, s0 + (s1 - s0) * (i + 1) / m;
					local cB, sB = cos(th2), sin(th2);
					if not dashed or i % 2 == 0 then
						local thm = (th1 + th2) / 2;
						local cm, sm = cos(thm), sin(thm);
						local x1, y1 = ex + ax * cA + bx * sA, ey + ay * cA + by * sA;
						local x2, y2 = ex + ax * cB + bx * sB, ey + ay * cB + by * sB;
						local x3, y3 = ex + ax * cm + bx * sm, ey + ay * cm + by * sm;
						local xl, xr, yl, yh;
						if flat then
							xl, xr = min(x1, x2), max(x1, x2);
							yl, yh = min(y1, y2, y3) - h, max(y1, y2, y3) + h;
						else
							yl, yh = min(y1, y2), max(y1, y2);
							xl, xr = min(x1, x2, x3) - h, max(x1, x2, x3) + h;
							if i == 0 and s0 == a0 then
								if xm < xa then xr = min(xr, xa); else xl = max(xl, xa); end
								if y1 >= y2 then yh = yh + h; else yl = yl - h; end
							end
							if i == m - 1 and s1 == a1 then
								if xm < xb then xr = min(xr, xb); else xl = max(xl, xb); end
								if y2 >= y1 then yh = yh + h; else yl = yl - h; end
							end
						end
						ArcPiece(path, k, line, x3, y3, bx * cm - ax * sm, by * cm - ay * sm,
							ax * cm + bx * sm, ay * cm + by * sm, cm, sm, w, xl, xr, yl, yh, r, g, b, a);
					end
					thA, cA, sA = th2, cB, sB;
				end
			end
		end
	end
	return true;
end
D.Arcs = Arcs;

-- A ring reaching past the horizon, in arc pieces as Arcs lays them but worked out point by point
-- through the camera (its picture isn't an ellipse any more): its part in front only. Its angles are
-- the ground's own (0 along +u), so `mask(th)` can leave out stretches of the ground circle.
local MA = {};
local MappedRun;
-- ra0..ra1 (radians, the ground's own, ra0 < ra1): only that arc of the ring (a cone's edge).
local function ArcsMapped(H, path, cu, cv, R, w, r, g, b, a, dashed, mask, ra0, ra1)
	local W0 = H[7] * cu + H[8] * cv + 1;
	local k7, k8 = H[7] * R, H[8] * R;
	local kk = sqrt(k7 * k7 + k8 * k8);
	if W0 + kk < WMIN then
		return true;
	end
	-- the part in front: either side of the nearest point, out to where it reaches WMIN
	local front = atan2(k8, k7);
	local reach = kk > 1e-9 and acos(max(-1, min(1, (WMIN - W0) / kk))) or PI;
	local t0, t1 = front - reach, front + reach;
	if not ra0 or ra1 - ra0 >= 2 * PI - 1e-6 then
		return MappedRun(H, path, cu, cv, R, w, r, g, b, a, dashed, mask, t0, t1, W0, kk);
	end
	-- the arc where it is in front: it can meet the part in front once on each side of a turn
	while ra0 < t0 - 2 * PI do
		ra0, ra1 = ra0 + 2 * PI, ra1 + 2 * PI;
	end
	while ra0 > t0 do
		ra0, ra1 = ra0 - 2 * PI, ra1 - 2 * PI;
	end
	for _ = 1, 3 do
		local s0, s1 = max(t0, ra0), min(t1, ra1);
		if s1 > s0 + 1e-6 then
			MappedRun(H, path, cu, cv, R, w, r, g, b, a, dashed, mask, s0, s1, W0, kk);
		end
		ra0, ra1 = ra0 + 2 * PI, ra1 + 2 * PI;
	end
	return true;
end

-- The ring's point at the ground angle th, on the screen.
local function OnRing(H, cu, cv, R, th)
	return Map(H, cu + R * cos(th), cv + R * sin(th));
end

MappedRun = function(H, path, cu, cv, R, w, r, g, b, a, dashed, mask, t0, t1, W0, kk)
	local k, line = K[path] or 1, LINE[path];
	-- the points where it slopes at 45 degrees on the screen (sign changes of |dx| - |dy|) and its
	-- ends: the stretches between
	local N = 64;
	local na = 1;
	MA[1] = t0;
	local prev;
	for i = 0, N do
		local th = t0 + (t1 - t0) * i / N;
		local x1, y1 = OnRing(H, cu, cv, R, th - 1e-3);
		local x2, y2 = OnRing(H, cu, cv, R, th + 1e-3);
		local d = (x1 and x2) and (abs(x2 - x1) - abs(y2 - y1)) or nil;
		if d and prev and (d > 0) ~= (prev > 0) and i > 0 then
			na = na + 1;
			MA[na] = th - (t1 - t0) / N * d / (d - prev);
		end
		prev = d or prev;
	end
	na = na + 1;
	MA[na] = t1;
	local h = w + 1;
	for sidx = 1, na - 1 do
		local a0, a1 = MA[sidx], MA[sidx + 1];
		local mid = (a0 + a1) / 2;
		local mx1, my1 = OnRing(H, cu, cv, R, mid - 1e-3);
		local mx2, my2 = OnRing(H, cu, cv, R, mid + 1e-3);
		if mx1 and mx2 then
			local flat = abs(mx2 - mx1) >= abs(my2 - my1);
			-- its on-screen length (only what's near the screen counts)
			local len, px, py = 0, OnRing(H, cu, cv, R, a0);
			for i = 1, 16 do
				local qx, qy = OnRing(H, cu, cv, R, a0 + (a1 - a0) * i / 16);
				if px and qx and not ((px < -200 and qx < -200) or (px > screenW + 200 and qx > screenW + 200)
					or (py < -200 and qy < -200) or (py > screenH + 200 and qy > screenH + 200)) then
					len = len + sqrt((qx - px) * (qx - px) + (qy - py) * (qy - py));
				end
				px, py = qx, qy;
			end
			-- a ring wholly in front (an arc of the spawn band): pieces as long as a whole ellipse's; one
			-- reaching past the horizon, shorter (its picture bends hard there)
			local m = max(1, min(160, ceil(len / (W0 - kk >= WMIN and 28 or 14))));
			local xa, xb, xm;
			if not flat then
				xa, xb, xm = OnRing(H, cu, cv, R, a0), OnRing(H, cu, cv, R, a1), OnRing(H, cu, cv, R, mid);
				-- (OnRing gives x and y: only each one's x is wanted)
			end
			-- a cut at a 45-degree point (not at an end near the horizon)
			local cutA, cutB = sidx > 1, sidx < na - 1;
			local xn, yn = OnRing(H, cu, cv, R, a0 + (a1 - a0) * 0 / m);
			for i = 0, m - 1 do
				local th1, th2 = a0 + (a1 - a0) * i / m, a0 + (a1 - a0) * (i + 1) / m;
				local thc = (th1 + th2) / 2;
				-- (a piece's end is the next one's start)
				local x1, y1 = xn, yn;
				local x2, y2 = OnRing(H, cu, cv, R, th2);
				xn, yn = x2, y2;
				local cm, sm, x3, y3;
				if x1 and x2 and (not dashed or i % 2 == 0) then
					cm, sm = cos(thc), sin(thc);
					x3, y3 = Map(H, cu + R * cm, cv + R * sm);
				end
				if x3 and (not mask or mask(thc)) then
					local xl, xr, yl, yh;
					if flat then
						xl, xr = min(x1, x2), max(x1, x2);
						yl, yh = min(y1, y2, y3) - h, max(y1, y2, y3) + h;
					else
						yl, yh = min(y1, y2), max(y1, y2);
						xl, xr = min(x1, x2, x3) - h, max(x1, x2, x3) + h;
						if i == 0 and cutA and xa then
							if xm < xa then xr = min(xr, xa); else xl = max(xl, xa); end
							if y1 >= y2 then yh = yh + h; else yl = yl - h; end
						end
						if i == m - 1 and cutB and xb then
							if xm < xb then xr = min(xr, xb); else xl = max(xl, xb); end
							if y2 >= y1 then yh = yh + h; else yl = yl - h; end
						end
					end
					-- (off the screen: nothing to lay, as ArcPiece itself would find)
					if yh > yl and xr > xl and xr >= -MARGIN and xl <= screenW + MARGIN and yh >= -MARGIN and yl <= screenH + MARGIN then
						-- the piece's map from the camera: along (per radian) and out (per radius)
						local tx1, ty1 = OnRing(H, cu, cv, R, thc - 1e-3);
						local tx2, ty2 = OnRing(H, cu, cv, R, thc + 1e-3);
						local ox1, oy1 = Map(H, cu + R * 0.999 * cm, cv + R * 0.999 * sm);
						local ox2, oy2 = Map(H, cu + R * 1.001 * cm, cv + R * 1.001 * sm);
						if tx1 and tx2 and ox1 and ox2 then
							ArcPiece(path, k, line, x3, y3, (tx2 - tx1) / 2e-3, (ty2 - ty1) / 2e-3,
								(ox2 - ox1) / 2e-3, (oy2 - oy1) / 2e-3, cm, sm, w, xl, xr, yl, yh, r, g, b, a);
						end
					end
				end
			end
		end
	end
	return true;
end

-- A ring texture laid whole on the ellipse, `scale` times its size (the thin-line case).
local function LayRing(path, ex, ey, ax, ay, bx, by, scale, r, g, b, a)
	local f = scale / (K[path] or 1);
	return Lay(path, "ADD", "ARTWORK", ex, ey, ax * f, ay * f, bx * f, by * f, r, g, b, a);
end

-- The line of the ground ring R round (cu, cv), w screen units wide at any size. `dashed`: in
-- dashes. `pieces`: always in arc pieces (a wide soft band: the fine line stretched across it).
function D.Line(H, cu, cv, R, w, r, g, b, a, dashed, pieces)
	if R <= 0.01 or a <= 0.003 or w <= 0 then
		return true;
	end
	local path = T.circle;
	if not Whole(H, cu, cv, R) then
		return ArcsMapped(H, path, cu, cv, R, w, r, g, b, a, dashed);
	end
	local ex, ey, ax, ay, bx, by = Fit(H, cu, cv, R, 0);
	if not ex then
		return ArcsMapped(H, path, cu, cv, R, w, r, g, b, a, dashed);
	end
	local rpx = sqrt(abs(ax * by - ay * bx));
	-- the ellipse's long and short half-axes (singular values of [a b])
	local tr = ax * ax + ay * ay + bx * bx + by * by;
	local dd = sqrt(max(0, tr * tr - 4 * rpx ^ 4));
	local long, short = sqrt((tr + dd) / 2), sqrt(max(0, (tr - dd) / 2));
	local lw = LINE[path] * long;
	if pieces or dashed or lw > 1.3 * w or long > 1.5 * short then
		return Arcs(path, ex, ey, ax, ay, bx, by, w, r, g, b, a, dashed);
	end
	-- a small, round ring: its own line is thinner than w, so it's laid whole, two or three times a
	-- little apart, as wide as w together (a flat one is left to the pieces: its copies would spread
	-- unevenly round it)
	local n = max(1, min(3, ceil(w / max(0.5, lw) - 0.25)));
	local aa = a * min(1, 0.4 + 0.6 * w / max(w, lw));
	for i = 1, n do
		LayRing(path, ex, ey, ax, ay, bx, by, 1 + (i - (n + 1) / 2) * w / n / rpx, r, g, b, aa);
	end
	return true;
end

-- A telegraph ring R round (cu, cv): its line w units wide; a soft band (haloA) along it, a few
-- times as wide, for emphasis; a faint fill inside (fillA).
function D.Ring(H, cu, cv, R, r, g, b, lineA, w, haloA, fillA, dashed)
	if fillA and fillA > 0.003 and not dashed and Whole(H, cu, cv, R) then
		D.Ground(H, T.fill, cu, cv, R, 0, r, g, b, fillA, "BLEND", "BACKGROUND");
	end
	if haloA and haloA > 0.003 then
		D.Line(H, cu, cv, R, w * 4, r, g, b, haloA, dashed, true);
	end
	return D.Line(H, cu, cv, R, w, r, g, b, lineA, dashed);
end

-- A mark's ring (the best spot, the next guardian): a soft ring texture laid whole on the ground,
-- so its edges stay smooth however flat the camera looks at it, with a wider, fainter one for its
-- glow. Until 1.21 a mark was a telegraph ring (D.Ring): on a ring only a few yards across its
-- glow band, four lines wide, was laid in straight pieces, and its outer edge looked jagged.
-- False when the ring isn't one ellipse in front of the camera (then D.Ring draws it).
function D.SoftRing(H, cu, cv, R, r, g, b, lineA, haloA)
	if R <= 0.01 or not Whole(H, cu, cv, R) then
		return false;
	end
	if haloA and haloA > 0.003 and not D.Ground(H, T.soft, cu, cv, R * 1.12, 0, r, g, b, haloA, "ADD", "BORDER") then
		return false;
	end
	if not D.Ground(H, T.soft, cu, cv, R, 0, r, g, b, lineA, "ADD", "ARTWORK") then
		return false;
	end
	D.Ground(H, T.soft, cu, cv, R, 0, r, g, b, lineA * 0.6, "ADD", "ARTWORK");
	return true;
end

-- Only the stretches of the ground ring R round (cu, cv) where mask(angle) holds (the angle from
-- +u, the ground's own), w units wide; dashed or not. Laid point by point, so it may be large.
function D.Arc(H, cu, cv, R, w, r, g, b, a, dashed, mask)
	if R <= 0.01 or a <= 0.003 or w <= 0 then
		return true;
	end
	return ArcsMapped(H, T.circle, cu, cv, R, w, r, g, b, a, dashed, mask);
end

-- An arrow `size` units across at screen point (x, y), pointing `ang` radians clockwise from up.
local ARROW = "Interface\\Minimap\\Rotating-MinimapArrow";
function D.Arrow(x, y, size, ang, r, g, b, a)
	local s, c = sin(ang), cos(ang);
	-- each corner (dx, dy) of the box (y down, as texture coordinates) samples the art turned back:
	-- 0.5 + dx c + dy s, 0.5 - dx s + dy c
	local t = Tex(ARROW, "BLEND", "OVERLAY");
	Place(t, x - size / 2, y - size / 2, size, size,
		0.5 + -0.5 * c + -0.5 * s, 0.5 - -0.5 * s + -0.5 * c, 0.5 + -0.5 * c + 0.5 * s, 0.5 - -0.5 * s + 0.5 * c,
		0.5 + 0.5 * c + -0.5 * s, 0.5 - 0.5 * s + -0.5 * c, 0.5 + 0.5 * c + 0.5 * s, 0.5 - 0.5 * s + 0.5 * c, r, g, b, a);
end

-- The screen's size (UIParent units), as the last frame began.
function D.ScreenSize()
	return screenW, screenH;
end

-- A rune circle R round (cu, cv), turned `rot` (a lair's mark).
function D.Rune(H, cu, cv, R, rot, r, g, b, a)
	if Whole(H, cu, cv, R) then
		D.Ground(H, T.rune, cu, cv, R, rot, r, g, b, a, "ADD", "OVERLAY");
	end
end

-- ─── telegraphs: the old addon's Texture style ───────────────────────────────────────────────
--
-- Built 1:1 from the old game's Azeroth Survivors Telegraphs (LabTextures.lua: TexRing, GlowFill,
-- TexCircle, TexSpot, TexBurst, TexCone, TexSegment; Core.lua: AddArc, FillPoly), here on
-- LairWatch's frames (a frame per centre, so a ring lies at its own height). A colour is
-- { r, g, b, a }; `alpha` multiplies its a. `st` is a telegraph's settings (Telegraphs.lua).

T.blob = "Spells\\GENERICGLOW64";        -- a soft blob, brightest in the middle (the fills)
T.soft = "particles\\genericglow5";      -- a thin soft ring (a ring's glow, a fill's front)
T.solid = "Interface\\Buttons\\WHITE8X8"; -- plain white (a cone's fill, in strips)
K[T.blob], K[T.soft], K[T.solid] = 0.75, 0.65, 1;

-- A colour brighter, towards white (a fill's front, the cast pulse).
local BR = {};
function D.Bright(c)
	local b = BR[c];
	if not b then
		b = {};
		BR[c] = b;
	end
	b[1], b[2], b[3], b[4] = c[1] * 0.4 + 0.6, c[2] * 0.4 + 0.6, c[3] * 0.4 + 0.6, c[4] or 1;
	return b;
end
local Bright = D.Bright;

-- Texture `path` on the ground in colour c x alpha (D.Ground with a colour).
local function GroundC(H, path, cu, cv, R, c, alpha, blend, layer)
	return D.Ground(H, path, cu, cv, R, 0, c[1], c[2], c[3], (c[4] or 1) * alpha, blend, layer);
end

-- The line of a fitted ring, w units wide, as D.Line lays it.
local function LineOnFit(ex, ey, ax, ay, bx, by, w, r, g, b, a)
	local path = T.circle;
	local rpx = sqrt(abs(ax * by - ay * bx));
	local tr = ax * ax + ay * ay + bx * bx + by * by;
	local dd = sqrt(max(0, tr * tr - 4 * rpx ^ 4));
	local long, short = sqrt((tr + dd) / 2), sqrt(max(0, (tr - dd) / 2));
	-- the ring texture's own line, at its widest; laid whole (one to three copies) while that is
	-- near enough w, as the first addon's TexRing did; in pieces of one width when it's too thick
	-- (D.thin, a quick flash: whole anyway, fainter)
	local lw = LINE[path] * long;
	if lw > 1.3 * w and not D.thin then
		return Arcs(path, ex, ey, ax, ay, bx, by, w, r, g, b, a);
	end
	local n = max(1, min(3, ceil(w / max(0.5, lw) - 0.25)));
	local aa = a * min(1, 0.4 + 0.6 * w / max(w, lw));
	for i = 1, n do
		LayRing(path, ex, ey, ax, ay, bx, by, 1 + (i - (n + 1) / 2) * w / n / rpx, r, g, b, aa);
	end
	return true;
end

-- A ring R round (cu, cv): the fine ring's line w units wide (none with noLine), and a soft glow
-- under it (glow; not on a ring big on the screen, where it would only wash out). TexRing.
function D.TexRing(H, cu, cv, R, c, alpha, w, glow, noLine)
	local a = (c[4] or 1) * alpha;
	if R <= 0.01 or a <= 0.003 then
		return true;
	end
	if not Whole(H, cu, cv, R) then
		-- reaching past the horizon: its part in front, point by point
		return noLine or ArcsMapped(H, T.circle, cu, cv, R, w, c[1], c[2], c[3], a);
	end
	local ex, ey, ax, ay, bx, by = Fit(H, cu, cv, R, 0);
	if not ex then
		return noLine or ArcsMapped(H, T.circle, cu, cv, R, w, c[1], c[2], c[3], a);
	end
	if not noLine then
		LineOnFit(ex, ey, ax, ay, bx, by, w, c[1], c[2], c[3], a);
	end
	local rpx = sqrt(abs(ax * by - ay * bx));
	if glow and rpx < 420 then
		LayRing(T.soft, ex, ey, ax, ay, bx, by, 1, c[1], c[2], c[3], a * 0.3 * min(1, (420 - rpx) / 200));
	end
	return true;
end
local TexRing = D.TexRing;

-- A fill: the whole area faint, the part filled so far (p; nil: all of it) full, as soft discs,
-- its front a soft glowing edge; brighter for a moment on a cast (since). GlowFill.
function D.GlowFill(H, cu, cv, R, st, alpha, p, since)
	local f = st.fill;
	if (f[4] or 1) <= 0.003 or R <= 0.05 or not Whole(H, cu, cv, R) then
		return;
	end
	local pulse = 0;
	if since and since < 0.35 then
		pulse = 1 - since / 0.35;
	end
	local fill, area, front = st.fillOn ~= false, st.areaOn ~= false, st.frontOn ~= false;
	if not p then
		if fill then
			GroundC(H, T.disc, cu, cv, R, f, alpha * (0.9 + pulse), "BLEND", "BORDER");
			GroundC(H, T.blob, cu, cv, R, f, alpha * 0.35, "BLEND", "BORDER");
		end
		return;
	end
	if p < 1 and area then
		GroundC(H, T.disc, cu, cv, R, f, alpha * 0.4, "BLEND", "BORDER");
	end
	if p > 0.02 then
		if fill then
			GroundC(H, T.disc, cu, cv, R * p, f, alpha * (1 + pulse), "BLEND", "BORDER");
			GroundC(H, T.blob, cu, cv, R * p, f, alpha * 0.5, "BLEND", "BORDER");
		end
		if p < 1 and front then
			GroundC(H, T.soft, cu, cv, R * p, Bright(f), alpha * 0.4, "BLEND", "BORDER");
		end
	end
end
local GlowFill = D.GlowFill;

-- A telegraph ring (always shown, on cast, on cooldown): its line and glow, its fill (p: the part
-- filled), the fill's front, and on a cast (since) a ring pulsing out from the middle. TexCircle.
function D.TelCircle(H, cu, cv, R, st, alpha, p, since)
	local pulsing, line = st.pulseOn ~= false, st.lineOn ~= false;
	local pulse = 0;
	if pulsing and since and since < 0.35 then
		pulse = 1 - since / 0.35;
	end
	if line or st.glow then
		TexRing(H, cu, cv, R, st.line, alpha * (1 + pulse * 0.6), st.width, st.glow, not line);
	end
	GlowFill(H, cu, cv, R, st, alpha, p, pulsing and since or nil);
	if st.frontOn ~= false and p and p > 0.02 and p < 1 then
		TexRing(H, cu, cv, R * p, Bright(st.fill), alpha, st.width, false);
	end
	if pulsing and since and since < 0.4 then
		TexRing(H, cu, cv, R * (0.3 + 0.7 * since / 0.4), Bright(st.line), alpha * (1 - since / 0.4), st.width * 1.5, false);
	end
end

-- A ground spot (an effect left on the ground): growing to full as it lasts (grow), pulsing at the
-- start when it follows you (age); `running`: one that lasts till its next cast, a slow breath.
function D.TelSpot(H, cu, cv, R, st, alpha, grow, age, now, around, running)
	if running then
		local line = st.lineOn ~= false;
		if line or st.glow then
			TexRing(H, cu, cv, R, st.line, alpha, st.width, st.glow, not line);
		end
		GlowFill(H, cu, cv, R, st, alpha * (0.8 + 0.2 * sin(now * 2 * PI / 3)), nil, nil);
	else
		D.TelCircle(H, cu, cv, R, st, alpha, grow, around and age or nil);
	end
end

-- A burst (an enemy exploding, a shield breaking): grows to its size as it fades. TexBurst.
function D.TelBurst(H, cu, cv, R, st, alpha, age)
	local flash = st.flash or 0.6;
	D.thin = true;
	D.TelCircle(H, cu, cv, R * (0.6 + 0.4 * age / flash), st, alpha * (1 - age / flash), nil, nil);
	D.thin = nil;
end

-- ─── telegraph signatures (what D.Keep compares) ──────────────────────────────────────────────

-- A telegraph's look into SIG from n + 1 on: line width, colours, which parts, the fill's strips.
local function SigStyle(n, st)
	local l, f = st.line, st.fill;
	SIG[n + 1] = (st.width or 2) * 4;
	SIG[n + 2], SIG[n + 3], SIG[n + 4], SIG[n + 5] = l[1] * 300, l[2] * 300, l[3] * 300, (l[4] or 1) * 300;
	SIG[n + 6], SIG[n + 7], SIG[n + 8], SIG[n + 9] = f[1] * 300, f[2] * 300, f[3] * 300, (f[4] or 1) * 300;
	SIG[n + 10] = (st.lineOn ~= false and 1 or 0) + (st.glow and 2 or 0) + (st.fillOn ~= false and 4 or 0)
		+ (st.areaOn ~= false and 8 or 0) + (st.frontOn ~= false and 16 or 0) + (st.pulseOn ~= false and 32 or 0);
	SIG[n + 11] = (st.strip or 3) * 4;
	return n + 11;
end

local function SigPt(i, x, y, ox, oy)
	if x then
		SIG[i], SIG[i + 1] = x - ox, y - oy;
	else
		SIG[i], SIG[i + 1] = -99999, -99999;
	end
end

-- A ring R round (cu, cv) of frame H, or (no H) round the world point (cu, cv, z) projected
-- straight (no frame needed unless it's laid again). p: its fill so far; since: time since a cast
-- (its pulse); extra: anything else that changes its look. True: kept as it was, draw nothing;
-- false: draw it (alpha 1, the frame carries alpha) and call D.Done(); nil: not on the screen.
function D.KeepRing(key, H, cu, cv, z, R, alpha, st, p, since, extra)
	local ox, oy;
	if H then
		ox, oy = Map(H, cu, cv);
		if not ox then
			return nil;
		end
		do local x, y = Map(H, cu + R, cv); SigPt(1, x, y, ox, oy); end
		do local x, y = Map(H, cu - R, cv); SigPt(3, x, y, ox, oy); end
		do local x, y = Map(H, cu, cv + R); SigPt(5, x, y, ox, oy); end
		do local x, y = Map(H, cu, cv - R); SigPt(7, x, y, ox, oy); end
	else
		local project = AZS_ProjectWorldPoint;
		if type(project) ~= "function" then
			return nil;
		end
		ox, oy = project(cu, cv, z);
		if not ox then
			return nil;
		end
		do local x, y = project(cu + R, cv, z); SigPt(1, x, y, ox, oy); end
		do local x, y = project(cu - R, cv, z); SigPt(3, x, y, ox, oy); end
		do local x, y = project(cu, cv + R, z); SigPt(5, x, y, ox, oy); end
		do local x, y = project(cu, cv - R, z); SigPt(7, x, y, ox, oy); end
	end
	local n = SigStyle(8, st);
	SIG[n + 1] = p and p * 300 or -1;
	SIG[n + 2] = since and since < 0.45 and since * 300 or -1;
	SIG[n + 3] = extra or 0;
	return D.Keep(key, ox, oy, alpha, n + 3);
end

-- Anything round (cu, cv) of frame H out to R (a lair's mark, the best spot): kept as it was while
-- its outline moves less than tol on the screen and e1..e4 (its look) stay the same; as KeepRing.
function D.KeepAround(key, H, cu, cv, R, alpha, tol, e1, e2, e3, e4)
	local ox, oy = Map(H, cu, cv);
	if not ox then
		return nil;
	end
	do local x, y = Map(H, cu + R, cv); SigPt(1, x, y, ox, oy); end
	do local x, y = Map(H, cu - R, cv); SigPt(3, x, y, ox, oy); end
	do local x, y = Map(H, cu, cv + R); SigPt(5, x, y, ox, oy); end
	do local x, y = Map(H, cu, cv - R); SigPt(7, x, y, ox, oy); end
	SIG[9], SIG[10], SIG[11], SIG[12] = e1 or 0, e2 or 0, e3 or 0, e4 or 0;
	return D.Keep(key, ox, oy, alpha, 12, tol);
end

-- A cone L long from frame H's centre, a0..a1; as KeepRing.
function D.KeepCone(key, H, L, a0, a1, alpha, st, p, since)
	local ox, oy = Map(H, 0, 0);
	if not ox then
		return nil;
	end
	do local x, y = Map(H, L * cos(a0), L * sin(a0)); SigPt(1, x, y, ox, oy); end
	do local x, y = Map(H, L * cos(a1), L * sin(a1)); SigPt(3, x, y, ox, oy); end
	do local x, y = Map(H, L * cos((a0 + a1) / 2), L * sin((a0 + a1) / 2)); SigPt(5, x, y, ox, oy); end
	local n = SigStyle(6, st);
	SIG[n + 1] = p and p * 300 or -1;
	SIG[n + 2] = since and since < 0.45 and since * 300 or -1;
	return D.Keep(key, ox, oy, alpha, n + 2);
end

-- The screen points of a shape (Core.lua's PX, PY), and how many.
local PX, PY, PN = {}, {}, 0;

local function AddPt(H, u, v)
	local x, y = Map(H, u, v);
	if not x then
		return false;
	end
	PN = PN + 1;
	PX[PN], PY[PN] = x, y;
	return true;
end

-- Points along an arc round (cu, cv), one every few screen units; only its part clear of the
-- horizon. AddArc.
local function AddArc(H, cu, cv, r, a0, a1)
	local scale = sqrt(abs(H[1] * H[5] - H[2] * H[4]));
	local n = ceil(r * abs(a1 - a0) * scale / 5);
	if n < 4 then
		n = 4;
	elseif n > 128 then
		n = 128;
	end
	local k7, k8 = H[7] * r, H[8] * r;
	local W0 = H[7] * cu + H[8] * cv + 1;
	local kk = sqrt(k7 * k7 + k8 * k8);
	if W0 - kk < 0.05 then
		if W0 + kk < 0.05 then
			return false;
		end
		local added = 0;
		for i = 0, n do
			local a = a0 + (a1 - a0) * i / n;
			local ca, sa = cos(a), sin(a);
			if W0 + k7 * ca + k8 * sa >= 0.05 and AddPt(H, cu + r * ca, cv + r * sa) then
				added = added + 1;
			end
		end
		return added >= 2;
	end
	for i = 0, n do
		local a = a0 + (a1 - a0) * i / n;
		if not AddPt(H, cu + r * cos(a), cv + r * sin(a)) then
			return false;
		end
	end
	return true;
end

-- Fills the polygon PX/PY (even-odd) with horizontal strips `strip` units tall. FillPoly.
local BK = {};
local MAX_STRIPS, PAD = 160, 50;
local function FillPoly(c, alpha, strip)
	local a = (c[4] or 1) * alpha;
	if PN < 3 or a <= 0.003 then
		return;
	end
	local ymin, ymax = PY[1], PY[1];
	for i = 2, PN do
		local y = PY[i];
		if y < ymin then
			ymin = y;
		elseif y > ymax then
			ymax = y;
		end
	end
	ymin, ymax = max(ymin, 0), min(ymax, screenH);
	if ymax <= ymin then
		return;
	end
	local s = max(1, strip or 3);
	if (ymax - ymin) / s > MAX_STRIPS then
		s = (ymax - ymin) / MAX_STRIPS;
	end
	local k0, k1 = floor(ymin / s), floor(ymax / s);
	for k = 1, k1 - k0 + 1 do
		local bk = BK[k];
		if bk then
			bk.n = 0;
		else
			BK[k] = { n = 0 };
		end
	end
	for i = 1, PN do
		local j = i < PN and i + 1 or 1;
		local x1, y1, x2, y2 = PX[i], PY[i], PX[j], PY[j];
		if y1 ~= y2 then
			if y1 > y2 then
				x1, y1, x2, y2 = x2, y2, x1, y1;
			end
			-- the strips whose middle, (k + 0.5) s, lies in [y1, y2)
			local ka, kb = max(k0, ceil(y1 / s - 0.5)), min(k1, ceil(y2 / s - 0.5) - 1);
			local slope = (x2 - x1) / (y2 - y1);
			for k = ka, kb do
				local bk = BK[k - k0 + 1];
				bk.n = bk.n + 1;
				bk[bk.n] = x1 + ((k + 0.5) * s - y1) * slope;
			end
		end
	end
	for k = k0, k1 do
		local bk = BK[k - k0 + 1];
		local n = bk.n;
		if n >= 2 then
			for i = 2, n do
				local v, j = bk[i], i - 1;
				while j >= 1 and bk[j] > v do
					bk[j + 1] = bk[j];
					j = j - 1;
				end
				bk[j + 1] = v;
			end
			for i = 1, n - 1, 2 do
				local xa, xb = max(bk[i], -PAD), min(bk[i + 1], screenW + PAD);
				if xb > xa then
					local t = Tex(T.solid, "BLEND", "BORDER");
					Place(t, xa, k * s, xb - xa, s, 0, 0, 0, 1, 1, 0, 1, 1, c[1], c[2], c[3], a);
				end
			end
		end
	end
end

-- Liang-Barsky: the part of a segment inside a box.
local function Clip1(p, q, t0, t1)
	if p == 0 then
		if q < 0 then
			return nil;
		end
		return t0, t1;
	end
	local r = q / p;
	if p < 0 then
		if r > t0 then t0 = r; end
	elseif r < t1 then
		t1 = r;
	end
	return t0, t1;
end
local function ClipSegment(x0, y0, x1, y1, xl, yl, xr, yh)
	local dx, dy = x1 - x0, y1 - y0;
	local t0, t1 = Clip1(-dx, x0 - xl, 0, 1);
	if t0 then t0, t1 = Clip1(dx, xr - x0, t0, t1); end
	if t0 then t0, t1 = Clip1(-dy, y0 - yl, t0, t1); end
	if t0 then t0, t1 = Clip1(dy, yh - y0, t0, t1); end
	if not t0 or t1 < t0 then
		return nil;
	end
	return x0 + dx * t0, y0 + dy * t0, x0 + dx * t1, y0 + dy * t1;
end

-- A straight line on the screen, w units wide, of the ring texture's line: a sliver of the ring
-- stretched along each piece, in pieces about 32 units long cut in columns or rows. TexSegment.
local function TexSegment(x0, y0, x1, y1, w, c, alpha)
	local a = (c[4] or 1) * alpha;
	if a <= 0.003 then
		return;
	end
	x0, y0, x1, y1 = ClipSegment(x0, y0, x1, y1, -60, -60, screenW + 60, screenH + 60);
	if not x0 then
		return;
	end
	local dx, dy = x1 - x0, y1 - y0;
	local len = sqrt(dx * dx + dy * dy);
	if len < 0.5 then
		return;
	end
	local path = T.circle;
	local h, d = w + 1, 0.05;
	local ux, uy = dx / len, dy / len;
	local flat = abs(dx) >= abs(dy);
	local n = max(1, min(16, ceil(len / 160)));
	local pl = len / n;
	for i = 0, n - 1 do
		local ax, ay = x0 + dx * i / n, y0 + dy * i / n;
		local bx, by = x0 + dx * (i + 1) / n, y0 + dy * (i + 1) / n;
		local xl, xr, yl, yh;
		if flat then
			xl, xr = min(ax, bx), max(ax, bx);
			yl, yh = min(ay, by) - h, max(ay, by) + h;
		else
			yl, yh = min(ay, by), max(ay, by);
			xl, xr = min(ax, bx) - h, max(ax, bx) + h;
		end
		ArcPiece(path, K[path], LINE[path], (ax + bx) / 2, (ay + by) / 2, ux * pl / d, uy * pl / d, -uy, ux, 1, 0, w,
			xl, xr, yl, yh, c[1], c[2], c[3], a);
	end
end
D.TexSegment = TexSegment;

-- The ellipse param of screen point (x, y) on the fitted ellipse e + a cos + b sin.
local function ParamOf(ex, ey, ax, ay, bx, by, x, y)
	local det = ax * by - ay * bx;
	local dx, dy = x - ex, y - ey;
	return atan2((ax * dy - ay * dx) / det, (dx * by - dy * bx) / det);
end

-- The arc a0..a1 (ground angles) of the ring L round the frame's centre: on its fitted ellipse (the
-- pieces as a whole ring's), or point by point when it reaches past the horizon.
local function ConeArc(H, L, a0, a1, w, r, g, b, a)
	if Whole(H, 0, 0, L) then
		local ex, ey, ax, ay, bx, by = Fit(H, 0, 0, L, 0);
		local x0, y0 = Map(H, L * cos(a0), L * sin(a0));
		local x1, y1 = Map(H, L * cos(a1), L * sin(a1));
		local xm, ym = Map(H, L * cos((a0 + a1) / 2), L * sin((a0 + a1) / 2));
		if ex and x0 and x1 and xm and abs(ax * by - ay * bx) > 1e-6 then
			local p0 = ParamOf(ex, ey, ax, ay, bx, by, x0, y0);
			local p1 = ParamOf(ex, ey, ax, ay, bx, by, x1, y1);
			local pm = ParamOf(ex, ey, ax, ay, bx, by, xm, ym);
			-- the way round that passes the middle
			while p1 < p0 do
				p1 = p1 + 2 * PI;
			end
			while pm < p0 do
				pm = pm + 2 * PI;
			end
			if pm > p1 then
				p0, p1 = p1, p0 + 2 * PI;
			end
			return Arcs(T.circle, ex, ey, ax, ay, bx, by, w, r, g, b, a, nil, p0, p1);
		end
	end
	return ArcsMapped(H, T.circle, 0, 0, L, w, r, g, b, a, nil, nil, a0, a1);
end

-- A cone's edge: its arc and both sides, w units wide.
local function ConeEdge(H, L, a0, a1, xo, yo, xa, ya, xb, yb, w, c, al)
	local aa = (c[4] or 1) * al;
	if aa <= 0.003 then
		return;
	end
	ConeArc(H, L, a0, a1, w, c[1], c[2], c[3], aa);
	if xo and xa then
		TexSegment(xo, yo, xa, ya, w, c, al);
	end
	if xo and xb then
		TexSegment(xo, yo, xb, yb, w, c, al);
	end
end

-- A cone from the frame's centre, L yd long, from angle a0 to a1 (the ground's own): its fill (p: the
-- part filled, the rest faint), then its edge (the arc and both sides), its glow (the same, wider
-- and fainter) and its fill's front line; each part as its settings have it. TexCone.
function D.TelCone(H, L, a0, a1, st, alpha, p, since)
	local fill, area, front = st.fillOn ~= false, st.areaOn ~= false, st.frontOn ~= false;
	local pulse = 0;
	if since and since < 0.35 and st.pulseOn ~= false then
		pulse = 1 - since / 0.35;
	end
	if p then
		if p < 1 and area then
			PN = 0;
			local ok = AddArc(H, 0, 0, L, a0, a1);
			if ok and p > 0 then
				ok = AddArc(H, 0, 0, L * p, a1, a0);
			elseif ok then
				ok = AddPt(H, 0, 0);
			end
			if ok then
				FillPoly(st.fill, alpha * 0.35, st.strip);
			end
		end
		PN = 0;
		if fill and p > 0 and AddPt(H, 0, 0) and AddArc(H, 0, 0, L * p, a0, a1) then
			FillPoly(st.fill, alpha * (1 + pulse), st.strip);
		end
	elseif fill then
		PN = 0;
		if AddPt(H, 0, 0) and AddArc(H, 0, 0, L, a0, a1) then
			FillPoly(st.fill, alpha * (1 + pulse), st.strip);
		end
	end
	local alpha2 = alpha * (1 + pulse * 0.6);
	local xo, yo = Map(H, 0, 0);
	local xa, ya = Map(H, L * cos(a0), L * sin(a0));
	local xb, yb = Map(H, L * cos(a1), L * sin(a1));
	if st.glow then
		ConeEdge(H, L, a0, a1, xo, yo, xa, ya, xb, yb, st.width * 3, st.line, alpha2 * 0.3);
	end
	if st.lineOn ~= false then
		ConeEdge(H, L, a0, a1, xo, yo, xa, ya, xb, yb, st.width, st.line, alpha2);
	end
	if front and p and p > 0.02 and p < 1 then
		local c = Bright(st.fill);
		ConeArc(H, L * p, a0, a1, st.width, c[1], c[2], c[3], (c[4] or 1) * alpha);
	end
end

-- ─── strips (1.39.01): a rectangle on the ground ─────────────────────────────────────────────

-- The four corners of the strip from (u0, v0) of frame H, the way (ca, sa) points, from t0 to t1
-- yd along it, hw yd either side, into PX/PY. False when a corner is past the horizon.
local function AddRect(H, u0, v0, ca, sa, hw, t0, t1)
	local nx, ny = -sa * hw, ca * hw;
	return AddPt(H, u0 + ca * t0 + nx, v0 + sa * t0 + ny) and AddPt(H, u0 + ca * t1 + nx, v0 + sa * t1 + ny)
		and AddPt(H, u0 + ca * t1 - nx, v0 + sa * t1 - ny) and AddPt(H, u0 + ca * t0 - nx, v0 + sa * t0 - ny);
end

-- A strip L yd long and 2 hw wide from (u0, v0) of frame H, the way `ang` points (the ground's own
-- angle, as a cone's); as KeepRing.
function D.KeepRect(key, H, u0, v0, ang, L, hw, alpha, st, p, since)
	local ox, oy = Map(H, u0, v0);
	if not ox then
		return nil;
	end
	local ca, sa = cos(ang), sin(ang);
	local nx, ny = -sa * hw, ca * hw;
	do local x, y = Map(H, u0 + ca * L + nx, v0 + sa * L + ny); SigPt(1, x, y, ox, oy); end
	do local x, y = Map(H, u0 + ca * L - nx, v0 + sa * L - ny); SigPt(3, x, y, ox, oy); end
	do local x, y = Map(H, u0 + nx, v0 + ny); SigPt(5, x, y, ox, oy); end
	local n = SigStyle(6, st);
	SIG[n + 1] = p and p * 300 or -1;
	SIG[n + 2] = since and since < 0.45 and since * 300 or -1;
	return D.Keep(key, ox, oy, alpha, n + 2);
end

-- The edge of a strip: its four sides, w units wide.
local function RectEdge(H, u0, v0, ca, sa, hw, L, w, c, al)
	if (c[4] or 1) * al <= 0.003 then
		return;
	end
	local nx, ny = -sa * hw, ca * hw;
	local ax, ay = Map(H, u0 + nx, v0 + ny);
	local bx, by = Map(H, u0 + ca * L + nx, v0 + sa * L + ny);
	local cx, cy = Map(H, u0 + ca * L - nx, v0 + sa * L - ny);
	local dx, dy = Map(H, u0 - nx, v0 - ny);
	if ax and bx then TexSegment(ax, ay, bx, by, w, c, al); end
	if bx and cx then TexSegment(bx, by, cx, cy, w, c, al); end
	if cx and dx then TexSegment(cx, cy, dx, dy, w, c, al); end
	if dx and ax then TexSegment(dx, dy, ax, ay, w, c, al); end
end

-- A strip on the ground (as D.TelCone): its fill (p: the part from its start filled, the rest
-- faint), its edge, glow and the fill's front line, each part as its settings have it.
function D.TelRect(H, u0, v0, ang, L, hw, st, alpha, p, since)
	local fill, area, front = st.fillOn ~= false, st.areaOn ~= false, st.frontOn ~= false;
	local ca, sa = cos(ang), sin(ang);
	local pulse = 0;
	if since and since < 0.35 and st.pulseOn ~= false then
		pulse = 1 - since / 0.35;
	end
	if p then
		if p < 1 and area then
			PN = 0;
			if AddRect(H, u0, v0, ca, sa, hw, L * p, L) then
				FillPoly(st.fill, alpha * 0.35, st.strip);
			end
		end
		PN = 0;
		if fill and p > 0 and AddRect(H, u0, v0, ca, sa, hw, 0, L * p) then
			FillPoly(st.fill, alpha * (1 + pulse), st.strip);
		end
	elseif fill then
		PN = 0;
		if AddRect(H, u0, v0, ca, sa, hw, 0, L) then
			FillPoly(st.fill, alpha * (1 + pulse), st.strip);
		end
	end
	local alpha2 = alpha * (1 + pulse * 0.6);
	if st.glow then
		RectEdge(H, u0, v0, ca, sa, hw, L, st.width * 3, st.line, alpha2 * 0.3);
	end
	if st.lineOn ~= false then
		RectEdge(H, u0, v0, ca, sa, hw, L, st.width, st.line, alpha2);
	end
	if front and p and p > 0.02 and p < 1 then
		local c = Bright(st.fill);
		local nx, ny = -sa * hw, ca * hw;
		local x0, y0 = Map(H, u0 + ca * L * p + nx, v0 + sa * L * p + ny);
		local x1, y1 = Map(H, u0 + ca * L * p - nx, v0 + sa * L * p - ny);
		if x0 and x1 then
			TexSegment(x0, y0, x1, y1, st.width + 1, c, alpha);
		end
	end
end

-- ─── labels ──────────────────────────────────────────────────────────────────────────────────

local FONT = "Fonts\\FRIZQT__.TTF";

-- Text centred above the screen point (x, y).
function D.Label(x, y, text, r, g, b, a, size)
	if not x or x < -100 or x > screenW + 100 or y < -50 or y > screenH + 50 then
		return;
	end
	labels.used = labels.used + 1;
	local fs = labels.list[labels.used];
	if not fs then
		fs = canvas:CreateFontString(nil, "OVERLAY");
		fs:SetShadowColor(0, 0, 0, 1);
		fs:SetShadowOffset(1, -1);
		labels.list[labels.used] = fs;
	end
	size = size or 13;
	if fs.size ~= size then
		fs:SetFont(FONT, size, "OUTLINE");
		fs.size = size;
	end
	if fs.text ~= text then
		fs:SetText(text);
		fs.text = text;
	end
	if fs.r ~= r or fs.g ~= g or fs.b ~= b or fs.a ~= a then
		fs:SetTextColor(r, g, b, a);
		fs.r, fs.g, fs.b, fs.a = r, g, b, a;
	end
	if not fs.x or abs(fs.x - x) > 0.33 or abs(fs.y - y) > 0.33 then
		fs:ClearAllPoints();
		fs:SetPoint("BOTTOM", canvas, "BOTTOMLEFT", x, y);
		fs.x, fs.y = x, y;
	end
	if not fs.on then
		fs:Show();
		fs.on = true;
	end
end

-- An icon on the screen (a raid mark over a goblin), its bottom at (x, y); as Label.
function D.Icon(x, y, tex, size, a)
	if not x or x < -100 or x > screenW + 100 or y < -50 or y > screenH + 100 then
		return;
	end
	icons.used = icons.used + 1;
	local t = icons.list[icons.used];
	if not t then
		t = canvas:CreateTexture(nil, "OVERLAY");
		icons.list[icons.used] = t;
	end
	if t.tex ~= tex then
		t:SetTexture(tex);
		t.tex = tex;
	end
	if t.size ~= size then
		t:SetWidth(size);
		t:SetHeight(size);
		t.size = size;
	end
	if t.a ~= a then
		t:SetAlpha(a);
		t.a = a;
	end
	if not t.x or abs(t.x - x) > 0.33 or abs(t.y - y) > 0.33 then
		t:ClearAllPoints();
		t:SetPoint("BOTTOM", canvas, "BOTTOMLEFT", x, y);
		t.x, t.y = x, y;
	end
	if not t.on then
		t:Show();
		t.on = true;
	end
end
D.icons = icons;

-- A world point on the screen (UIParent units), when it is on it.
function D.Screen(x, y, z)
	if type(AZS_ProjectWorldPoint) ~= "function" then
		return nil;
	end
	local sx, sy, _, _, onScreen = AZS_ProjectWorldPoint(x, y, z);
	if sx and onScreen ~= false then
		return sx, sy;
	end
	return nil;
end

-- ─── a frame's drawing ───────────────────────────────────────────────────────────────────────

local timing = { sum = 0, n = 0, most = 0 };
D.timing = timing;

local function Ms()
	if debugprofilestop then
		local ok, ms = pcall(debugprofilestop);
		if ok and type(ms) == "number" then
			return ms;
		end
	end
	return GetTime() * 1000;
end

function D.Begin()
	D.startMs = Ms();
	frameNo = frameNo + 1;
	D.calls, D.kept, D.laid = 0, 0, 0;
	G, MARGIN = nil, 50;
	screenW, screenH = UIParent:GetWidth() or 1024, UIParent:GetHeight() or 768;
	D.count = 0;
end

-- Hides whatever wasn't drawn this frame.
function D.Finish()
	FinishGroups();
	for _, pl in pairs(pools) do
		for i = pl.used + 1, pl.shown do
			local t = pl.list[i];
			if t and t.on then
				t:Hide();
				t.on = false;
				D.calls = D.calls + 1;
			end
		end
		pl.shown = pl.used;
		pl.used = 0;
	end
	for i = labels.used + 1, labels.shown do
		local fs = labels.list[i];
		if fs and fs.on then
			fs:Hide();
			fs.on = false;
		end
	end
	labels.shown = labels.used;
	labels.used = 0;
	for i = icons.used + 1, icons.shown do
		local t = icons.list[i];
		if t and t.on then
			t:Hide();
			t.on = false;
		end
	end
	icons.shown = icons.used;
	icons.used = 0;
	if D.startMs then
		local ms = Ms() - D.startMs;
		D.startMs = nil;
		if ms >= 0 and ms < 1000 then
			timing.sum, timing.n = timing.sum + ms, timing.n + 1;
			timing.calls = (timing.calls or 0) + D.calls;
			timing.pieces = (timing.pieces or 0) + D.count;
			if ms > timing.most then
				timing.most = ms;
			end
		end
	end
end
