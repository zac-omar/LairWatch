-- LairWatch: a sound of your own for any skill, played as it goes off.
--
-- You put sound files (.ogg, .mp3 or .wav) in Interface\AddOns\LairWatch\Sounds and type a file's
-- name by a skill on the Sounds page (or several, split by commas: one at random each time, never
-- the same one twice in a row). It plays with PlaySoundFile (as the game's own addons play
-- their horns and music) the moment the skill goes off:
--   * its first hit or heal in the game's combat text feed (AZS_GetCombatTextEvents), matched by the
--     spell id the spell list gives for it or by its name; a damage-over-time tick is no cast;
--   * for a skill with no hit or heal to go by (a buff, a summon, a shield), its cooldown starting
--     again in the spell list (AZS_SPELLS), a little later as that line comes.
-- An addon can't mute the skill's own sound: both play. Nothing runs while no sound is set (its
-- frame is hidden, so it has no OnUpdate).

LairWatch = LairWatch or {};
local LW = LairWatch;
local SND = {};
LW.Sounds = SND;

local getn = table.getn;
local max, min, floor, abs = math.max, math.min, math.floor, math.abs;

SND.FOLDER = "Interface\\AddOns\\LairWatch\\Sounds\\";
SND.CHANNELS = { "Master", "SFX", "Ambience", "Music" };

-- ─── saved: LairWatchDB.sounds = { on, channel, gap, files = { [skill key] = file } } ──────────

local function DB()
	LairWatchDB = LairWatchDB or {};
	local s = LairWatchDB.sounds;
	if type(s) ~= "table" then
		s = {};
		LairWatchDB.sounds = s;
	end
	if s.on == nil then
		s.on = true;
	end
	local okChannel = false;
	for i = 1, getn(SND.CHANNELS) do
		okChannel = okChannel or s.channel == SND.CHANNELS[i];
	end
	if not okChannel then
		s.channel = "Master";
	end
	s.gap = tonumber(s.gap) or 0.1;
	if type(s.files) ~= "table" then
		s.files = {};
	end
	return s;
end
SND.DB = DB;

local function Norm(s)
	return string.lower((string.gsub(tostring(s or ""), "[^%w]", "")));
end

local function Trim(s)
	return (string.gsub(tostring(s or ""), "^%s*(.-)%s*$", "%1"));
end

-- ─── every class's skills: the game's own list when it's there, else the copy in SoundData.lua ──

-- { key, name, icon } each, for `class` (a client token: WARRIOR...).
function SND.Skills(class)
	local gen = type(AZS_GEN) == "table" and type(AZS_GEN.spells) == "table" and AZS_GEN.spells[class];
	if type(gen) == "table" and getn(gen) > 0 then
		local list = SND.cache and SND.cache[class];
		if not list or list.from ~= gen then
			SND.cache = SND.cache or {};
			list = { from = gen };
			for i = 1, getn(gen) do
				local s = gen[i];
				if type(s) == "table" and s.key then
					table.insert(list, { tostring(s.key), tostring(s.name or s.key), s.icon });
				end
			end
			SND.cache[class] = list;
		end
		return list;
	end
	return (LW.SKILLS and LW.SKILLS[class]) or {};
end

-- A skill's name by its key (any class).
local function NameOf(key)
	for class in pairs(LW.SKILLS or {}) do
		local list = SND.Skills(class);
		for i = 1, getn(list) do
			if list[i][1] == key then
				return list[i][2];
			end
		end
	end
	return key;
end
SND.NameOf = NameOf;

-- ─── playing ─────────────────────────────────────────────────────────────────────────────────

-- A file's path: a bare name is in LairWatch's Sounds folder; one with a folder in it is taken as
-- written (a game sound, Sound\Spells\...).
function SND.Path(file)
	file = Trim(file);
	if file == "" then
		return nil;
	end
	if string.find(file, "[\\/]") then
		return (string.gsub(file, "/", "\\"));
	end
	return SND.FOLDER .. file;
