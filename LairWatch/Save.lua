-- LairWatch: its two saved files, and what keeps both of them files the game can load.
--
-- The settings, the best times and the map spots are in the account's saved file (LairWatchDB). Since
-- 1.35.10 the damage log's runs (Collect.lua) are in the character's own (LairWatchLogsDB), a file apart.
-- Before, they shared the account's. The game loads a saved file as one piece of Lua: with more than
-- 262,143 different texts and numbers in it, or a number that isn't one (1.#INF, -1.#IND), none of it
-- loads and Lair Watch starts from its defaults. Fifty recorded runs could reach that. What keeps it
-- from happening:
--
--   * The runs aren't with the settings (SV.Attach moves the ones an earlier version kept there, to the
--     first character that logs in).
--   * There are never more than SV.MAX_RUNS runs, whatever the setting says.
--   * Old runs hold less. Past the newest few (the setting "For the newest"), a run loses what only
--     its hit by hit log needs (SV.DETAIL; the damage log page shows none of it but the journal), its
--     timeline is rounded, and in the newest ones the long lists are joined into one text each.
--   * Each file is measured (SV.Fit) as you log in and out, over loading screens and before every save:
--     past SV.MAX_VALUES or SV.MAX_BYTES the hit by hit logs go first, oldest first, then the oldest
--     runs. Never a setting, a best time or a map spot. Numbers that aren't numbers are taken out.
--   * The settings, best times and spots are kept again beside the runs (LairWatchBackup, in each
--     character's file, measured with them): the last logout's, an earlier day's, and the ones from before
--     a reset or before the settings started over. When the account's file can't be read (a crash or a
--     power cut as it was written), they come back by themselves; /lairs restore brings any of them back.
--   * Nothing here or in the damage log can change a setting: the settings are looked at again after
--     every step on the runs, and put right from before it if anything differs (SV.Guarded).

LairWatch = LairWatch or {};
local LW = LairWatch;
local SV = {};
LW.saved = SV;

local floor, max, min, abs, huge = math.floor, math.max, math.min, math.abs, math.huge;
local getn = table.getn;

SV.LIMIT = 262143;       -- what Lua 5.1 takes in one file
SV.MAX_RUNS = 20;        -- the most recorded runs kept, whatever the setting says
SV.MAX_DETAIL = 20;      -- the most of them with their hit by hit log
SV.MAX_VALUES = 150000;  -- what Lair Watch lets a file hold: the rest is room for the run going on
SV.MAX_BYTES = 20000000; -- and its size, about
SV.MAX_LEARNED = 20000;  -- the enemies' health learned on the way (by minute and difficulty): learned again past this
-- What only a run's hit by hit log needs, kept for the newest runs.
SV.DETAIL = { "lines", "hits", "dict", "auras", "foeCasts", "probe", "buildlog" };
-- What else a run can lose before it is dropped whole (a single run of many hours).
SV.BULK = { "tls", "statlog", "picks", "hands", "gains" };
SV.last = nil;           -- what the last Fit found: { values, bytes, runs, dropped, detail }

-- The settings "Runs kept" and "For the newest" as numbers that can be used: never past the caps above;
-- one that isn't a number from 1 up counts as not set.
local function Whole(v, cap, unset)
	v = tonumber(v);
	if not v or not (v >= 1) then
		return unset;
	end
	return v >= cap and cap or floor(v);
end
function SV.RunsKept(v)
	return Whole(v, SV.MAX_RUNS, SV.MAX_RUNS);
end
function SV.DetailKept(v)
	return Whole(v, SV.MAX_DETAIL, 5);
end

-- ─── the settings, apart from the log ─────────────────────────────────────────────────────────

-- What the damage log keeps in the settings' file, in LairWatchDB.dps: nothing else there is its own.
local LOG = { runs = true, plates = true, creatures = true, moved = true, movedTo = true, movedBy = true, split = true };

local function DPS()
	return type(LairWatchDB) == "table" and type(LairWatchDB.dps) == "table" and LairWatchDB.dps or nil;
end

local function Plain(v)
	local t = type(v);
	return t == "string" or t == "boolean" or (t == "number" and v == v and v ~= huge and v ~= -huge);
end

-- A copy of the settings (their top table: depth nil), without the log's own keys and those in `skip`.
local function Copy(v, skip, depth)
	depth = depth or 0;
	if type(v) == "table" then
		if depth > 60 then
			return nil;
		end
		local out = {};
		for k, x in pairs(v) do
			if not (skip and skip[k]) and (type(k) == "string" or type(k) == "number") then
				out[k] = Copy(x, depth == 0 and k == "dps" and LOG or nil, depth + 1);
			end
		end
		return out;
	elseif Plain(v) then
		return v;
	end
	return nil;
end

-- Makes `dst` hold again exactly what `src`, a copy of it, holds; its tables stay the same tables.
local function PutRight(dst, src, skip, depth)
	local n, gone = 0, nil;
	for k, v in pairs(src) do
		if type(v) == "table" and type(dst[k]) == "table" then
			n = n + PutRight(dst[k], v, depth == 0 and k == "dps" and LOG or nil, depth + 1);
		elseif dst[k] ~= v then
			dst[k] = Copy(v, nil, 1);
			n = n + 1;
		end
	end
	for k, v in pairs(dst) do
		if src[k] == nil and not (skip and skip[k]) and (type(k) == "string" or type(k) == "number") and (type(v) == "table" or Plain(v)) then
			gone = gone or {};
			gone[getn(gone) + 1] = k;
		end
	end
	for _, k in ipairs(gone or {}) do
		dst[k] = nil;
		n = n + 1;
	end
	return n;
end

-- Runs a step of the log's, and whatever it did or failed at, leaves every setting as it was before.
function SV.Guarded(step, ...)
	local before = type(LairWatchDB) == "table" and Copy(LairWatchDB) or nil;
	local inside = SV.guarding;
	SV.guarding = true;
	local ok, res = pcall(step, ...);
	SV.guarding = inside;
	if not ok then
		SV.error = tostring(res);
	end
	if before then
		if type(LairWatchDB) ~= "table" then
			LairWatchDB = before;
			SV.mended = (SV.mended or 0) + 1;
		else
			SV.mended = (SV.mended or 0) + PutRight(LairWatchDB, before, nil, 0);
		end
	end
	return ok and res or nil, ok;
end

-- ─── the runs' own file ───────────────────────────────────────────────────────────────────────

SV.attached = nil;       -- the table that has taken the runs over (LairWatchLogsDB, once SV.Attach has gone through)
SV.moving = false;       -- the runs came over from the account's file in this session (kept there too until
                         -- they're seen to have loaded from the character's)

