-- LairWatch: per-map video settings. Any of the game's live video settings (the Video window's
-- Atmosphere, Light & Shadow, Screen & Effects, Advanced Lighting and Art Style tabs, the azs*
-- CVars, plus the stock Brightness) can be set for one map. On that map LairWatch writes them with
-- SetCVar, as the game's own window does; on a map with none of its own, your own settings come back.
--
--   * A map's settings keep only what you changed for it; the rest stays your own.
--   * Your own value of each setting a map changes is kept (LairWatchDB.video.base) until you leave
--     that map, so a reload or a logout on the map doesn't lose it.
--   * A setting you change yourself in the game's Video window while on such a map is yours: leaving
--     the map keeps it rather than putting back the old value.
--   * The map: the game's AZSZONE line (its zone key), the hub its own map.
-- Only settings that take hold at once are here: nothing that needs a restart (the Models tab) and
-- nothing that only sets how fast the game draws (the Performance tab).

LairWatch = LairWatch or {};
local LW = LairWatch;
local V = {};
LW.video = V;
local floor, max, min = math.floor, math.max, math.min;
local getn = table.getn;

-- Formats as the game's Video window shows them.
local function Percent(v) return string.format("%d%%", floor(v * 100 + 0.5)); end
local function Times(v) return string.format("x%.1f", v); end
local function Yards(v) return string.format("%.1f yd", v); end
local function Cast(v)
	if v < -0.025 then
		return "Warm " .. Percent(-v);
	elseif v > 0.025 then
		return "Cold " .. Percent(v);
	end
	return "Neutral";
end
local function Hour(v)
	if v < 0 then
		return "Server";
	end
	local h = floor(v);
	return string.format("%02d:%02d", h, floor((v - h) * 60 + 0.5));
end
local function Named(names, first)
	return function(v) return names[floor(v + 0.5) - first + 1] or tostring(v); end
end
local function OnOff(v) return v >= 0.5 and "On" or "Off"; end