end

-- The file names in what was typed by a skill: several, split by commas (or ; or |).
function SND.Files(text)
	local out = {};
	for part in string.gmatch(tostring(text or ""), "[^,;|]+") do
		part = Trim(part);
		if part ~= "" then
			table.insert(out, part);
		end
	end
	return out;
end

local lastAny = -1000;
local lastPick = {};  -- key -> the file it played last (not the same twice in a row)
SND.lastPick = lastPick;

-- One of a skill's files, at random; with several, never the one it played last.
function SND.Pick(key, text)
	local list = SND.Files(text);
	local n = getn(list);
	if n == 0 then
		return nil;
	end
	local i = 1;
	if n > 1 then
		local was;
		for j = 1, n do
			if list[j] == lastPick[key] then
				was = j;
			end
		end
		if was then
			i = math.random(1, n - 1);
			if i >= was then
				i = i + 1;
			end
		else
			i = math.random(1, n);
		end
	end
	lastPick[key] = list[i];
	return list[i];
end

-- Plays a skill's sound (one of its files, or of `text`); true if PlaySoundFile took it.
function SND.Play(key, text, test)
	local db = DB();
	if type(PlaySoundFile) ~= "function" then
		return false;
	end
	local now = GetTime();
	if not test and now - lastAny < db.gap then
		return false;
	end
	local path = SND.Path(SND.Pick(key, text or db.files[key]));
	if not path then
		return false;
	end
	lastAny = now;
	local ok, played = pcall(PlaySoundFile, path, db.channel);
	SND.last = { key = key, path = path, at = now, ok = ok and played ~= false };
	return ok and played ~= false;
end

-- ─── when a skill goes off ───────────────────────────────────────────────────────────────────

local byName, byId = {}, {};  -- the skills with a sound: Norm(name) -> key; spell id -> key
local played = {};            -- key -> when its sound last played (a cast)
local hitSeen = {};           -- key -> when the feed last showed its hit (then only hits count)
local lineLeft, lineMax = {}, {};
local lastLine, cursor;
SND.played, SND.hitSeen = played, hitSeen;