-- The table that holds this character's runs: runs, oldest first; plates and creatures, the enemies'
-- health learned on the way.
function SV.Logs()
	local t = LairWatchLogsDB;
	if type(t) ~= "table" then
		t = { v = 1 };
		LairWatchLogsDB = t;
	end
	for _, k in ipairs({ "runs", "plates", "creatures" }) do
		if type(t[k]) ~= "table" then
			t[k] = {};
		end
	end
	return t;
end

-- This character, as the account's file names it (nil when the client doesn't say yet).
local function Me()
	local name = type(UnitName) == "function" and UnitName("player");
	if type(name) ~= "string" or name == "" or name == UNKNOWNOBJECT then
		return nil;
	end
	return name .. "-" .. tostring(type(GetRealmName) == "function" and GetRealmName() or "");
end

-- The newer of two records of the same run: the longer one, else the one with more damage.
local function Longer(a, b)
	local sa, sb = tonumber(a.secs) or 0, tonumber(b.secs) or 0;
	if sa ~= sb then
		return sa > sb;
	end
	return (tonumber(a.dmg) or 0) > (tonumber(b.dmg) or 0);
end

-- Puts the runs of `from` that `into` lacks (or has shorter) among its own, in their order. How many.
local function Merge(into, from)
	local at, n = {}, 0;
	for i, r in ipairs(into) do
		if type(r) == "table" and r.id ~= nil then
			at[r.id] = i;
		end
	end
	for _, r in pairs(from) do
		if type(r) == "table" then
			local i = r.id ~= nil and at[r.id];
			if not i then
				into[getn(into) + 1] = r;
				if r.id ~= nil then
					at[r.id] = getn(into);
				end
				n = n + 1;
			elseif into[i] ~= r and Longer(r, into[i]) then
				into[i] = r;
				n = n + 1;
			end
		end
	end
	if n > 0 then
		local place = {};
		for i, r in ipairs(into) do
			place[r] = i;
		end
		table.sort(into, function(a, b)
			local wa, wb = tonumber(a.when) or 0, tonumber(b.when) or 0;
			if wa ~= wb then
				return wa < wb;
			end
			return place[a] < place[b];
		end);
	end
	return n;