-- Each setting: its CVar, label, range and step (a switch: 0 to 1 by 1), its format, the game's
-- default and its section. Ranges and defaults are the game's own (AzerothSurvivors Graphics.lua).
V.SETTINGS = {
	{ "Light", "azsTimeOfDay", "Time of Day", -1, 23.5, 0.5, Hour, -1 },
	{ "Light", "gamma", "Brightness", 0.5, 1.5, 0.05, Percent, 1, "Full screen only: in a window the game uses your desktop's brightness." },
	{ "Light", "azsDarkness", "Darkness", 0, 0.8, 0.05, Percent, 0.2 },
	{ "Light", "azsNightDarkness", "Night Darkness", 0, 0.8, 0.05, Percent, 0.15 },
	{ "Light", "azsTint", "Color", -1, 1, 0.1, Cast, 0.3 },
	{ "Fog and Glow", "azsFog", "Fog", 1, 10, 0.5, Times, 6.5 },
	{ "Fog and Glow", "azsGroundFog", "Ground Mist", 0, 1, 0.05, Percent, 0.6 },
	{ "Fog and Glow", "azsGlow", "Glow", 0, 3, 0.1, Percent, 1.5 },
	{ "Fog and Glow", "azsWorldRim", "Ghostly Plants", 0, 1, 0.05, Percent, 0.05 },
	{ "Fog and Glow", "azsFogView", "Shorter View in Fog", 0, 1, 1, OnOff, 1 },
	{ "Fog and Glow", "azsEventEffects", "Event Effects", 0, 1, 1, OnOff, 1 },
	{ "Screen", "azsVignette", "Vignette", 0, 1, 0.05, Percent, 0.35 },
	{ "Screen", "azsContrast", "Contrast", 0.5, 1.5, 0.05, Percent, 1.15 },
	{ "Screen", "azsSaturation", "Saturation", 0, 2, 0.05, Percent, 0.8 },
	{ "Screen", "azsSharpen", "Sharpen", 0, 1, 0.05, Percent, 0.5 },
	{ "Screen", "azsLightning", "Lightning in Storms", 0, 1, 1, OnOff, 1 },
	{ "Effects", "azsSpellLight", "Spell Light", 0, 2, 0.1, Percent, 0.1 },
	{ "Effects", "azsRimLight", "Enemy Outline", 0, 1, 0.05, Percent, 0.5 },
	{ "Effects", "azsSelfRim", "Your Outline", 0, 1, 0.05, Percent, 0.1 },
	{ "Effects", "azsChestRim", "Chest Outline", 0, 1, 0.05, Percent, 0.4 },
	{ "Effects", "azsMotes", "Fireflies", 0, 2, 0.1, Percent, 0.7 },
	{ "Effects", "azsBossMood", "Boss Atmosphere", 0, 1, 0.05, Percent, 0.8 },
	{ "Shadows", "azsShadowSkew", "Shadow Length", 0, 1, 0.05, Percent, 0.6 },
	{ "Shadows", "azsShadowDarkness", "Shadow Darkness", 0, 1, 0.05, Percent, 0.65 },
	{ "Shadows", "azsSoftShadows", "Soft Shadows", 0, 1, 1, OnOff, 1 },
	{ "Light and Color", "azsHeroLight", "Hero Light", 0, 2, 0.1, Percent, 0.6 },
	{ "Light and Color", "azsMissileLight", "Projectile Light", 0, 2, 0.1, Percent, 1 },
	{ "Light and Color", "azsSpellBloom", "Spell Glow", 0, 1, 0.05, Percent, 0.5 },
	{ "Light and Color", "azsHighlightRolloff", "Soft Highlights", 0, 1, 0.05, Percent, 0.6 },
	{ "Light and Color", "azsSplitTone", "Color Grade", 0, 1, 0.05, Percent, 0.35 },
	{ "Depth, Water and Sky", "azsAO", "Ambient Occlusion", 0, 1, 0.05, Percent, 0 },
	{ "Depth, Water and Sky", "azsAORadius", "Occlusion Radius", 0.5, 3, 0.1, Yards, 1 },
	{ "Depth, Water and Sky", "azsWaterQuality", "Water Quality", 0, 4, 1, Named({ "Classic", "Basic", "Full", "High", "Forever" }, 0), 0 },
	{ "Depth, Water and Sky", "azsCloudShadows", "Cloud Shadows", 0, 1, 0.05, Percent, 0 },
	{ "Fog layer", "azsFogForever", "Forever Fog", 0, 1, 1, OnOff, 0 },
	{ "Fog layer", "azsFogLayer", "Fog Layer", 0, 1, 0.05, Percent, 0.35 },
	{ "Fog layer", "azsFogLayerHeight", "Layer Height", 1, 40, 1, Yards, 4 },
	{ "Fog layer", "azsFogGlow", "Fog Glow", 0, 3, 0.1, Percent, 1 },
	{ "Fog layer", "azsFogSunGlow", "Sun Glow", 0, 3, 0.1, Percent, 1 },
	{ "Fog layer", "azsVolumetric", "Volumetric Fog", 0, 1, 0.05, Percent, 0 },
	{ "Fog layer", "azsVolumetricQuality", "Volumetric Quality", 1, 3, 1, Named({ "Low", "Medium", "High" }, 1), 1 },
	{ "Art style", "azsInk", "Ink Outlines", 0, 1, 0.05, Percent, 0 },
	{ "Art style", "azsPaint", "Painted Look", 0, 1, 0.05, Percent, 0 },
	{ "Art style", "azsComic", "Comic Shading", 0, 1, 0.05, Percent, 0 },
	{ "Art style", "azsSoftParticles", "Soft Particles", 0, 1, 0.05, Percent, 0 },
	{ "Art style", "azsHeatShimmer", "Heat Shimmer", 0, 1, 0.05, Percent, 0 },
	{ "Art style", "azsGroundDetail", "Ground Detail", 0, 1, 0.05, Percent, 0 },
	{ "Art style", "azsPixelLights", "Sharp Spell Light", 0, 1, 1, OnOff, 0 },
};
V.BY_CVAR = {};
for i = 1, getn(V.SETTINGS) do
	local s = V.SETTINGS[i];
	V.BY_CVAR[s[2]] = { section = s[1], cvar = s[2], label = s[3], lo = s[4], hi = s[5], step = s[6], fmt = s[7], default = s[8], tip = s[9] };
