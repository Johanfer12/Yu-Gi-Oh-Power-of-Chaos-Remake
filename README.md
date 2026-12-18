<p align="center">
  <img src="game/assets/icons/launcher.svg" width="112" height="112" alt="PoC Remake icon">
</p>

# Yu-Gi-Oh! Power of Chaos Remake

**English** | [Español](README.es.md)

[![Download EXE for Windows](https://img.shields.io/badge/Download_EXE-Windows-2ea44f?style=for-the-badge)](https://github.com/Johanfer12/Yu-Gi-Oh-Power-of-Chaos-Remake/releases/download/v0.1.0-beta.6/PowerOfChaos.exe)

[![Download Android APK ARM64](https://img.shields.io/badge/Android-64--bit-3DDC84?style=for-the-badge)](https://github.com/Johanfer12/Yu-Gi-Oh-Power-of-Chaos-Remake/releases/download/v0.1.0-beta.6/PowerOfChaos-Android.apk) [![Download Android APK ARMv7](https://img.shields.io/badge/Android-32--bit-3DDC84?style=for-the-badge)](https://github.com/Johanfer12/Yu-Gi-Oh-Power-of-Chaos-Remake/releases/download/v0.1.0-beta.6/PowerOfChaos-Android-ARMv7.apk)

**Direct download · Windows & Android · v0.1.0-beta.6 · No ZIP required**

Play **Yugi the Destiny**, **Kaiba the Revenge**, and **Joey the Passion** from one modern launcher on Windows and Android, using your own copies of the original games.

**New in 0.1.0-beta.6.** Improved gamepad button layout and Android D-pad navigation, fixed touch Special Summons (e.g. The Fiend Megacyber), added smooth opponent hand-reveal flips, fixed graveyard window drag flicker, and restored Joey's phase banner rotation. [Release notes](RELEASE_NOTES.md)

![English launcher with Yugi, Kaiba and Joey ready to play](docs/images/launcher-library-en.png)

![English import screen with ISO and folder selection](docs/images/launcher-import-en.png)

> **Note:** No original game files, card art, voices, or in-game music are included in the download. You provide your own compatible ISO or installed game folder, and the launcher prepares everything locally on your device.

---

## Get started on Windows

1. [Download **`PowerOfChaos.exe`**](https://github.com/Johanfer12/Yu-Gi-Oh-Power-of-Chaos-Remake/releases/download/v0.1.0-beta.6/PowerOfChaos.exe) and place it in any writable folder (no installer needed).
2. Open it, hover over a game, and pick **ISO** or **Folder** to select your copy. One game is enough to start — you can add the others anytime.
3. Click **Build** and wait a moment while the launcher prepares your game locally.
4. Click the game's logo to play.

Keep **`PowerOfChaos.exe`** and its **`PoC Data`** folder together when moving or backing up your games.

## Get started on Android

1. In the Windows launcher (with at least one game prepared or selected), click **Android → Create .pck** to generate your private resource pack in `PoC Data/android/pck/`.
2. Under **Android**, download the APK for your phone (**ARM64 64-bit** for most modern phones, or **ARMv7 32-bit** for older devices).
3. Copy the APK and the `.pck` file to your phone, install the APK, open it, and pick your `.pck` once.
4. **Adding more games later:** add them on PC, run **Create .pck** again, copy it to your phone, and open **Settings → Save data → Import .pck…**.

When a new version comes out, use the circular **Update** button in the launcher (on Windows or Android) to update without losing your games or saves.

---

## Features

- **All three games in one place.** Start with Yugi, Kaiba, or Joey and add the rest later without losing progress. Your card collection carries across games with the original compatibility, while each game keeps its own active deck.
- **Continue a duel anytime.** Leave a CPU duel (or tournament match) and pick it right back up from **Continue** in the launcher. Results, unlocked cards, and deck edits save automatically.
- **Optional Google Drive sync.** Link your account from the cloud button to sync your saves, decks, replays, and in-progress duel between PC and Android. [Privacy policy](docs/PRIVACY.md)
- **Joey LAN multiplayer.** Play Joey duels over your local network between PC↔PC and PC↔Android (no legacy DirectPlay needed).
- **Import extras & custom packs.** Open **Import more resources** to add extra voice packs (`Voice.dat`), decks (`.ydc`), replays (`.ydr`), saves (`system.dat` / `system.json`), custom duel backgrounds, or `.zip` **Asset packs** (HD cards, sleeves, mats, voices) on both PC and Android. [Custom packs guide](docs/CUSTOM_PACKS.md)
- **Android touch controls.** Choose between **Hold** (tap to view, tap again to act, hold to set) and **Menu** (tap a card to open its list of actions) under **Settings → Touch controls**.
- **6 languages.** English, Spanish, German, French, Italian, and Japanese (availability of in-game text/voices depends on your imported edition).

## Launcher settings

Open the **gear** button in the bottom-left corner to customize how you play (press **F11** or **Alt+Enter** on PC for fullscreen):

| Setting | Options |
|---|---|
| **Aspect** | **Stretched**, **Original, no background** (4:3), or **Overlay** (16:9 decorative side panels or your own imported duel background). |
| **FPS** | **30**, **60**, or **Display** (matches your screen refresh rate). |
| **Simulation** | **Normal** or **2×** speed (independent of FPS). |
| **Quick play** | Skips character intros, outros, portrait reactions, voices, and scene wipes while keeping music and sound effects. |
| **Translations** | **Original** or **Improved (ES)** — optional community Spanish names and descriptions for all 771 cards (~110 MB one-time download when enabled, then works offline). |

---

## Technical details & developers

### Supported editions & compatibility
- **Windows:** requires OpenGL 3.3 / Compatibility renderer support. The packaged EXE bundles Godot, the local converter, and 7-Zip.
- **Original game copies:** an installed folder needs `Data.dat` (or an unpacked `data/` folder), `Voice.dat`, `Region.dat`, and the original `.exe` (read only for engine tables, never executed). Yugi supports EU/Spanish and US editions (for the original 165-card US disc, the importer prompts for the Dec 2003 US Kaiba disc to update it automatically). Kaiba and Joey support their English editions. MSI/CAB discs extract automatically; Inno Setup discs require `innoextract` on `PATH` (or installing first and selecting the folder).
- **Compression & updates:** imported graphics use lossless WebP and audio uses OGG Vorbis (~44% smaller on Yugi). The built-in updater verifies SHA-256 checksums before replacing the EXE or opening Android's installer (keeping `PoC Data` and saves intact). See [Android update guide](docs/ANDROID_UPDATES.md).
- **Status:** this is an active **beta**. Gameplay, effects, AI, and timing are continuously compared against the originals, but edge cases may still exist. Please report bugs on [GitHub Issues](https://github.com/Johanfer12/Yu-Gi-Oh-Power-of-Chaos-Remake/issues) without attaching original game files.

### Portable folder layout (`PoC Data/`)
| Content | Location |
|---|---|
| Converted game resources & engine data | `PoC Data/resources/` |
| Custom `.zip` asset & HD texture packs | `PoC Data/packs/` |
| Saves, decks, replays & duel checkpoints | `PoC Data/saves/` |
| Launcher settings | `PoC Data/content.cfg` |
| Bundled converter tools & licenses | `PoC Data/tools/` |
| Android `.pck`, tools & build logs | `PoC Data/android/` |
| Import / update diagnostic logs | `PoC Data/import-last-error.log`, `PoC Data/updates/last-update.log` |

### Run from source
Requires **Godot 4.7.2**, **Python 3.12+** (CI uses 3.13), and **7-Zip** on `PATH` (for local ISO imports):

```powershell
git clone https://github.com/Johanfer12/Yu-Gi-Oh-Power-of-Chaos-Remake.git
cd Yu-Gi-Oh-Power-of-Chaos-Remake
python -m pip install ./tools
godot --editor --path game
```

Run synthetic importer tests (no original game files required):
```powershell
$env:PYTHONPATH = "tools"
python -m unittest discover -s tools/tests -p "test_*import.py" -v
```

For manual voice imports via CLI:
```powershell
python -m pocx.import_games --base "existing-data" --voice "joey=C:\My Joey Copy\Voice.dat" --out "new-data"
```

### Builds, licenses & legal notices
- **CI builds:** [GitHub Actions](https://github.com/Johanfer12/Yu-Gi-Oh-Power-of-Chaos-Remake/actions/workflows/build-windows.yml) builds and signs the public Windows EXE and Android APKs (ARM64/ARMv7) from source on every release tag, with no original game resources included.
- **Unofficial project:** PoC Remake is an independent engine reimplementation, not affiliated with or endorsed by the original games' publishers or rights holders. "Remake" refers to the engine reconstruction — original card art, voices, and in-game music are supplied by each player.
- **Licenses:** project-authored build and publication tools listed in [NOTICE](NOTICE) are licensed under [Apache-2.0](LICENSES/Apache-2.0.txt). Third-party components (Godot, 7-Zip, libsndfile, Feather icons, Cinzel Decorative, game-icons.net Egyptian icons) keep their respective licenses — see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) or **Licenses** in the launcher.
