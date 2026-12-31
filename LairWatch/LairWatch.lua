-- LairWatch: the guardians' lairs on the ground, and when and where the empty ones take their next guardian.
--
-- What the game does (read from the game's own code, AZ Reborn 0.8.19, 2026-12-13):
--   * A sleeping guardian wakes when a hero comes within the mode's wake_range (24 yd: the [lairs]
--     table of modes/standard.toml, which every mode with lairs uses) of its LAIR, measured on the
--     ground (height left out), or as soon as it is hit (its health below full). Asleep, it never moves.
--   * Awake, it uses its elite's abilities on a hero within ability_reach (30 yd) of ITSELF.
--   * A slain guardian's lair takes a new guardian 180 s later (150 s from difficulty tier 2 up). The
--     first four come at 40, 100, 160 and 220 s of run time. AZSLAIRS' `left` counts down to it.
--   * WHERE is decided only as it comes: a random spot on a ring round the arena's centre (radius
--     max(arena radius - 8, 10), the same for every lair), the first of 24 tries that is 50 yd or more
--     from the hero and from every lair held then (else the best try). So the addon can't show the
--     spot ahead; it shows that ring, lit only where the rule lets a guardian come (the spawn band).
--     The ring's centre comes from the zone line (acx, acy: the same centre the game places by); its
--     radius from the lairs seen (they all lie on it).
--   * No leash was found: nothing in the code sends an awake guardian home or back to sleep. So the
--     leash ring is drawn only at a size you set (/lairs leash <yd>), or at one the addon has seen
--     for itself (a guardian going back to sleep while you were that far from its lair).
-- Lines keep one width on the screen at any size (Draw.lua). Official addon API only: AZS_LAIRS
-- (AZSLAIRS), AZS_ZONE, AZS_GetWorldAnchors, AZS_UnitWorldPosition, AZS_ProjectWorldPoint,
-- AZS_RegisterWorldAnchorFrameHandler, AZS_GetPhase, AZS_GetRunTime. It reads no memory and sends
-- nothing to the server.

LairWatch = LairWatch or {};
local LW = LairWatch;
local D = LW.draw;

local sqrt, sin, cos, atan2, abs, min, max, floor, ceil = math.sqrt, math.sin, math.cos, math.atan2, math.abs,
	math.min, math.max, math.floor, math.ceil;
local PI = math.pi;

LW.VERSION = "1.35.02";

-- How far a new guardian's spot must be from the hero and from every lair held (tick_lairs' 50.0).
local SPACING = 50;