end

local function DB()
	local _, db = LW.Settings();
	if not db then
		return nil;
	end
	local d = type(db.video) == "table" and db.video or {};
	db.video = d;
	d.maps = type(d.maps) == "table" and d.maps or {};
	d.base = type(d.base) == "table" and d.base or {};
	d.applied = type(d.applied) == "table" and d.applied or {};
	if d.on == nil then
		d.on = true;
	end
	return d;
end
V.DB = DB;

local function Get(cvar)
	if type(GetCVar) ~= "function" then
		return nil;
	end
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
-- A value as a CVar takes it ("1", "0.35", "-1").
local function Str(v)
	v = tonumber(v) or 0;
	local s = string.format("%.2f", v);
	s = string.gsub(s, "0+$", "");
	s = string.gsub(s, "%.$", "");
	if s == "-0" then
		s = "0";
	end
	return s;
end
V.Str = Str;
local function Same(a, b)
	a, b = tonumber(a), tonumber(b);
	return a ~= nil and b ~= nil and math.abs(a - b) < 0.001;
end

-- Whether the game has the setting at all (a client without it is left alone).
function V.Has(cvar)
	return Get(cvar) ~= nil;
end

-- The map you're on: the game's zone key, "hub" in the hub, nil before the game says.
function V.Here()
	local z = type(AZS_ZONE) == "table" and AZS_ZONE or nil;
	if not z then
		return nil;
	end
	if tostring(z.hub) == "1" then
		return "hub";
	end
	if z.zone and z.zone ~= "" then
		return tostring(z.zone);
	end
	return nil;
end

-- A map's name: the game's list, the name the game gave the map you're on, else its key.
local names;
function V.Name(key)
	if not key then
		return "No map yet";
	end
	if key == "hub" then
		return "Hub";
	end
	if not names then
		names = {};
		for _, m in ipairs(LW.MAP_DATA or {}) do
			names[m.key] = m.name;
		end
	end
	local d = DB();
	local z = type(AZS_ZONE) == "table" and AZS_ZONE or {};
	return names[key] or (z.zone == key and z.zname) or (d and d.names and d.names[key]) or key;
end

-- The maps to pick from: the hub, every map in the game's list, then any other map with settings
-- of its own (a newer one), and the one you're on.
function V.Maps()
	local out, seen = {}, {};
	local function Add(k)
		if k and not seen[k] then
			seen[k] = true;
			table.insert(out, k);
		end
	end
	Add("hub");
	for _, m in ipairs(LW.MAP_DATA or {}) do
		Add(m.key);
	end
	local d = DB();
	local extra = {};
	for k in pairs(d and d.maps or {}) do
		if not seen[k] then
			table.insert(extra, k);
		end
	end
	table.sort(extra);
	for i = 1, getn(extra) do
		Add(extra[i]);
	end
	Add(V.Here());
	return out;
end

-- Your own value of a setting: the one kept while a map has changed it, else what the game has now.
function V.Yours(cvar)
	local d = DB();
	if d and d.applied[cvar] ~= nil and d.base[cvar] ~= nil then
		return tonumber(d.base[cvar]);
	end
	local v = tonumber(Get(cvar));
	if v == nil then
		local s = V.BY_CVAR[cvar];
		return s and s.default;
	end
	return v;
end

-- A map's value of a setting, or nil when the map leaves it to you.
function V.MapValue(key, cvar)
	local d = DB();
	local m = d and key and d.maps[key];
	return m and tonumber(m[cvar]);
end
-- What the setting is on that map: its own value, else yours.
function V.Value(key, cvar)
	local v = V.MapValue(key, cvar);
	if v ~= nil then
		return v;
	end
	return V.Yours(cvar);