end

-- Both files are read: runs still in the account's (an earlier version's) come over to the first
-- character that logs in, and stay there as well through this session's save; they leave it at that
-- character's next login, once its file is seen to hold them (the same mark in both). So a crash between
-- the two saves loses nothing, and neither does a character's file the game wouldn't load. After going
-- back to an earlier version, the runs it recorded come over the same way.
local function Attach()
	local d, me = DPS(), Me();
	local there = type(LairWatchLogsDB) == "table";
	local logs = SV.Logs();
	SV.moving, SV.unread = false, false;
	if not d then
		SV.attached = logs;
		return;
	end
	for _, k in ipairs({ "plates", "creatures" }) do
		if type(d[k]) == "table" and not next(logs[k]) then
			logs[k] = d[k];
		end
		d[k] = nil;
	end
	-- (runs on their way to another character are that one's)
	local other = d.movedBy and me and d.movedBy ~= me;
	if type(d.runs) == "table" and next(d.runs) and not other then
		local new = {};
		if d.moved and logs.moved == d.moved then
			-- they were written to both files: only what an earlier version added since is still to come
			local have, last = {}, tonumber(d.movedTo) or 0;
			for _, r in pairs(logs.runs) do
				if type(r) == "table" and r.id ~= nil then
					have[r.id] = r;
				end
			end
			for _, r in pairs(d.runs) do
				if type(r) == "table" then
					local h = r.id ~= nil and have[r.id];
					if (h and Longer(r, h)) or (not h and (tonumber(r.when) or 0) > last) then
						new[getn(new) + 1] = r;
					end
				end
			end
		else
			new = d.runs;
		end
		SV.moving = Merge(logs.runs, new) > 0;
	end
	if not SV.moving and not other then
		d.runs, d.moved, d.movedTo, d.movedBy = nil, nil, nil, nil;
	end
	-- this character's file held runs before, and gave nothing now
	SV.unread = not there and not SV.moving and me and type(d.split) == "table" and d.split[me] and true or false;
	SV.attached = logs;
end
-- As the settings load, and once more when the world is there (a client could read the character's file
-- in between); at the save too, should it have failed until then.
function SV.Attach()
	if type(LairWatchDB) == "table" and (not SV.attached or SV.attached ~= LairWatchLogsDB) then
		if LW.collect then
			pcall(LW.collect.Store);
		end
		SV.Guarded(Attach);
	end
end

-- Before any run goes: the best times set in earlier versions take what they still lack (their class,
-- their goblin portals) from the runs that set them. The best times themselves are kept apart from the runs.
function SV.Bests()
	local d = DPS();
	-- (not inside a guarded step: what it fills in would be put back)
	if LW.meter and d and type(d.pb) == "table" and SV.attached and not SV.guarding then
		pcall(LW.meter.PBStore);
		pcall(LW.meter.PortalBackfill);
	end
end

-- ─── measuring ────────────────────────────────────────────────────────────────────────────────

local seen, added, nAdded = {}, {}, 0; -- the texts and numbers met so far; those of the part being measured
local values, bytes = 0, 0;

local function Value(v)
	if not seen[v] then
		seen[v] = true;
		nAdded = nAdded + 1;
		added[nAdded] = v;
		values = values + 1;
	end
end

local function Bad(v)
	return v ~= v or v == huge or v == -huge;
end

-- Counts a table's different texts and numbers (a list's own places aren't written) and about how
-- long it is written out. A number that isn't one is put right on the way: 0 in a list, gone elsewhere
-- (a setting then takes its default).
local function Measure(t, depth)
	local n = 0;
	for i = 1, getn(t) do
		if t[i] == nil then
			break;
		end
		n = i;
	end
	for k, v in pairs(t) do
		local kt, vt = type(k), type(v);
		local item = kt == "number" and k >= 1 and k <= n and k == floor(k);
		if vt == "number" and Bad(v) then
			v = item and 0 or nil;
			t[k], vt = v, type(v);
		end
		if vt == "string" or vt == "number" or vt == "table" or vt == "boolean" then
			bytes = bytes + depth + 4;
			if item then
				bytes = bytes + 10;
			elseif kt == "string" then
				Value(k);
				bytes = bytes + #k + 7;
			elseif kt == "number" then
				Value(k);
				bytes = bytes + 10;
			end
			if vt == "table" then
				bytes = bytes + depth + 4;
				Measure(v, depth + 1);
			elseif vt == "string" then
				Value(v);
				bytes = bytes + #v + 2;
			elseif vt == "number" then
				Value(v);
				bytes = bytes + (v == floor(v) and 6 or 16);
			else
				bytes = bytes + 5;
			end
		end
	end
end

-- One part of the file: true when it fits with what is in already; if not, it is as if never measured.
local function Part(t, depth, must)
	local v0, b0 = values, bytes;
	nAdded = 0;
	Measure(t, depth);
	if must or (values <= SV.MAX_VALUES and bytes <= SV.MAX_BYTES) then
		return true;
	end
	for i = 1, nAdded do
		seen[added[i]] = nil;
	end
	values, bytes = v0, b0;
	return false;
end

local function Begin()
	seen, added, nAdded, values, bytes = {}, {}, 0, 0, 0;
end
local function Done()
	seen, added, nAdded = {}, {}, 0;
	return values, bytes;
end

-- The different texts and numbers in a table, and about its size written out.
function SV.Count(t)
	Begin();
	Measure(t, 1);
	return Done();
end

-- ─── a run made smaller ───────────────────────────────────────────────────────────────────────

local function Join(list)
	local out = {};
	for i = 1, getn(list) do
		out[i] = string.gsub(tostring(list[i]), ";", ",");
	end
	return table.concat(out, ";");
end
local function Split(text)
	local out, n = {}, 0;
	if text ~= "" then
		for s in string.gmatch(text .. ";", "([^;]*);") do
			n = n + 1;
			out[n] = s;
		end
	end
	return out;
end

-- The hit log's lists, each as one text joined by ";": run.auras, run.foeCasts, and in run.dict (v = 2)
-- s and g as they were, n the targets' different names and gn each target's place in n.
function SV.Pack(r)
	for _, k in ipairs({ "auras", "foeCasts" }) do
		if type(r[k]) == "table" then
			r[k] = Join(r[k]);
		end
	end
	local d = r.dict;
	if type(d) == "table" and d.v ~= 2 then
		local names, at, gn = {}, {}, {};
		for i, name in ipairs(type(d.gn) == "table" and d.gn or {}) do
			if not at[name] then
				names[getn(names) + 1] = name;
				at[name] = getn(names);
			end
			gn[i] = at[name];
		end
		r.dict = { v = 2, s = Join(d.s or {}), g = Join(d.g or {}), n = Join(names), gn = Join(gn) };
	end
end

-- The same back into lists (a run carried on after a /reload).
function SV.Unpack(r)
	for _, k in ipairs({ "auras", "foeCasts" }) do
		if type(r[k]) == "string" then
			r[k] = Split(r[k]);
		end
	end
	local d = r.dict;
	if type(d) == "table" and d.v == 2 then
		local names, gn = Split(d.n), Split(d.gn);
		for i = 1, getn(gn) do
			gn[i] = names[tonumber(gn[i])] or "?";
		end
		r.dict = { s = Split(d.s), g = Split(d.g), gn = gn };
	end
end

function SV.DropDetail(r)
	for _, k in ipairs(SV.DETAIL) do
		r[k] = nil;
	end
	-- the picks on their own only where the run has no hands and gains (from 1.31), which hold them too
	if type(r.hands) == "table" and next(r.hands) and type(r.gains) == "table" and next(r.gains) then
		r.picks = nil;
	end
end

-- A finished run's timeline: whole numbers, each skill's to three figures (1,234,567 as 1,230,000), and
-- its picks' times to a hundredth of a second. Runs then share most of their numbers. Its totals, its bosses
-- and its portals stay exactly as recorded.
local function Round(t, figures)
	for i, v in pairs(t) do
		if type(v) == "number" and not Bad(v) then
			local step = 1;
			if figures then
				local a = abs(v);
				while a >= figures do
					a, step = a / 10, step * 10;
				end
			end
			t[i] = floor(v / step + 0.5) * step;
		end
	end
end
function SV.Slim(r)
	if r.slim or not r.done then
		return;
	end
	for _, k in ipairs({ "tl", "tlh" }) do
		if type(r[k]) == "table" then
			Round(r[k]);
		end
	end
	for _, t in pairs(type(r.tls) == "table" and r.tls or {}) do
		if type(t) == "table" then
			Round(t, 1000);
		end
	end
	for _, k in ipairs({ "hands", "gains", "picks", "statlog", "buildlog" }) do
		for _, e in pairs(type(r[k]) == "table" and r[k] or {}) do
			if type(e) == "table" and type(e.t) == "number" and not Bad(e.t) then
				e.t = floor(e.t * 100 + 0.5) / 100;
			end
		end
	end
	r.slim = 1;
end

-- ─── the whole file made to fit ───────────────────────────────────────────────────────────────

-- Parts of a run lifted out while the rest is measured, then put back.
local function Lift(r, keys)
	local out = {};
	for _, k in ipairs(keys) do
		out[k], r[k] = r[k], nil;
	end
	return out;
end
local function PutBack(r, held)
	for k, v in pairs(held) do
		r[k] = v;
	end
end

-- Measures one file (`db`, its runs and what's learned in `d`, a table in it or itself) and takes out of
-- the damage log what doesn't fit. First what always stays (the settings, the best times, the spots),
-- then the newest run whole, then the other runs from the newest
-- back, then their hit by hit logs from the newest back. `live` is the run being recorded: measured and
-- left as it is, unless `final` (the game is about to save).
local function FitFile(db, d, live, final)
	local runs, plates, creatures;
	if d then
		if d.runs ~= nil and type(d.runs) ~= "table" then
			d.runs = nil;
		end
		runs, plates, creatures = d.runs, d.plates, d.creatures;
		d.runs, d.plates, d.creatures = nil, nil, nil;
	end
	Begin();
	if db == LairWatchLogsDB and type(LairWatchBackup) == "table" then
		pcall(Part, LairWatchBackup, 1, true); -- in the same file
	end
	local ok, err = pcall(Part, db, 1, true);
	if d then
		d.runs, d.plates, d.creatures = runs, plates, creatures;
	end
	if not ok then
		error(err, 0);
	end
	if not d then
		local res = { values = values, bytes = bytes, runs = 0, dropped = 0, detail = 0 };
		Done();
		return res;
	end
	-- the enemies' health as learned
	for _, k in ipairs({ "plates", "creatures" }) do
		if type(d[k]) == "table" then
			local before = values;
			if not Part(d[k], 3) or values - before > SV.MAX_LEARNED then
				d[k] = {};
			end
		end
	end
	-- the runs, the newest first
	local all, kept, detail = {}, {}, {};
	for _, r in pairs(type(runs) == "table" and runs or {}) do
		if type(r) == "table" then
			all[getn(all) + 1] = r;
		end
	end
	if getn(all) ~= getn(runs or {}) then
		table.sort(all, function(a, b) return (tonumber(a.when) or 0) < (tonumber(b.when) or 0); end);
	else
		for i = 1, getn(all) do
			all[i] = runs[i];
		end
	end
	local n, dropped, lost = getn(all), 0, 0;
	for i = n, 1, -1 do
		local r = all[i];
		local still = r == live and not final;
		-- (a run something is wrong with goes alone)
		local broken = not still and not (pcall(SV.Slim, r) and pcall(SV.Pack, r));
		local fits;
		if still then
			fits = Part(r, 4, true);
		elseif broken then
			fits = nil;
		elseif getn(kept) >= SV.MAX_RUNS then
			fits = false; -- the cap, held here too
		elseif i == n then
			fits = Part(r, 4);
			if not fits then
				-- the newest run alone is too long: its hit by hit log goes, then its long lists one by one
				SV.DropDetail(r);
				lost = lost + 1;
				fits = Part(r, 4);
				for _, k in ipairs(SV.BULK) do
					if not fits and r[k] ~= nil then
						r[k] = {};
						fits = Part(r, 4);
					end
				end
			end
		else
			local held = Lift(r, SV.DETAIL);
			fits = Part(r, 4);
			if fits then
				detail[getn(detail) + 1] = { r = r, held = held };
			end
		end
		if broken then
			dropped = dropped + 1;
		elseif not fits then
			dropped = dropped + i; -- this one and every older one
			break;
		else
			table.insert(kept, 1, r);
		end
	end
	local room = true;
	for _, e in ipairs(detail) do
		if next(e.held) then
			room = room and Part(e.held, 4);
			if room then
				PutBack(e.r, e.held);
			else
				lost = lost + 1;
			end
		end
	end
	if runs ~= nil then
		d.runs = kept;
	end
	local res = { values = values, bytes = bytes, runs = getn(kept), dropped = dropped, detail = lost };
	Done();
	return res;
end

-- FitFile, made safe: should it ever fail, that file's runs go before the save rather than the rest of it.
local function Safe(db, d, live, final)
	local ok, res = pcall(FitFile, db, d, live, final);
	if ok then
		return res;
	end
	SV.error = tostring(res);
	Done();
	if final and d then
		d.runs, d.plates, d.creatures = nil, nil, nil;
	end
	return nil;
end

-- Both files made to fit. What it found of the one with the runs: { values, bytes, runs, dropped, detail }.
local function Fit(live, final)
	local t = SV.Logs();
	SV.last = Safe(t, t, live, final);
	t = SV.Logs();
	local d, me = DPS(), Me();
	if final and d then
		if me then
			d.split = type(d.split) == "table" and d.split or {};
			d.split[me] = getn(t.runs) > 0 or nil;
		end
		if SV.moving then
			-- the runs in both files for this one save, with the same mark
			local copy, last = {}, 0;
			for i, r in ipairs(t.runs) do
				copy[i], last = r, max(last, tonumber(r.when) or 0);
			end
			t.moved = (type(time) == "function" and time() or 0) .. "-" .. math.random(1, 1000000);
			d.runs, d.moved, d.movedTo, d.movedBy = copy, t.moved, last, me;
		end
	end
	SV.main = Safe(LairWatchDB, d, live, final);
	return SV.last;
end
function SV.Fit(live, final)
	if type(LairWatchDB) ~= "table" then
		return;
	end
	SV.Bests();
	if LairWatchDB.dps ~= nil and type(LairWatchDB.dps) ~= "table" then
		LairWatchDB.dps = nil;
	end
	local res, ok = SV.Guarded(Fit, live, final);
	if not ok and final then
		-- it couldn't be made sure of: no runs in either file rather than a file that may not load
		LairWatchLogsDB = { v = 1 };
		if DPS() then
			LairWatchDB.dps.runs, LairWatchDB.dps.plates, LairWatchDB.dps.creatures = nil, nil, nil;
		end
	end
	return res;
end

-- ─── the settings kept again ──────────────────────────────────────────────────────────────────
--
-- LairWatchBackup, one for each character: { v = 2, at, db (the last logout's), day = { at, db } (the newest
-- from an earlier day), older = { { at, db }, ... } (the newest first: from before a reset, a restore, or
-- before the settings started over) }. LairWatchDB.born names one life of the settings: another name in
-- the copy than in the file says that the settings started over since, and that copy is never written over
-- without being put among the older ones first. (1.35.09's v = 1 had at and db alone.)

SV.OLDER = 3;
-- Not in a copy: the other logs.
local SKIP = { frostfall = true, heroBarDump = true, ringChecks = true };
-- Learned or counted by itself, so no sign that someone has set something.
local LEARNED = { dps = true, leashSeen = true, spots = true, ringChecks = true, orbEntries = true, goblinEntries = true, spawns = true,
	reach = true, frostfall = true, heroBarDump = true, gear = true, video = true, born = true, bornPrint = true, v = true, chaseMax = true };

local function Good(c)
	return type(c) == "table" and type(c.db) == "table" and type(c.db.cfg) == "table" and next(c.db.cfg) ~= nil;
end

local function Now()
	return type(time) == "function" and time() or 0;
end

-- A short print of the settings: the same settings, the same print.
local function Print(db)
	local h, n = 7, 0;
	local function Add(x)
		x = type(x) .. tostring(x);
		for i = 1, #x do
			h = (h * 31 + string.byte(x, i)) % 1000000007;
		end
		n = n + 1;
	end
	local function Walk(t, top)
		local keys = {};
		for k in pairs(t) do
			if not (top and LEARNED[k]) then
				keys[getn(keys) + 1] = k;
			end
		end
		table.sort(keys, function(a, b)
			local ta, tb = type(a), type(b);
			if ta ~= tb then
				return ta < tb;
			end
			return a < b;
		end);
		for _, k in ipairs(keys) do
			Add(k);
			if type(t[k]) == "table" then
				Walk(t[k]);
				Add("}");
			else
				Add(t[k]);
			end
		end
	end
	Walk(db, true);
	return h .. "-" .. n;
end

-- Defaults nobody has touched: settings that started from nothing and are still as they started, with no
-- best time in them either.
local function Untouched(db)
	local pb = type(db.dps) == "table" and db.dps.pb;
	if type(pb) == "table" and next(pb) ~= nil then
		return false;
	end
	return db.bornPrint ~= nil and db.bornPrint == Print(db);
end

-- Puts a copy among the older ones (never defaults nobody touched, never the same one twice).
local function PutBy(b, c)
	if not Good(c) or Untouched(c.db) then
		return;
	end
	b.older = type(b.older) == "table" and b.older or {};
	local p = Print(c.db);
	for i = getn(b.older), 1, -1 do
		if not Good(b.older[i]) or Print(b.older[i].db) == p then
			table.remove(b.older, i);
		end
	end
	table.insert(b.older, 1, { at = c.at, db = c.db });
	while getn(b.older) > SV.OLDER do
		table.remove(b.older);
	end
end

-- Before a reset of everything: the settings as they are, put by.
function SV.Keep()
	if type(LairWatchDB) == "table" then
		LairWatchBackup = type(LairWatchBackup) == "table" and LairWatchBackup or { v = 2 };
		PutBy(LairWatchBackup, { at = Now(), db = Copy(LairWatchDB, SKIP) });
	end
end

-- At each logout. The copy before it goes to `day` when it's from an earlier day, and among the older
-- ones when the settings aren't the same life as it.
function SV.Backup()
	if type(LairWatchDB) ~= "table" or type(LairWatchDB.cfg) ~= "table" or next(LairWatchDB.cfg) == nil or Untouched(LairWatchDB) then
		return;
	end
	local b = type(LairWatchBackup) == "table" and LairWatchBackup or {};
	if Good(b) then
		if b.db.born and b.db.born ~= LairWatchDB.born then
			PutBy(b, b);
		elseif type(date) == "function" and tonumber(b.at) and date("%Y%m%d", b.at) ~= date("%Y%m%d", Now()) then
			b.day = { at = b.at, db = b.db };
		end
	end
	b.v, b.at, b.db = 2, Now(), Copy(LairWatchDB, SKIP);
	LairWatchBackup = b;
end

-- As the saved settings load: the account's file when the game could read it, else this character's
-- newest copy. Settings that started over elsewhere since (the file was lost while another character
-- played): the copy too, when nobody has set anything in them yet; else they stay, and the login says
-- that there is a copy.
function SV.Restore()
	local b = LairWatchBackup;
	local best = Good(b) and b or nil;
	if type(b) == "table" and not best then
		best = Good(b.day) and b.day or (type(b.older) == "table" and Good(b.older[1]) and b.older[1]) or nil;
	end
	local there = type(LairWatchDB) == "table" and type(LairWatchDB.cfg) == "table" and next(LairWatchDB.cfg) ~= nil;
	if there then
		if not (best and best.db.born and best.db.born ~= LairWatchDB.born) then
			return false;
		end
		if not Untouched(LairWatchDB) then
			SV.startedOver = tonumber(best.at) or 0;
			return false;
		end
	elseif not best then
		SV.fresh = LairWatchDB == nil;
		return false;
	end
	LairWatchDB = Copy(best.db);
	SV.restored = tonumber(best.at) or 0;
	return true;
end

-- The settings are up: their life's name, and for ones that started from nothing, how they started.
function SV.Born()
	if type(LairWatchDB) == "table" and LairWatchDB.born == nil then
		LairWatchDB.born = Now() .. "-" .. math.random(1, 1000000) .. "-" .. (Me() or "");
	end
end

-- The copies there are, the newest first, each once.
function SV.Copies()
	local b, out, had = LairWatchBackup, {}, {};
	local function Add(c)
		if Good(c) then
			local p = Print(c.db);
			if not had[p] then
				had[p] = true;
				out[getn(out) + 1] = c;
			end
		end
	end
	if type(b) == "table" then
		Add(b);
		Add(b.day);
		for _, c in ipairs(type(b.older) == "table" and b.older or {}) do
			Add(c);
		end
	end
	return out;
end

local function When(at)
	at = tonumber(at) or 0;
	return at > 0 and type(date) == "function" and date("%Y-%m-%d %H:%M", at) or "an earlier login";
end

-- /lairs restore: the copies; with a number, that one from the next /reload on (put in at the save, so
-- nothing in this session can write over it). The settings of now are put by first.
function SV.Slash(arg, print)
	local list = SV.Copies();
	if getn(list) == 0 then
		print("no copy of your settings on this character yet: one is made at each logout.");
		return;
	end
	local c = list[tonumber(arg) or 0];
	if c then
		SV.pending = { at = c.at, db = Copy(c.db) };
		print("the settings of " .. When(c.at) .. " come back when you type /reload. The ones you have now are kept as a copy too.");
		return;
	end
	print("copies of your settings on this character:");
	for i, x in ipairs(list) do
		print(string.format("  %d: %s", i, When(x.at)));
	end
	print("/lairs restore 1 brings back the first.");
end

local function TakePending()
	local c, b, d = SV.pending, LairWatchBackup, DPS();
	if not Good(c) then
		return;
	end
	SV.Keep();
	b = LairWatchBackup;
	local db = Copy(c.db);
	db.dps = type(db.dps) == "table" and db.dps or {};
	for k in pairs(LOG) do
		db.dps[k] = d and d[k];
	end
	b.v, b.at, b.db = 2, Now(), Copy(db, SKIP);
	for k in pairs(SKIP) do
		db[k] = LairWatchDB[k];
	end
	LairWatchDB = db;
end

-- ─── when ─────────────────────────────────────────────────────────────────────────────────────

-- Numbers that aren't numbers, taken out of the settings: one of them and the file doesn't load.
local function Clean()
	local d = DPS();
	local runs = d and d.runs;
	if d then
		d.runs = nil;
	end
	pcall(SV.Count, LairWatchDB);
	if d then
		d.runs = runs;
	end
end

-- Before a save, last of all (Collect.lua): PLAYER_LOGOUT, which a /reload sends too. `finish` puts the
-- run going on away. The settings and their copy first, then the log, which can't touch them.
function SV.Final(finish)
	if finish then
		SV.Guarded(finish);
	end
	SV.Attach();
	SV.Bests();
	Clean();
	pcall(SV.Backup);
	if SV.pending then
		pcall(TakePending);
	end
	if LW.collect then
		SV.Guarded(LW.collect.Trim);
	end
	SV.Fit(nil, true);
end

-- What the login has to say, each at most once in a session.
local function Tell()
	if not LW.Print then
		return;
	end
	if SV.restored then
		local when = SV.restored > 0 and type(date) == "function" and (" of " .. date("%Y-%m-%d %H:%M", SV.restored)) or "";
		LW.Print("the settings file couldn't be read, so your settings and best times came back from their copy" .. when
			.. ". If you see this at every login, quit the game and delete LairWatch.lua in WTF\\Account\\(your account)\\"
			.. "SavedVariables: your settings come back from the copy again, and stay.");
	elseif SV.late then
		LW.Print("the settings file couldn't be read, but there is a copy of your settings: type /reload and they're back.");
	elseif SV.startedOver then
		LW.Print("your settings started over since this character last played, and it still has a copy from " .. When(SV.startedOver)
			.. ". To get those back, type /lairs restore 1.");
	end
	local cfg = LW.Settings and LW.Settings();
	if SV.unread and cfg and cfg.dpsCollect then
		LW.Print("the file with this character's recorded runs couldn't be read, so the list starts empty. Your settings are fine."
			.. " If you see this at every login, runs aren't being saved: quit the game and delete LairWatch.lua in WTF\\Account\\"
			.. "(your account)\\(realm)\\(character)\\SavedVariables.");
	end
end

local F = CreateFrame("Frame");
SV.frame = F;
F:RegisterEvent("PLAYER_ENTERING_WORLD");
F:SetScript("OnEvent", function()
	F:UnregisterEvent("PLAYER_ENTERING_WORLD");
	if SV.fresh and type(LairWatchDB) == "table" and LairWatchDB.bornPrint == nil then
		local late = SV.Copies()[1];
		if late then
			SV.pending = { at = late.at, db = Copy(late.db) }; -- a client that reads the character's file later than the account's
			SV.late = true;
		else
			LairWatchDB.bornPrint = Print(LairWatchDB);
		end
	end
	SV.Attach();
	SV.Bests();
	if LW.collect then
		SV.Guarded(LW.collect.Trim);
	end
	SV.Fit(LW.collect and LW.collect.current and LW.collect.current());
	Tell();
end);

-- /lairs dps: how full the saved file is.
function SV.Status(print)
	local f = SV.Fit(LW.collect and LW.collect.current and LW.collect.current());
	if not f then
		print("saved file: couldn't be measured (" .. tostring(SV.error) .. ").");
		return;
	end
	print(string.format("the runs' file: about %.1f MB and %d%% of the room Lair Watch gives it. Past that the oldest runs go, never a setting.",
		f.bytes / 1000000, floor(100 * max(f.values / SV.MAX_VALUES, f.bytes / SV.MAX_BYTES) + 0.5)));
end