-- Once a cast: not again until most of its cooldown has gone (a spell's several hits, its line).
local function Cast(key, at, now)
	local mx = lineMax[key] or 0;
	local p = played[key];
	if p and at - p < max(0.4, 0.6 * mx) then
		return;
	end
	played[key] = at;
	if now - at < 1 then
		SND.Play(key);
	end
end
SND.Cast = Cast;

local function ReadLine(now)
	local stamp = AZS_SPELLS_AT or AZS_SPELLS_UPDATED;
	if not stamp or stamp == lastLine then
		return;
	end
	lastLine = stamp;
	local files = DB().files;
	local list = type(AZS_SPELLS) == "table" and AZS_SPELLS or {};
	local TL = LW.tele;
	for i = 1, getn(list) do
		local e = list[i];
		local key = e.key and tostring(e.key);
		local cd, mx = tonumber(e.cd), tonumber(e.cdmax);
		if key and files[key] then
			if e.spell and tonumber(e.spell) then
				byId[tonumber(e.spell)] = key;
			end
			if cd and mx and mx > 0 then
				-- time left (the usual) unless the telegraphs' tracker found this one counts up
				local c = TL and TL.cds and TL.cds[key];
				local left = (c and c.up and c.down and c.up > c.down + 3) and mx - cd or cd;
				local before = lineLeft[key];
				if before and left > before + 0.25 and left >= 0.5 * mx then
					local t = hitSeen[key];
					if not (t and now - t < 90) then
						Cast(key, now, now);
					end
				end
				lineLeft[key], lineMax[key] = left, mx;
			end
		end
	end
end

local function ReadFeed(now)
	if type(AZS_GetCombatTextEvents) ~= "function" then
		return;
	end
	for _ = 1, 4 do
		local ok, r = pcall(AZS_GetCombatTextEvents, cursor, 256);
		if not ok or type(r) ~= "table" then
			return;
		end
		if r.cursor ~= nil then
			cursor = r.cursor;
		end
		local evs = r.events;
		if type(evs) == "table" then
			for i = 1, getn(evs) do
				local e = evs[i];
				if (e.kind == "damage" or e.kind == "heal") and not e.periodic then
					local key = (e.spellId and byId[tonumber(e.spellId)]) or (e.abilityName and byName[Norm(e.abilityName)]);
					local at = tonumber(e.at) or now;
					if key and now - at < 1 then
						hitSeen[key] = now;
						Cast(key, min(at, now), now);
					end
				end
			end
		end
		if not r.hasMore then
			return;
		end
	end
end

local frame = CreateFrame("Frame");
frame:Hide();
frame:SetScript("OnUpdate", function()
	local now = GetTime();
	ReadLine(now);
	ReadFeed(now);
end);
SND.frame = frame;

-- After any change: which skills have a sound, and whether to listen at all.
function SND.Refresh()
	local db = DB();
	for k in pairs(byName) do
		byName[k] = nil;
	end
	local any = false;
	for key, file in pairs(db.files) do
		if getn(SND.Files(file)) == 0 then
			db.files[key] = nil;
		else
			any = true;
			byName[Norm(NameOf(key))] = key;
		end
	end
	for id, key in pairs(byId) do
		if not db.files[key] then
			byId[id] = nil;
		end
	end
	local cfg = LW.Settings and LW.Settings();
	local on = any and db.on and not (cfg and cfg.enabled == false);
	if on and not frame:IsShown() then
		-- the hits and the line up to now are old news
		cursor, lastLine = nil, AZS_SPELLS_AT or AZS_SPELLS_UPDATED;
		if type(AZS_GetCombatTextEvents) == "function" then
			local ok, r = pcall(AZS_GetCombatTextEvents, nil, 256);
			cursor = ok and type(r) == "table" and r.cursor or nil;
		end
		frame:Show();
	elseif not on and frame:IsShown() then
		frame:Hide();
	end
	SND.listening = on and true or false;
end

-- Whether your hero has the skill now (the spell list).
function SND.Owned(key)
	local list = type(AZS_SPELLS) == "table" and AZS_SPELLS or {};
	for i = 1, getn(list) do
		if list[i].key == key and (tonumber(list[i].rank) or 1) > 0 then
			return true;
		end
	end
	return false;
end

-- A skill's sound file (nil: none).
function SND.Get(key)
	return DB().files[key];
end

-- `text`: a file name, or several split by commas.
function SND.Set(key, text)
	local list = SND.Files(text);
	DB().files[key] = getn(list) > 0 and table.concat(list, ", ") or nil;
	SND.Refresh();
end

function SND.Count()
	local n = 0;
	for _ in pairs(DB().files) do
		n = n + 1;
	end
	return n;
end

function SND.ClearAll()
	local db = DB();
	for k in pairs(db.files) do
		db.files[k] = nil;
	end
	SND.Refresh();
end

-- /lairs sound status
function SND.Status(print)
	local db = DB();
	print(string.format("sounds: %d skills with a sound, %s, channel %s, %.1f s apart at least%s.", SND.Count(),
		db.on and "on" or "off", db.channel, db.gap, SND.listening and "" or " (not listening)"));
	for key, file in pairs(db.files) do
		local list, paths = SND.Files(file), {};
		for i = 1, getn(list) do
			table.insert(paths, SND.Path(list[i]));
		end
		print(string.format("  %s: %s%s", NameOf(key), table.concat(paths, ", "), getn(list) > 1 and " (one at random)" or ""));
	end
	if SND.last then
		print(string.format("  last played: %s (%s)%s", SND.last.path, NameOf(SND.last.key or "?"),
			SND.last.ok and "" or ", the game didn't take it"));
	end
end
