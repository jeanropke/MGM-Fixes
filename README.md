# MGM-Fixes

An unofficial widescreen patch for **Minigolf Maniacs 1.0** on Windows. Play in a borderless or framed window, adjust the in-game HUD, and change display settings without restarting.

![Wacky Windmill in widescreen, with the tee and windmill visible across the course](screenshots/wacky-windmill.jpg)

MGM-Fixes keeps the original vertical field of view and expands the horizontal view on wider screens. The menus retain their 4:3 proportions with side margins. The game renders the 3D scene at your selected resolution, independently of the HUD scale.

## Install

This project does not include any original game files. A working copy of Minigolf Maniacs 1.0 is required.

The patcher runs locally and requires .NET Framework 4.x and write access to the game folder.

1. Close the game and back up your saves.
2. Download `MGM-Fixes-Patch.zip` from **Releases** and extract it.
3. Run `MGM-Fixes-Patcher.exe`. Drag your game folder into the console and press Enter. If you put the patcher beside `MINIGOLF.EXE`, it uses that folder automatically.
4. Launch **MGM-Fixes.exe** and open **Preferences**.

For command-line installation, pass the game folder as the only argument.

```powershell
.\MGM-Fixes-Patcher.exe "C:\Games\Minigolf Maniacs"
```

The patcher verifies both original files, reconstructs the modified files in memory and checks their SHA-256 hashes before installation. Running it again keeps matching files and your existing save. If it finds a conflicting version, move the old `MGM-Fixes.exe` and `MGM-Fixes.rbx` to a backup folder and try again.

## Display settings

Use the arrows beside **Display Mode**, **Resolution** and **HUD Scale**. Click **Save Settings** to apply the changes immediately and return to the main menu. The pink back arrow discards changes. Press **F12** to quit the game.

![Preferences showing Windowed mode, 1920 × 1080 resolution and 125% HUD scale](screenshots/preferences.png)

| Display mode | Auto resolution | Selected resolution |
| --- | --- | --- |
| Borderless (default) | Fills the primary display | Centered window without a frame |
| Windowed | Uses 87.5% of the screen width and height | Centered window with a title bar |

**Auto** is the default resolution. The list offers 4:3 and widescreen sizes that fit your display. The game falls back to Auto if a selected size no longer fits after a display or mode change. The original `ScreenWidth` and `FullScreen` options remain separate.

If Windows rejects a display change, the game tries to restore the previous window and keeps Preferences open so you can choose another resolution.

### HUD scale

Enter a course to see the new size of the text, power meter, stroke counter and pause menu. The main menus keep their usual size.

Both screenshots show Crystal Cliffs at 1600 × 900. Compare the course name and stroke counter in the top corners.

| HUD at 100% | HUD at 150% |
| :---: | :---: |
| ![Crystal Cliffs with the original HUD size](screenshots/hud-100.jpg) | ![Crystal Cliffs with larger HUD text and stroke counter](screenshots/hud-150.jpg) |

| Game area height | Automatic HUD scale |
| --- | --- |
| Up to 720 pixels | 100% |
| 1080 pixels | 150% |
| 1440 pixels | 200% |
| 2160 pixels (4K) | 300% |

**Auto** scales continuously above 720 pixels. You can also choose **100%** (original size), **125%**, **150%** or **200%**. Small windows limit scaling to leave at least 480 logical pixels of height for the interface.

## Saves and removal

The patcher always keeps an existing `MGM-FIXES.CFG`. On first installation it copies your progress and preferences from `MGM-WIDE.CFG` if you previously used **MGM-Wide**. Otherwise it copies `MINIGOLF.CFG`. If neither file exists, run `MINIGOLFCONFIG.EXE` and save your settings first. Each version then saves progress independently.

| Launcher | Progress and settings | Logs |
| --- | --- | --- |
| `MGM-Fixes.exe` | `MGM-FIXES.CFG` | `f-game.txt`, `f-errs.txt` |
| `MINIGOLF.EXE` | `MINIGOLF.CFG` | `stdout.txt`, `stderr.txt` |

Start **MINIGOLF.EXE** to play the original version at any time. To uninstall the patch, remove `MGM-Fixes.exe` and `MGM-Fixes.rbx`. The two MGM-Fixes logs can also be removed. **Keep or back up MGM-FIXES.CFG to retain your progress.**

## Supported files

The patch targets one Windows build of Minigolf Maniacs 1.0. Check the original files with `Get-FileHash` in PowerShell if installation reports an unsupported version.

| Original file | SHA-256 |
| --- | --- |
| `MINIGOLF.EXE` | `E89C0A5BEB28466ADBE59ECC781E004596841260831ED85572B768FFC66073E5` |
| `scripts.rbx` | `D141AB481CD42E414D688AEB327B7E37A2CA2E13D204D6B00BEE6DA0DA43F088` |

## Build from source

Use Windows PowerShell 5.1, Node.js 18 or newer, Clang, llvm-objcopy and the Windows SDK manifest tool (`mt.exe`). Building the release also requires the .NET Framework C# compiler (`csc.exe`). No npm packages are needed.

Keep the game outside the repository. Run these commands from the source folder. Pass `-LLVM` with the directory containing both LLVM tools and `-ManifestTool` with the full path to `mt.exe` if the defaults in `build.ps1` differ from your installation.

```powershell
$game = 'C:\Games\Minigolf Maniacs'

# Build the redistributable patch ZIP in the source folder.
.\release.ps1 -GameDirectory $game

# Build directly into a local game folder for testing.
.\build.ps1 -GameDirectory $game

# Test Auto with a fixed size using MGM-Fixes-1600x900.exe.
.\build.ps1 -GameDirectory $game -Width 1600 -Height 900
```

Both scripts accept an existing output directory through `-Destination` and refuse to overwrite an existing executable or ZIP. The direct build reuses a matching script archive and preserves an existing `MGM-FIXES.CFG`.

- `display.s` implements the window, projection, input and HUD changes. `build.ps1` assembles the code and embeds `display.manifest` for DPI awareness.
- `preferences.cjs` updates the Preferences menu in a separate script archive.
- `make-patch.cjs` represents unchanged data as references to the player's original files. `Patcher.cs` applies the embedded changes and verifies the results.
- `release.ps1` builds in a temporary directory without copying saves. It runs `test-patch.cjs` to check installation, reinstallation, save preservation and file conflicts before packaging only `MGM-Fixes-Patcher.exe` and `INSTALL.txt`.