-- Every setting, and its default. The settings window (Options.lua) shows each of them.
local DEFAULTS = {
	enabled = true,    -- everything
	-- the rings round the guardians (all off by default)
	wake = false,      -- the wake ring round each sleeping guardian's lair, and its rune mark
	reach = false,     -- the ability ring round each awake guardian
	leash = false,     -- the leash ring round an awake guardian's lair (only when its size is known)
	fill = false,      -- a faint fill inside the rings
	glow = false,      -- a soft band along every ring (they glow anyway as you near them)
	pop = false,       -- a ring popping out as a new guardian takes its lair
	lairText = false,  -- names and "wakes in N yd" over the lairs
	wakeYd = 24,
	reachYd = 30,
	leashYd = 0,       -- 0: none set (the one seen, if any)
	warnYd = 10,       -- the wake ring warms over this last stretch before it
	view = 160,        -- rings drawn for lairs this near
	-- the next guardian (all off by default)
	band = false,      -- marks where the next guardian will (or may) come
	best = false,      -- the best spot to stand
	arcs = false,      -- on the lair ring: where it may come, with the odds
	text = true,       -- the marks' labels
	markExplain = false, -- under a mark's label, how far it comes and why (1.21: off, the label only)
	markLook = "soft", -- the marks' rings: "soft" (one smooth ring) or "sharp" (pre-1.21: line and glow band)
	predArrow = true,  -- arrows at the screen's edge to the marks off the screen
	bandSoon = 30,     -- the marks show this many seconds before it comes
	-- the arrival: the line on the ground to a new guardian (off by default since 1.12)
	path = false,
	arrow = false,     -- and an arrow at the screen's edge while it's off the screen
	pathTime = 15,     -- for this many seconds at most
	pathStopYd = 30,   -- until you're this near it
	pathGap = 3,       -- yards between its dots
	pathSize = 0.55,   -- its dots' radius, in yards
	-- the spawn timers
	panel = true,
	locked = false,
	panelScale = 1,
	panelAlpha = 0.8,  -- its background
	panelHint = true,  -- on the next lair's row, whether its spot is marked (with the marks on)
	boxTitle = false,  -- its title (1.35.06: off by default)
	boxNext = true,    -- the next guardian's countdown in large type at its top
	boxNextElite = true,  -- 1.35.06: the next elites' beside it (Spawns.lua)
	boxNextCursed = true, -- and the next cursed chest's (one standing: the time before it crumbles)
	boxNextLook = "side", -- the countdowns "side" by side or in "lines", one under the other
	boxSoon = 10,         -- they turn to the "soon" colour this many seconds before (0: never)
	boxPulse = true,      -- and pulse then
	boxBars = true,    -- a bar under each timer, filling as it runs out (and an awake guardian's health)
	boxDist = true,    -- how far each guardian is
	boxHP = true,      -- an awake guardian's health
	boxAsleep = true,  -- rows for the sleeping guardians
	boxAwake = true,   -- for the awake ones
	boxEmpty = true,   -- for the empty lairs and their timers
	boxWakeWarn = false, -- "wakes in N yd" on a sleeping guardian's row as you near it
	boxPortal = true,  -- the goblin portal's time left, and the treasury's
	boxRift = true,    -- the rift's crystals
	boxRiftHide = true, -- the rift's row goes once its boss is dead
	boxCursed = true,  -- the cursed chest's time left (Chests.lua)
	boxGoblins = true, -- each goblin treasury's goblins caught this run (Goblins.lua)
	boxBoss = true,    -- the boss chests, and after a victory the victory chests' claim time
	boxCache = true,   -- the caches standing, their price and the nearest's distance
	boxSort = "lair",  -- "lair": by number; "time": awake, then asleep nearest, then the soonest timers
	boxWidth = 250,
	boxFontSize = 11,  -- the names
	boxTimeSize = 13,  -- the timers
	boxHeadSize = 20,  -- the countdowns at its top
	boxBarHeight = 2,  -- (1.35.06: 2, was 4)
	boxBorder = true,
	boxPad = 10,             -- the space between the box's edge and its text (0: text to the edge)
	-- the next guardian's timer, where the pointer stands while the pointer isn't showing
	nextTimer = true,
	nextTimerWhen = "hidden", -- the guardian's: "hidden": whenever the pointer isn't showing; "off": only with the pointer turned off; "always"
	nextTimerName = true,     -- the lair's name over the time
	nextTimerLabel = true,    -- "Next guardian" over that
	nextTimerSize = 26,       -- the time's text size
	nextTimerSoon = 10,       -- it turns to its "soon" colour this many seconds before (0: never)
	nextTimerAlpha = 1,
	nextTimerLocked = false,
	nextTimerElite = true,    -- 1.35.07: the next elites and cursed chest with it (Pointer.lua, Spawns.lua)
	nextTimerCursed = true,
	nextTimerStands = true,   -- a cursed chest that stands: the time before it crumbles, and how far it is
	nextTimerLook = "side",   -- "side" by side (the guardian in the middle), in "lines" under it, or "split": each its own place
	nextTimerGap = 110,       -- side by side: how far the other two are from the middle
	nextEliteSize = 20,       -- their times' text sizes
	nextCursedSize = 20,
	-- the 3D pointer to the nearest guardian
	pointer = true,
	pointerStyle = "gold",  -- the arrow: "gold" or "steel"
	pointerAsleep = true,   -- it may point at a sleeping guardian
	pointerAwake = true,    -- and at an awake one
	pointerName = true,     -- the guardian's name under it
	pointerDist = true,     -- how far it is, under that
	pointerBob = false,     -- a gentle bob
	pointerLocked = false,
	pointerSize = 72,       -- in screen units
	pointerAlpha = 1,
	pointerHideYd = 0,      -- hidden once you're this near it (0: never)
	-- the goblin portal (Portals.lua): a ring on the ground with its time left, and a movable timer
	-- with an optional arrow to it
	portalRing = true,      -- the ring round it on the ground
	portalRingYd = 4,       -- its radius
	portalRingFill = 0.25,  -- its fill, draining as the time runs out (0: no fill)
	portalRingText = true,  -- the time over it
	portalTimer = true,     -- the movable timer
	portalArrow = false,    -- the arrow to it, over the timer (off: the timer alone)
	portalArrowRift = false, -- the arrow points at the rift's open portal when no goblin portal stands
	portalLabel = true,     -- "Goblin portal" over the time
	portalDist = true,      -- how far it is, under the time
	portalStyle = "gold",   -- the arrow: "gold" or "steel"
	portalSize = 64,
	portalTextSize = 16,
	portalAlpha = 1,
	portalLocked = false,
	goblinVeil = true,      -- the game's own full-screen overlay as you step into it (Goblins.lua; false: hidden)
	goblinVeilBar = true,   -- and the loading bar on it, with or without the overlay
	-- teleport portals (Portals.lua): a ring round each with its time until it moves you
	teleRing = true,        -- a ring round each on the ground
	teleRingYd = 4,         -- its radius
	teleRingFill = 0.25,    -- its fill, draining to the move (0: no fill)
	teleRingText = true,    -- the time over it
	teleTimer = true,       -- in the movable timer (and arrow) when no goblin portal stands
	-- the damage log (Collect.lua): every run recorded in a file of its own, for the damage log page
	dpsCollect = true,      -- record runs
	dpsRuns = 20,           -- runs kept, 20 at most (the oldest go; sooner when the saved file has no room: Save.lua)
	dpsJournal = true,      -- keep the game's own lines of each run too
	dpsJournalRuns = 5,     -- for this many of the newest runs
	dpsHits = true,         -- and every hit, with auras, casts and blows taken (the same newest runs)
	-- the meter window (Meter.lua): damage, bosses, healing, damage taken
	meterShow = true,       -- the window shown
	meterTab = "damage",    -- the tab open
	meterRows = 8,          -- lines shown (the mouse wheel scrolls the rest)
	meterScale = 1,         -- its size
	meterLocked = false,    -- can't be dragged
	meterPets = "pet",      -- a pet's, summon's or item's damage, one line: "pet" named as the game's meter names it (Treant), "spell" as the spell its hits come as (Force of Nature)
	-- the "enemies cannot reach you" warning (Reach.lua): a countdown to the pull
	reachTimer = true,      -- show it
	reachSecs = 0,          -- your own time for the pull (0: the game's 3 s)
	reachSize = 22,         -- its type size
	meterBorder = true,     -- the border round it
	meterWidth = 270,       -- its width (its corner resizes it)
	editGrid = true,        -- edit mode: the grid shown
	editSnap = true,        -- edit mode: boxes snap to the grid, the screen's middle and each other
	editGridSize = 32,      -- edit mode: the grid's spacing
	-- the Lich King's Frostfall (Frostfall.lua): each meteor's spot marked, seen from anywhere
	frostfall = true,       -- mark them
	frostfallIcon = true,   -- a raid icon over each spot
	frostfallIconWhich = 8, -- which (1 Star ... 8 Skull)
	frostfallIconSize = 32,
	frostfallBeam = true,   -- a shaft of light from each spot up into the sky
	frostfallBeamWidth = 6, -- its width in yards
	frostfallTimer = true,  -- the time to each impact, under its icon
	frostfallTextSize = 16,
	frostfallArrow = true,  -- an arrow at the screen's edge to a spot off it
	-- the splits window (Splits.lua): the bosses' kill times against your best run
	splitsShow = true,      -- the window shown
	splitsLocked = false,   -- can't be dragged
	splitsBorder = true,    -- the border round it
	splitsPortals = true,   -- 1.41: a coin by each boss stretch with a goblin portal gone through, and the run's tally
	splitsScale = 1,        -- its size
	splitsWidth = 230,      -- its width (its corner resizes it)
	splitsRows = 8,         -- lines shown (the mouse wheel scrolls the rest)
	-- the treasury's goblins (Goblins.lua): a skull raid mark over each, or a ring under each
	goblinMark = true,      -- mark them
	goblinMarkHow = "skull", -- "skull" over each, "ring" under each, or "both"
	goblinMarkSize = 24,    -- the skull's size
	goblinMarkAlpha = 1,
	goblinRingYd = 1.5,     -- the ring's radius
	goblinMarkLeft = 0,     -- only once this many or fewer are left (0: always)
	goblinGuards = false,   -- the bodyguards too (a cross)
	goblinArrow = true,     -- the movable timer (and arrow) points at the nearest goblin in the treasury
	-- the rift orbs elites and guardians drop (Orbs.lua): a raid icon over each, a ring under each
	orbIcon = true,         -- the icon
	orbIconWhich = 3,       -- which raid icon (1 star, 2 circle, 3 diamond, 4 triangle, 5 moon, 6 square, 7 cross, 8 skull)
	orbIconSize = 22,
	orbIconAlpha = 1,
	orbRing = false,        -- the ring
	orbRingYd = 1,          -- its radius
	orbSound = true,        -- a sound as you pick orbs up (1.30.05; on the Sounds page since 1.30.06)
	orbSoundWhich = "coin", -- which: coin, ping, ready, warning or own (orbSoundFile)
	orbSoundEach = false,   -- once for all picked up at once (false), or once for every orb (true)
	orbSoundFile = "orb.ogg", -- your own: file names as for a skill (in LairWatch's Sounds folder, or a game sound's path)
	-- the chests (Chests.lua): a ring on each, the cursed chest's time left, and a movable timer
	-- for each kind with an optional arrow to the nearest
	chestCacheRing = true,   -- a ring round each cache (its price over it)
	chestBossRing = true,    -- round each boss chest
	chestCursedRing = true,  -- round the cursed chest, its fill draining as its 40 seconds run out
	chestCursedTimer = true, -- the cursed chest's movable timer
	chestBossTimer = true,   -- the victory chests' claim time, after a victory
	chestCacheArrow = false, -- an arrow to the nearest cache (with its price)
	chestBossArrow = false,  -- to the nearest boss chest
	chestCursedArrow = false, -- to the cursed chest, over its timer
	chestRingYd = 2.5,       -- the rings' radius
	-- map spots (Spots.lua, 1.36): where they're shown and how
	spots = true,            -- shown at all
	spotsNames = true,       -- each one's name over it
	spotsIcons = true,       -- its icon over it
	spotsRings = true,       -- a ring on the ground round it
	spotsBeams = false,      -- a beam of light up from it
	spotsDist = true,        -- how far it is, by its name
	spotsArrow = false,      -- an arrow at the screen's edge to each one off the screen
	spotsMinimap = true,     -- a pin on the minimap for each
	spotsPinEdge = false,    -- pins past the minimap's edge kept at its edge
	spotsAltClick = true,    -- an Alt-click on the minimap marks a spot there
	spotsView = 150,         -- drawn for spots this near
	spotsRingYd = 3,         -- the rings' radius (a spot can have its own)
	spotsFill = 0.18,        -- the rings' fill
	spotsIconSize = 26,
	spotsNameSize = 14,
	spotsIconUp = 3,         -- yards over the ground the icon stands
	spotsBeamWidth = 2,      -- yards
	spotsPinSize = 12,
	spotsAlpha = 1,
	spotsIcon = "skull",     -- a new spot's icon
	chestRingFill = 0.25,    -- their fill (the cursed one's drains; 0: no fill)
	chestRingText = true,    -- the cursed chest's time over its ring
	chestCachePrice = false, -- a cache's price over its ring (the box shows it already)
	chestLabel = true,       -- the chest's name over its timer
	chestDist = true,        -- how far it is, under the timer
	chestStyle = "gold",     -- the arrows: "gold" or "steel"
	chestSize = 56,
	chestTextSize = 16,
	chestAlpha = 1,
	chestLocked = false,
	-- the outline round the mouse cursor (Cursor.lua)
	cursor = true,           -- on
	cursorMode = "game",     -- "game": one of the game's own cursors in place of the pointer; "under": an outline drawn under it
	cursorGame = "Point",    -- game: which of the game's cursors (Interface\\Cursor), picked from a grid
	cursorKeep = true,       -- game: leave the game its own cursor over a unit, while targeting or holding something
	cursorShape = "outline", -- under: "outline" (only the edge) or "whole" (the gauntlet and its edge)
	cursorSize = 32,         -- under: in screen pixels (the game's own pointer is 32)
	cursorX = 0,             -- under: nudges, in screen pixels (right, down)
	cursorY = 0,
	cursorAlpha = 1,
	cursorTurn = true,       -- under: hidden while turning the camera
	-- the icons for your skills and racials (Icons.lua; each icon's own settings with it)
	icons = true,
	iconsLocked = false,
	-- look
	width = 2.5,       -- the rings' line, in screen units, at any size
	alpha = 1,
	minimap = true,    -- the minimap button
	-- the buttons by the minimap that flip the game's own settings (Toggles.lua)
	mmButtons = true,  -- shown
	mmFx = true,       -- the spell effects button
	mmNums = true,     -- the damage numbers button
	mmStyle = "ring",  -- "ring": round buttons on the minimap's edge, like the compass; "side": squares beside it
	mmFxAngle = 229,   -- on the ring: where each sits, in degrees (as the compass's minimapAngle)
	mmNumsAngle = 253,
	mmSide = "left",   -- beside it: by the minimap's "left" or "right" side, or "below" it (in a row)
	mmSize = 24,       -- each button's size
	mmGap = 4,         -- the space between them
	mmX = 0,           -- moved from that spot (shift-drag sets these)
	mmY = 0,
	mmAlpha = 1,
	mmLabels = false,  -- "FX" and "123" written on them
	mmTips = true,     -- a tooltip on each
	mmLock = false,    -- no shift-drag
	mmFxOff = "off",   -- spell effects: what a click turns them down to: "off" or "low"
	mmNumsWhat = "damage", -- numbers: "damage" (over enemies, yours and the pet's) or "all" (heals and your own floating text too)
	-- your own skills, set bonuses and jewelry (Telegraphs.lua; each one's own settings in its window)
	tele = true,
	cardPreview = false,    -- 1.40: a window beside the level-up or jewelry card you are on (1.41.02: off by default)
	cardLines = false,      -- 1.40: the cards show what they change, in their own text space (1.41.02: off by default)
	-- 1.41.02: each kind of number on its own
	cardCooldown = true, cardRoom = true, cardSize = true, cardDuration = true, cardTargets = true,
	cardDamage = true, cardBoosts = true, cardJewelry = true, cardJewelryLines = 3, cardUnchanged = true,
};
LW.DEFAULTS = DEFAULTS;
-- 1.1 made the fill off by default (the rings are lines of one width now): once, for saved settings.
-- 1.5 turned the rings round the guardians and on the lair ring off by default. 1.7 turned every
-- telegraph and predictor off, keeping the arrival line and the spawn timers. 1.9 made the gold arrow
-- the pointer and its bob off. Each once, for saved settings (a setting turned back on afterwards
-- stays on). 1.10 split the pointer's text setting into its name and its distance, each keeping the
-- one setting's value.
-- 1.12 turned the arrival line and its arrow off by default.
-- 1.35.06 gave the timers box its new look: no title and thin bars by default, once.
local SETTINGS_V = 11;

-- 1.12 shelved the rings round the guardians (their wake, reach and leash rings, the pop and the
-- lair labels): they aren't drawn and have no settings page; their settings are kept for later.
LW.RINGS_SHELVED = true;

-- The colours, each one a setting (the settings window's Colours page); the drawing reads these
-- tables, which are the saved ones once the settings load.
local COLOR_DEFAULTS = {
	asleep = { 1, 0.66, 0.2 },    -- amber: the wake ring, a sleeping guardian
	hot = { 1, 0.18, 0.1 },       -- the wake ring as you reach it
	reach = { 0.8, 0.4, 1 },      -- violet: the ability ring
	leash = { 0.4, 0.75, 1 },     -- blue: the leash ring
	edge = { 0.95, 0.95, 1 },     -- the leash ring near its edge
	awake = { 1, 0.3, 0.2 },      -- an awake guardian
	empty = { 0.62, 0.62, 0.68 }, -- an empty lair (the panel)
	new = { 1, 0.9, 0.55 },       -- the next guardian: its marks, the pop
	wait = { 0.45, 1, 0.6 },      -- the best spot to stand
	path = { 1, 0.9, 0.55 },      -- the arrival line and its arrow
	pointer = { 1, 1, 1 },        -- the 3D pointer's tint (white: its own colours)
	timer = { 1, 0.85, 0.45 },    -- the next guardian's timer
	timerSoon = { 1, 0.35, 0.2 }, -- and in its last seconds
	portal = { 0.4, 1, 0.45 },    -- the goblin portal: its ring, timer and arrow
	portalSoon = { 1, 0.35, 0.2 }, -- and in its last seconds
	teleport = { 0.45, 0.75, 1 }, -- a teleport portal: its ring, row and timer
	goblin = { 1, 0.82, 0.2 },    -- the treasury's goblins: their rings, the caught row, the timer
	goblinGuard = { 0.85, 0.3, 0.25 }, -- their bodyguards' rings
	orb = { 0.7, 0.4, 1 },        -- the rift orbs' rings
	frostfall = { 0.75, 0.9, 1 }, -- the Lich King's Frostfall: its light shafts and times
	rift = { 0.65, 0.55, 1 },     -- the rift's row in the timers box
	bar = { 1, 0.85, 0.45 },      -- the timers box's bars
	elite = { 0.5, 0.82, 1 },     -- the next elites' countdown
	chestCache = { 0.95, 0.75, 0.45 }, -- a cache: its ring, row and arrow
	chestBoss = { 1, 0.85, 0.2 },      -- a boss chest (and the victory chests)
	chestCursed = { 0.75, 0.45, 1 },   -- the cursed chest
	chestSoon = { 1, 0.35, 0.2 },      -- its last seconds (and a cache's price you can't pay)
	cursorTint = { 1, 1, 1 },          -- the outline drawn under the cursor (white: its own colours)
	spot = { 1, 0.3, 0.25 },           -- a map spot with no colour of its own (Spots.lua)
};
local COLOR = {};
for k, v in pairs(COLOR_DEFAULTS) do
	COLOR[k] = { v[1], v[2], v[3] };
end
LW.COLOR, LW.COLOR_DEFAULTS = COLOR, COLOR_DEFAULTS;

local DB, CFG;
local S = {
	lairs = {},        -- [index] = { index, state, id, name, left, hp, hpm, home, sure, gx, gy, gz, chase, H, G }
	order = {},        -- the indexes, in order
	stamp = nil,       -- AZS_LAIRS_UPDATED of the last line read
	clockAt = nil,     -- the run clock as that line came (GetTime() too, timeAt)
	timeAt = nil,
	guids = {},        -- [low 24 bits] = guid of each guardian up
	guidsAt = -10,
	hero = {},
	flash = {},        -- [index] = GetTime() its new guardian came (the pop)
	came = {},         -- [index] = GetTime() its new guardian came (the arrow)
	radii = {},        -- distances of the lairs seen from the arena's centre (the spawn ring)
	test = nil,
};
LW.state = S;

local function Print(msg)
	DEFAULT_CHAT_FRAME:AddMessage("|cffffa833LairWatch|r: " .. msg);
end
LW.Print = Print;

-- Experience gained in a run (1.36), for the experience bar's rates and the run log: the game gives
-- only the experience toward the next level (AZS_RUN.xp of .xpn) and the level, so a level up adds
-- what was still needed for it, then the new level's own. Fed with the run clock (pauses left out).
-- T.total: gained so far; T:Rate(now, over): a minute's worth, over the whole run ("run") or the last
-- `over` seconds; nil before there's enough to tell.
function LW.XPTracker()
	local T = { total = 0, samples = {} };
	function T:Reset(key)
		self.key, self.total, self.samples = key, 0, {};
		self.xp, self.need, self.lvl, self.t0, self.last = nil, nil, nil, nil, nil;
	end
	function T:Feed(xp, need, lvl, now, key)
		xp, need, lvl, now = tonumber(xp), tonumber(need), tonumber(lvl), tonumber(now);
		if not (xp and need and need > 0 and now) then
			return self.total;
		end
		-- a new run: by its key, the run clock going back, or the level going down
		if key ~= self.key or (self.last and now < self.last - 1) or (self.lvl and lvl and lvl < self.lvl) then
			self:Reset(key);
		end
		if self.xp then
			local gain;
			if lvl and self.lvl and lvl > self.lvl then
				gain = max(0, self.need - self.xp) + xp;
			else
				gain = max(0, xp - self.xp);
			end
			self.total = self.total + gain;
		else
			self.t0 = now;
		end
		self.xp, self.need, self.lvl, self.last = xp, need, lvl or self.lvl, now;
		-- a sample a second at most, the last 5 minutes
		local sm = self.samples;
		local top = sm[#sm];
		if not top or now - top[1] >= 1 then
			table.insert(sm, { now, self.total });
			while #sm > 1 and now - sm[1][1] > 300 do
				table.remove(sm, 1);
			end
		elseif top then
			top[2] = self.total;
		end
		return self.total;
	end
	function T:Rate(now, over)
		now = tonumber(now) or self.last;
		if not (now and self.t0) then
			return nil;
		end
		if over == "run" or not tonumber(over) then
			local span = now - self.t0;
			if span < 3 then
				return nil;
			end
			return self.total / span * 60;
		end
		-- the first sample no older than that (they stand in order of time: halved down to it)
		local sm, span = self.samples, tonumber(over);
		local lo, hi = 1, #sm + 1;
		while lo < hi do
			local mid = floor((lo + hi) / 2);
			if now - sm[mid][1] <= span then
				hi = mid;
			else
				lo = mid + 1;
			end
		end
		local from = sm[lo];
		if not from or now - from[1] < 3 then
			return nil;
		end
		return (self.total - from[2]) / (now - from[1]) * 60;
	end
	return T;
end
-- The saved settings and their table (nil before ADDON_LOADED).
function LW.Settings()
	return CFG, DB;
end

local function Clamp(v)
	return max(0, min(1, v));
end

local function Dist(ax, ay, bx, by)
	local dx, dy = ax - bx, ay - by;
	return sqrt(dx * dx + dy * dy);
end

local function Mix(a, b, w)
	return a[1] + (b[1] - a[1]) * w, a[2] + (b[2] - a[2]) * w, a[3] + (b[3] - a[3]) * w;
end

-- (both made once for each second and each colour, then kept: the same few come every frame)
local clocks = {};
local function Clock(sec)
	sec = max(0, ceil(sec));
	local t = clocks[sec];
	if not t then
		t = string.format("%d:%02d", floor(sec / 60), sec - 60 * floor(sec / 60));
		if sec <= 3600 then
			clocks[sec] = t;
		end
	end
	return t;
end

local function Hex(r, g, b)
	return LW.HexOf(floor(r * 255 + 0.5), floor(g * 255 + 0.5), floor(b * 255 + 0.5));
end

-- The run clock (it stands still in pauses and level-up choices), or nil before the first.
local function RunClock()
	local t = type(AZS_GetRunTime) == "function" and AZS_GetRunTime();
	return tonumber(t);
end

-- The hero's feet: the client's own place, else the API's.
-- The ground's height under you: your height while you stand or walk, kept while you're in the air
-- (a jump, a fall), so what's drawn on the ground doesn't rise and fall as you jump; lower at once
-- when you drop below it (off a ledge). The game tells an addon no ground height, so this is the
-- nearest to it: `state` keeps the last one (its `gz`).
local function Grounded()
	if type(IsFalling) == "function" then
		return not IsFalling();
	end
	return true;
end
-- The ground under you, kept through a jump: state.gz follows your height (z) while you stand or
-- walk (up and down hills too), and stays put while you're in the air, unless you drop below it (off
-- a ledge). In the air: the game's IsFalling, or, should this client not report a jump there, a
-- hop seen from the height alone: rising fast with little ground covered (6 yd/s and more, faster
-- than a slope could lift you at that pace), for at most 1.2 s or until you're back down.
-- state.x, state.y: where you are (set before the call).
function LW.GroundZ(state, z)
	if not z then
		return state.gz;
	end
	local now = GetTime();
	local air = not Grounded();
	if state.hop and (air or now - state.hop > 1.2 or z <= (state.gz or z) + 0.1) then
		state.hop = nil;
	end
	if not air and not state.hop and state.lz and state.gz and state.lt and now > state.lt and now - state.lt < 0.5 then
		local dt = now - state.lt;
		local vz = (z - state.lz) / dt;
		local hs = 0;
		if state.x and state.lx then
			local dx, dy = state.x - state.lx, state.y - state.ly;
			hs = math.sqrt(dx * dx + dy * dy) / dt;
		end
		if vz > 6 and vz > 1.3 * hs and z > state.gz + 0.05 then
			state.hop = now;
		end
	end
	if not state.gz or (not air and not state.hop) or z < state.gz then
		state.gz = z;
	end
	state.lz, state.lt, state.lx, state.ly = z, now, state.x, state.y;
	return state.gz;
end
LW.Grounded = Grounded;

local function ReadHero()
	local h = S.hero;
	h.x, h.y, h.z = nil, nil, nil;
	if type(AZS_UnitWorldPosition) == "function" then
		local x, y, z = AZS_UnitWorldPosition("player");
		h.x, h.y, h.z = tonumber(x), tonumber(y), tonumber(z);
	end
	if not (h.x and h.y) and type(AZS_GetPlayerPosition) == "function" then
		local p = AZS_GetPlayerPosition();
		if type(p) == "table" then
			h.x, h.y, h.z = tonumber(p.x), tonumber(p.y), tonumber(p.z);
		end
	end
	LW.GroundZ(h, h.z);
	return h.x ~= nil and h.y ~= nil;
end

-- In the goblin treasury (the guardians step aside there).
local function InVault()
	local v = AZS_VAULT;
	return type(v) == "table" and (v.st == "enter" or v.st == "open");
end

-- (1.41.01) the game's phase read once a frame: a dozen parts ask each frame, and it can't change
-- within one (the game's lines come between frames)
local phaseAt, phaseIn = nil, false;
local function Active_()
	if S.test then
		return true;
	end
	if not (CFG and CFG.enabled) then
		return false;
	end
	local now = GetTime();
	if now ~= phaseAt then
		phaseAt = now;
		phaseIn = type(AZS_GetPhase) == "function" and AZS_GetPhase() ~= nil;
	end
	return phaseIn;
end
local Active = Active_;
LW.Active, LW.ReadHero = Active, ReadHero;

-- ─── the arena: where new guardians can come ─────────────────────────────────────────────────

-- The arena in the game's zone data (Arenas.lua) whose centre the zone line's acx, acy name: each
-- zone's map bounds carry acx, acy to world yards (acx = (left - y) / (left - right), acy =
-- (top - x) / (top - bottom), as the zone line's writer makes them), and the arena whose
-- own centre lies there (within 25 yd; the line rounds to 4 decimals) is the one. Cached per line.
local arenaMemo = { acx = nil, acy = nil, hit = nil };
local function DataArena(acx, acy)
	if arenaMemo.acx == acx and arenaMemo.acy == acy then
		return arenaMemo.hit;
	end
	local z = AZS_ZONE or {};
	local map, mw, mh = tonumber(z.map), tonumber(z.mw), tonumber(z.mh);
	local best, bestD;
	for _, a in ipairs(LW.ARENAS or {}) do
		local b = a.b;
		if b and (not map or not a.map or a.map == map)
			and (not mw or abs((b[1] - b[2]) - mw) < 2) and (not mh or abs((b[3] - b[4]) - mh) < 2) then
			local x, y = b[3] - acy * (b[3] - b[4]), b[1] - acx * (b[1] - b[2]);
			local d = Dist(x, y, a.x, a.y);
			if d < 25 and (not bestD or d < bestD) then
				best, bestD = a, d;
			end
		end
	end
	arenaMemo.acx, arenaMemo.acy, arenaMemo.hit = acx, acy, best;
	return best;
end

-- The arena's centre in world yards, its data entry (or nil) and a key for it. The data's own
-- centre when the arena is known; else the zone line's acx, acy placed through a lair or cache row
-- that has both its world and its map place (as the API's own HeroFromMap does), then kept for the
-- arena (a moment with no such row on the map loses nothing); else through your own place and
-- GetPlayerMapPosition, when that answers for this map (the centre within 400 yd of you).
local centres = {};
local NONE = {};
local keyMap, keyX, keyY, keyText; -- the key made last, and what of
local function ArenaCentre()
	if S.test then
		return S.test.cx, S.test.cy, nil, "test";
	end
	local z = AZS_ZONE;
	if type(z) ~= "table" then
		return nil;
	end
	local acx, acy = tonumber(z.acx), tonumber(z.acy);
	if not (acx and acy) then
		return nil;
	end
	if not keyText or keyMap ~= z.map or keyX ~= acx or keyY ~= acy then
		keyMap, keyX, keyY = z.map, acx, acy;
		keyText = string.format("%s:%.4f,%.4f", tostring(z.map), acx, acy);
	end
	local key = keyText;
	local a = DataArena(acx, acy);
	if a then
		return a.x, a.y, a, key;
	end
	local mw, mh = tonumber(z.mw), tonumber(z.mh);
	if not (mw and mh and mw > 0 and mh > 0) then
		return nil;
	end
	for pass = 1, 2 do
		for _, row in ipairs((pass == 1 and AZS_LAIRS or pass == 2 and AZS_CHESTS) or NONE) do
			if type(row) == "table" then
				local x, y, mx, my = tonumber(row.x), tonumber(row.y), tonumber(row.mx), tonumber(row.my);
				if x and y and mx and my and mx >= 0 and my >= 0 then
					local cx, cy = x - (acy - my) * mh, y - (acx - mx) * mw;
					-- the map place is rounded, so the centre wavers by a yard or two from row to row:
					-- the one kept stands unless this one is well away from it
					local kept = centres[key];
					if kept and abs(kept[1] - cx) <= 3 and abs(kept[2] - cy) <= 3 then
						return kept[1], kept[2], nil, key;
					end
					centres[key] = { cx, cy };
					return cx, cy, nil, key;
				end
			end
		end
	end
	local kept = centres[key];
	if kept then
		return kept[1], kept[2], nil, key;
	end
	if type(GetPlayerMapPosition) == "function" and S.hero.x then
		local px, py = GetPlayerMapPosition("player");
		px, py = tonumber(px), tonumber(py);
		if px and py and (px ~= 0 or py ~= 0) then
			local cx, cy = S.hero.x - (acy - py) * mh, S.hero.y - (acx - px) * mw;
			if Dist(cx, cy, S.hero.x, S.hero.y) <= 400 then
				return cx, cy, nil, key;
			end
		end
	end
	return nil;
end

LW.ArenaCentre, LW.RunClock, LW.Clock, LW.Hex = ArenaCentre, RunClock, Clock, Hex;

-- The lair ring's radius from the zone data: max(radius - 8, 10).
local function DataRing(a)
	return a and max(a.r - 8, 10) or nil;
end

-- The lairs seen in this arena (a portal to the next arena starts afresh).
local function Radii(key)
	if S.radiiKey ~= key then
		S.radii, S.radiiKey, S.ringTold = {}, key, nil;
	end
	return S.radii;
end

-- A lair seen where its guardian sleeps: its distance from the centre is the spawn ring's radius.
-- The first one is checked against the zone data's ring, and a difference told once.
local function NoteRadius(home)
	local cx, cy, a, key = ArenaCentre();
	if not cx then
		return;
	end
	local radii = Radii(key);
	local d = Dist(home.x, home.y, cx, cy);
	table.insert(radii, d);
	S.radiiMid = nil; -- (RingRadius works its middle out again)
	-- where on the ring it came, kept per arena across runs (the ground rules out some stretches)
	if not S.test then
		DB.spots = DB.spots or {};
		local list = DB.spots[key] or {};
		DB.spots[key] = list;
		table.insert(list, floor(math.deg(atan2(home.y - cy, home.x - cx)) % 360 + 0.5) % 360);
		while #list > 400 do
			table.remove(list, 1);
		end
	end
	while #radii > 12 do
		table.remove(radii, 1);
	end
	local want = DataRing(a);
	if want and not S.ringTold then
		S.ringTold = true;
		DB.ringChecks = DB.ringChecks or {};
		table.insert(DB.ringChecks, { zone = a.zone, data = want, seen = floor(d * 10 + 0.5) / 10, at = time and time() or 0 });
		while #DB.ringChecks > 20 do
			table.remove(DB.ringChecks, 1);
		end
		if abs(d - want) > 3 then
			Print(string.format("this arena's lairs lie %.1f yd from its centre, not the %g yd its zone data gives: the spawn band follows the lairs now. (/lairs status)", d, want));
		end
	end
end

-- The spawn ring's radius: the middle of the lairs seen in this arena, else the zone data's.
local function RingRadius()
	if S.test then
		return S.test.ring, "test";
	end
	local cx, _, a, key = ArenaCentre();
	if not cx then
		return nil;
	end
	local radii = Radii(key);
	local n = #radii;
	if n == 0 then
		local r = DataRing(a);
		return r, r and "data" or nil;
	end
	-- (their middle, kept until another lair is seen)
	if not S.radiiMid or S.radiiOf ~= radii or S.radiiN ~= n then
		local list = {};
		for i = 1, n do
			list[i] = radii[i];
		end
		table.sort(list);
		S.radiiMid, S.radiiOf, S.radiiN = list[floor((n + 1) / 2)], radii, n;
	end
	return S.radiiMid, "seen";
end

-- ─── the leash: set, or seen ─────────────────────────────────────────────────────────────────

local function SeenLeash()
	local seen = DB and DB.leashSeen;
	if not seen or #seen == 0 then
		return nil;
	end
	local list = {};
	for i = 1, #seen do
		list[i] = seen[i].d;
	end
	table.sort(list);
	return list[floor((#list + 1) / 2)];
end

-- The leash ring's size and where it's from ("set" or "seen"), or nil.
local function LeashYd()
	if CFG.leashYd and CFG.leashYd > 0 then
		return CFG.leashYd, "set";
	end
	local seen = SeenLeash();
	if seen then
		return seen, "seen";
	end
	if S.test then
		return 60, "test";
	end
	return nil, nil;
end

-- A guardian went back to sleep while held by the same guardian: a leash, if you were far from it.
local function GaveUp(rec)
	if S.test or InVault() or not (rec.home and rec.sure) or not ReadHero() then
		return;
	end
	local d = Dist(S.hero.x, S.hero.y, rec.home.x, rec.home.y);
	if d < CFG.wakeYd then
		return;   -- you were by its lair: not a leash
	end
	DB.leashSeen = DB.leashSeen or {};
	table.insert(DB.leashSeen, { d = floor(d * 2 + 0.5) / 2, name = rec.name, at = time and time() or 0 });
	while #DB.leashSeen > 20 do
		table.remove(DB.leashSeen, 1);
	end
	Print(string.format("%s went back to sleep while you were %.1f yd from its lair: a leash, seen %d time(s). /lairs leash lists them.",
		rec.name or "A guardian", d, #DB.leashSeen));
end

-- An awake guardian is gone (slain, or the run ended): how far from its lair it was kept awake.
local function Chased(rec)
	if not S.test and rec.chase and DB then
		if rec.chase > (DB.chaseMax or 0) then
			DB.chaseMax, DB.chaseName = floor(rec.chase), rec.name;
		end
	end
	rec.chase = nil;
end

-- ─── the lairs, from AZSLAIRS ────────────────────────────────────────────────────────────────

local function Record(index)
	local rec = S.lairs[index];
	if not rec then
		rec = { index = index, H = {}, G = {} };
		S.lairs[index] = rec;
	end
	return rec;
end

local function Sort()
	local order = {};
	for index in pairs(S.lairs) do
		table.insert(order, index);
	end
	table.sort(order);
	S.order = order;
end

local function Reset()
	for _, rec in pairs(S.lairs) do
		if rec.state == "awake" then
			Chased(rec);
		end
	end
	S.lairs, S.order, S.flash, S.came, S.radii, S.radiiKey, S.ringTold = {}, {}, {}, {}, {}, nil, nil;
	S.stamp = AZS_LAIRS_UPDATED;
end
LW.Reset = Reset;

-- One AZSLAIRS line: index, state, name, id, left, x, y, z, mx, my, flag, hp, hpm per lair. A held
-- lair's x, y, z are where its guardian stands; asleep, that is the lair itself.
local function OnLine()
	S.clockAt, S.timeAt = RunClock(), GetTime();
	local seen = {};
	for i, row in ipairs(AZS_LAIRS or {}) do
		if type(row) == "table" then
			local index = tonumber(row.index) or i;
			seen[index] = true;
			local rec = Record(index);
			local id = tonumber(row.id) or 0;
			local state = tostring(row.state or "empty");
			local held = id > 0 and state ~= "empty";
			if not held then
				state = "empty";
			end
			local x, y, z = tonumber(row.x), tonumber(row.y), tonumber(row.z);
			local was, wasId = rec.state, rec.id;
			if held and was == "awake" and state == "asleep" and wasId == id then
				GaveUp(rec);
			end
			if was == "awake" and (not held or id ~= wasId) then
				Chased(rec);
			end
			if held and was ~= nil and wasId ~= id then
				-- a new guardian took the lair
				S.flash[index], S.came[index] = GetTime(), GetTime();
			end
			rec.state, rec.id = state, held and id or 0;
			local name = row.name;
			rec.name = (held and name and name ~= "" and tostring(name)) or (held and rec.name) or nil;
			rec.left = tonumber(row.left);
			rec.hp, rec.hpm = tonumber(row.hp), tonumber(row.hpm);
			if held and x and y then
				rec.gx, rec.gy, rec.gz = x, y, z or rec.gz or 0;
				-- the lair is where its guardian sleeps; one first seen awake is only a guess
				if state == "asleep" or wasId ~= id or not rec.home then
					local new = not rec.home or wasId ~= id;
					rec.home = rec.home or {};
					rec.home.x, rec.home.y, rec.home.z = x, y, z or 0;
					rec.sure = (state == "asleep");
					if new and rec.sure then
						NoteRadius(rec.home);
					end
				end
				rec.ever = true;
			end
			if held and state == "awake" and was ~= "awake" then
				rec.chase = 0;
			end
		end
	end
	for index in pairs(S.lairs) do
		if not seen[index] then
			S.lairs[index] = nil;
		end
	end
	Sort();
end

-- Reads a new line when one came.
local function Sync()
	if not S.test and AZS_LAIRS_UPDATED ~= S.stamp then
		S.stamp = AZS_LAIRS_UPDATED;
		OnLine();
	end
end

-- The time now and the time the lairs' line came, on the same clock (the run's, else the client's).
local function LineClock()
	if S.test then
		return GetTime(), S.test.start;
	end
	local now, at = RunClock(), S.clockAt;
	if not (now and at) then
		now, at = GetTime(), S.timeAt;
	end
	return now, at;
end

-- Seconds until an empty lair takes its next guardian (counted down from its line on the run clock).
local function Remaining(rec)
	if not rec.left then
		return nil;
	end
	local now, at = LineClock();
	if not (now and at) then
		return rec.left;
	end
	return max(0, rec.left - (now - at));
end
LW.Remaining = Remaining;

-- The empty lair whose guardian comes first, and in how long.
local function Soonest()
	-- (all of them on one reading of the clock)
	local best, left, now, at, read;
	for _, index in ipairs(S.order) do
		local rec = S.lairs[index];
		if rec and rec.state == "empty" and rec.left then
			if not read then
				read = true;
				now, at = LineClock();
			end
			local l = (now and at) and max(0, rec.left - (now - at)) or rec.left;
			if not left or l < left then
				best, left = rec, l;
			end
		end
	end
	return best, left;
end
LW.Soonest = Soonest;

-- Each guardian's guid (its lair's id is the guid's low 24 bits), twice a second.
local GUARDIANS = { kinds = { "guardian" } };
local function RefreshGuids()
	local now = GetTime();
	if now - S.guidsAt < 0.5 then
		return;
	end
	S.guidsAt = now;
	for k in pairs(S.guids) do
		S.guids[k] = nil;
	end
	if type(AZS_GetWorldAnchors) ~= "function" then
		return;
	end
	local res = AZS_GetWorldAnchors(GUARDIANS, nil, 32);
	local list = type(res) == "table" and res.entries;
	if type(list) ~= "table" then
		return;
	end
	for _, e in ipairs(list) do
		if type(e) == "table" and tonumber(e.unitId) and type(e.guid) == "string" then
			S.guids[tonumber(e.unitId)] = e.guid;
		end
	end
end

-- Where an awake guardian stands now: its unit, smooth each frame, else its lair line's place.
local GuardianAt;
function GuardianAt(rec, now)
	if rec.testOrbit then
		local a = now * 0.45;
		return rec.home.x + rec.testOrbit * cos(a), rec.home.y + rec.testOrbit * sin(a), rec.home.z;
	end
	local guid = S.guids[rec.id];
	if guid and type(AZS_UnitWorldPosition) == "function" then
		local x, y, z = AZS_UnitWorldPosition(guid);
		x, y, z = tonumber(x), tonumber(y), tonumber(z);
		if x and y then
			return x, y, z or rec.gz or 0;
		end
	end
	return rec.gx, rec.gy, rec.gz;
end
LW.GuardianAt = GuardianAt;

-- ─── drawing ─────────────────────────────────────────────────────────────────────────────────

-- The ground at (x, y, z) on the screen: a frame round that point, else (the point off the screen
-- and the client giving no place there) one round the hero at that height, the same ground plane.
-- True and the point's place (cu, cv) in the frame.
local function FrameAt(H, x, y, z)
	if D.Frame(H, x, y, z, 8) then
		return true, 0, 0;
	end
	local h = S.hero;
	if h.x and D.Frame(H, h.x, h.y, z, 6) then
		return true, x - h.x, y - h.y;
	end
	return false;
end

local function DrawAsleep(rec, now, hx, hy, alpha)
	local home = rec.home;
	local d = Dist(hx, hy, home.x, home.y);
	if d > CFG.view then
		return;
	end
	if not (CFG.wake or CFG.pop or CFG.lairText) then
		return;
	end
	local ok, cu, cv = FrameAt(rec.H, home.x, home.y, home.z);
	if not ok then
		return;
	end
	local R = CFG.wakeYd;
	local warn = max(1, CFG.warnYd);
	local w = Clamp((warn - (d - R)) / warn);
	local beat = 0.5 + 0.5 * sin(now * 2 * PI * (0.6 + 2.0 * w));
	local r, g, b = Mix(COLOR.asleep, COLOR.hot, w);
	if CFG.wake then
		D.Ring(rec.H, cu, cv, R, r, g, b,
			alpha * (0.6 + 0.25 * w + 0.15 * w * beat),
			CFG.width * (1 + 0.5 * w),
			alpha * ((CFG.glow and 0.18 or 0) + 0.3 * w * beat),
			CFG.fill and alpha * (0.04 + 0.1 * w) or 0);
	end
	if CFG.wake then
		D.Rune(rec.H, cu, cv, 2.6, now * 0.35, r, g, b, alpha * 0.85);
	end
	-- a new guardian: a ring popping out to its wake range
	local at = CFG.pop and S.flash[rec.index];
	if at then
		local p = (now - at) / 1.4;
		if p >= 1 then
			S.flash[rec.index] = nil;
		elseif p >= 0 then
			local c = COLOR.new;
			D.Ring(rec.H, cu, cv, 3 + (R - 3) * p, c[1], c[2], c[3], alpha * (1 - p), CFG.width * 1.6, alpha * 0.35 * (1 - p), 0);
		end
	end
	if CFG.lairText and d <= 90 then
		local sx, sy = D.Screen(home.x, home.y, home.z + 4.5);
		if sx then
			local text = rec.name or "Guardian";
			if d - R <= warn then
				text = text .. "\n" .. (d - R > 0 and string.format("wakes in %d yd", ceil(d - R)) or "waking");
			end
			D.Label(sx, sy, text, r, g, b, alpha, 12);
		end
	end
end

local function DrawAwake(rec, now, hx, hy, alpha)
	local gx, gy, gz = GuardianAt(rec, now);
	local home = rec.home;
	-- the leash, round its lair, dashed
	if home and (rec.sure or rec.testOrbit) then
		if not S.test and not InVault() then
			rec.chase = max(rec.chase or 0, Dist(hx, hy, home.x, home.y));
		end
		local L = CFG.leash and LeashYd();
		local d = Dist(hx, hy, home.x, home.y);
		if L and d <= L + CFG.view or d <= CFG.view then
			local ok, cu, cv = FrameAt(rec.H, home.x, home.y, home.z);
			if ok and L then
				local warn = max(1, CFG.warnYd);
				local w = Clamp((d - (L - warn)) / warn);
				local r, g, b = Mix(COLOR.leash, COLOR.edge, w);
				D.Ring(rec.H, cu, cv, L, r, g, b, alpha * (0.55 + 0.4 * w), CFG.width, alpha * 0.25 * w, 0, true);
			end
			if ok and CFG.wake then
				D.Rune(rec.H, cu, cv, 2.6, -now * 0.8, COLOR.awake[1], COLOR.awake[2], COLOR.awake[3], alpha * 0.75);
			end
		end
	end
	-- its ability reach, round itself
	if CFG.reach and gx and gy then
		local d = Dist(hx, hy, gx, gy);
		local ok, cu, cv;
		if d <= CFG.view then
			ok, cu, cv = FrameAt(rec.G, gx, gy, gz or 0);
		end
		if ok then
			local inside = d <= CFG.reachYd;
			local beat = 0.5 + 0.5 * sin(now * 2 * PI * 1.5);
			local c = COLOR.reach;
			D.Ring(rec.G, cu, cv, CFG.reachYd, c[1], c[2], c[3],
				alpha * (inside and (0.75 + 0.25 * beat) or 0.5),
				CFG.width * (inside and 1.4 or 1),
				alpha * ((CFG.glow and 0.15 or 0) + (inside and 0.25 * beat or 0)),
				CFG.fill and alpha * (inside and 0.08 or 0.03) or 0);
		end
	end
end

-- ─── the next guardian: where it will come, before it comes; the way to it once it has ───────
--
-- The spot is rolled on the tick the lair fills, from the sim's
-- one shared random stream (drawn on by 36 systems), as up to 48 uniform tries on the
-- ring (two passes of 24). A try 50 yd or more from you and from every lair held is taken at once; if
-- none is, the try farthest from you and the lairs (the nearer of them) is taken. So:
--   * where none is (small arenas: most raids, Gurubashi, Karazhan...; or wherever you stand so), it
--     comes at the ring point farthest from you and the lairs, give or take the tries' spread: the
--     addon marks that spot and how far off it may land. It moves as you move: you choose it;
--   * where some of the ring is 50 yd+ from you and the lairs, each such point is as likely as the
--     next: the addon marks the middle of each such stretch with its odds and its reach;
--   * on every map, the best spot to stand: the one from which it comes nearest (by the same rule).

local RING_N = 180;    -- the ring's points for the rule, 2 degrees apart
local FINE_N = 360;    -- the ring's points for the prediction, 1 degree apart
local TRIES = 24;      -- the tries it's the best of, at the least (a pass; the second adds 24 more)
local SP = { key = nil, hx = {}, hy = {}, xs = {}, ys = {}, fx = {}, fy = {}, fc = {}, order = {}, likely = {}, held = {}, heldOk = {},
	seenOk = {}, ok = {}, H = {}, W = {}, B = {}, P = {}, Q = {} };
-- the lairs seen in an arena before its ground is learned, and how near a seen one a point must lie
local LEARN_MIN, LEARN_TOL = 40, 10;
LW.spawn = SP;

-- The ring's points and the lairs held now (their spots): set again when either changes.
-- The ring and the lairs held are taken as changed only when something moved a yard and a half: a
-- centre or a lair's place that wavers in its last digit from line to line would otherwise start
-- the best spot's search and the prediction over every frame (1.12's frame rate with Best spot on).
local SETUP_TOL = 1.5;
local function Setup(cx, cy, R)
	local held = SP.held;
	for i = #held, 1, -1 do
		held[i] = nil;
	end
	for _, index in ipairs(S.order) do
		local rec = S.lairs[index];
		if rec and rec.state ~= "empty" and rec.home then
			table.insert(held, rec.home);
		end
	end
	local same = SP.cx and abs(cx - SP.cx) <= SETUP_TOL and abs(cy - SP.cy) <= SETUP_TOL and abs(R - SP.R) <= SETUP_TOL
		and #held == #SP.hx;
	if same then
		for j = 1, #held do
			if abs(held[j].x - SP.hx[j]) > SETUP_TOL or abs(held[j].y - SP.hy[j]) > SETUP_TOL then
				same = false;
				break;
			end
		end
	end
	if not same then
		if not SP.cx or abs(cx - SP.cx) > 30 or abs(cy - SP.cy) > 30 then
			SP.shown = nil;   -- another arena: its old best spot doesn't stand meanwhile
		end
		SP.gen = (SP.gen or 0) + 1;
		SP.key = tostring(SP.gen);
		for j = #SP.hx, 1, -1 do
			SP.hx[j], SP.hy[j] = nil, nil;
		end
		for j = 1, #held do
			SP.hx[j], SP.hy[j] = held[j].x, held[j].y;
		end
		local s2 = SPACING * SPACING;
		for i = 1, RING_N do
			local th = 2 * PI * (i - 1) / RING_N;
			local x, y = cx + R * cos(th), cy + R * sin(th);
			SP.xs[i], SP.ys[i] = x, y;
			local good = true;
			for j = 1, #held do
				local dx, dy = x - held[j].x, y - held[j].y;
				if dx * dx + dy * dy < s2 then
					good = false;
					break;
				end
			end
			SP.heldOk[i] = good;
		end
		for j = 1, FINE_N do
			local th = 2 * PI * (j - 1) / FINE_N;
			SP.fx[j], SP.fy[j] = cx + R * cos(th), cy + R * sin(th);
		end
		SP.cx, SP.cy, SP.R = cx, cy, R;
		SP.pkey = nil;
		SP.best = nil;   -- the best spot to stand: found again, a few dozen points a frame
	end
	-- the stretches lairs have come at in this arena: once 40 or more were seen, a point more than
	-- 10 degrees from all of them is taken as ground the game turns down (walls, water)
	local _, _, _, key = ArenaCentre();
	local spots = DB and DB.spots and DB.spots[key];
	local n = spots and #spots or 0;
	if SP.seenKey ~= key or SP.seenN ~= n then
		SP.seenKey, SP.seenN = key, n;
		SP.learned = n >= LEARN_MIN;
		local bins = {};
		for j = 1, n do
			bins[spots[j]] = true;
		end
		for i = 1, RING_N do
			local deg = (i - 1) * 360 / RING_N;
			local seen = not SP.learned;
			for dd = -LEARN_TOL, LEARN_TOL do
				if seen then
					break;
				end
				seen = bins[floor(deg + dd + 0.5) % 360] or false;
			end
			SP.seenOk[i] = seen;
		end
		SP.best = nil;
	end
end

-- Standing at (px, py): how many ring points keep the rule (50 yd from you and the lairs), and into
-- `ok` those it may come at (with the learned ground, when that leaves any). The count is the rule's.
local function Allowed(px, py, ok)
	local s2 = SPACING * SPACING;
	local n, nl = 0, 0;
	local xs, ys, heldOk, seenOk = SP.xs, SP.ys, SP.heldOk, SP.learned and SP.seenOk;
	for i = 1, RING_N do
		local good = heldOk[i];
		if good then
			local dx, dy = xs[i] - px, ys[i] - py;
			good = dx * dx + dy * dy >= s2;
		end
		if good then
			n = n + 1;
			if seenOk and seenOk[i] then
				nl = nl + 1;
			end
		end
		if ok then
			ok[i] = good;
		end
	end
	local learned = SP.learned and nl > 0;
	if ok and learned then
		for i = 1, RING_N do
			ok[i] = ok[i] and SP.seenOk[i];
		end
	end
	return n, learned and nl or n, learned;
end
LW.Allowed = Allowed;

-- Standing at (px, py) with no ring point keeping the rule: where it comes. The ring point farthest
-- from you and the lairs (index into fx/fy), the 90% set of where the best of TRIES tries lands (the
-- top 1 - 0.1^(1/TRIES) of points by that distance; into SP.likely), its reach either side of the
-- best in yards, and whether the ring is so even round you that the best isn't pinned (you stand at
-- its middle with no lair held). Worked out again only as you move a yard.
local farthest; -- the distances being sorted (SP.fc)
local function Farther(a, b)
	return farthest[a] > farthest[b];
end
local function Predict(px, py)
	-- (standing still: the same as last time)
	if SP.pkey and SP.ppx == px and SP.ppy == py and SP.pgen == SP.key then
		return SP.pbest, SP.pspread, SP.pflat;
	end
	SP.ppx, SP.ppy, SP.pgen = px, py, SP.key;
	local key = string.format("%.0f,%.0f;", px, py) .. SP.key;
	if SP.pkey == key then
		return SP.pbest, SP.pspread, SP.pflat;
	end
	SP.pkey = key;
	local c, order, held = SP.fc, SP.order, SP.held;
	local lo, hi, bi;
	local fx, fy, nh = SP.fx, SP.fy, #held;
	for j = 1, FINE_N do
		local x, y = fx[j], fy[j];
		local v = Dist(x, y, px, py);
		for k = 1, nh do
			local d = Dist(x, y, held[k].x, held[k].y);
			if d < v then
				v = d;
			end
		end
		c[j] = v;
		order[j] = j;
		if not hi or v > hi then
			hi, bi = v, j;
		end
		if not lo or v < lo then
			lo = v;
		end
	end
	farthest = c;
	table.sort(order, Farther);
	local k = ceil(FINE_N * (1 - 0.1 ^ (1 / TRIES)));
	local spread = 0;
	for j = 1, FINE_N do
		SP.likely[j] = false;
	end
	for r = 1, k do
		local j = order[r];
		SP.likely[j] = true;
		local dj = abs(j - bi);
		spread = max(spread, min(dj, FINE_N - dj));
	end
	SP.pbest, SP.pspread, SP.pflat = bi, spread * 2 * PI / FINE_N * SP.R, (hi - lo) < 2;
	return SP.pbest, SP.pspread, SP.pflat;
end
LW.Predict = Predict;

-- Standing at (px, py): how far from you the next guardian comes, by the rule. Some ring points 50 yd
-- from you and the lairs: on average over them (the learned ground's, when it leaves any); none: the
-- ring point farthest from you and the lairs (where the best of its tries comes). And whether that's
-- the pinned case.
local function SpawnDistance(px, py)
	local s2 = SPACING * SPACING;
	local sum, n, suml, nl = 0, 0, 0, 0;
	local xs, ys, heldOk, seenOk = SP.xs, SP.ys, SP.heldOk, SP.learned and SP.seenOk;
	for i = 1, RING_N do
		if heldOk[i] then
			local dx, dy = xs[i] - px, ys[i] - py;
			local d2 = dx * dx + dy * dy;
			if d2 >= s2 then
				local d = sqrt(d2);
				sum, n = sum + d, n + 1;
				if seenOk and seenOk[i] then
					suml, nl = suml + d, nl + 1;
				end
			end
		end
	end
	if nl > 0 then
		return suml / nl, false;
	end
	if n > 0 then
		return sum / n, false;
	end
	local best, bx, by;
	local held = SP.held;
	local nh = #held;
	for i = 1, RING_N do
		local x, y = xs[i], ys[i];
		local c = Dist(x, y, px, py);
		for j = 1, nh do
			local d = Dist(x, y, held[j].x, held[j].y);
			if d < c then
				c = d;
			end
		end
		if not best or c > best then
			best, bx, by = c, x, y;
		end
	end
	return Dist(bx, by, px, py), true;
end
LW.SpawnDistance = SpawnDistance;

-- The best spot to stand: of points across the arena (its centre, then rings at 15% to 90% of the
-- lair ring's radius, 24 round each, then a finer look round the best), the one from which it comes
-- nearest. Twenty points a frame, so no frame stalls; found again when the lairs held change.
local BEST_F = { 0.15, 0.3, 0.45, 0.6, 0.75, 0.9 };
local function BestStep()
	local w = SP.best;
	if not w then
		w = { cands = { { SP.cx, SP.cy } }, i = 1 };
		for _, f in ipairs(BEST_F) do
			local r = SP.R * f;
			for a = 0, 23 do
				local th = 2 * PI * a / 24;
				table.insert(w.cands, { SP.cx + r * cos(th), SP.cy + r * sin(th) });
			end
		end
		SP.best = w;
	end
	if w.done then
		SP.shown = w;
		return w;
	end
	local stop = min(#w.cands, w.i + 19);
	for i = w.i, stop do
		local c = w.cands[i];
		local d, pinned = SpawnDistance(c[1], c[2]);
		if not w.d or d < w.d - 1e-9 then
			w.d, w.x, w.y, w.pinned = d, c[1], c[2], pinned;
		end
	end
	w.i = stop + 1;
	if w.i > #w.cands and not w.refined then
		w.refined = true;
		local step = max(2, SP.R * 0.05);
		local bx, by = w.x, w.y;
		for dx = -2, 2 do
			for dy = -2, 2 do
				local x, y = bx + dx * step, by + dy * step;
				if (dx ~= 0 or dy ~= 0) and Dist(x, y, SP.cx, SP.cy) <= SP.R then
					table.insert(w.cands, { x, y });
				end
			end
		end
	end
	w.done = w.refined and w.i > #w.cands;
	if w.done then
		SP.shown = w;
		return w;
	end
	-- still looking: the last answer stands meanwhile (no spot hopping about as it searches)
	return SP.shown;
end
LW.BestStep = BestStep;

-- The allowed points from where you stand, by angle; and the likely points of the prediction.
local function BandMask(th)
	local i = floor(((th / (2 * PI)) % 1) * RING_N + 0.5) % RING_N + 1;
	return SP.ok[i];
end
local function LikelyMask(th)
	local j = floor(((th / (2 * PI)) % 1) * FINE_N + 0.5) % FINE_N + 1;
	return SP.likely[j];
end

-- An arrow at the screen's edge toward a ground point off the screen, and a label by it.
local function EdgeArrow(hx, hy, hz, tx, ty, tz, text, c, a)
	if D.Screen(tx, ty, tz) then
		return false;
	end
	local W, Hh = D.ScreenSize();
	local d = Dist(hx, hy, tx, ty);
	local ax, ay = D.Screen(hx, hy, hz or tz);
	local bx, by;
	if type(AZS_ProjectWorldPoint) == "function" and d > 0.1 then
		local step = min(6, d);
		bx, by = AZS_ProjectWorldPoint(hx + (tx - hx) / d * step, hy + (ty - hy) / d * step, hz or tz);
	end
	if not (ax and bx) then
		return false;
	end
	local dx, dy = bx - ax, by - ay;
	local len = sqrt(dx * dx + dy * dy);
	if len < 0.01 then
		return false;
	end
	dx, dy = dx / len, dy / len;
	local margin = 70;
	local t = min((W / 2 - margin) / max(abs(dx), 1e-6), (Hh / 2 - margin) / max(abs(dy), 1e-6));
	local x, y = W / 2 + dx * t, Hh / 2 + dy * t;
	D.Arrow(x, y, 40, atan2(dx, dy), c[1], c[2], c[3], a);
	D.Label(x, y - 42, text, c[1], c[2], c[3], a, 12);
	return true;
end
LW.EdgeArrow = EdgeArrow;

-- Soft dots on the ground from you to (tx, ty, tz), a pulse running along them toward it.
local function Path(now, hx, hy, hz, tx, ty, tz, c, a)
	local d = Dist(hx, hy, tx, ty);
	local gap = max(1, CFG.pathGap or 3);
	if d < 2 * gap + 2 then
		return;
	end
	local okA, au, av = FrameAt(SP.P, hx, hy, hz or tz);
	local okB, bu, bv = FrameAt(SP.Q, tx, ty, tz);
	local ux, uy = (tx - hx) / d, (ty - hy) / d;
	local n = min(80, floor((d - 2 * gap) / gap));
	local size = CFG.pathSize or 0.55;
	for i = 1, n do
		local s = gap + i * gap;
		local f = s / d;
		local wave = 0.5 + 0.5 * cos((s / 18 - now * 1.6) * 2 * PI);
		local aa = a * (0.35 + 0.65 * wave);
		-- the near half on your ground, the far half on its own (they may stand at other heights)
		if f < 0.5 and okA then
			D.Ground(SP.P, D.T.disc, au + ux * s, av + uy * s, size, 0, c[1], c[2], c[3], aa, "ADD", "ARTWORK");
		elseif okB then
			D.Ground(SP.Q, D.T.disc, bu - ux * (d - s), bv - uy * (d - s), size, 0, c[1], c[2], c[3], aa, "ADD", "ARTWORK");
		end
	end
end

local function LairHeight(hz)
	local zs, zn = 0, 0;
	for _, index in ipairs(S.order) do
		local l = S.lairs[index];
		if l and l.home and l.home.z then
			zs, zn = zs + l.home.z, zn + 1;
		end
	end
	return zn > 0 and zs / zn or hz or 0;
end

-- A place the next guardian may come, marked: a ring of `size` yd and a rune there, a label over it,
-- an arrow to it while it's off the screen (`arrow`: its text); where it would wake, with the wake
-- rings on.
-- Its ring, rune and wake ring are laid once and kept (Draw.lua D.KeepAround) while they look the
-- same on the screen to a pixel and a half; the beat only fades the lot (one call a frame), and the
-- rune stands still. Until 1.13 every piece was set again every frame for the beat and the turning
-- rune, a couple of hundred calls a frame.
local MARK_KEYS = {};
-- A mark's label without its explanation (markExplain off): only its first line.
local function FirstLine(text)
	local i = string.find(text, "\n", 1, true);
	return i and string.sub(text, 1, i - 1) or text;
end
LW.FirstLine = FirstLine;
local function Mark(now, hx, hy, hz, px, py, z, label, size, arrow, beat, alpha, faint)
	local c = COLOR.new;
	local a = alpha * (faint and 0.7 or 1);
	local ok, pu, pv = FrameAt(SP.W, px, py, z);
	if ok then
		SP.marks = (SP.marks or 0) + 1;
		local key = MARK_KEYS[SP.marks];
		if not key then
			key = "lairwatch-mark-" .. SP.marks;
			MARK_KEYS[SP.marks] = key;
		end
		local wakeR = CFG.wake and CFG.wakeYd or 0;
		local wc = COLOR.asleep;
		if D.KeepAround(key, SP.W, pu, pv, max(size, wakeR), a * (0.8 + 0.2 * beat), 1.5, size * 1000 + wakeR + (CFG.markLook == "sharp" and 0.5 or 0),
			CFG.width * 100, c[1] * 1e6 + c[2] * 1e3 + c[3], wc[1] * 1e6 + wc[2] * 1e3 + wc[3]) == false then
			if CFG.markLook == "sharp" or not D.SoftRing(SP.W, pu, pv, size, c[1], c[2], c[3], 1, 0.35) then
				D.Ring(SP.W, pu, pv, size, c[1], c[2], c[3], 1, CFG.width * 1.6, CFG.markLook == "sharp" and 0.18 or 0, 0);
			end
			D.Rune(SP.W, pu, pv, size * 0.65, 0, c[1], c[2], c[3], 0.9);
			if CFG.wake then
				D.Ring(SP.W, pu, pv, CFG.wakeYd, wc[1], wc[2], wc[3], 0.4, CFG.width, 0, 0, true);
			end
			D.Done();
		end
	end
	if CFG.text and label then
		if not CFG.markExplain then
			label = FirstLine(label);
		end
		local sx, sy = D.Screen(px, py, z + 4);
		if sx then
			D.Label(sx, sy, label, c[1], c[2], c[3], a, 12);
		end
	end
	if CFG.predArrow and arrow then
		EdgeArrow(hx, hy, hz, px, py, z, arrow, c, a * 0.9);
	end
end

-- The stretches of the ring in SP.ok: { first point, length } each; and whether it's all of it.
local function Stretches()
	local segs, start = {}, nil;
	local allowed = SP.ok;
	for i = 1, RING_N do
		if not allowed[i] then
			start = i;
			break;
		end
	end
	if not start then
		return segs, true;
	end
	local i, seen = start, 0;
	while seen < RING_N do
		if allowed[i] then
			local first, len = i, 0;
			while allowed[i] and seen < RING_N do
				len, seen = len + 1, seen + 1;
				i = i % RING_N + 1;
			end
			table.insert(segs, { first, len });
		else
			seen, i = seen + 1, i % RING_N + 1;
		end
	end
	return segs, false;
end

-- A stretch's middle on the ground (between two ring points when it has an even number of them).
local function Middle(first, len)
	local th = ((first - 1) + (len - 1) / 2) * 2 * PI / RING_N;
	return SP.cx + SP.R * cos(th), SP.cy + SP.R * sin(th);
end

-- How far either side of its middle a stretch of `len` ring points reaches, in yards along the ring.
local function Reach(len)
	return (len - 1) / 2 * 2 * PI / RING_N * SP.R;
end

-- The best spot to stand, marked in green, with how near the guardian comes from there and from you.
local function DrawBest(w, now, hx, hy, hz, z, beat, alpha)
	if not (w and w.x) then
		return;
	end
	local gc = COLOR.wait;
	local here = Dist(hx, hy, w.x, w.y) <= 5;
	local ok, wu, wv = FrameAt(SP.B, w.x, w.y, z);
	if ok then
		-- laid once and kept (as Mark); the beat fades it, the rune stands still
		if D.KeepAround("lairwatch-best", SP.B, wu, wv, 3, alpha * (here and 1 or 0.75 + 0.25 * beat), 1.5, (here and 1 or 0) + (CFG.markLook == "sharp" and 2 or 0),
			CFG.width * 100, gc[1] * 1e6 + gc[2] * 1e3 + gc[3]) == false then
			local la = here and 0.95 or 0.9;
			if CFG.markLook == "sharp" or not D.SoftRing(SP.B, wu, wv, 3, gc[1], gc[2], gc[3], la, here and 0.5 or 0.3) then
				D.Ring(SP.B, wu, wv, 3, gc[1], gc[2], gc[3], la, CFG.width * (here and 1.6 or 1.3), CFG.markLook == "sharp" and (here and 0.35 or 0.2) or 0, 0);
			end
			D.Rune(SP.B, wu, wv, 2, 0, gc[1], gc[2], gc[3], 0.8);
			D.Done();
		end
	end
	if CFG.text then
		local sx, sy = D.Screen(w.x, w.y, z + 3);
		if sx then
			-- how near it comes from where you are: worked out again as you move half a yard
			local bl = SP.bl;
			if not bl then
				bl = {};
				SP.bl = bl;
			end
			if bl.key ~= SP.key or not bl.x or abs(bl.x - hx) > 0.5 or abs(bl.y - hy) > 0.5 then
				bl.key, bl.x, bl.y = SP.key, hx, hy;
				bl.mine = floor(SpawnDistance(hx, hy) + 0.5);
			end
			local d = floor(w.d + 0.5);
			if not CFG.markExplain then
				if bl.here ~= here or bl.short ~= true then
					bl.d, bl.short, bl.here = nil, true, here;
					bl.text = here and "you're on the best spot" or "best spot";
				end
			elseif bl.d ~= d or bl.mineT ~= bl.mine or bl.here ~= here or bl.pinned ~= w.pinned or bl.short then
				bl.d, bl.mineT, bl.here, bl.pinned, bl.short = d, bl.mine, here, w.pinned, nil;
				bl.text = string.format("%s\nit comes ~%d yd from here%s\n(from where you are: ~%d)",
					here and "you're on the best spot" or "best spot", d,
					w.pinned and ", where it's farthest from you" or " on average", bl.mine);
			end
			D.Label(sx, sy, bl.text, gc[1], gc[2], gc[3], alpha, 12);
		end
	end
	if CFG.predArrow and not here then
		EdgeArrow(hx, hy, hz, w.x, w.y, z, "best spot", gc, alpha * 0.85);
	end
end

-- Before it comes, from 30 s out, on every map (each case is the game's own rule):
--   * no ring point is 50 yd from you and the lairs: it comes where it's farthest from you and the
--     lairs, to a few yards: one mark ("pinned");
--   * the points that are lie in one stretch: it comes in it, any point alike: one mark at its
--     middle with its reach ("stretch");
--   * in several stretches: a mark at each one's middle with its odds and reach ("spread");
--   * all of the ring: anywhere on it ("anywhere");
--   and the best spot to stand, in green.
local function DrawNext(now, hx, hy, hz, alpha)
	local rec, left = Soonest();
	if not ((CFG.band or CFG.best or CFG.arcs) and rec and left and left <= CFG.bandSoon) then
		SP.mode = nil;
		return;
	end
	local cx, cy = ArenaCentre();
	local R = RingRadius();
	if not (cx and R) then
		SP.mode = nil;
		return;
	end
	Setup(cx, cy, R);
	SP.marks = 0;
	local w = CFG.best and BestStep() or nil;
	local marks = CFG.band;
	local z = LairHeight(hz);
	local k = Clamp(1 - left / max(1, CFG.bandSoon));
	local beat = 0.5 + 0.5 * sin(now * 2 * PI * (0.5 + 1.5 * k));
	local c = COLOR.new;
	local nrule, n, learned = Allowed(hx, hy, SP.ok);
	local ok, cu, cv = FrameAt(SP.H, cx, cy, z);
	local when = Clock(left);
	if nrule == 0 then
		SP.mode, SP.places = "pinned", 1;
		local bi, spread, flat = Predict(hx, hy);
		if ok and CFG.arcs then
			D.Arc(SP.H, cu, cv, R, CFG.width * 1.6, c[1], c[2], c[3], alpha * (0.6 + 0.35 * k), false, LikelyMask);
		end
		if marks then Mark(now, hx, hy, hz, SP.fx[bi], SP.fy[bi], z, string.format("next guardian here · %s\n%s\nit comes where it's farthest from you and the lairs", when,
			flat and "you're at the middle: step aside and it comes opposite you" or string.format("within ~%d yd (9 in 10)", max(1, ceil(spread)))),
			4, "next guardian · " .. when, beat, alpha); end
	else
		local segs, whole = Stretches();
		-- (anywhere on the ring: the ring itself is the mark, so it's drawn with the marks on even
		-- with the lair ring's arcs off)
		if ok and (CFG.arcs or (marks and whole)) then
			D.Arc(SP.H, cu, cv, R, CFG.width * (1 + 0.4 * k), c[1], c[2], c[3], alpha * (0.5 + 0.4 * k), false, BandMask);
		end
		local star = learned and " (from the lairs seen here)" or "";
		if whole then
			-- Every ring point is 50 yd from you and the lairs (a large map, or you near its middle):
			-- it may come anywhere on the ring. Until 1.12 that drew no mark at all, only a label with
			-- the labels on, so on a large map nothing showed until you went back far enough toward
			-- the ring to rule part of it out. Now the nearest place it can come is marked (faintly,
			-- as it's no more likely than the rest), with its label and an arrow to it off the screen.
			SP.mode, SP.places = "anywhere", 1;
			if marks then
				local bi, bd;
				for i = 1, RING_N do
					local d = Dist(SP.xs[i], SP.ys[i], hx, hy);
					if not bd or d < bd then
						bi, bd = i, d;
					end
				end
				Mark(now, hx, hy, hz, SP.xs[bi], SP.ys[bi], z, string.format("next guardian: anywhere on this ring · %s\nnearest it can come: ~%d yd", when,
					floor(bd + 0.5)), 4, "next guardian · anywhere on the ring · " .. when, beat, alpha, true);
			end
		elseif #segs == 1 then
			SP.mode, SP.places = "stretch", 1;
			local first, len = segs[1][1], segs[1][2];
			local mx, my = Middle(first, len);
			if marks then
				Mark(now, hx, hy, hz, mx, my, z, string.format("next guardian here · %s\nwithin ~%d yd either side%s", when,
					max(1, ceil(Reach(len))), star), 4, "next guardian · " .. when, beat, alpha);
			end
		else
			SP.mode = "spread";
			local top = 0;
			for _, sg in ipairs(segs) do
				top = max(top, sg[2]);
			end
			local places, toldTop = 0, false;
			for _, sg in ipairs(segs) do
				local first, len = sg[1], sg[2];
				local share = len / n;
				if share >= 0.04 then
					places = places + 1;
					local mx, my = Middle(first, len);
					local isTop = len == top and not toldTop;
					toldTop = toldTop or isTop;
					if marks then Mark(now, hx, hy, hz, mx, my, z,
						string.format("%snext guardian: %d%% here%s\nwithin ~%d yd either side", isTop and (when .. " · ") or "",
							floor(share * 100 + 0.5), star, max(1, ceil(Reach(len)))),
						isTop and 4 or 3, isTop and string.format("next guardian · %d%% · %s", floor(share * 100 + 0.5), when) or nil,
						beat, alpha, not isTop); end
				end
			end
			SP.places = places;
		end
	end
	if w then
		DrawBest(w, now, hx, hy, hz, z, beat, alpha);
	end
end

-- Once it has come: the way to it on the ground, and an arrow while it's off the screen, until you're
-- within its ability reach or 15 s have gone.
local function DrawCome(now, hx, hy, hz, alpha)
	for index, at in pairs(S.came) do
		local rec = S.lairs[index];
		local age = now - at;
		local home = rec and rec.home;
		local life = max(1, CFG.pathTime or 15);
		if age > life or not home or Dist(hx, hy, home.x, home.y) <= (CFG.pathStopYd or 30) then
			S.came[index] = nil;
		elseif age >= 0 then
			local c = COLOR.path;
			local fade = alpha * min(1, (life - age) / 2);
			if CFG.path then
				Path(now, hx, hy, hz, home.x, home.y, home.z, c, fade * 0.9);
			end
			if CFG.arrow then
				EdgeArrow(hx, hy, hz, home.x, home.y, home.z,
					string.format("%s %d yd", rec.name or "Guardian", floor(Dist(hx, hy, home.x, home.y) + 0.5)), c, fade);
			end
		end
	end
end

local EMPTY = {};
local function DrawFrame()
	if not CFG then
		return;
	end
	D.Begin();
	if S.test and GetTime() > S.test.ends then
		LW.EndTest();
	end
	Sync();
	if Active() and ReadHero() then
		RefreshGuids();
		local now = GetTime();
		-- the ground under you, not your height in a jump
		local hx, hy, hz, alpha = S.hero.x, S.hero.y, S.hero.gz or S.hero.z, CFG.alpha;
		for _, index in ipairs(LW.RINGS_SHELVED and EMPTY or S.order) do
			local rec = S.lairs[index];
			if rec then
				if rec.state == "asleep" and rec.home then
					DrawAsleep(rec, now, hx, hy, alpha);
				elseif rec.state == "awake" then
					DrawAwake(rec, now, hx, hy, alpha);
				end
			end
		end
		DrawNext(now, hx, hy, hz, alpha);
		DrawCome(now, hx, hy, hz, alpha);
	end
	-- your own skills' telegraphs (Telegraphs.lua), with or without lairs
	if LW.tele then
		LW.tele.Frame();
	end
	-- the goblin portal's ring (Portals.lua)
	if LW.portals then
		LW.portals.Frame();
	end
	-- the chests' rings (Chests.lua)
	if LW.chests then
		LW.chests.Frame();
	end
	-- the treasury's goblins: their skulls or rings (Goblins.lua)
	if LW.goblins then
		LW.goblins.Frame();
	end
	-- the rift orbs: an icon over each, a ring under each (Orbs.lua)
	if LW.orbs then
		LW.orbs.Frame();
	end
	-- the Lich King's Frostfall: each meteor's spot (Frostfall.lua)
	if LW.frostfall then
		LW.frostfall.Frame();
	end
	-- your map spots (Spots.lua)
	if LW.spots then
		LW.spots.Frame();
	end
	D.Finish();
end
LW.DrawFrame = DrawFrame;

-- ─── the panel: each lair, and when the empty ones fill ──────────────────────────────────────

local panel = CreateFrame("Frame", "LairWatchPanel", UIParent);
panel:SetWidth(250);
panel:SetHeight(44);
panel:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -210, -200);
panel:SetFrameStrata("LOW");
panel:SetMovable(true);
panel:SetClampedToScreen(true);
panel:RegisterForDrag("LeftButton");
panel:Hide();
LW.panel = panel;

local BOX_FONT = "Fonts\\FRIZQT__.TTF";
local FLAT = "Interface\\Buttons\\WHITE8X8";

-- The box's text: plain, with a soft shadow (no outline).
local function Text(size)
	local fs = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight");
	fs:SetFont(BOX_FONT, size);
	fs:SetShadowColor(0, 0, 0, 0.85);
	fs:SetShadowOffset(1, -1);
	fs:SetJustifyH("LEFT");
	return fs;
end
local function Flat(layer)
	local t = panel:CreateTexture(nil, layer);
	t:SetTexture(FLAT);
	return t;
end

-- (1.35.06) the box's look: the countdowns at its top (the next guardian, elites and cursed chest),
-- each a small name, its time in large type and a thin bar; a hairline; then a line for each lair and
-- the rest, with a mark in its colour. The title, off by default, is small over them.
panel.title = Text(9);
panel.title:SetPoint("TOPLEFT", panel, "TOPLEFT", 9, -7);
panel.title:SetText("Timers");
panel.title:SetTextColor(0.62, 0.62, 0.66, 1);
panel.rule = Flat("ARTWORK");
panel.heads = {};
for i = 1, 3 do
	panel.heads[i] = { label = Text(9), num = Text(20), barBg = Flat("BORDER"), bar = Flat("ARTWORK") };
end
-- (the first is always the next guardian's when that's shown)
panel.headLeft, panel.headRight = panel.heads[1].label, panel.heads[1].num;
panel.rows = {};

local function Row(i)
	local row = panel.rows[i];
	if not row then
		row = {};
		row.mark = Flat("ARTWORK");
		row.left = Text(11);
		row.right = Text(13);
		row.right:SetJustifyH("RIGHT");
		row.barBg = Flat("BORDER");
		row.bar = Flat("ARTWORK");
		panel.rows[i] = row;
	end
	return row;
end

-- The box's pieces are written only here, ten times a second, so each keeps what it was last sent
-- and gets only what changed (Draw.lua: Say, Tint, Shade, Seen; At and Size below).
local Say, Tint, Shade, SeenOn = LW.Say, LW.Tint, LW.Shade, LW.Seen;
local function At(r, point, x, y)
	if r.atX ~= x or r.atY ~= y or r.atP ~= point then
		r:ClearAllPoints();
		r:SetPoint(point, panel, point, x, y);
		r.atX, r.atY, r.atP = x, y, point;
	end
end
local function Size(r, w, h)
	if r.sizeW ~= w then
		r:SetWidth(w);
		r.sizeW = w;
	end
	if r.sizeH ~= h then
		r:SetHeight(h);
		r.sizeH = h;
	end
end

-- (1.35.11) How wide a text of the box is at a size, as the client draws it: every digit taken as a 0
-- and a distance as two digits at least, so what's fitted to it stands still while it counts.
local measure = Text(11);
measure:Hide();
panel.measure = measure;
local widths = {};
local function Shape(text)
	text = string.gsub(string.gsub(text or "", "|c%x%x%x%x%x%x%x%x", ""), "|r", "");
	text = string.gsub(text, "%d", "0");
	return (string.gsub(text, " 0 yd", " 00 yd"));
end
local function Width(text, size)
	local shape = Shape(text);
	local of = widths[size];
	if not of then
		of = {};
		widths[size] = of;
	end
	local w = of[shape];
	if not w then
		measure:SetFont(BOX_FONT, size);
		measure:SetText(shape);
		w = measure.GetStringWidth and measure:GetStringWidth() or 0;
		if w <= 0 then
			return size * 0.52 * string.len(shape); -- (not known yet: a guess, asked again)
		end
		of[shape] = w;
	end
	return w;
end

local function HideRow(row)
	SeenOn(row.mark, false);
	SeenOn(row.left, false);
	SeenOn(row.right, false);
	SeenOn(row.bar, false);
	SeenOn(row.barBg, false);
end

local function SavePanel()
	local point, _, rel, x, y = panel:GetPoint(1);
	DB.panelPos = { point, rel, x, y };
end

-- The box's look, from the settings: its size, background, border and type.
local boxLook;
local function ApplyPanel()
	if not CFG then
		return;
	end
	local scale = max(0.4, min(3, CFG.panelScale or 1));
	panel:SetScale(scale);
	if panel.fitted ~= scale then
		-- (the client rounds letters to the screen's pixels: measured anew)
		panel.fitted, widths, panel.plan = scale, {}, nil;
	end
	local border = CFG.boxBorder ~= false;
	if boxLook ~= border then
		panel:SetBackdrop({
			-- (its border a hairline; with or without it the background goes right to the box's edge, so it
			-- sits flush in a corner)
			bgFile = FLAT, edgeFile = border and FLAT or nil, edgeSize = 1,
			insets = { left = 0, right = 0, top = 0, bottom = 0 },
		});
		boxLook = border;
	end
	panel:SetBackdropColor(0.035, 0.035, 0.05, CFG.panelAlpha or 0.8);
	panel:SetBackdropBorderColor(1, 0.74, 0.36, 0.45 * min(1, (CFG.panelAlpha or 0.8) + 0.1));
	panel:EnableMouse(not CFG.locked);
	panel:SetWidth(max(160, min(500, CFG.boxWidth or 250)));
	panel.title:SetFont(BOX_FONT, max(8, (CFG.boxFontSize or 11) - 2));
	local pad = max(0, min(20, CFG.boxPad or 10));
	panel.title:ClearAllPoints();
	panel.title:SetPoint("TOPLEFT", panel, "TOPLEFT", max(0, pad - 1), -max(1, pad - 3));
end
LW.ApplyPanel = ApplyPanel;

local function PlacePanel()
	panel:ClearAllPoints();
	local p = DB and DB.panelPos;
	if p and p[1] then
		panel:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0);
	else
		panel:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -210, -200);
	end
	ApplyPanel();
end
LW.PlacePanel = PlacePanel;

panel:SetScript("OnDragStart", function(self)
	if CFG and not CFG.locked then
		self:StartMoving();
	end
end);
panel:SetScript("OnDragStop", function(self)
	self:StopMovingOrSizing();
	if DB then
		SavePanel();
	end
end);

-- The lairs in the box's order: by number, or by what comes first (awake, then asleep nearest,
-- then empty soonest).
local sorted = {};
local function Before(a, b)
	if a.sortKey == b.sortKey then
		return (a.index or 0) < (b.index or 0);
	end
	return a.sortKey < b.sortKey;
end
local function Ordered(hero)
	for i = #sorted, 1, -1 do
		sorted[i] = nil;
	end
	for _, index in ipairs(S.order) do
		local rec = S.lairs[index];
		if rec and (rec.state == "asleep" and CFG.boxAsleep ~= false or rec.state == "awake" and CFG.boxAwake ~= false
				or rec.state ~= "asleep" and rec.state ~= "awake" and CFG.boxEmpty ~= false) then
			table.insert(sorted, rec);
			if CFG.boxSort == "time" then
				if rec.state == "awake" then
					rec.sortKey = -1e6;
				elseif rec.state == "asleep" then
					local d = hero and rec.home and Dist(hero.x, hero.y, rec.home.x, rec.home.y);
					rec.sortKey = -1e5 + (d or 1e4);
				else
					rec.sortKey = Remaining(rec) or 1e6;
				end
			else
				rec.sortKey = rec.index or index;
			end
		end
	end
	table.sort(sorted, Before);
	return sorted;
end

local function SetBar(row, y, frac, c, w)
	if not frac then
		SeenOn(row.bar, false);
		SeenOn(row.barBg, false);
		return 0;
	end
	local h = CFG.boxBarHeight or 4;
	local pad = max(0, min(20, CFG.boxPad or 10));
	local inner = w - 2 * pad;
	At(row.barBg, "TOPLEFT", pad, y);
	Size(row.barBg, inner, h);
	Shade(row.barBg, 1, 1, 1, 0.07);
	SeenOn(row.barBg, true);
	local f = max(0, min(1, frac));
	At(row.bar, "TOPLEFT", pad, y);
	Size(row.bar, max(1, inner * f), h);
	Shade(row.bar, c[1], c[2], c[3], 0.9);
	SeenOn(row.bar, true);
	return h + 3;
end

-- The countdowns at the box's top, in `list` (Spawns.lua's cells): beside each other or in lines.
-- Returns the box's height left under them (y).
--
-- (1.35.11) They fit their text: beside each other each column is as wide as what stands in it, and what's
-- left of the box's width goes to the narrower ones first, so they are equal where the text lets them be.
-- The times are as large as their setting says, or as large as the box's width holds. A digit's foot
-- stands at 0.8 of its line's height and its head at 0.1, and the spaces are kept from there.
local PULSE = {}; -- the ones in their last seconds
local plan = { x = {}, w = {}, ns = {}, label = {} };

-- A countdown's name in a tight box.
local function Short(label)
	return (string.gsub(string.gsub(label, " · %d+ yd$", ""), " chest$", ""));
end
local function IsTime(text)
	return string.find(text, "%d") or text == "now";
end
-- Words ("after boss") are smaller than a time.
local function NumSize(text, ls, hs, side)
	return IsTime(text) and hs or min(hs, side and ls + 3 or ls + 1);
end
-- (at least a minute's width, so nothing moves when one goes from 1:00 to 0:59 or "now")
local function NumWidth(text, ls, hs, side)
	return max(Width("0:00", hs), Width(text, NumSize(text, ls, hs, side)));
end

local function Plan(list, inner, fs, side)
	local n = #list;
	local size, title = CFG.boxHeadSize or 20, side and max(8, fs - 2) or fs;
	local key = n .. (side and "s" or "l") .. inner .. "/" .. title .. "/" .. size;
	for i = 1, n do
		key = key .. "/" .. Shape(list[i].label) .. "/" .. Shape(list[i].text);
	end
	if panel.plan == key then
		return plan;
	end
	local function Name(i, short)
		return short and Short(list[i].label) or list[i].label;
	end
	local function Fits(ls, short, hs)
		local sum = 8 * (n - 1);
		for i = 1, n do
			local lw, nw = Width(Name(i, short), ls), NumWidth(list[i].text, ls, hs, side);
			if side then
				sum = sum + max(lw, nw);
			elseif lw + 10 + nw > inner then
				return false;
			end
		end
		return not side or sum <= inner;
	end
	-- too narrow for the names with a fair time: them a little smaller, then short, then smaller still
	local fair = min(size, 14);
	local ls, short = title, false;
	while ls > max(8, title - 2) and not Fits(ls, false, fair) do
		ls = ls - 1;
	end
	if not Fits(ls, false, fair) then
		ls, short = title, true;
		while ls > 6 and not Fits(ls, true, fair) do
			ls = ls - 1;
		end
	end
	local hs = size;
	while hs > 6 and not Fits(ls, short, hs) do
		hs = hs - 1;
	end
	plan.ls, plan.hs = ls, hs;
	local sum = 0;
	for i = 1, n do
		plan.label[i] = short;
		plan.ns[i] = NumSize(list[i].text, ls, hs, side);
		plan.w[i] = side and max(Width(Name(i, short), ls), NumWidth(list[i].text, ls, hs, side)) or inner;
		sum = sum + plan.w[i];
	end
	if side and n > 1 then
		local gap = max(4, min(14, inner * 0.06, (inner - sum) / (n - 1)));
		-- the same width for each that fits in it, the rest their own
		local room, left = inner - gap * (n - 1), n;
		local even = room / n;
		for _ = 1, n do
			room, left = inner - gap * (n - 1), n;
			for i = 1, n do
				if plan.w[i] > even then
					room, left = room - plan.w[i], left - 1;
				end
			end
			even = left > 0 and room / left or even;
		end
		local x = 0;
		for i = 1, n do
			plan.w[i] = max(plan.w[i], even);
			plan.x[i] = x;
			x = x + plan.w[i] + gap;
		end
	else
		plan.x[1], plan.x[2], plan.x[3] = 0, 0, 0;
		if side then
			plan.w[1] = inner;
		end
	end
	panel.plan = key;
	return plan;
end

local function Heads(list, y, w, pad, fs)
	for i = #PULSE, 1, -1 do
		PULSE[i] = nil;
	end
	local n = #list;
	local side = CFG.boxNextLook ~= "lines";
	local h = CFG.boxBarHeight or 2;
	local bars = CFG.boxBars ~= false;
	local p = n > 0 and Plan(list, w - 2 * pad, fs, side) or plan;
	local ls, hs = p.ls, p.hs;
	for i = 1, 3 do
		local e, hd = list[i], panel.heads[i];
		if e then
			local c = COLOR[e.c] or COLOR.timer;
			local x, col, ns = pad + p.x[i], p.w[i], p.ns[i];
			if hd.ls ~= ls then
				hd.label:SetFont(BOX_FONT, ls);
				hd.ls = ls;
			end
			if hd.ns ~= ns then
				hd.num:SetFont(BOX_FONT, ns);
				hd.ns = ns;
			end
			local under;
			if side then
				local at = y - floor(ls * 0.8 + 6 - hs * 0.1 + 0.5);
				hd.num:SetJustifyH("LEFT");
				At(hd.label, "TOPLEFT", x, y);
				At(hd.num, "TOPLEFT", x, at - floor((hs - ns) / 2 + 0.5));
				under = at - floor(hs * 0.8 + 0.5);
			else
				local tall = max(hs, ls);
				hd.num:SetJustifyH("RIGHT");
				At(hd.label, "TOPLEFT", x, y - floor((tall - ls) / 2 + 0.5));
				At(hd.num, "TOPRIGHT", -pad, y - floor((tall - ns) / 2 + 0.5));
				under = y - floor((tall - hs) / 2 + hs * 0.8 + 0.5);
			end
			under = under - (bars and 5 or 1);
			-- (the beat over: its own strength again)
			local beat = e.soon and CFG.boxPulse ~= false;
			if hd.num.pulsed and not beat then
				hd.num:SetAlpha(1);
				hd.num.pulsed, hd.num.ta = nil, nil;
			end
			Say(hd.label, p.label[i] and Short(e.label) or e.label);
			Tint(hd.label, 0.66, 0.66, 0.7, 1);
			Say(hd.num, e.text);
			Tint(hd.num, c[1], c[2], c[3], e.dim and 0.6 or 1);
			SeenOn(hd.label, true);
			SeenOn(hd.num, true);
			if bars then
				At(hd.barBg, "TOPLEFT", x, under);
				Size(hd.barBg, col, h);
				Shade(hd.barBg, 1, 1, 1, 0.09);
				SeenOn(hd.barBg, true);
				local f = e.frac and max(0, min(1, e.frac)) or 0;
				At(hd.bar, "TOPLEFT", x, under);
				Size(hd.bar, max(1, col * f), h);
				Shade(hd.bar, c[1], c[2], c[3], e.dim and 0.5 or 0.95);
				SeenOn(hd.bar, f > 0);
				under = under - h;
			else
				SeenOn(hd.bar, false);
				SeenOn(hd.barBg, false);
			end
			if beat then
				table.insert(PULSE, hd.num);
			end
			if i == n then
				y = under;
			elseif not side then
				y = under - 7;
			end
		else
			SeenOn(hd.label, false);
			SeenOn(hd.num, false);
			SeenOn(hd.bar, false);
			SeenOn(hd.barBg, false);
		end
	end
	return y;
end

-- (1.35.11) A line's name and status within `room`, so they never run into each other: whole; else without
-- the name's hint (" · spot marked"), then the distance, then "(next)"; else a size or two smaller; else
-- the name cut short; else both smaller still. Kept on the row until its text or the box's look changes.
local function Cut(name, size, room)
	if Width(name, size) <= room then
		return name;
	end
	-- (never within a letter of more than one byte)
	local ends = {};
	for at in string.gmatch(name, "()[^\128-\191]") do
		table.insert(ends, at - 1);
	end
	for i = #ends, 2, -1 do
		local t = (string.gsub(string.sub(name, 1, ends[i]), "[%s%(]+$", "")) .. "..";
		if Width(t, size) <= room then
			return t, i - 1;
		end
	end
	return "", 0;
end
local function FitRow(row, name, status, fs, ss, room)
	if row.inN == name and row.inS == status and row.inF == fs and row.inT == ss and row.inW == room and row.inP == widths then
		return;
	end
	row.inN, row.inS, row.inF, row.inT, row.inW, row.inP = name, status, fs, ss, room, widths;
	local plain = string.gsub(name, " · .*$", "");
	local bare = string.gsub(plain, " %(next%)$", "");
	local near = string.gsub(status, " · %d+ yd(|?r?)$", "%1");
	local function Fits(a, b, f, t)
		if Width(a, f) + 6 + Width(b, t) <= room then
			row.outN, row.outS, row.outF, row.outT = a, b, f, t;
			return true;
		end
	end
	if Fits(name, status, fs, ss) or Fits(plain, status, fs, ss) or Fits(plain, near, fs, ss) or Fits(bare, near, fs, ss)
			or Fits(bare, near, max(8, fs - 1), max(8, ss - 1)) or Fits(bare, near, max(8, fs - 2), max(8, ss - 2)) then
		return;
	end
	local f, t = fs, ss;
	while true do
		if Fits(bare, near, f, t) then
			return;
		end
		local cut, letters = Cut(bare, f, room - 6 - Width(near, t));
		local last = f <= 8 and t <= 8;
		if last or letters and letters >= 6 then
			row.outN, row.outS, row.outF, row.outT = cut, near, f, t;
			return;
		end
		f, t = max(8, f - 1), max(8, t - 1);
	end
end

-- One line of the box: a mark in its colour, its name, its time or state, and its bar.
local box = { n = 0, y = 0 };
local function Put(name, status, c, frac, barC)
	local n = box.n + 1;
	box.n = n;
	local row = Row(n);
	local fs, ts, pad, y = box.fs, box.ts, box.pad, box.y;
	-- a time in the timers' size, words ("asleep · 41 yd") a little smaller than the names
	if row.status ~= status then
		row.status = status;
		row.timed = string.find((string.gsub(status, "|c%x%x%x%x%x%x%x%x", "")), "^%d+:%d%d") and true or false;
	end
	FitRow(row, name, status, fs, row.timed and ts or min(ts, fs), box.w - 2 * pad - 8);
	local ns, ss = row.outF, row.outT;
	if row.fs ~= ns or row.ss ~= ss then
		row.left:SetFont(BOX_FONT, ns);
		row.right:SetFont(BOX_FONT, ss);
		row.fs, row.ss = ns, ss;
	end
	local tall = max(fs, ts);
	At(row.mark, "TOPLEFT", pad, y - (tall - fs) / 2);
	Size(row.mark, 2, fs);
	Shade(row.mark, c[1], c[2], c[3], 0.9);
	At(row.left, "TOPLEFT", pad + 8, y - (tall - ns) / 2);
	At(row.right, "TOPRIGHT", -pad, y - (tall - ss) / 2);
	Say(row.left, row.outN);
	Tint(row.left, 0.9, 0.9, 0.92, 1);
	Say(row.right, row.outS);
	Tint(row.right, 0.7, 0.7, 0.74, 1);
	SeenOn(row.mark, true);
	SeenOn(row.left, true);
	SeenOn(row.right, true);
	y = y - box.rowH;
	box.y = y - SetBar(row, y + 1, CFG.boxBars ~= false and frac or nil, barC or c, box.w);
end

local heads, guardian = {}, { label = "Guardian" };
local function UpdatePanel()
	local extra = LW.portals and LW.portals.Rows(CFG) or {};
	if LW.chests then
		extra = LW.chests.Rows(CFG, extra);
	end
	if LW.goblins then
		extra = LW.goblins.Rows(CFG, extra);
	end
	for i = #heads, 1, -1 do
		heads[i] = nil;
	end
	if CFG and CFG.panel and Active() then
		-- the next guardian (all the lairs taken: none to come)
		if CFG.boxNext ~= false and #S.order > 0 then
			local rec, left = Soonest();
			local e = guardian;
			local soon = left and left <= (CFG.boxSoon or 10) or false;
			if left then
				rec.barMax = max(rec.barMax or 0, left);
			end
			e.text, e.c, e.soon, e.dim = left and (left > 0 and Clock(left) or "now") or "–", soon and "timerSoon" or "timer", soon, not left;
			e.frac = left and rec.barMax > 0 and 1 - left / rec.barMax or nil;
			table.insert(heads, e);
		end
		-- the next elites and cursed chest (Spawns.lua)
		if LW.spawns then
			LW.spawns.Cells(CFG, heads);
		end
	end
	if not (CFG and CFG.panel and Active() and (#S.order > 0 or #extra > 0 or #heads > 0)) then
		if panel:IsShown() then
			panel:Hide();
		end
		return;
	end
	if not panel:IsShown() then
		panel:Show();
	end
	local fs = CFG.boxFontSize or 11;
	local ts = CFG.boxTimeSize or 13;
	local rowH = max(fs, ts) + 4;
	local w = panel:GetWidth();
	if w <= 0 then
		w = CFG.boxWidth or 250;
	end
	local pad = max(0, min(20, CFG.boxPad or 10));
	local y = -max(1, pad - 3);
	-- the title
	if CFG.boxTitle ~= false then
		SeenOn(panel.title, true);
		y = y - (max(8, fs - 2) + 6);
	else
		SeenOn(panel.title, false);
	end
	local hero = ReadHero() and S.hero;
	local now = GetTime();
	local soonest = Soonest();
	-- the countdowns, in large type at the top, and a hairline under them
	y = Heads(heads, y, w, pad, fs);
	local top = y;
	if #heads > 0 then
		y = y - 12;
	end
	box.n, box.y, box.w, box.pad, box.rowH, box.fs, box.ts = 0, y, w, pad, rowH, fs, ts;
	for _, rec in ipairs(Ordered(hero)) do
		local index = rec.index;
		local name, status, c, frac, barC;
		if rec.state == "asleep" then
			c = COLOR.asleep;
			name = rec.name or "Guardian";
			local d = hero and rec.home and Dist(hero.x, hero.y, rec.home.x, rec.home.y);
			if CFG.boxWakeWarn and d and d - CFG.wakeYd <= CFG.warnYd then
				status = Hex(COLOR.hot[1], COLOR.hot[2], COLOR.hot[3]) .. (d > CFG.wakeYd and string.format("wakes in %d yd", ceil(d - CFG.wakeYd)) or "waking") .. "|r";
			else
				status = "asleep" .. (CFG.boxDist ~= false and d and string.format(" · %d yd", floor(d + 0.5)) or "");
			end
		elseif rec.state == "awake" then
			c = COLOR.awake;
			name = rec.name or "Guardian";
			local gx, gy = GuardianAt(rec, now);
			local d = hero and gx and Dist(hero.x, hero.y, gx, gy);
			local hp = CFG.boxHP ~= false and rec.hp and rec.hpm and rec.hpm > 0 and string.format(" · %d%%", floor(100 * rec.hp / rec.hpm + 0.5)) or "";
			status = "AWAKE" .. hp .. (CFG.boxDist ~= false and d and string.format(" · %d yd", floor(d + 0.5)) or "");
			if CFG.boxHP ~= false and rec.hp and rec.hpm and rec.hpm > 0 then
				frac, barC = rec.hp / rec.hpm, COLOR.awake;
			end
		else
			local next = rec == soonest;
			c = next and COLOR.new or COLOR.empty;
			name = "Lair " .. index .. (next and " (next)" or "");
			local left = Remaining(rec);
			if left then
				local soon = left <= (CFG.boxSoon or 10);
				if next and SP.mode and CFG.band and CFG.panelHint then
					name = name .. ((SP.mode == "pinned" or SP.mode == "stretch") and " · spot marked"
						or SP.mode == "spread" and string.format(" · %d places", SP.places or 0)
						or " · anywhere");
				end
				local tc = soon and COLOR.timerSoon or next and COLOR.new or COLOR.timer;
				status = Hex(tc[1], tc[2], tc[3]) .. Clock(left) .. "|r";
				rec.barMax = max(rec.barMax or 0, left);
				if rec.barMax > 0 then
					frac, barC = 1 - left / rec.barMax, soon and COLOR.timerSoon or COLOR.bar;
				end
			else
				status = "empty";
			end
		end
		Put(name, status, c, frac, barC);
	end
	-- the goblin portal, the treasury and the rift (Portals.lua), the chests (Chests.lua)
	for _, e in ipairs(extra) do
		local c = COLOR[e[3]] or COLOR.portal;
		local status = e[2];
		if e[3] == "portal" or e[3] == "portalSoon" or e[3] == "teleport" or e[3] == "goblin" then
			status = Hex(c[1], c[2], c[3]) .. status .. "|r";
		end
		Put(e[1], status, c, e[4], c);
	end
	for i = box.n + 1, #panel.rows do
		HideRow(panel.rows[i]);
	end
	if #heads > 0 and box.n > 0 then
		At(panel.rule, "TOPLEFT", pad, top - 7);
		Size(panel.rule, w - 2 * pad, 1);
		Shade(panel.rule, 1, 1, 1, 0.08);
		SeenOn(panel.rule, true);
	else
		SeenOn(panel.rule, false);
	end
	local tall = -(box.n > 0 and box.y or top) + max(1, box.n > 0 and pad - 4 or pad);
	if box.tall ~= tall then
		panel:SetHeight(tall);
		box.tall = tall;
	end
end
LW.UpdatePanel = UpdatePanel;

local since = 0;
local ticker = CreateFrame("Frame");
ticker:SetScript("OnUpdate", function(_, elapsed)
	-- the countdowns in their last seconds, a soft beat a second (every frame, so it's smooth)
	if #PULSE > 0 then
		local a = 0.8 + 0.2 * cos(GetTime() * 2 * PI);
		for i = 1, #PULSE do
			PULSE[i]:SetAlpha(a);
			PULSE[i].pulsed = true;
		end
	end
	since = since + (elapsed or 0);
	if since < 0.1 then
		return;
	end
	since = 0;
	if CFG then
		Sync();
		UpdatePanel();
	end
end);

-- ─── a test: made-up lairs round you, to see the look anywhere ───────────────────────────────

function LW.StartTest()
	if not ReadHero() then
		Print("no hero position yet: try again in the world.");
		return;
	end
	local h = S.hero;
	local now = GetTime();
	-- a small made-up arena (lair ring 30 yd, its centre 10 yd from you), so the next guardian's spot
	-- is pinned and shown
	S.test = { ends = now + 45, start = now, cx = h.x - 6, cy = h.y + 8, ring = 30,
		saved = { lairs = S.lairs, order = S.order, flash = S.flash, came = S.came } };
	S.lairs, S.flash, S.came = {}, {}, {};
	local function Lair(index, th)
		local rec = { index = index, H = {}, G = {} };
		if th then
			rec.home = { x = S.test.cx + S.test.ring * cos(th), y = S.test.cy + S.test.ring * sin(th), z = h.z };
		end
		S.lairs[index] = rec;
		return rec;
	end
	-- on that ring
	local a = Lair(1, 0.45);
	a.state, a.id, a.name, a.sure, a.ever = "asleep", 1, "Sleeping Guardian", true, true;
	local b = Lair(2, 3.1);
	b.state, b.id, b.name, b.sure, b.ever, b.hp, b.hpm = "awake", 2, "Angry Guardian", true, true, 63, 100;
	b.testOrbit = 14;
	local c = Lair(3);
	c.state, c.id, c.left, c.ever = "empty", 0, 18, true;
	local e = Lair(4);
	e.state, e.id, e.left = "empty", 0, 75;
	S.flash[1] = now + 0.5;
	Sort();
	Print("test: a sleeping guardian, an awake one circling its lair, and two empty lairs; the next guardian's spot (gold mark) in 0:18, moving as you move; a goblin portal with its 25 seconds; a cache, a boss chest and a cursed chest with its 40 seconds; and the elites' countdown. 45 s; /lairs test again stops it. The rings round guardians are off: /lairs wake, /lairs reach.");
end

function LW.EndTest()
	local saved = S.test and S.test.saved;
	S.test = nil;
	if saved then
		S.lairs, S.order, S.flash, S.came = saved.lairs, saved.order, saved.flash, saved.came;
	end
	S.stamp = nil;   -- read the real line again
end

-- ─── commands ────────────────────────────────────────────────────────────────────────────────

local function OnOff(v)
	return v and "|cff40ff40on|r" or "|cffff4040off|r";
end

local function Help()
	Print("v" .. LW.VERSION .. " — the guardians' lairs. /lairs alone opens the settings (or the minimap button). Commands:");
	Print("  on | off — everything; test — made-up lairs round you for 45 s");
	Print("  cursor — tries the cursor swap a few ways, to see which works");
	Print(string.format("  wake [yd] — the wake ring %s (%g yd); reach [yd] — the ability ring %s (%g yd)", OnOff(CFG.wake), CFG.wakeYd, OnOff(CFG.reach), CFG.reachYd));
	local L, how = LeashYd();
	Print(string.format("  leash [yd | auto | forget] — the leash ring %s (%s)", OnOff(CFG.leash), L and string.format("%g yd, %s", L, how) or "no size yet"));
	Print(string.format("  band [s] — the next guardian's spot %s, from %g s before it; arcs %s — the lair ring's stretches and odds", OnOff(CFG.band), CFG.bandSoon, OnOff(CFG.arcs)));
	Print(string.format("  width <1-8> — the rings' line (%g); arrow %s, glow %s, fill %s, text %s, panel %s — toggles", CFG.width, OnOff(CFG.arrow), OnOff(CFG.glow), OnOff(CFG.fill), OnOff(CFG.text), OnOff(CFG.panel)));
	Print(string.format("  pointer [gold | steel | bob | name | distance] — the arrow to the nearest guardian %s (the %s one; bob %s, name %s, distance %s)",
		OnOff(CFG.pointer), CFG.pointerStyle or "gold", OnOff(CFG.pointerBob), OnOff(CFG.pointerName), OnOff(CFG.pointerDist)));
	Print("  spots [forget] — where lairs have come, per arena; lock / unlock the panel; alpha <0.1-1>; status — what it sees; reset — the default settings");
	Print(string.format("  tele [on | off | status] — your skills' telegraphs %s; tele alone opens their window", OnOff(CFG.tele)));
	Print("  sound [on | off | status] — your own sounds for skills; sound alone opens the Sounds page");
	Print("  video [on | off | status] — the game's video settings per map; video alone opens its page");
	Print("  ui [show | status] — the game's own interface, piece by piece: ui alone opens its switches, show brings every piece back");
	Print(string.format("  meter [damage | bosses | healing | taken | overkill | lock | unlock | reset] — the meter window %s", OnOff(CFG.meterShow)));
	Print(string.format("  splits [lock | unlock | reset] — the splits window %s; pb [clear] — your best runs", OnOff(CFG.splitsShow)));
	Print("  dps [probe | clear] — the damage log: this run so far, what the client lets it see, or forget every run");
	Print("  again — restart the run (ends it as a loss and starts it over); a key for it is in Key Bindings > Lair Watch");
	Print("  gear [debug] — a code with everything your hero wears and your talents, to copy into a gear planner; debug shows the game's lines it's made from");
	Print("  edit — edit mode: a grid, and a box over each frame to move it, resize the windows from their corner; Done or Esc leaves it");
	Print("  pull — the out-of-reach countdown: the time it uses, and how long your pulls took");
	Print("  portal — the goblin portal: where it is, its height and how it was found, and what stands on it");
	Print("  spawns — when the next elites and cursed chest come, as far as it knows");
	Print(string.format("  bar [lock | unlock | test | reset | shield | xp [detach | attach | lock | unlock]] — the hero bar %s; what — the frame under the mouse, and what the hero bar hides",
		OnOff(LW.heroBar and LW.heroBar.S() and LW.heroBar.S().on)));
	Print(string.format("  spot [add [name] | remove | list | maps | on | off] — map spots: mark where you stand, remove the nearest, list them; spot alone opens its page (%d marked)",
		LW.spots and LW.spots.Count() or 0));
	Print(string.format("  target [lock | unlock | test | reset] — the target bar %s",
		OnOff(LW.targetBar and LW.targetBar.S() and LW.targetBar.S().on)));
	Print("  frostfall [list | <number>] — the Lich King's last Frostfall in full: the banner, the game's telegraph lines, blasts and casts, and where it was marked, with their times");
end

local function LeashReport()
	local L, how = LeashYd();
	if L then
		Print(string.format("leash ring: %g yd (%s).", L, how == "set" and "set by you" or how == "seen" and "seen in play" or how));
	else
		Print("leash ring: no size. The game's code (0.8.19) has no leash that I could find: nothing sends an awake guardian home. Set one with /lairs leash <yd>.");
	end
	local seen = DB.leashSeen or {};
	if #seen > 0 then
		local parts = {};
		for i = 1, #seen do
			table.insert(parts, string.format("%g", seen[i].d));
		end
		Print(string.format("seen: a guardian went back to sleep %d time(s), you this far from its lair (yd): %s.", #seen, table.concat(parts, ", ")));
	else
		Print("seen: no guardian has gone back to sleep while you were away from its lair.");
	end
	if DB.chaseMax and DB.chaseMax > 0 then
		Print(string.format("farthest: %s stayed awake while you were %d yd from its lair.", DB.chaseName or "a guardian", DB.chaseMax));
	end
end

local function Status()
	local ph = type(AZS_GetPhase) == "function" and AZS_GetPhase();
	Print(string.format("phase %s, %d lair(s), drawing on %s, projection %s.", tostring(ph), #S.order, tostring(S.hook),
		type(AZS_ProjectWorldPoint) == "function" and "ok" or "MISSING"));
	local cx, cy, a = ArenaCentre();
	local R, how = RingRadius();
	local z = type(AZS_ZONE) == "table" and AZS_ZONE or {};
	Print(string.format("arena %s, centre %s, spawn ring %s (zone line acx %s acy %s ar %s).",
		a and string.format("%s (radius %g in the zone data)", a.zone, a.r) or "not in the zone data",
		cx and string.format("%.1f, %.1f", cx, cy) or "not known yet",
		R and string.format("%.1f yd, %s", R, how == "seen" and string.format("from %d lair(s) seen", #S.radii) or how == "data" and "from the zone data" or tostring(how)) or "not known yet",
		tostring(z.acx), tostring(z.acy), tostring(z.ar)));
	local _, _, _, akey = ArenaCentre();
	local seen = akey and DB.spots and DB.spots[akey];
	Print(string.format("lairs seen in this arena: %d (from 40 the odds leave out ground no lair has come on).", seen and #seen or 0));
	for _, c in ipairs(DB.ringChecks or {}) do
		Print(string.format("  ring check, %s: data %g yd, lairs %g yd.", tostring(c.zone), c.data, c.seen));
	end
	for _, index in ipairs(S.order) do
		local rec = S.lairs[index];
		local left = Remaining(rec);
		Print(string.format("  lair %d: %s %s id %s%s%s", index, rec.state or "?", rec.name or "", tostring(rec.id),
			rec.home and string.format(" at %.1f, %.1f, %.1f%s", rec.home.x, rec.home.y, rec.home.z or 0, rec.sure and "" or " (first seen awake)") or "",
			left and string.format(", %s left", Clock(left)) or ""));
	end
	local t = D.timing;
	if t.n > 0 then
		Print(string.format("drawing: %.3f ms a frame on average, %.3f ms at most, %d pieces now.", t.sum / t.n, t.most, D.count or 0));
	end
end

local function SetNumber(key, arg, lo, hi)
	local n = tonumber(arg);
	if n and n >= lo and n <= hi then
		CFG[key] = n;
		return true;
	end
	return false;
end

-- /lairs <word>: the on/off settings, by the word typed
local TOGGLES = { panel = "panel", text = "text", fill = "fill", glow = "glow", arrow = "arrow", arcs = "arcs", pop = "pop",
	labels = "lairText", best = "best", path = "path", line = "path", marks = "band", predarrow = "predArrow", hint = "panelHint",
	minimap = "minimap" };

SLASH_LAIRWATCH1 = "/lairs";
SLASH_LAIRWATCH2 = "/lw";
SlashCmdList["LAIRWATCH"] = function(msg)
	if not CFG then
		return;
	end
	local cmd, arg = string.match(string.lower(msg or ""), "^%s*(%S*)%s*(.-)%s*$");
	if cmd == "" or cmd == "options" or cmd == "settings" or cmd == "config" then
		if LW.ToggleOptions then
			LW.ToggleOptions();
		else
			Help();
		end
	elseif cmd == "help" then
		Help();
	elseif cmd == "on" or cmd == "off" then
		CFG.enabled = (cmd == "on");
		Print("lairs " .. OnOff(CFG.enabled) .. ".");
	elseif cmd == "wake" or cmd == "reach" then
		local key = cmd .. "Yd";
		if arg == "" then
			CFG[cmd] = not CFG[cmd];
			Print(cmd .. " ring " .. OnOff(CFG[cmd]) .. ".");
		elseif arg == "default" then
			CFG[key] = DEFAULTS[key];
			Print(string.format("%s ring back to %g yd.", cmd, CFG[key]));
		elseif SetNumber(key, arg, 1, 200) then
			Print(string.format("%s ring: %g yd.", cmd, CFG[key]));
		else
			Print("give a size in yards (1-200), or default.");
		end
	elseif cmd == "band" then
		if arg == "" then
			CFG.band = not CFG.band;
			Print("spawn band " .. OnOff(CFG.band) .. ".");
		elseif SetNumber("bandSoon", arg, 1, 240) then
			Print(string.format("spawn band shows %g s before a guardian comes.", CFG.bandSoon));
		else
			Print("band [seconds 1-240].");
		end
	elseif cmd == "width" then
		if SetNumber("width", arg, 1, 8) then
			Print(string.format("ring lines %g wide.", CFG.width));
		else
			Print("width takes 1 to 8.");
		end
	elseif cmd == "leash" then
		if arg == "" then
			LeashReport();
		elseif arg == "on" or arg == "off" then
			CFG.leash = (arg == "on");
			Print("leash ring " .. OnOff(CFG.leash) .. ".");
		elseif arg == "auto" or arg == "clear" then
			CFG.leashYd = 0;
			LeashReport();
		elseif arg == "forget" then
			DB.leashSeen, DB.chaseMax, DB.chaseName = {}, nil, nil;
			Print("forgot the leashes seen.");
		elseif SetNumber("leashYd", arg, 1, 500) then
			CFG.leash = true;
			Print(string.format("leash ring: %g yd, round an awake guardian's lair.", CFG.leashYd));
		else
			Print("leash <yd>, auto (the one seen), on, off or forget.");
		end
	elseif cmd == "spots" then
		if arg == "forget" then
			DB.spots = {};
			Print("forgot where lairs have come in every arena.");
		else
			local n, arenas = 0, 0;
			for _, list in pairs(DB.spots or {}) do
				n, arenas = n + #list, arenas + 1;
			end
			Print(string.format("%d lair spot(s) kept in %d arena(s). /lairs spots forget clears them.", n, arenas));
		end
	elseif cmd == "pointer" then
		if arg == "" then
			CFG.pointer = not CFG.pointer;
			Print("pointer " .. OnOff(CFG.pointer) .. ".");
		elseif arg == "gold" or arg == "steel" then
			CFG.pointerStyle = arg;
			if LW.OnSettingsChanged then
				LW.OnSettingsChanged();
			end
			Print("pointer: the " .. arg .. " arrow.");
		elseif arg == "bob" then
			CFG.pointerBob = not CFG.pointerBob;
			Print("pointer bob " .. OnOff(CFG.pointerBob) .. ".");
		elseif arg == "name" then
			CFG.pointerName = not CFG.pointerName;
			Print("pointer name " .. OnOff(CFG.pointerName) .. ".");
		elseif arg == "distance" or arg == "dist" then
			CFG.pointerDist = not CFG.pointerDist;
			Print("pointer distance " .. OnOff(CFG.pointerDist) .. ".");
		else
			Print("pointer [gold | steel | bob | name | distance].");
		end
	elseif TOGGLES[cmd] then
		local key = TOGGLES[cmd];
		CFG[key] = not CFG[key];
		if LW.OnSettingsChanged then
			LW.OnSettingsChanged();
		elseif LW.ApplyPanel then
			LW.ApplyPanel();
		end
		Print(cmd .. " " .. OnOff(CFG[key]) .. ".");
	elseif cmd == "lock" or cmd == "unlock" then
		CFG.locked = (cmd == "lock");
		panel:EnableMouse(not CFG.locked);
		Print("panel " .. (CFG.locked and "locked (clicks pass through it)" or "unlocked: drag it") .. ".");
	elseif cmd == "alpha" then
		if SetNumber("alpha", arg, 0.1, 1) then
			Print(string.format("opacity %g.", CFG.alpha));
		else
			Print("alpha takes 0.1 to 1.");
		end
	elseif cmd == "cursor" then
		if LW.cursor then
			LW.cursor.Test(Print);
		end
	elseif cmd == "test" then
		if S.test then
			LW.EndTest();
			Print("test over.");
		else
			LW.StartTest();
		end
	elseif cmd == "tele" then
		if arg == "on" or arg == "off" then
			CFG.tele = (arg == "on");
			Print("telegraphs " .. OnOff(CFG.tele) .. ".");
		elseif arg == "status" then
			if LW.tele then
				LW.tele.Status(Print);
			end
		elseif arg == "feed" then
			if LW.tele and LW.tele.Feed then
				LW.tele.Feed(Print);
			end
		elseif LW.OpenTelegraphs then
			LW.OpenTelegraphs();
		end
	elseif cmd == "dps" or cmd == "log" then
		if LW.collect then
			if arg == "clear" then
				LW.collect.Clear();
				Print("damage log cleared.");
			elseif arg == "probe" then
				LW.collect.Probe(Print);
			else
				LW.collect.Status(Print);
			end
		end
	elseif cmd == "meter" then
		if LW.meter then
			LW.meter.Slash(arg, Print);
		end
	elseif cmd == "again" or cmd == "restart" then
		if LW.reset then
			LW.reset.Press(Print);
		end
	elseif cmd == "pb" then
		if LW.meter then
			LW.meter.PBSlash(arg, Print);
		end
	elseif cmd == "splits" or cmd == "split" then
		if LW.splits then
			LW.splits.Slash(arg, Print);
		end
	elseif cmd == "pull" then
		if LW.reach then
			LW.reach.Status(Print);
		end
	elseif cmd == "cards" or cmd == "card" then
		if LW.cards then
			LW.cards.Status(Print);
		end
	elseif cmd == "gear" then
		if LW.gear then
			LW.gear.Slash(arg);
		end
	elseif cmd == "edit" then
		if LW.edit then
			LW.edit.Slash(arg, Print);
		end
	elseif cmd == "spot" then
		if LW.spots then
			-- (a spot's name as typed: its own case)
			local _, raw = string.match(msg or "", "^%s*(%S*)%s*(.-)%s*$");
			local sub = string.match(raw or "", "^(%S*)") or "";
			LW.spots.Slash(string.lower(sub) .. string.sub(raw or "", string.len(sub) + 1), Print);
		end
	elseif cmd == "bar" then
		if LW.heroBar then
			LW.heroBar.Slash(arg, Print);
		end
	elseif cmd == "target" then
		if LW.targetBar then
			LW.targetBar.Slash(arg, Print);
		end
	elseif cmd == "what" then
		if LW.heroBar then
			LW.heroBar.What(Print);
		end
	elseif cmd == "frostfall" then
		if LW.frostfall then
			LW.frostfall.Status(Print, arg);
		end
	elseif cmd == "video" then
		if not LW.video then
			Print("per-map video isn't loaded.");
		elseif arg == "status" then
			LW.video.Status(Print);
		elseif arg == "on" or arg == "off" then
			LW.video.SetOn(arg == "on");
			Print("per-map video " .. OnOff(arg == "on") .. ".");
		elseif LW.options and LW.options.Show then
			LW.options.Show("video");
		end
	elseif cmd == "ui" then
		if not LW.gameUI then
			Print("the game's interface switches aren't loaded.");
		elseif arg == "show" or arg == "status" then
			LW.gameUI.Slash(arg, Print);
		elseif LW.options and LW.options.Show then
			LW.options.Show("units");
		end
	elseif cmd == "orbs" or cmd == "orb" then
		if LW.orbs then
			LW.orbs.Status(Print);
		end
	elseif cmd == "portal" then
		if LW.portals and LW.portals.Status then
			LW.portals.Status(Print);
		end
	elseif cmd == "spawns" or cmd == "spawn" then
		if LW.spawns then
			LW.spawns.Status(Print);
		end
	elseif cmd == "goblins" or cmd == "goblin" then
		if LW.goblins then
			LW.goblins.Status(Print);
		end
	elseif cmd == "sound" or cmd == "sounds" then
		if arg == "status" then
			if LW.Sounds then
				LW.Sounds.Status(Print);
			end
		elseif arg == "on" or arg == "off" then
			if LW.Sounds then
				LW.Sounds.DB().on = (arg == "on");
				LW.Sounds.Refresh();
				Print("your skill sounds " .. OnOff(arg == "on") .. ".");
			end
		elseif LW.options and LW.options.Show then
			LW.options.Show("sounds");
		end
	elseif cmd == "perf" then
		-- what the drawing has cost since the last /lairs perf
		local t = D.timing;
		if t.n > 0 then
			Print(string.format("drawing over %d frames: %.3f ms a frame on average (%.3f at most), %.1f client calls and %.0f pieces a frame%s.",
				t.n, t.sum / t.n, t.most, (t.calls or 0) / t.n, (t.pieces or 0) / t.n,
				LW.tele and LW.tele.Listening() and "; reading the combat log" or ""));
		else
			Print("nothing drawn yet.");
		end
		t.sum, t.n, t.most, t.calls, t.pieces = 0, 0, 0, 0, 0;
		Print("counting again from now: play a little, then type /lairs perf again.");
	elseif cmd == "status" then
		Status();
	elseif cmd == "restore" then
		if LW.saved then
			LW.saved.Slash(arg, Print);
		end
	elseif cmd == "reset" then
		if LW.saved then
			LW.saved.Keep(); -- a copy of the settings from before (/lairs restore)
		end
		for k, v in pairs(DEFAULTS) do
			CFG[k] = v;
		end
		DB.panelPos = nil;
		PlacePanel();
		Print("settings back to the defaults.");
	else
		Print("unknown command: /lairs for the list.");
	end
end

-- ─── loading ─────────────────────────────────────────────────────────────────────────────────

local function Start()
	if S.hook then
		return;
	end
	-- each frame right after the camera moved, so the rings don't trail it
	if type(AZS_RegisterWorldAnchorFrameHandler) == "function" and AZS_RegisterWorldAnchorFrameHandler(DrawFrame) then
		S.hook = "the camera hook";
	else
		D.canvas:SetScript("OnUpdate", DrawFrame);
		S.hook = "OnUpdate";
	end
	-- a new run's lairs are its own
	if type(AZS) == "table" and type(AZS.On) == "function" then
		pcall(AZS.On, "AZSZONE", function()
			local run = type(AZS_ZONE) == "table" and AZS_ZONE.run or nil;
			if run == nil or run ~= S.run then
				S.run = run;
				Reset();
			end
		end);
	end
end

local events = CreateFrame("Frame");
events:RegisterEvent("ADDON_LOADED");
events:RegisterEvent("PLAYER_LEAVING_WORLD");
events:SetScript("OnEvent", function(_, event, arg1)
	if event == "ADDON_LOADED" and arg1 == "LairWatch" then
		if LW.saved then
			LW.saved.Restore(); -- a main file the game couldn't read: the settings from their copy
		end
		LairWatchDB = type(LairWatchDB) == "table" and LairWatchDB or {};
		DB = LairWatchDB;
		DB.cfg = type(DB.cfg) == "table" and DB.cfg or {};
		local v = DB.v or 1;
		if v < 2 then
			DB.cfg.fill = nil;   -- 1.1: off by default
		end
		if v < 3 then
			DB.cfg.wake, DB.cfg.reach, DB.cfg.leash = nil, nil, nil;   -- 1.5: off by default
		end
		if v < 4 then
			-- 1.7: every telegraph and predictor off by default
			for _, k in ipairs({ "wake", "reach", "leash", "arcs", "band", "best", "fill", "glow", "pop", "lairText" }) do
				DB.cfg[k] = nil;
			end
		end
		if v < 5 then
			DB.cfg.pointerStyle, DB.cfg.pointerBob = nil, nil;   -- 1.9: the gold arrow, no bob
		end
		if v < 6 then
			-- 1.10: the name and the distance, each its own setting, as the one text setting was
			if DB.cfg.pointerText ~= nil then
				DB.cfg.pointerName, DB.cfg.pointerDist = DB.cfg.pointerText, DB.cfg.pointerText;
			end
			DB.cfg.pointerText = nil;
		end
		if v < 7 then
			DB.cfg.path, DB.cfg.arrow = nil, nil;   -- 1.12: the arrival line off by default
		end
		if v < 9 then
			DB.cfg.cursorMode = nil;   -- 1.20: the game's own cursors by default (an addon's own file doesn't load as one)
		end
		if v < 10 then
			-- 1.41.02: the card numbers off by default (the lines and the window). 1.40 and 1.41 saved
			-- them on for everyone (their default), and a choice can't be told from that: off once;
			-- whoever wants them turns them on (General > Level-up cards).
			DB.cfg.cardPreview, DB.cfg.cardLines = nil, nil;
		end
		if v < 11 then
			-- 1.35.06: the timers box's new look. Its title off and its bars thin, where they were still as
			-- they came (their old default can't be told from a choice of it); the countdowns' last seconds
			-- as the next guardian's timer has them, as its countdown in the box had
			if DB.cfg.boxTitle == true then
				DB.cfg.boxTitle = nil;
			end
			if DB.cfg.boxBarHeight == 4 then
				DB.cfg.boxBarHeight = nil;
			end
			DB.cfg.boxSoon = tonumber(DB.cfg.nextTimerSoon);
		end
		if DB.cfg.nextTimer == false and DB.cfg.nextTimerElite == nil then
			-- 1.35.07: the movable timer turned off stays off, the two that came to it too
			DB.cfg.nextTimerElite, DB.cfg.nextTimerCursed = false, false;
		end
		DB.v = SETTINGS_V;
		for k, v in pairs(DEFAULTS) do
			if DB.cfg[k] == nil then
				DB.cfg[k] = v;
			end
		end
		if LW.saved then
			-- 1.35.10: no more than 20 runs kept (50 came as the default, and it went to 200)
			DB.cfg.dpsRuns = LW.saved.RunsKept(DB.cfg.dpsRuns);
			DB.cfg.dpsJournalRuns = LW.saved.DetailKept(DB.cfg.dpsJournalRuns);
			LW.saved.Born();
			LW.saved.Attach();
		end
		CFG = DB.cfg;
		-- the colours: the saved ones, the drawing's own tables
		CFG.colors = type(CFG.colors) == "table" and CFG.colors or {};
		for k, v in pairs(COLOR_DEFAULTS) do
			local c = CFG.colors[k];
			if type(c) ~= "table" or not (tonumber(c[1]) and tonumber(c[2]) and tonumber(c[3])) then
				c = { v[1], v[2], v[3] };
				CFG.colors[k] = c;
			end
			COLOR[k] = c;
		end
		DB.leashSeen = DB.leashSeen or {};
		if LW.tele then
			LW.tele.Load(DB);
		end
		PlacePanel();
		if LW.meter then
			LW.meter.Place();
		end
		if LW.reach and LW.reach.Place then
			LW.reach.Place();
		end
		-- the meter's old Splits tab: a window of its own since 1.28.09
		if CFG.meterTab == "splits" then
			CFG.meterTab = "damage";
		end
		if LW.splits then
			LW.splits.Place();
		end
		Start();
		if LW.OnSettingsLoaded then
			LW.OnSettingsLoaded();
		end
	elseif event == "PLAYER_LEAVING_WORLD" then
		if S.test then
			LW.EndTest();
		end
		Reset();
		S.run = nil;
	end
end);
