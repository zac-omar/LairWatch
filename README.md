# Lair Watch

An addon for **AZ Reborn**. It started by tracking the guardians' lairs, and since 1.20 it also covers your own skills, chests, the goblin portal, the mouse cursor and cooldown icons:
- when each empty lair takes its next guardian, a line on the ground to a guardian the moment it appears, and a 3D pointer to the nearest one;
- optionally, ground rings and markers for the guardians and for where the next one will appear;
- telegraphs (rings and cones) for your own skills, set bonuses and jewelry;
- your own sound for any skill (put your files in `Interface\AddOns\LairWatch\Sounds`; see the README there);
- the goblin portal's time left, and rings, timers and arrows for chests;
- a choice of the game's own mouse cursors, or an outline under the cursor;
- icons for your skills' and racials' cooldowns and durations.

It uses only the game's official addon API. It reads no game memory and sends nothing to the server.

## Install

1. Download `LairWatch-<version>.zip` from [Releases](../../releases).
2. Extract it into your game's `Interface\AddOns\` folder, so that this file exists:
   `Interface\AddOns\LairWatch\LairWatch.toc`
3. Start the game, or type `/reload` if it's already running.

It requires the game's own `AzerothSurvivorsAPI` addon, which ships with the game.

## Keep it updated automatically (optional)

If you'd rather not re-download by hand, grab **`LairWatch-Play.exe`** from the latest [release](../../releases) (or from [`updater/`](updater/)) and drop it in your game folder — the one with `AzerothSurvivorsGame.exe`. Double-click it to play: it installs the newest Lair Watch if there is one, then opens the game's own launcher, which installs any game update and starts the game. It talks only to this repo, writes only the addon folder (your own sound files are left alone), refuses any addon download that isn't just the addon or that contains anything runnable, and loads nothing into the game — so it has nothing to do with the game's anti-cheat.

It also keeps **itself** current, so future improvements reach you without another manual download — but the only code it will ever run that it didn't ship with is a newer updater, and only when it is **signed with the author's private key** (held off GitHub) and its hash matches that signed record. Anything unsigned, altered or mismatched is ignored and the built-in version runs instead, so a compromised host can't make it run code. See [`updater/README.md`](updater/README.md).

## Guardian features: what's on by default

| Feature | Default |
|---|---|
| **Spawn timers panel:** each lair asleep or awake (health and distance), or when an empty one fills | on |
| **Arrival line:** a pulsing line of dots on the ground from you to a guardian that just appeared, plus an arrow at the screen's edge while it's off screen | on |
| Wake ring: how near you can get before a sleeping guardian wakes | off |
| Ability ring: within this, an awake guardian uses its abilities on you | off |
| Leash ring | off |
| Pop ring when a guardian arrives; names over lairs; fill; glow | off |
| **3D pointer:** a gold arrow on screen (or a steel one) that turns toward the nearest guardian, with its name and distance (drag it anywhere) | on |
| Where the next guardian will appear (markers) | off |
| Best spot to stand | off |

Everything can be turned on and tuned in the settings window.

## Settings

Open the settings with **`/lairs`**, or by left-clicking the **compass button** on the minimap. Right-click the compass to turn the whole addon on or off, and drag it to move it around the minimap's edge.

Since 1.20 the window has the tabs **General**, **All telegraphs**, **Guardians**, **Sounds** and **Icons**, plus your class's skills. The guardian settings below were on six pages in 1.10 and are now on the Guardians tab:

- **General:** addon on/off, minimap button, opacity, line width, draw distance. Quick buttons turn every telegraph on or off, start a 45-second preview anywhere, or reset everything (click twice).
- **Spawn timers:** show or lock the panel, its size and background, whether the next lair's row says where its guardian will appear, and the row colors.
- **Arrival line:** line and arrow on/off, how long they last, the distance at which they disappear, dot spacing and size, and color.
- **Guardian rings:** the wake ring (size, and the stretch over which it warms up as you approach), ability ring, leash ring, pop, names over lairs, fill and glow, with their colors.
- **Next guardian:** markers on/off, how many seconds before arrival they show, best spot, labels, edge arrows, lair-ring arcs, and resetting the learned lair spots.
- **Pointer:** the 3D pointer on/off, gold or steel arrow, whether it points at sleeping or awake guardians, its name and its distance (each on or off), bob (off by default), lock, size, opacity, the distance at which it hides, and a tint.
- **Colours:** every color the addon uses, each with its own editor and a "default" button.

Changes save immediately (`LairWatchDB`). Hover over any setting to see what it does. `/lairs help` lists the chat commands.

## How guardians work

- **Waking:** a sleeping guardian wakes when you come within **24 yd of its lair**, measured on the ground, or as soon as you hit it.
- **Abilities:** awake, it uses its abilities only on a hero within **30 yd of itself**.
- **Leash:** none found. Nothing in the code sends an awake guardian home.
- **Respawn:** after a guardian dies, its lair takes a new guardian **3:00 later**, or **2:30 from Heroic II up**. The first four guardians of a run arrive at 0:40, 1:40, 2:40 and 3:40.
- **Where the new one appears:** never where the old one was. The game makes up to 48 random tries on a ring 8 yd inside the arena's edge:
  - It takes the first try that is **at least 50 yd from you and from every occupied lair**. Each such point is equally likely.
  - If no try qualifies, it takes the try **farthest from you and the occupied lairs**.
  - So on small arenas you decide where it appears by where you stand. It lands within a few yards of the ring point farthest from you, and the addon can mark that spot.
  - On big arenas (radius 70 yd or more: 90 of the game's 138 arenas) the spot can't be known in advance. The addon marks each place it can appear, with its odds.
