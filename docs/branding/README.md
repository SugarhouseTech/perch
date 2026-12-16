# Perch's icons

Perch’s menu bar and title bar buttons share two right-facing robins.
The bird flies while nothing is perched and settles on a branch while
a window is perched.

| What | Where it lives | How it is made |
|---|---|---|
| Menu bar and title bar robins | `Resources/BadgeFlying.png`, `BadgePerched.png` (and `@2x`) | `scripts/badge-images.py` |
| App icon | `docs/branding/app-icon-art.png` → `Resources/AppIcon.icns` | `swift generate_icon.swift` |
| References | `docs/branding/reference/` | The images the earlier shapes were traced from |

## The menu bar

`MenuBarGlyph` draws the artwork at its native 22 points in the menu bar,
20 points inside the optional gray oval and 16 points beside the Perch
and Unperch commands. It picks the light or dark appearance at draw time.
The pale disc behind the flying menu bar robin lets 25% of the background
show through. Turning on Reduce Transparency in macOS makes the fill opaque.
The robin, its rim and the perched sunset stay opaque in both modes. The
menu keeps its color when title bar buttons fade or turn gray. Keep the
images full color in AppKit. Template tinting would fill the entire disc.

Run `scripts/glyph-preview.sh` for `.build/glyph-preview/glyphs.png` and
`glyphs@2x.png`. Each light and dark row shows both poses enlarged, then
the title bar button, menu bar samples and 16-point menu item at actual
size. The first pair on the colored patch shows Reduce Transparency off
and the second pair shows it on. The red warning dot goes at the top left
to keep both faces visible.

## The title bar buttons

Not perched is C6O4 from the [archive](archive/README.md), a flying robin on
a white disc; perched is C6O5, a robin on a branch before a sunset, in an
orange ring. Both come from one sheet by OpenAI GPT-5.4 Image 2.
`scripts/badge-images.py` cuts them out and saves them at exactly the size
they are drawn, 22 points. To change one, point the script at another sheet
or cell and run:

```sh
uv run --with pillow python scripts/badge-images.py
```

The originals are the light appearance in color. `BadgeArtwork` derives
a cooler flying disc and a dimmer sunset for dark mode and a grayscale
version of each, preserving both resolutions and the transparent margins.
The live buttons follow the effective macOS appearance. The preview in
Settings → Behavior uses the same images.

## The app icon

`app-icon-art.png` is a full-bleed square with no rounded corners.
`generate_icon.swift` scales it onto Apple's macOS icon grid (an 824 pixel
rounded square centred on 1024), adds the soft shadow macOS icons carry and
writes `Resources/AppIcon.icns`. To change the icon, replace the art and run:

```sh
swift generate_icon.swift
```

The design is Google Gemini 3 Pro Image's own variation from round four
(below), `reference/app-icon-concept.jpg`: a big robin gripping the title bar
of a window that comes in from the lower right, on orange fading to teal. The
final art was redrawn from it, full bleed, by OpenAI GPT-5.4 Image 2, with:

> The attached image is an app icon design I've chosen. Recreate it as final
> production artwork: one square image, the artwork filling the whole square
> edge to edge, with NO rounded corners, NO border, NO drop shadow and nothing
> outside the art (I will apply the macOS rounded-square mask myself, which
> trims about 10% from each edge, so keep the bird's beak, head and tail clear
> of the outer tenth). Keep the same design exactly: [the design, described].
> Crisp edges, bold shapes, strong contrast, readable at 32 pixels. No text.

## Making more

`scripts/generate-images.py` sends a brief, with optional reference images,
to several image models through OpenRouter at once and saves what comes back:

```sh
export OPENROUTER_API_KEY=...
scripts/generate-images.py --prompt-file brief.txt \
    --ref docs/branding/reference/menubar-robin.png --out .build/generated-images/round4
scripts/generate-images.py --list    # the image models available now
```

It uses only the Python standard library and prints each model's cost.
Prepare the chosen buttons with `scripts/badge-images.py` and app icon
art with `generate_icon.swift`.
The `perch-icon-images` skill in `.agents/skills/` walks an agent through a round.

## How the design was chosen

Every icon from these rounds, with an ID for each, the prompts and the
references, is in [`archive/`](archive/README.md); open `archive/index.html`.

The rounds in November 2026 used Google Gemini Nano Banana 2.1, Google
Gemini 3 Pro Image and OpenAI GPT-5.4 Image 2 through OpenRouter's chat
completions API (`modalities: ["image", "text"]`).

1. Drawn by hand: app icons in thirteen styles and menu bar glyph pairs (in
   flight, perched). Spread-wing birds seen from the front did not read at
   menu bar size; side-on flight did.
2. The image models: side-on songbirds only, in four styles, and a robin
   perched on a floating window as the app icon, in six.
3. The favourites attached as references, with the brief: slim and swift,
   never chubby, one touch of colour (the robin's breast); for the app icon,
   the same bird perched on an app window, gripping its top edge.
4. The first app icon (a robin on a frosted window at dusk) was too soft to
   see in the Dock. The brief: the bird large, in the top three fifths, with
   a strong outline, gripping only a macOS title bar with its traffic lights,
   not a whole window; bold shapes that read at 32 pixels.
5. The chosen design redrawn as full-bleed final art, several takes, compared
   through the real rounded-square mask at Dock size and at 32 pixels.

The glyph first chosen, OpenAI GPT-5.4 Image 2's slim robin, was too thin to
read as a bird at 16 points, in the menu bar and on the buttons. In
November 2026 it was replaced by Nano Banana's rounder robin from the same
round, turned to face left. Its original is `reference/menubar-robin.png`.
The archive draws those vector shapes from git history.

A sixth round, in December 2026, explored the title bar button only: a
robin crossed with a push pin, and a full-colour button. Two of the colour
ones replaced the monochrome button that month. The menu bar and menu
items then adopted the same artwork.
