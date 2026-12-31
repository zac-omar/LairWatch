-- Lair Watch's meter window (1.28): the run's damage, the boss fights, healing and damage taken, all
-- from the damage log's record of the run going on (Collect.lua), or the last run when none is. The
-- splits (the bosses' kill times against your best run) are worked out here too, but shown in a window
-- of their own since 1.28.09 (Splits.lua).
--
-- Kept small by default: one line per skill with its amount, its rate and its share; the rest (hits,
-- crits, the best crit, average hit, overkill, casts and damage per cast, which of your pets or summons
-- dealt it) shows when you point at a line. Tabs: Damage, Bosses, Healing, Taken, Overkill (1.31.01).
--
-- Splits: a boss's kill time is on the game's run clock (it stands still in the goblin treasury and
-- while paused, as the game's own does). Your best run for an arena, difficulty and class (1.31: each class clears at its own pace) is the victory that
-- took the least time; its kill times are the splits you're timed against, and each boss's fastest kill
-- ever is kept as your best for that boss. Kept in LairWatchDB.dps.pb. The splits are listed from the start of a run
-- (1.28.07), each giving way to your kill time and its + or - as you kill that boss.

LairWatch = LairWatch or {};
local LW = LairWatch;
local ME = {};
LW.meter = ME;

local floor, max, min, abs = math.floor, math.max, math.min, math.abs;
local getn = table.getn;
local Say, Tint, Shade, SeenOn = LW.Say, LW.Tint, LW.Shade, LW.Seen; -- (Draw.lua: only what changed is sent)

local TABS = { "damage", "bosses", "healing", "taken", "overkill" };
local TAB_LABEL = { damage = "Damage", bosses = "Bosses", healing = "Healing", taken = "Taken", overkill = "Overkill" };
ME.TABS = TABS;

local function Cfg()
	return LW.Settings and LW.Settings() or {};
end

-- ─── numbers ──────────────────────────────────────────────────────────────────────────────────

local function Num(n)
	n = tonumber(n) or 0;
	local a = abs(n);
	if a >= 1e9 then
		return string.format("%.2fB", n / 1e9);
	elseif a >= 1e6 then
		return string.format("%.2fM", n / 1e6);
	elseif a >= 1e4 then
		return string.format("%.1fK", n / 1e3);
	end
	return string.format("%d", floor(n + 0.5));
end
ME.Num = Num;

local function Clock(t)
	t = tonumber(t) or 0;
	local neg = t < 0;
	t = floor(abs(t) + 0.5);
	return (neg and "-" or "") .. string.format("%d:%02d", floor(t / 60), t % 60);
end
ME.Clock = Clock;

-- A split's difference (1.36.04): +6s, -12s, +1min, +1min1s; 0s for none.
local function Diff(d)
	d = tonumber(d) or 0;
	local t = floor(abs(d) + 0.5);
	if t == 0 then
		return "0s";
	end
	local m, sec = floor(t / 60), t % 60;
	local s = (m > 0 and (m .. "min") or "") .. ((sec > 0 or m == 0) and (sec .. "s") or "");
	return (d < 0 and "-" or "+") .. s;
end
ME.Diff = Diff;

local function Pct(a, b)
	if not b or b <= 0 then
		return "0%";
	end
	return string.format("%.0f%%", 100 * (a or 0) / b);
end

-- ─── which run ────────────────────────────────────────────────────────────────────────────────

-- The run going on, or the newest run kept.
function ME.Run()
	local cur = LW.collect and LW.collect.current and LW.collect.current();
	if cur then
		return cur, true;
	end
	local runs = LW.collect and LW.collect.Log().runs;
	if type(runs) == "table" and getn(runs) > 0 then
		return runs[getn(runs)], false;
	end
	return nil, false;
end

local function Secs(r)
	return max(1, tonumber(r.secs) or 0);
end

-- Casts of a skill: the client's own event for your spells, the combat log's for a pet's.
local castOf, castSpell = nil, {};
local function Casts(r, name)
	local u = r.ucasts and r.ucasts["player|" .. tostring(name)];
	if u then
		return u.n;
	end
	local by = r.probe and r.probe.by;
	if by then
		-- (each of its keys read once and kept, a run's list at a time: every skill asks for all of them)
		if castOf ~= by then
			castOf, castSpell = by, {};
		end
		local n = 0;
		for k, e in pairs(by) do
			local of = castSpell[k];
			if of == nil then
				local kind, _, spell = string.match(k, "^(%a+)|(.-)|(.-)|");
				of = kind == "cast" and spell or false;
				castSpell[k] = of;
			end
			if of and of == name then
				n = n + (e.n or 0);
			end
		end
		if n > 0 then
			return n;
		end
	end
	return nil;
end
ME.Casts = Casts;

local function BestCrit(r, name)
	for _, c in ipairs(r.bestCrits or {}) do
		if c.name == name then
			return tonumber(c.best);
		end
	end
	return nil;
end

-- ─── the tabs' lines ──────────────────────────────────────────────────────────────────────────
-- Each line: { name, right (text), frac (bar, 0 to 1), color = { r, g, b }, tip = { lines } }.

local COL = {
	you = { 0.58, 0.51, 0.79 }, pet = { 0.40, 0.70, 0.40 }, boss = { 0.75, 0.30, 0.30 }, heal = { 0.30, 0.80, 0.50 },
	taken = { 0.80, 0.45, 0.25 }, ahead = { 0.25, 0.85, 0.35 }, behind = { 0.90, 0.30, 0.25 }, gold = { 1, 0.82, 0.2 },
	plain = { 0.55, 0.55, 0.55 }, over = { 0.78, 0.50, 0.92 },
};
ME.COL = COL;

local function SpellName(id)
	id = tonumber(id);
	if id and id > 0 and type(GetSpellInfo) == "function" then
		local n = GetSpellInfo(id);
		if n and n ~= "" then
			return n;
		end
	end
	return nil;
end

-- A line the game's meter gives a summon or an item (it has no spell of its own: the Treant, The
-- Eye of Hakkar), or one of your pets' or summons' lines.
local function PetLine(s)
	return s.pet ~= nil or ((tonumber(s.spell) or 0) == 0 and not s.fromHits);
end

-- Pets, summons and items as one line each (1.31): the game's meter has a line for the Treant, and
-- its hits come as Force of Nature (that line's icon), so a run recorded before 1.31 kept both, the
-- same damage twice. Each such pair is one line here, named as the setting (meterPets) says: "pet"
-- the game's name for it (Treant), "spell" the spell its hits came as (Force of Nature). Lines from
-- your pets' hits with no line of the game's for them are summed one line a pet, or kept a line an
-- ability ("Claw (Imp)") for "spell". Returns the lines to show; a pair's line is a new table.
local function Folded(r, mode)
	mode = mode == "spell" and "spell" or "pet";
	local list, seen = {}, {};
	for _, s in ipairs(r.skills or {}) do
		local k = tostring(s.name) .. "|" .. tostring(s.spell) .. "|" .. tostring(s.pet);
		if (tonumber(s.dmg) or 0) > 0 and not seen[k] then
			seen[k] = true; -- a line kept twice (older records): once
			table.insert(list, s);
		end
	end
	-- each game line with no hits of its own: the hits' line that is its twin
	local twin, used = {}, {};
	for _, m in ipairs(list) do
		-- (an item's line may have the hits the server summed, which name it; never a hit of its own)
		if PetLine(m) and not m.fromHits and (tonumber(m.hits) or 0) == 0 then
			local best, bestD;
			for _, h in ipairs(list) do
				if h.fromHits and not used[h] then
					local ratio = (tonumber(h.dmg) or 0) / max(1, tonumber(m.dmg) or 0);
					-- its icon's spell, its pet's name, or (an older record: no icon kept) the same damage
					local match = (m.icon and tonumber(h.spell) == tonumber(m.icon)) or (h.pet and h.pet == m.name)
						or (not m.icon and not h.pet and ratio >= 0.5 and ratio <= 1.5);
					if match and (not bestD or abs(1 - ratio) < bestD) then
						best, bestD = h, abs(1 - ratio);
					end
				end
			end
			if best then
				twin[m], used[best] = best, true;
			end
		end
	end
	local out, pets = {}, {};
	for _, s in ipairs(list) do
		if not used[s] then
			local h = twin[s];
			local row = s;
			if h then
				-- the game's exact amount, the hits' figures
				row = {};
				for k, v in pairs(h) do
					row[k] = v;
				end
				row.name, row.spell, row.dmg, row.fromHits, row.icon = s.name, s.spell, s.dmg, nil, s.icon or tonumber(h.spell);
				row.hitName = s.hitName or h.name;
				row.pet = s.pet or h.pet;
			end
			if row.fromHits and row.pet then
				-- your pet's hits, with no line of the game's for that pet
				if mode == "pet" then
					local p = pets[row.pet];
					if not p then
						p = { name = row.pet, spell = 0, dmg = 0, hits = 0, crits = 0, critDmg = 0, max = 0, over = 0, seen = 0, skipped = 0, pet = row.pet, parts = {} };
						pets[row.pet] = p;
						table.insert(out, p);
					end
					p.dmg, p.hits, p.crits = p.dmg + (row.dmg or 0), p.hits + (row.hits or 0), p.crits + (row.crits or 0);
					p.critDmg, p.seen, p.over = p.critDmg + (row.critDmg or 0), p.seen + (row.seen or 0), p.over + (row.over or 0);
					p.max = max(p.max, row.max or 0);
					table.insert(p.parts, row);
				else
					local copy = {};
					for k, v in pairs(row) do
						copy[k] = v;
					end
					copy.name = string.format("%s (%s)", tostring(row.name), tostring(row.pet));
					table.insert(out, copy);
				end
			else
				if mode == "spell" and PetLine(row) and not row.fromHits then
					local spell = row.hitName or SpellName(row.icon);
					if spell and spell ~= row.name then
						if row == s then
							row = {};
							for k, v in pairs(s) do
								row[k] = v;
							end
						end
						row.gameName, row.name = s.name, spell;
					end
				end
				table.insert(out, row);
			end
		end
	end
	return out;
end
ME.Folded = Folded;

local function DamageLines(r)
	local out, total = {}, tonumber(r.dmg) or 0;
	local list = Folded(r, Cfg().meterPets);
	table.sort(list, function(a, b) return (a.dmg or 0) > (b.dmg or 0); end);
	if total <= 0 then
		for _, s in ipairs(list) do
			total = total + (s.dmg or 0);
		end
	end
	local top = list[1] and list[1].dmg or 1;
	local secs = Secs(r);
	for _, s in ipairs(list) do
		local hits = tonumber(s.hits) or 0;
		local tip = {};
		local pet = PetLine(s) or (hits == 0 and (s.skipped or 0) == 0);
		if hits > 0 then
			table.insert(tip, string.format("Hits seen: %d, crits %s", hits, Pct(s.crits, hits)));
			table.insert(tip, string.format("Average hit: %s, biggest %s", Num((s.seen or 0) / hits), Num(s.max)));
			if (s.crits or 0) > 0 then
				table.insert(tip, string.format("Average crit: %s", Num((s.critDmg or 0) / s.crits)));
			end
			if (s.over or 0) > 0 then
				table.insert(tip, string.format("Overkill: %s (%s of what it dealt)", Num(s.over), Pct(s.over, (s.seen or 0) + s.over)));
			end
		end
		local best = BestCrit(r, s.name);
		if best then
			table.insert(tip, string.format("Best crit this run: %s", Num(best)));
		end
		local casts = Casts(r, s.name);
		if casts and casts > 0 then
			table.insert(tip, string.format("Casts: %d, %s a cast", casts, Num((s.dmg or 0) / casts)));
		end
		if type(s.srcs) == "table" then
			local parts = {};
			for who, amt in pairs(s.srcs) do
				table.insert(parts, string.format("%s %s", who, Pct(amt, s.seen or 0)));
			end
			if getn(parts) > 1 then
				table.sort(parts);
				table.insert(tip, "From: " .. table.concat(parts, ", "));
			end
		end
		if (s.skipped or 0) > 0 then
			table.insert(tip, string.format("%d smaller hits came summed by the game", s.skipped));
		end
		if pet then
			if s.gameName then
				table.insert(tip, string.format("The game's meter calls it %s (a pet, a summon or an item)", s.gameName));
			elseif s.hitName and s.hitName ~= s.name then
				table.insert(tip, string.format("A pet, a summon or an item: its hits come as %s", s.hitName));
			else
				table.insert(tip, "A pet, a summon or an item");
			end
			for _, part in ipairs(s.parts or {}) do
				table.insert(tip, string.format("  %s: %s", tostring(part.name), Num(part.dmg)));
			end
		end
		table.insert(out, { name = s.name, right = string.format("%s  %s  %s", Num(s.dmg), Num(s.dmg / secs), Pct(s.dmg, total)),
			frac = (s.dmg or 0) / max(1, top), color = pet and COL.pet or COL.you, tip = tip });
	end
	return string.format("Damage %s · %s a second", Num(total), Num(total / secs)), out;
end

local function BossLines(r)
	local out = {};
	local top = 1;
	for _, b in ipairs(r.bosses or {}) do
		top = max(top, b.dmg or 0);
	end
	for _, b in ipairs(r.bosses or {}) do
		local secs = max(1, tonumber(b.secs) or 0);
		local tip = { string.format("Up at %s, fight %s", Clock(b.at), Clock(b.secs)) };
		local list = {};
		for _, s in ipairs(b.skills or {}) do
			table.insert(list, s);
		end
		table.sort(list, function(x, y) return (x.dmg or 0) > (y.dmg or 0); end);
		for i = 1, min(6, getn(list)) do
			table.insert(tip, string.format("%s: %s (%s)", tostring(list[i].name), Num(list[i].dmg), Pct(list[i].dmg, b.dmg)));
		end
		if b.rift then
			table.insert(tip, "A rift's boss: its damage worked out from the run's damage over the fight");
		end
		table.insert(out, { name = tostring(b.name) .. (b.rift and " (rift)" or ""), right = string.format("%s  %s  %s", Num(b.dmg), Num((b.dmg or 0) / secs), Clock(b.secs)),
			frac = (b.dmg or 0) / top, color = COL.boss, tip = tip });
	end
	return string.format("Boss fights: %d", getn(r.bosses or {})), out;
end

-- The overkill (1.31.01): each skill's damage past what its kills needed, and its share of what the
-- skill's hits dealt. From the hits seen (the game sums a share of the small ones, with no overkill).
local function OverkillLines(r)
	local out, total, seen = {}, 0, 0;
	local list = {};
	for _, s in ipairs(Folded(r, Cfg().meterPets)) do
		if (tonumber(s.over) or 0) > 0 then
			table.insert(list, s);
		end
		total, seen = total + (tonumber(s.over) or 0), seen + (tonumber(s.seen) or 0);
	end
	table.sort(list, function(a, b) return (a.over or 0) > (b.over or 0); end);
	local top = list[1] and list[1].over or 1;
	for _, s in ipairs(list) do
		local tip = { string.format("Overkill %s of the %s its hits dealt (%s wasted)", Num(s.over), Num((s.seen or 0) + s.over), Pct(s.over, (s.seen or 0) + s.over)) };
		if (s.hits or 0) > 0 then
			table.insert(tip, string.format("Hits seen: %d", s.hits));
		end
		table.insert(out, { name = s.name, right = string.format("%s  %s", Num(s.over), Pct(s.over, (s.seen or 0) + s.over)),
			frac = s.over / max(1, top), color = COL.over, tip = tip });
	end
	return string.format("Overkill %s · %s wasted", Num(total), Pct(total, seen + total)), out;
end

local function HealLines(r)
	local out, total, over = {}, 0, 0;
	local list = {};
	for _, h in ipairs(r.heals or {}) do
		if (tonumber(h.amt) or 0) > 0 then
			table.insert(list, h);
			total, over = total + h.amt, over + (h.over or 0);
		end
	end
	table.sort(list, function(a, b) return (a.amt or 0) > (b.amt or 0); end);
	local top = list[1] and list[1].amt or 1;
	local secs = Secs(r);
	for _, h in ipairs(list) do
		local tip = {};
		local seen = (h.seen or 0);
		if seen > 0 then
			table.insert(tip, string.format("Healed %s, overhealed %s (%s of the heals seen)", Num(h.eff or seen), Num(h.over), Pct(h.over, seen)));
		end
		if (h.hits or 0) > 0 then
			table.insert(tip, string.format("Heals seen: %d, biggest %s", h.hits, Num(h.max)));
		end
		table.insert(out, { name = h.name, right = string.format("%s  %s  %s", Num(h.amt), Num(h.amt / secs), Pct(h.amt, total)),
			frac = h.amt / max(1, top), color = COL.heal, tip = tip });
	end
	return string.format("Healing %s · overhealing %s", Num(total), Num(over)), out;
end

local function TakenLines(r)
	local out, total = {}, 0;
	local rows = {};
	if type(r.takenSrc) == "table" and getn(r.takenSrc) > 0 then
		for _, t in ipairs(r.takenSrc) do
			table.insert(rows, { name = (t.source and t.source ~= "") and t.source or "No attacker named (affixes)", dmg = tonumber(t.dmg) or 0 });
		end
	elseif type(r.taken) == "table" and type(r.taken.by) == "table" then
		for who, b in pairs(r.taken.by) do
			table.insert(rows, { name = (who ~= "" and who ~= "?") and who or "No attacker named (affixes)", dmg = b.dmg or 0, hits = b.hits, max = b.max });
		end
	end
	table.sort(rows, function(a, b) return a.dmg > b.dmg; end);
	for _, t in ipairs(rows) do
		total = total + t.dmg;
	end
	local top = rows[1] and rows[1].dmg or 1;
	for _, t in ipairs(rows) do
		local tip = {};
		if t.hits then
			table.insert(tip, string.format("Blows: %d, biggest %s", t.hits, Num(t.max)));
		end
		table.insert(out, { name = t.name, right = string.format("%s  %s", Num(t.dmg), Pct(t.dmg, total)), frac = t.dmg / max(1, top), color = COL.taken, tip = tip });
	end
	local absorbed = type(r.taken) == "table" and r.taken.absorbed or 0;
	return string.format("Taken %s · absorbed %s", Num(total), Num(absorbed)), out;
end

-- ─── splits and personal bests ────────────────────────────────────────────────────────────────

-- Your best runs are kept a class at a time (1.31): each class clears at its own pace. The key is
-- "arena|difficulty|CLASS".
local function PBKey(r)
	local z = (r.zoneInfo and r.zoneInfo.zone) or r.zone or "?";
	return tostring(z) .. "|" .. tostring(r.diff or "") .. "|" .. tostring(r.class or "?");
end
ME.PBKey = PBKey;

local CLASS_NAME = { DEATHKNIGHT = "Death Knight", DEMONHUNTER = "Demon Hunter" };
local function ClassName(token)
	token = tostring(token or "?");
	local loc = type(LOCALIZED_CLASS_NAMES_MALE) == "table" and LOCALIZED_CLASS_NAMES_MALE[token];
	if loc then
		return loc;
	end
	return CLASS_NAME[token] or (string.upper(string.sub(token, 1, 1)) .. string.lower(string.sub(token, 2)));
end
ME.ClassName = ClassName;

-- Best runs from before 1.31 ("arena|difficulty", any class) go under the class of the run that set
-- them, if it's still kept; else they stay as they were, listed by /lairs pb but raced by no class.
local function PBMigrate(d)
	if d.pbv == 2 then
		return;
	end
	if LW.saved and not LW.saved.attached then
		return; -- the runs aren't read yet: they say which class
	end
	local pb = d.pb;
	local old = {};
	for key, e in pairs(pb) do
		if type(key) == "string" and type(e) == "table" and not string.find(key, "|.*|") then
			table.insert(old, key);
		end
	end
	for _, key in ipairs(old) do
		local e = pb[key];
		local class;
		for _, r in ipairs(LW.saved.Logs().runs) do
			if e.id and r.id == e.id then
				class = r.class;
			end
		end
		if class then
			local nk = key .. "|" .. tostring(class);
			local n = pb[nk];
			if not n then
				pb[nk] = e;
			else
				if e.total and (not n.total or e.total < n.total) then
					n.total, n.when, n.id, n.splits = e.total, e.when, e.id, e.splits;
				end
				n.best = n.best or {};
				for b, t in pairs(e.best or {}) do
					if not n.best[b] or t < n.best[b] then
						n.best[b] = t;
					end
				end
			end
			pb[key] = nil;
		end
	end
	d.pbv = 2;
end

local function PBStore()
	LairWatchDB = LairWatchDB or {};
	LairWatchDB.dps = LairWatchDB.dps or {};
	LairWatchDB.dps.pb = LairWatchDB.dps.pb or {};
	PBMigrate(LairWatchDB.dps);
	return LairWatchDB.dps.pb;
end
ME.PBStore = PBStore;

-- The bosses killed in a run, in order: { name, t (run clock) }. A fight still going isn't one.
local function Kills(r, live)
	local out = {};
	local n = getn(r.bosses or {});
	for i, b in ipairs(r.bosses or {}) do
		local going = live and i == n and (b.secs or 0) == 0;
		if not going and not b.died and not b.rift then
			table.insert(out, { name = tostring(b.name), t = (tonumber(b.at) or 0) + (tonumber(b.secs) or 0) });
		end
	end
	return out;
end
ME.Kills = Kills;

-- ─── goblin portals per boss stretch (1.41) ────────────────────────────────────────────────────
-- A stretch is the time from one boss kill to the next (the first from the run's start), so each
-- split's line is a stretch. A portal belongs to the stretch it was gone through in: its run-clock
-- time (Collect.lua's run.portals; the run clock stands still inside, so a boss dying meanwhile
-- still counts it to that boss) up to that boss's kill. A run recorded before 1.41 has no portals
-- kept: its treasuries' reward picks (hands from "vault", on the play clock) place them instead, but
-- only when there is one such pick for every treasury the record counts (otherwise unknown, and
-- shown as nothing, never as "none").
ME.COIN = "|TInterface\\MoneyFrame\\UI-GoldIcon:10:10:1:0|t";
ME.COIN_MISSED = "|TInterface\\MoneyFrame\\UI-SilverIcon:10:10:1:0|t";
ME.VAULT_GAP = 2; -- reward picks this close together are one treasury's (its rerolls)

-- { [i] = { got, missed, list }, after = { got, missed, list }, total, missed, known, retro }:
-- i the index of the kill in Kills(r, live); `after` the portals past the last kill (the stretch
-- going on, in a live run).
function ME.PortalMarks(r, live)
	local kills = Kills(r, live);
	local m = { after = { got = 0, missed = 0, list = {} }, total = 0, missed = 0, known = false };
	for i = 1, getn(kills) do
		m[i] = { got = 0, missed = 0, list = {} };
	end
	local function Put(i, p)
		local slot = m[i] or m.after;
		table.insert(slot.list, p);
		if p.missed then
			slot.missed = slot.missed + 1;
			m.missed = m.missed + 1;
		else
			slot.got = slot.got + 1;
			m.total = m.total + 1;
		end
	end
	if type(r.portals) == "table" then
		m.known = true;
		for _, p in ipairs(r.portals) do
			local t = tonumber(p.t);
			if t then
				local at;
				for i, k in ipairs(kills) do
					if k.t >= t - 0.05 then
						at = i;
						break;
					end
				end
				Put(at, p);
			end
		end
		return m;
	end
	-- an older record: the treasuries' reward picks, matched to the kills on the play clock
	local hands, treas = r.hands, r.treasuries;
	if type(hands) ~= "table" or type(treas) ~= "table" or type(r.bosses) ~= "table" then
		return m;
	end
	local times = {};
	for _, h in ipairs(hands) do
		if type(h) == "table" and h.kind == "jewel" and h.src == "vault" and tonumber(h.t) then
			local t = tonumber(h.t);
			local last = times[getn(times)];
			if not last or abs(t - last) > ME.VAULT_GAP then
				table.insert(times, t);
			end
		end
	end
	if getn(times) ~= getn(treas) then
		return m;
	end
	-- the kills on the play clock (each boss's fight start on it, pat, and its length)
	local pk = {};
	local n = getn(r.bosses);
	for i, b in ipairs(r.bosses) do
		local going = live and i == n and (b.secs or 0) == 0;
		if not going and not b.died and not b.rift then
			if not tonumber(b.pat) then
				return m;
			end
			table.insert(pk, tonumber(b.pat) + (tonumber(b.secs) or 0));
		end
	end
	if getn(pk) ~= getn(kills) then
		return m;
	end
	m.known, m.retro = true, true;
	for j, t in ipairs(times) do
		local at;
		for i, k in ipairs(pk) do
			if k > t then
				at = i;
				break;
			end
		end
		local tr = treas[j];
		Put(at, { pt = t, got = type(tr) == "table" and tonumber(tr.got) or nil, of = type(tr) == "table" and tonumber(tr.of) or nil, retro = true });
	end
	-- the game opens one portal at most in a stretch: two placed in one means a pick out of place
	for i = 1, getn(kills) do
		if m[i].got > 1 then
			return { after = { got = 0, missed = 0, list = {} }, total = 0, missed = 0, known = false };
		end
	end
	return m;
end

-- Its marks on a best run's splits: s.portal (taken) and s.missed by each split; the run's total.
local function PortalSplits(splits, m)
	if not (splits and m and m.known) then
		return false;
	end
	for i, s in ipairs(splits) do
		s.portal = m[i] and m[i].got or 0;
		s.missed = m[i] and m[i].missed or 0;
	end
	return true;
end

-- The best runs set before 1.41: their portals, from their run's record where it's still kept and
-- shows them for certain (ME.PortalMarks); once a session. Left unknown otherwise.
local backfilled = false;
function ME.PortalBackfill(force)
	if backfilled and not force then
		return;
	end
	if LW.saved and not LW.saved.attached then
		return; -- the runs aren't read yet: they show the portals
	end
	local d = LairWatchDB and LairWatchDB.dps;
	if type(d) ~= "table" or type(d.pb) ~= "table" then
		return;
	end
	local byId = {};
	-- (runs on their way out of the account's file are all still there for this session)
	for _, list in ipairs({ type(d.runs) == "table" and d.runs or {}, LW.saved.Logs().runs }) do
		for _, r in pairs(list) do
			if type(r) == "table" and r.id then
				byId[r.id] = r;
			end
		end
	end
	for _, e in pairs(d.pb) do
		if type(e) == "table" and e.splits and e.portalKnown == nil then
			local r = e.id and byId[e.id];
			local ok = false;
			if r and r.done and r.result == "victory" then
				local m = ME.PortalMarks(r, false);
				local kills = Kills(r, false);
				local same = m.known and getn(kills) == getn(e.splits);
				for i = 1, getn(e.splits) do
					if not same or not kills[i] or kills[i].name ~= e.splits[i].name then
						same = false;
					end
				end
				if same then
					ok = PortalSplits(e.splits, m);
					e.portalTotal = m.total;
					e.portalRetro = m.retro or nil;
				end
			end
			e.portalKnown = ok;
		end
	end
	backfilled = true; -- (not before: one that failed is tried again at the save)
end

-- A boss fight ended (Collect.lua): its kill time, and each boss's best.
function ME.OnKill(r, enc)
	if not (r and enc) then
		return;
	end
	if AZS_RUN and AZS_RUN.ph == "dead" then
		enc.died = true; -- the fight ended with you down: no kill
		return;
	end
	local pb = PBStore();
	local key = PBKey(r);
	local e = pb[key] or { best = {} };
	pb[key] = e;
	e.best = e.best or {};
	local t = (tonumber(enc.at) or 0) + (tonumber(enc.secs) or 0);
	local name = tostring(enc.name);
	if not e.best[name] or t < e.best[name] then
		e.best[name] = t;
		enc.gold = true;
	end
end

-- A run ended (Collect.lua): a victory faster than your best is your new best.
function ME.OnEnd(r)
	if not r or r.result ~= "victory" then
		return;
	end
	local total = tonumber(r.endInfo and r.endInfo.t) or tonumber(r.secs) or 0;
	if total <= 0 then
		return;
	end
	local pb = PBStore();
	local key = PBKey(r);
	local e = pb[key] or { best = {} };
	pb[key] = e;
	if not e.total or total < e.total then
		-- the best run it beat, so this run's splits still show against it
		e.prevSplits, e.prevTotal = e.splits, e.total;
		e.prevPortalKnown, e.prevPortalTotal = e.portalKnown, e.portalTotal;
		e.total, e.when, e.id, e.splits = total, r.when, r.id, Kills(r, false);
		-- (1.41) its goblin portals, stretch by stretch
		local m = ME.PortalMarks(r, false);
		e.portalKnown = PortalSplits(e.splits, m);
		e.portalTotal = m.known and m.total or nil;
		e.portalRetro = nil;
		r.newPB = true;
	end
end

-- A stretch's coins: a gold one for each goblin portal gone through, a silver one for each that came
-- and closed untaken.
local function Coins(got, missed)
	local s = "";
	got, missed = got or 0, missed or 0;
	if got > 0 then
		s = s .. " " .. ME.COIN .. (got > 1 and ("|cffffd100x" .. got .. "|r") or "");
	end
	if missed > 0 then
		s = s .. " " .. ME.COIN_MISSED .. (missed > 1 and ("|cffa0a0a0x" .. missed .. "|r") or "");
	end
	return s;
end
ME.Coins = Coins;

-- A stretch's portals, line by line for its tooltip.
local function PortalTips(tip, slot)
	for _, p in ipairs(slot and slot.list or {}) do
		if p.missed then
			table.insert(tip, "|cffa0a0a0A goblin portal came and closed untaken|r");
		elseif p.got and p.of and p.of > 0 then
			table.insert(tip, string.format("|cffffd100Goblin portal: %d of %d goblins caught|r", p.got, p.of));
		else
			table.insert(tip, "|cffffd100Goblin portal gone through|r");
		end
	end
end

local function SplitLines(r, live)
	local out = {};
	ME.PortalBackfill();
	local e = PBStore()[PBKey(r)];
	local pbAt = {};
	local against = e and e.splits;
	local pbKnown = e and e.portalKnown;
	if e and e.id and e.id == r.id then
		against = e.prevSplits; -- this run is the best run: timed against the one it beat
		pbKnown = e.prevPortalKnown;
	end
	local marks = ME.PortalMarks(r, live);
	if Cfg().splitsPortals == false then
		marks, pbKnown = { after = { got = 0, missed = 0, list = {} }, total = 0, missed = 0, known = false }, false;
	end
	-- your best run's kills, in order, each one matched to this run's by name (and which time it's
	-- that boss: a boss met twice is matched first to first)
	local plan, slot = {}, {};
	if against then
		for _, s in ipairs(against) do
			pbAt[s.name] = pbAt[s.name] or s.t;
			local key = s.name .. "#" .. tostring((slot[s.name] or 0) + 1);
			slot[s.name] = (slot[s.name] or 0) + 1;
			table.insert(plan, { name = s.name, t = s.t, key = key, portal = s.portal, missed = s.missed });
			plan[key] = plan[getn(plan)];
		end
	end
	local last;
	local seen = {};
	for ki, k in ipairs(Kills(r, live)) do
		seen[k.name] = (seen[k.name] or 0) + 1;
		local p = plan[k.name .. "#" .. tostring(seen[k.name])];
		if p then
			p.done = true;
		end
		local at = p and p.t;
		local d = at and (k.t - at) or nil;
		local best = e and e.best and e.best[k.name];
		local gold = best and k.t <= best + 0.05;
		local right = Clock(k.t);
		if d then
			right = right .. "  " .. Diff(d);
			last = d;
		end
		local tip = {};
		if at then
			table.insert(tip, string.format("Your best run: %s", Clock(at)));
		end
		if best then
			table.insert(tip, string.format("Your fastest kill: %s", Clock(best)));
		end
		local slot = marks.known and marks[ki];
		PortalTips(tip, slot);
		if p and pbKnown and p.portal then
			table.insert(tip, p.portal > 0 and string.format("|cff999999Your best run went through %s goblin portal%s before this boss|r",
				p.portal == 1 and "a" or tostring(p.portal), p.portal == 1 and "" or "s") or "|cff999999Your best run had no goblin portal before this boss|r");
		end
		local name = k.name .. (slot and Coins(slot.got, slot.missed) or "");
		table.insert(out, { name = name, right = right, frac = 1,
			color = gold and COL.gold or (d and (d <= 0 and COL.ahead or COL.behind)) or COL.plain, tip = tip });
	end
	-- the bosses still to kill: your best run's times, there from the start of the run, so you see
	-- the pace to beat; each one gives way to this run's time (and its + or -) when you kill it.
	-- (listed after the boss up now and the next one coming, below)
	local todo = {};
	for _, p in ipairs(plan) do
		if not p.done then
			local tip = { string.format("Killed at %s in your best run", Clock(p.t)) };
			local best = e and e.best and e.best[p.name];
			if best then
				table.insert(tip, string.format("Your fastest kill: %s", Clock(best)));
			end
			-- the best run's own coin by its time; this run's, so far, by the name of the boss it's headed for
			local right = Clock(p.t);
			local name = p.name;
			if pbKnown and (p.portal or 0) > 0 then
				right = string.gsub(Coins(p.portal, 0), "^ ", "") .. " " .. right;
				table.insert(tip, string.format("|cff999999Your best run went through %s goblin portal%s before this boss|r",
					p.portal == 1 and "a" or tostring(p.portal), p.portal == 1 and "" or "s"));
			elseif pbKnown and p.portal then
				table.insert(tip, "|cff999999Your best run had no goblin portal before this boss|r");
			end
			if getn(todo) == 0 and live and marks.known and (marks.after.got > 0 or marks.after.missed > 0) then
				name = name .. Coins(marks.after.got, marks.after.missed);
				PortalTips(tip, marks.after);
			end
			table.insert(todo, { name = name, right = right, frac = 0, color = COL.plain, tip = tip, pending = true });
		end
	end
	-- the portals past the last kill when there's no line for them (a finished run's, or no best run)
	if (getn(todo) == 0 or not live) and marks.known and (marks.after.got > 0 or marks.after.missed > 0) and getn(out) > 0 then
		local lastLine = out[getn(out)];
		table.insert(lastLine.tip, string.format("After this boss: %s", marks.after.got > 0 and
			string.format("%d goblin portal%s gone through", marks.after.got, marks.after.got == 1 and "" or "s") or "a goblin portal came and closed untaken"));
	end
	-- the tally: this run's portals gone through, and the best run's
	ME.portalTally = { got = marks.known and marks.total or nil, missed = marks.known and marks.missed or nil,
		best = pbKnown and ((e and e.id and e.id == r.id) and e.prevPortalTotal or (e and e.portalTotal)) or nil };
	-- now: the boss up, else the next one coming, by name only (shown beside the heading)
	local nxt;
	if live then
		local now = LW.RunClock and LW.RunClock() or 0;
		for _, b in ipairs(AZS_SCHEDULE or {}) do
			if b.state == "up" then
				nxt = "Up: " .. tostring(b.name);
				break;
			end
		end
		if not nxt then
			for _, b in ipairs(AZS_SCHEDULE or {}) do
				local at = tonumber(b.at);
				if b.state ~= "up" and b.state ~= "dead" and at and at > now then
					nxt = "Next: " .. tostring(b.name);
					break;
				end
			end
		end
	end
	for _, l in ipairs(todo) do
		table.insert(out, l);
	end
	local head;
	local who = ClassName(r.class);
	if e and e.total then
		head = string.format("%s best %s", who, Clock(e.total));
		if last then
			head = head .. " · pace " .. Diff(last);
		end
	else
		head = string.format("No %s victory here yet to race", who);
	end
	if r.newPB then
		head = string.format("New %s best! %s", who, Clock(tonumber(r.endInfo and r.endInfo.t) or r.secs));
	end
	return head, out, nxt, ME.portalTally;
end

-- One tab's heading and lines.
function ME.Lines(tab, r, live)
	r = r or ME.Run();
	if not r then
		return "No run recorded yet", {};
	end
	if tab == "bosses" then
		return BossLines(r);
	elseif tab == "healing" then
		return HealLines(r);
	elseif tab == "taken" then
		return TakenLines(r);
	elseif tab == "overkill" then
		return OverkillLines(r);
	elseif tab == "splits" then
		return SplitLines(r, live);
	end
	return DamageLines(r);
end

-- ─── the window ───────────────────────────────────────────────────────────────────────────────

local FONT = "Fonts\\FRIZQT__.TTF";
local BAR = "Interface\\TargetingFrame\\UI-StatusBar";
local ROW_H = 15;
local W = 270;          -- its width to begin with
ME.WIDTH_LO, ME.WIDTH_HI = 220, 600; -- 220: the five tabs still fit
ME.PAD = 52;            -- its height past the lines: the tabs and heading above, the grip below
local function Width()
	return max(ME.WIDTH_LO, min(ME.WIDTH_HI, floor(tonumber(Cfg().meterWidth) or W)));
end
local function Rows()
	return max(3, min(20, floor(tonumber(Cfg().meterRows) or 8)));
end

local win = CreateFrame("Frame", "LairWatchMeter", UIParent);
win:SetWidth(W);
win:SetHeight(60);
win:SetPoint("RIGHT", UIParent, "RIGHT", -40, -60);
win:SetFrameStrata("LOW");
win:SetMovable(true);
win:SetClampedToScreen(true);
win:EnableMouse(true);
win:RegisterForDrag("LeftButton");
-- its look: the border on or off (meterBorder)
local look;
local function Look()
	local border = Cfg().meterBorder ~= false;
	if look == border then
		return;
	end
	look = border;
	win:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = border and "Interface\\Tooltips\\UI-Tooltip-Border" or nil,
		edgeSize = 12, tile = true, tileSize = 16,
		insets = border and { left = 3, right = 3, top = 3, bottom = 3 } or { left = 0, right = 0, top = 0, bottom = 0 } });
	win:SetBackdropColor(0.05, 0.04, 0.03, 0.8);
	win:SetBackdropBorderColor(1, 0.66, 0.2, 0.9);
	ME.border = border;
end
Look();
win:Hide();
ME.frame = win;
ME.scroll = 0;

win.head = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
win.head:SetFont(FONT, 10);
win.head:SetJustifyH("LEFT");
win.head:SetPoint("TOPLEFT", win, "TOPLEFT", 8, -24);

-- the tabs along the top
win.tabs = {};
local tabX = 6;
for _, tab in ipairs(TABS) do
	local b = CreateFrame("Button", nil, win);
	b:SetHeight(16);
	b:SetWidth(42);
	b:SetPoint("TOPLEFT", win, "TOPLEFT", tabX, -5);
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall");
	b.text:SetFont(FONT, 10);
	b.text:SetPoint("CENTER", b, "CENTER", 0, 0);
	b.text:SetText(TAB_LABEL[tab]);
	b.tab = tab;
	b:SetScript("OnClick", function(self)
		Cfg().meterTab = self.tab;
		ME.scroll = 0;
		ME.Update();
	end);
	win.tabs[tab] = b;
	tabX = tabX + 43;
end

-- Restart: the quick restart (Reset.lua), the same as its key
win.restart = CreateFrame("Button", nil, win);
win.restart:SetHeight(14);
win.restart:SetWidth(44);
win.restart:SetPoint("TOPRIGHT", win, "TOPRIGHT", -6, -22);
win.restart.text = win.restart:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall");
win.restart.text:SetFont(FONT, 9);
win.restart.text:SetPoint("CENTER", win.restart, "CENTER", 0, 0);
win.restart.text:SetText("Restart");
win.restart.text:SetTextColor(0.9, 0.45, 0.3);
win.restart:SetScript("OnClick", function()
	if LW.reset then
		LW.reset.Press();
	end
end);
win.restart:SetScript("OnEnter", function(self)
	if GameTooltip then
		GameTooltip:SetOwner(self, "ANCHOR_LEFT");
		GameTooltip:AddLine("Restart the run", 1, 0.82, 0);
		GameTooltip:AddLine("Ends it as a loss (everything it earned is kept) and starts it over.", 1, 1, 1);
		GameTooltip:AddLine("A key for it: Key Bindings > Lair Watch.", 1, 1, 1);
		GameTooltip:Show();
	end
end);
win.restart:SetScript("OnLeave", function()
	if GameTooltip then
		GameTooltip:Hide();
	end
end);

win.rows = {};
local function Row(i)
	local row = win.rows[i];
	if not row then
		row = CreateFrame("Button", nil, win);
		row:SetHeight(ROW_H - 1);
		row:SetWidth(Width() - 14);
		row:SetPoint("TOPLEFT", win, "TOPLEFT", 7, -38 - (i - 1) * ROW_H);
		row.bar = row:CreateTexture(nil, "ARTWORK");
		row.bar:SetTexture(BAR);
		row.bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0);
		row.bar:SetHeight(ROW_H - 1);
		row.left = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
		row.left:SetFont(FONT, 10, "OUTLINE");
		row.left:SetJustifyH("LEFT");
		row.left:SetPoint("LEFT", row, "LEFT", 3, 0);
		row.right = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
		row.right:SetFont(FONT, 10, "OUTLINE");
		row.right:SetJustifyH("RIGHT");
		row.right:SetPoint("RIGHT", row, "RIGHT", -3, 0);
		row:EnableMouse(true);
		row:SetScript("OnEnter", function(self)
			if not self.line or not GameTooltip then
				return;
			end
			GameTooltip:SetOwner(self, "ANCHOR_LEFT");
			GameTooltip:AddLine(self.line.name, 1, 0.82, 0);
			for _, t in ipairs(self.line.tip or {}) do
				GameTooltip:AddLine(t, 1, 1, 1);
			end
			GameTooltip:Show();
		end);
		row:SetScript("OnLeave", function()
			if GameTooltip then
				GameTooltip:Hide();
			end
		end);
		win.rows[i] = row;
	end
	return row;
end

win:EnableMouseWheel(true);
win:SetScript("OnMouseWheel", function(_, delta)
	ME.scroll = max(0, ME.scroll - (delta or 0));
	ME.Update();
end);
win:SetScript("OnDragStart", function(self)
	if not Cfg().meterLocked then
		self:StartMoving();
	end
end);
win:SetScript("OnDragStop", function(self)
	self:StopMovingOrSizing();
	local p, _, rp, x, y = self:GetPoint(1);
	if LairWatchDB then
		LairWatchDB.meterPos = { p, rp, x, y };
	end
end);

function ME.Place()
	win:ClearAllPoints();
	local p = LairWatchDB and LairWatchDB.meterPos;
	if p and p[1] then
		win:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0);
	else
		win:SetPoint("RIGHT", UIParent, "RIGHT", -40, -60);
	end
	win:SetScale(max(0.5, min(2, tonumber(Cfg().meterScale) or 1)));
end

-- A new size from its corner (edit mode, or the grip outside it): `w` by `h` in the window's own
-- units; the height in whole lines.
function ME.Resize(w, h)
	local cfg = Cfg();
	cfg.meterWidth = max(ME.WIDTH_LO, min(ME.WIDTH_HI, floor((tonumber(w) or W) + 0.5)));
	cfg.meterRows = max(3, min(20, floor(((tonumber(h) or 0) - ME.PAD) / ROW_H + 0.5)));
	if cfg.meterShow then
		ME.Update();
	end
end

-- the grip in its corner: drag to resize (not while it's locked)
win.grip = CreateFrame("Button", nil, win);
win.grip:SetWidth(14);
win.grip:SetHeight(14);
win.grip:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -2, 2);
win.grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up");
win.grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down");
win.grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight");
win.grip:EnableMouse(true);
win.grip:SetScript("OnMouseDown", function(_, button)
	if (button == nil or button == "LeftButton") and not Cfg().meterLocked and LW.edit then
		LW.edit.BeginResize("meter");
	end
end);
win.grip:SetScript("OnMouseUp", function()
	if LW.edit then
		LW.edit.EndDrag();
	end
end);
win.grip:SetScript("OnEnter", function(self)
	if GameTooltip then
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
		GameTooltip:AddLine("Drag to resize", 1, 1, 1);
		GameTooltip:Show();
	end
end);
win.grip:SetScript("OnLeave", function()
	if GameTooltip then
		GameTooltip:Hide();
	end
end);

-- The corner grip: while the mouse is over the window (so it doesn't cover the last line's
-- numbers), or while it's dragged; never while it's locked.
function ME.Grip()
	local want = not Cfg().meterLocked;
	if want and type(MouseIsOver) == "function" then
		want = MouseIsOver(win) or (LW.edit and LW.edit.Dragging and LW.edit.Dragging()) and true or false;
	end
	if want then
		if not win.grip:IsShown() then
			win.grip:Show();
		end
	elseif win.grip:IsShown() then
		win.grip:Hide();
	end
end
win:SetScript("OnUpdate", function()
	ME.Grip();
end);

-- The window drawn from the record as it stands.
function ME.Update()
	local cfg = Cfg();
	if not cfg.meterShow then
		win:Hide();
		return;
	end
	Look();
	local tab = cfg.meterTab or "damage";
	if not TAB_LABEL[tab] then
		tab = "damage";
	end
	local r, live = ME.Run();
	local head, lines = ME.Lines(tab, r, live);
	ME.head, ME.lines, ME.tab = head, lines, tab;
	Say(win.head, head);
	for t, b in pairs(win.tabs) do
		if t == tab then
			Tint(b.text, 1, 0.82, 0);
		else
			Tint(b.text, 0.6, 0.6, 0.6);
		end
	end
	local rows = Rows();
	local width = Width();
	win:SetWidth(width);
	win:SetScale(max(0.5, min(2, tonumber(cfg.meterScale) or 1)));
	ME.scroll = min(ME.scroll, max(0, getn(lines) - rows));
	for i = 1, rows do
		local row = Row(i);
		row:SetWidth(width - 14);
		local line = lines[i + ME.scroll];
		if line then
			row.line = line;
			Say(row.left, line.name);
			Say(row.right, line.right);
			local c = line.color or COL.plain;
			Shade(row.bar, c[1], c[2], c[3], 0.85);
			row.bar:SetWidth(max(1, (width - 14) * max(0, min(1, line.frac or 0))));
			SeenOn(row.bar, (line.frac or 0) > 0);
			row:Show();
		else
			row.line = nil;
			row:Hide();
		end
	end
	for i = rows + 1, getn(win.rows) do
		win.rows[i]:Hide();
		win.rows[i].line = nil;
	end
	win:SetHeight(ME.PAD + rows * ROW_H);
	ME.Grip();
	win:Show();
end

local acc = 0;
local tick = CreateFrame("Frame");
tick:SetScript("OnUpdate", function(_, elapsed)
	acc = acc + (elapsed or 0);
	if acc < 0.5 then
		return;
	end
	acc = 0;
	if Cfg().meterShow then
		pcall(ME.Update);
	elseif win:IsShown() then
		win:Hide();
	end
end);

-- /lairs meter [tab | scale N]: shows or hides the window, or opens a tab.
function ME.Slash(arg, print)
	local cfg = Cfg();
	arg = string.lower(arg or "");
	if arg == "splits" then
		-- the splits have a window of their own now
		if LW.splits then
			LW.splits.Slash("", print);
		end
		return;
	elseif TAB_LABEL[arg] then
		cfg.meterShow, cfg.meterTab = true, arg;
	elseif arg == "lock" or arg == "unlock" then
		cfg.meterLocked = arg == "lock";
		cfg.meterShow = true;
	elseif arg == "reset" then
		if LairWatchDB then
			LairWatchDB.meterPos = nil;
		end
		ME.Place();
	else
		cfg.meterShow = not cfg.meterShow;
	end
	ME.Place();
	ME.Update();
	if print then
		print("meter " .. (cfg.meterShow and ("shown (" .. TAB_LABEL[cfg.meterTab or "damage"] .. ")") or "hidden")
			.. (cfg.meterLocked and ", locked" or ", unlocked (drag it)") .. ". Tabs: damage, bosses, healing, taken, overkill; lock, unlock. The splits: /lairs splits.");
	end
end

-- /lairs pb [clear]: your best runs, or forget them.
function ME.PBSlash(arg, print)
	local pb = PBStore();
	if arg == "clear" then
		for k in pairs(pb) do
			pb[k] = nil;
		end
		print("best runs forgotten.");
		return;
	end
	local any = false;
	ME.PortalBackfill();
	for key, e in pairs(pb) do
		if e.total then
			any = true;
			local parts = {};
			for _, s in ipairs(e.splits or {}) do
				table.insert(parts, s.name .. " " .. Clock(s.t) .. (e.portalKnown and (s.portal or 0) > 0 and (" " .. ME.COIN) or ""));
			end
			if e.portalKnown and e.portalTotal then
				table.insert(parts, string.format("%d goblin portal%s", e.portalTotal, e.portalTotal == 1 and "" or "s"));
			end
			local zone, diff, class = string.match(key, "^(.-)|(.-)|(.*)$");
			local label = zone and string.format("%s %s, %s", zone, diff, ClassName(class)) or (tostring(key) .. ", any class (from before 1.31)");
			print(string.format("%s: %s%s", label, Clock(e.total), getn(parts) > 0 and (" (" .. table.concat(parts, ", ") .. ")") or ""));
		end
	end
	if not any then
		print("no best run yet: a victory sets one for its arena, difficulty and your class.");
	end
end
