# Custom Asset & HD Texture Packs

Power of Chaos Remake does not include Konami artwork or third-party HD card packs, but you can import your own **`.zip` asset packs** (HD cards, custom card backs/sleeves, duel mats, portraits, or voice packs) on both **Windows** and **Android**.

Packs override your imported files non-destructively: disabling or deleting a pack restores the original assets immediately.

## How to install a pack

1. Open the launcher, go to **ISO / Folder** (**ISO / Carpeta** in Spanish), click **Import more resources** (**Importar más recursos**), and choose **Asset packs** (**Packs de recursos**).
2. Click **Add `.zip`…** (**Añadir `.zip`…**) and choose your `.zip` file.
3. Use the checkbox to enable/disable packs, **↑ / ↓** to change priority (the top pack wins if two packs replace the same file), or **✕** to remove a pack.
4. On Windows, you can also click **Open folder** (**Abrir carpeta**) and drop extracted pack folders directly into `PoC Data/packs/<pack_name>/`.

## How files must be named

Every file inside your `.zip` must use the **same relative path and filename** as the original imported file in `PoC Data/resources/` (case-insensitive).

If all files are inside a single top-level folder (for example `HD_Cards_v1/common/...`), the importer strips that wrapper folder automatically.

```text
my_hd_pack.zip
├── pack.json                  # Optional metadata
└── common/
    ├── card/
    │   ├── card_ura.png       # Custom card back (large)
    │   ├── sdk001.webp        # Blue-Eyes White Dragon (large)
    │   └── lon055.webp        # Card art (large)
    └── mini/
        ├── card_ura.png       # Custom card back (field mini)
        ├── sdk001.webp        # Blue-Eyes White Dragon (field mini)
        └── lon055.webp        # Card art (field mini)
```

### Card filenames (`common/card/` and `common/mini/`)

- Each card uses its **original Power of Chaos set-code filename** (for example `sdk001`, `lob001`, `lon055`, `mrd060`), **not** the 8-digit Konami passcode.
- **`common/card/<name>.webp`** (or `.png` / `.jpg`): large card image shown in the detail panel, deck editor, and card viewer.
- **`common/mini/<name>.webp`** (or `.png` / `.jpg`): small card image shown on the duel field.
- **`common/card/card_ura.png`** and **`common/mini/card_ura.png`**: custom card back (sleeves).
- **How to check every card's exact filename:**
  1. Open `PoC Data/resources/common/card/` to see all existing card filenames, or
  2. Open `PoC Data/resources/common/db/cards.json` and check the `"image"` field for each card (for example `"LON055.bmp"` → name your file `lon055.webp`, `lon055.png`, or `lon055.jpg`).

### Other assets (mats, portraits, UI, voices)

Mirror the exact subfolder and filename from `PoC Data/resources/`:
- **Duel fields / UI:** e.g. `yugi/duel/...`, `kaiba/duel/...`, `joey/duel/...`
- **Portraits:** e.g. `yugi/bust_up/...`, `kaiba/bust_up/...`, `joey/bust_up/...`
- **Voices / audio:** e.g. `yugi/voice/e/internal/...`, `kaiba/voice/s/internal/...`

### Supported formats

- **Images:** `.webp`, `.png`, `.jpg`, `.jpeg`. A `.webp` or `.jpg` file automatically replaces a `.png` of the same name. **WebP is recommended for HD card packs** (especially on Android) to keep file sizes small.
- **Audio:** `.ogg`, `.wav` (`.ogg` automatically replaces `.wav`).

### Optional `pack.json`

Place a `pack.json` at the root of the pack to give it a clean name in the launcher:

```json
{
  "name": "HD Cards Pack",
  "author": "YourName",
  "version": "1.0"
}
```

For a pack with uniformly enlarged textures, add `"texture_scale": 2` to
`pack.json` for double-size images. The game retains the image resolution
while using the original dimensions for layout. Omit this setting for
original-size packs. Supported scale factors range from 1 to 4.
