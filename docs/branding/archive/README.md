# Icon archive

Every app icon and title bar button explored for Perch, on one page with an
ID for each, so they can be compared and talked about. Open `index.html` in a
browser; it is also published as a private artifact.

## IDs

Letter, round, who drew it, number. `B3N3` is a bird glyph from round three,
drawn by N, the third on its sheet.

- `A`: app icon. `B`: bird glyph, a pair (window not perched, perched).
  `C`: colour title bar button, a pair. `V0` to `V3`: the buttons that shipped.
- Round `0` is WindowPin, before Perch; rounds `1` to `6` are below.
- `P` Google Gemini 3 Pro Image, `N` Google Gemini Nano Banana 2.1,
  `O` OpenAI GPT-5.4 Image 2, `F` Google Gemini 3.1 Flash Image,
  `H` drawn by hand. A suffix `F` (`A3O4F`, the dusk icon) is final art.

## Rounds

| Round | Date | What | Prompt |
|---|---|---|---|
| 0 | before Nov 2026 | WindowPin's Dock icon and pin button | |
| 1 | 17–18 Nov | Hand-drawn vectors: 13 app icons, 8 glyph pairs | |
| 2 | 18 Nov | Side-on songbirds and robin app icons, three models; two hand robins | `briefs/round2-*.txt` |
| 3 | 18 Nov | Slim and swift, one touch of orange; the dusk icon made final | `briefs/round3-*.txt` |
| 4 | 18 Nov | The Dock icon, bold: a big robin gripping a title bar | `briefs/round4-dock-bold.txt` |
| 5 | 18 Nov | A4P4 redrawn as final art; A5O2 ships | `briefs/round5-final-art.txt` |
| 6 | 2 Dec | Title bar button: bird + pin, and full colour; four models, two takes | `briefs/round6-*.txt` |

The references each round was given are named at the top of its brief.
Round 6 cost about $2.40 through OpenRouter (`scripts/generate-images.py`).

## Files

- `sources/sheets`: the generated sheets as they came back (round 5 survives
  only as a comparison strip; its chosen art is `../app-icon-art.png`).
- `sources/cells`, `sources/round6`: the sheets cut into single icons, which
  the page uses. `sources/hand`: the hand-drawn rounds, rasterised.
- `sources/history`: icons recovered from git history (WindowPin's two Dock
  icons and the dusk Dock icon).
- `build.py` makes `img/` and `index.html` from `page.html` and `sources/`,
  and draws the shipped robins straight from `Sources/MenuBarGlyph.swift` at
  the commits that shipped them:

```sh
uv run --with pillow python docs/branding/archive/build.py   # needs rsvg-convert
```