end

-- Keeps the game's name for the map you're on, so the settings page can name a map the list lacks
-- after you've left it.
local function NoteName(key)
	local z = type(AZS_ZONE) == "table" and AZS_ZONE or {};
	local d = DB();
	if d and key ~= "hub" and z.zone == key and z.zname and not (names and names[key]) then
		d.names = d.names or {};
		d.names[key] = tostring(z.zname);
	end
end

-- Sets a map's value (nil, or your own value, leaves it to you again), and writes it at once when
-- you're on that map.
function V.SetValue(key, cvar, v)
	local d = DB();
	local s = V.BY_CVAR[cvar];
	if not (d and key and s) then
		return;
	end
	if v ~= nil then
		v = max(s.lo, min(s.hi, tonumber(v) or s.lo));
		if Same(v, V.Yours(cvar)) then
			v = nil;
		end
	end
	local m = d.maps[key] or {};
	m[cvar] = v ~= nil and Str(v) or nil;
	d.maps[key] = next(m) and m or nil;
	V.Apply();
end

-- How many settings a map changes.
function V.Count(key)
	local d = DB();
	local n = 0;
	for _ in pairs(d and key and d.maps[key] or {}) do
		n = n + 1;
	end
	return n;
end

-- A map's settings back to yours.
function V.Clear(key)
	local d = DB();
	if d and key then
		d.maps[key] = nil;
		V.Apply();
	end
end

-- Writes what the map you're on wants and puts back your own values of what it doesn't.
function V.Apply()
	local d = DB();
	if not d then
		return;
	end
	local here = V.Here();
	V.here = here;
	if here then
		V.Name(here);
		NoteName(here);
	end
	local want = (d.on and here and d.maps[here]) or {};
	-- first what this map no longer changes: yours back, unless you changed it yourself meanwhile
	for cvar, set in pairs(d.applied) do
		if want[cvar] == nil then
			local now = Get(cvar);
			if now ~= nil and Same(now, set) and d.base[cvar] ~= nil then
				Set(cvar, d.base[cvar]);
			end
			d.applied[cvar], d.base[cvar] = nil, nil;
		end
	end
	for cvar, v in pairs(want) do
		local now = Get(cvar);
		if now ~= nil and V.BY_CVAR[cvar] then
			if d.applied[cvar] == nil then
				d.base[cvar] = now;
			elseif not Same(now, d.applied[cvar]) then
				-- you moved it yourself on this map: that is your own value now
				d.base[cvar] = now;
			end
			if not Same(now, v) then
				Set(cvar, v);
			end
			d.applied[cvar] = v;
		end
	end
end

-- Turns the whole thing on or off (off: every setting back to yours).
function V.SetOn(on)
	local d = DB();
	if d then
		d.on = on and true or false;
		V.Apply();
	end
end

-- A change of map: the AZSZONE line, and a look twice a second for anything it missed.
local frame = CreateFrame("Frame");
local acc, started = 0, false;
frame:SetScript("OnUpdate", function(_, elapsed)
	acc = acc + (elapsed or 0);
	if acc < 0.5 then
		return;
	end
	acc = 0;
	if not LW.Settings() then
		return;
	end
	if not started then
		started = true;
		if type(AZS) == "table" and type(AZS.On) == "function" then
			pcall(AZS.On, "AZSZONE", function()
				if V.Here() ~= V.here then
					V.Apply();
				end
			end);
		end
		V.Apply();
		return;
	end
	if V.Here() ~= V.here then
		V.Apply();
	end
end);

function V.Status(print)
	local d = DB();
	if not d then
		return;
	end
	local here = V.Here();
	local n = 0;
	for _ in pairs(d.maps) do
		n = n + 1;
	end
	print(string.format("per-map video %s; %d map%s with settings of their own; here: %s (%d setting%s of its own).",
		d.on and "on" or "off", n, n == 1 and "" or "s", V.Name(here), V.Count(here), V.Count(here) == 1 and "" or "s"));
end
