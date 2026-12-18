# Lair Watch - one-click update & play

**`LairWatch-Play.exe`** keeps the addon up to date for you, then opens the game's own launcher, which
updates the game and starts it (just like the game's shortcut).
It carries the game's icon, so it looks like what it launches.

## Use it

1. Put **`LairWatch-Play.exe`** in your AZ Reborn game folder - the folder that
   has `AzerothSurvivorsGame.exe`.
2. Double-click it whenever you want to play.

Each time, it checks GitHub for the newest Lair Watch, installs it if there's a
new one, then opens the game's launcher (`AzerothSurvivorsLauncher.exe`), so the
game's own patches still install. If you're already up to date it just opens the
launcher; if your internet or GitHub is down it skips the check and opens it
anyway. (A game folder with no launcher gets the game started directly.) (Want it on your desktop? Right-click -> *Send to -> Desktop (create
shortcut)* and launch from there.)

The first time, Windows SmartScreen may say "Windows protected your PC" because
the file isn't code-signed - click **More info -> Run anyway**. Your antivirus may
also ask once, since it downloads a file.

## What it can and can't do

It is built to be unable to harm anything but keep Lair Watch current:

- It talks **only** to the public repo it was built for
  (`github.com/zac-omar/LairWatch`), over HTTPS.
- It writes **only** your `Interface\AddOns\LairWatch` folder. It never touches
  your other addons, your saved settings, or the game's own files. Your own
  files in `LairWatch\Sounds` are left alone.
- The **addon** it installs is only ever data (`.lua` / `.toc` / `.tga` / `.blp`
  / `.txt`). It **refuses** an addon download that is anything other than the
  `LairWatch` folder, or that contains any program or script file, and it
  **never runs** it - it only copies the files in.
- It loads nothing into the game process, so it has nothing to do with the
  game's anti-cheat.

## Keeping itself up to date

So the tool can be improved later without asking you to re-download it, it can
also update **itself**. This is the one case where it runs code it fetched, so
it is locked down:

- The only code it will ever run that it didn't ship with is a newer copy of its
  own update script, or a newer `LairWatch-Play.exe`.
- It does that **only** when a small `updater-manifest.json`, **signed with the
  author's private key** (the matching public key is baked into the script), says
  a newer version exists **and** the download's SHA-256 matches the hash in that
  signed manifest.
- Anything unsigned, signed with the wrong key, altered, or hash-mismatched is
  ignored, and the built-in version runs instead. A hacked GitHub account that
  doesn't have the private key cannot make the updater run new code.
- A new launcher is swapped in safely (the old one is kept beside it as `.old`
  and cleaned up next run) and takes effect the next time you run it.

## What's in this folder

| File | What it is |
|---|---|
| `LairWatch-Play.exe` | The thing you run. A tiny launcher with the game's icon that runs the script below. |
| `LairWatch-Update.ps1` | The actual logic, in plain text - read it to see exactly what the exe does. |
| `Launcher.cs` | The source of the exe (it runs the embedded `.ps1`, and tells it the launcher's own version). |
| `lairwatch.ico` | The game's icon, embedded in the exe. |
| `updater-manifest.json` | The signed record of the current logic/exe versions and their SHA-256 hashes. |
| `updater-manifest.json.sig` | The signature of that manifest (base64), made with the author's private key. |
| `tools/release-updater.ps1` | Maintainer script: builds the exe and produces the signed manifest. |

If you'd rather not run the `.exe`, you can run the script directly: right-click
`LairWatch-Update.ps1` -> *Run with PowerShell*. (Run that way it only updates
the addon and opens the game's launcher; it won't self-update, which is fine.)

## Releasing an update (maintainers)

The signing **private key lives outside the repo** and is never committed. To
make one the first time:

```powershell
$k = New-Object System.Security.Cryptography.RSACryptoServiceProvider 2048
$k.ToXmlString($true)  | Out-File C:\keep\safe\lairwatch-updater-private.xml -Encoding ascii -NoNewline
# put $k.ToXmlString($false) into $LW_PUBKEY in LairWatch-Update.ps1
```

Then, each time you change the updater:

1. **Change the logic** in `LairWatch-Update.ps1`. If you did, bump the
   `## logic-version:` header **and** `$LW_LOGIC_VER` (keep them equal).
2. **Change the launcher** (`Launcher.cs`) only if you must; if you did, bump
   `const int ExeVersion`.
3. Build + sign in one step (it hashes the freshly built exe so they always
   match):

   ```powershell
   .\tools\release-updater.ps1 -PrivateKey "C:\keep\safe\lairwatch-updater-private.xml"
   ```

4. Attach to the GitHub release (so `/releases/latest` serves them):
   `LairWatch-Play.exe`, `LairWatch-Update.ps1`, `updater-manifest.json`,
   `updater-manifest.json.sig` (and the addon zip `LairWatch-<ver>.zip`).

Deployed copies pick up a newer **logic** version with no exe change (so the
exe's SmartScreen reputation is kept). Bump the exe only for a change to the
launcher itself.

> Rebuild the exe by hand instead (no signing) with the .NET Framework C#
> compiler that ships with Windows:
> ```
> csc -nologo -target:winexe -win32icon:lairwatch.ico ^
>     -resource:LairWatch-Update.ps1,update.ps1 -out:LairWatch-Play.exe Launcher.cs
> ```
