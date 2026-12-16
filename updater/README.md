# Lair Watch — one-click update &amp; play

**`LairWatch-Play.exe`** keeps the addon up to date for you and starts the game.
It carries the game's icon, so it looks like what it launches.

## Use it

1. Put **`LairWatch-Play.exe`** in your AZ Reborn game folder — the folder that
   has `AzerothSurvivorsGame.exe`.
2. Double-click it whenever you want to play.

Each time, it checks GitHub for the newest Lair Watch, installs it if there's a
new one, then launches the game. If you're already up to date it just starts the
game; if your internet or GitHub is down it skips the check and starts the game
anyway. (Want it on your desktop? Right-click → *Send to → Desktop (create
shortcut)* and launch from there.)

The first time, Windows SmartScreen may say "Windows protected your PC" because
the file isn't code-signed — click **More info → Run anyway**. Your antivirus may
also ask once, since it downloads a file.

## What it can and can't do

It is built to be unable to harm anything but keep Lair Watch current:

- It talks **only** to the public repo it was built for
  (`github.com/zac-omar/LairWatch`), over HTTPS.
- It writes **only** your `Interface\AddOns\LairWatch` folder. It never touches
  your other addons, your saved settings, or the game's own files. Your own
  files in `LairWatch\Sounds` are left alone.
- It **refuses** a download that is anything other than the `LairWatch` folder,
  or that contains any program or script file — so it can only ever place addon
  data (`.lua` / `.toc` / `.tga` / `.blp` / `.txt`), never something that runs.
- It **never runs** anything it downloads. It only copies files in, then starts
  the game you already have.
- If anything is wrong — no internet, a bad download, the folder can't be written
  — it changes nothing and just starts the game.

## What's in this folder

| File | What it is |
|---|---|
| `LairWatch-Play.exe` | The thing you run. A tiny launcher with the game's icon that runs the script below. |
| `LairWatch-Update.ps1` | The actual logic, in plain text — read it to see exactly what the exe does. |
| `Launcher.cs` | The source of the exe (it just runs the embedded `.ps1`). |
| `lairwatch.ico` | The game's icon, embedded in the exe. |

If you'd rather not run the `.exe`, you can run the script directly: right-click
`LairWatch-Update.ps1` → *Run with PowerShell*.

## Rebuilding the exe

With the .NET Framework C# compiler (ships with Windows):

```
csc -nologo -target:exe -win32icon:lairwatch.ico ^
    -resource:LairWatch-Update.ps1,update.ps1 -out:LairWatch-Play.exe Launcher.cs
```
