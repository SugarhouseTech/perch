"""Builds the icon archive page: img/ (every icon named by its ID) and index.html.

    uv run --with pillow python docs/branding/archive/build.py

Needs rsvg-convert (brew install librsvg) for the vector glyphs. Reads only
sources/, the repo's current icon art, and the robin shapes from git history.
"""
import json, os, re, shutil, subprocess, tempfile
from PIL import Image, ImageChops

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = f"{HERE}/sources"
ART, CROP, HAND, GIT, R6 = (f"{SRC}/{d}" for d in ("sheets", "cells", "hand", "history", "round6"))
IMG = f"{HERE}/img"
REPO = os.path.abspath(f"{HERE}/../../..")
VEC = tempfile.mkdtemp()
shutil.rmtree(IMG, ignore_errors=True); os.makedirs(IMG)
ORANGE = "#F26B1F"

def glyph_shapes(rev):
    """The flying and perched robin path data in Sources/MenuBarGlyph.swift at a revision."""
    path = "Sources/MenuBarGlyph.swift"
    s = subprocess.run(["git", "-C", REPO, "show", f"{rev}:{path}"], capture_output=True, text=True, check=True).stdout
    out = {}
    for name in ("flying", "perched"):
        blk = s[s.index(f"static let {name} = Shape("):]
        blk = blk[:blk.index("feet:") + 200]
        get = lambda k: re.search(k + r': "([^"]*)"', blk).group(1)
        eye = re.search(r"eye: CGPoint\(x: ([\d.]+), y: ([\d.]+)\), eyeRadius: ([\d.]+)", blk)
        feet = re.search(r'feet: (nil|"([^"]*)")', blk)
        out[name] = dict(outline=get("outline"), breast=get("breast"), cut=get("cut"),
                         eye=[float(x) for x in eye.groups()], feet=feet.group(2))
    return out
# The robin as it first shipped, after its first redraw, and today.
shapes = {"73ea489": glyph_shapes("73ea489"), "c17fd79": glyph_shapes("c17fd79"), "current": glyph_shapes("HEAD")}

# ---------- app icons ----------
apps = []
def app(id, src, note, round_, tag=None, box=None):
    im = Image.open(src).convert("RGBA").convert("RGB")
    if box: im = im.crop(box)
    im.thumbnail((360, 360), Image.LANCZOS)
    im.save(f"{IMG}/{id}.jpg", quality=88)
    apps.append(dict(id=id, round=round_, note=note, tag=tag))

hand_names = ["Flat gradient", "Line art on light", "Kawaii", "Paper fold", "Woodcut", "Stained glass",
              "Mid-century", "Ukiyo-e", "Pixel art", "Bauhaus", "Neon line", "Isometric ledge", "Watercolour"]
r2 = {"P": ("gemini-3-pro-image-appicons-0", ["Frosted glass robin", "Kawaii on a cloud", "Woodcut", "Line art", "Oil painting, gilt frame", "Paper fold"]),
      "N": ("gemini-nano-banana-2.1-appicons-0", ["Glass, aurora", "Cartoon", "Linocut", "Gold line on navy", "Painterly", "Frosted window"]),
      "O": ("gpt-5.4-image-2-appicons-0", ["Flat blue", "Storybook", "Woodcut on black", "Line art", "Impressionist", "Glass at night"])}
r3 = {"P": ("r3-gemini-3-pro-image-appicons-0", ["Flat on blue", "Gold line on navy", "Outlined on cream", "Copper on charcoal"]),
      "N": ("r3-gemini-nano-banana-2.1-appicons-0", ["Flat on blue", "Gold line on navy", "Bold on cream", "Glass on teal"]),
      "O": ("r3-gpt-5.4-image-2-appicons-0", ["Flat on blue", "Gold line on navy", "Bold on cream", "Dusk glass"])}
r4 = {"P": ("r4-gemini-3-pro-image", ["Dusk", "Sky", "Cream", "Its own idea: orange to teal"]),
      "N": ("r4-gemini-nano-banana-2.1", ["Dusk", "Sky", "Cream", "Forest night"]),
      "O": ("r4-gpt-5.4-image-2", ["Dusk", "Sky", "Cream", "Teal to gold"])}

art = Image.open(f"{REPO}/docs/branding/app-icon-art.png").convert("RGB")
art.resize((720, 720), Image.LANCZOS).save(f"{IMG}/A5O2-art.jpg", quality=90)
r5 = Image.open(f"{ART}/r5-compare.png").convert("RGB")
for i, (id, note) in enumerate([("A5P1", "Gemini take 1"), ("A5P2", "Gemini take 2"), ("A5O1", "GPT take 1"), ("A5O2", "GPT take 2: biggest bird, boldest title bar")]):
    x = 47 + i * 300
    app(id, f"{ART}/r5-compare.png", note, 5, "chosen" if id == "A5O2" else None, (x - 2, 35, x + 228, 265))
for m, (f, names) in r4.items():
    for i, n in enumerate(names):
        app(f"A4{m}{i+1}", f"{ART}/{f}-{i+1}.jpg", n, 4, "concept" if (m, i) == ("P", 3) else None)
for m, (f, names) in r3.items():
    for i, n in enumerate(names):
        app(f"A3{m}{i+1}", f"{CROP}/{f}-{i+1}.png", n, 3)
for m, (f, names) in r2.items():
    for i, n in enumerate(names):
        app(f"A2{m}{i+1}", f"{CROP}/{f}-{i+1}.png", n, 2)
app("A3O4F", f"{GIT}/dusk.jpg", "A3O4 redrawn as final art: the first robin in the Dock, too soft at small sizes", 3, "shipped first")
app("A0W1", f"{GIT}/windowpin.png", "WindowPin's icon: a head-on push pin", 0)
app("A0W2", f"{GIT}/windowpin-tipped.png", "The pin tipped, before the robin", 0)
for i, n in enumerate(hand_names):
    app(f"A1H{i+1:02d}", f"{HAND}/a{i+1}.png", n, 1)

# ---------- glyphs ----------
def unmix(im):
    """Black-on-white artwork to ink on transparent: (k) as drawn, (w) with every grey turned white."""
    im = im.convert("RGB"); W, H = im.size
    k = Image.new("RGBA", im.size); w = Image.new("RGBA", im.size)
    src, pk, pw = im.load(), k.load(), w.load()
    for y in range(H):
        for x in range(W):
            r, g, b = src[x, y]
            a = 255 - min(r, g, b)
            if a < 14: pk[x, y] = pw[x, y] = (0, 0, 0, 0); continue
            af = a / 255
            c = [max(0, min(255, round((v - 255 * (1 - af)) / af))) for v in (r, g, b)]
            pk[x, y] = (*c, a)
            pw[x, y] = (255, 255, 255, a) if max(c) - min(c) < 70 else (*c, a)
    return k, w

def square(im, size=200):
    """Flattened onto white and padded square."""
    im = im.convert("RGBA")
    im = Image.alpha_composite(Image.new("RGBA", im.size, (255, 255, 255, 255)), im).convert("RGB")
    W, H = im.size; s = max(W, H)
    bg = Image.new("RGB", (s, s), (255, 255, 255))
    bg.paste(im, ((s - W) // 2, (s - H) // 2)); return bg.resize((size, size), Image.LANCZOS)

def glyph_files(id, state, path):
    k, w = unmix(square(Image.open(path)))
    k.save(f"{IMG}/{id}-{state}-k.png"); w.save(f"{IMG}/{id}-{state}-w.png")

glyphs = []
def pair(id, round_, note, fly, perch, face=("r", "r"), tag=None, button="ring"):
    glyph_files(id, "fly", fly); glyph_files(id, "perch", perch)
    glyphs.append(dict(id=id, round=round_, note=note, face=list(face), tag=tag, button=button))

g1 = {"P": ("gemini-3-pro-image-menubar-0", ["Solid", "Line art", "Chubby", "Geometric"], "l"),
      "N": ("gemini-nano-banana-2.1-menubar-0", ["Solid", "Line art", "Chubby", "Geometric"], None),
      "O": ("gpt-5.4-image-2-menubar-0", ["Solid", "Line art", "Chubby, white breast", "Geometric"], None)}
g3 = {"P": ("r3-gemini-3-pro-image-menubar-0", ["Swift, solid", "Swift, line art", "Swift, orange breast"]),
      "N": ("r3-gemini-nano-banana-2.1-menubar-0", ["Solid", "Line art", "Orange breast"]),
      "O": ("r3-gpt-5.4-image-2-menubar-0", ["Slim, solid", "Slim, line art", "Slim, orange breast"])}
for m, (f, names) in g3.items():
    for i, n in enumerate(names):
        tag = {"N3": "source of V3", "O3": "source of V1"}.get(f"{m}{i+1}")
        pair(f"B3{m}{i+1}", 3, n, f"{CROP}/{f}-{2*i+1}.png", f"{CROP}/{f}-{2*i+2}.png", tag=tag)
pair("B2H1", 2, "Robin silhouette", f"{HAND}/rb1.png", f"{HAND}/rb2.png")
pair("B2H2", 2, "Robin line art", f"{HAND}/rb4.png", f"{HAND}/rb5.png")
for m, (f, names, pf) in g1.items():
    for i, n in enumerate(names):
        perch_face = "l" if pf or (m, i) == ("N", 3) else "r"
        pair(f"B2{m}{i+1}", 2, n, f"{CROP}/{f}-{2*i+1}.png", f"{CROP}/{f}-{2*i+2}.png", face=("r", perch_face))
hand_glyphs = ["Spread wings, line", "Songbird, line", "Swallow, front", "Songbird, solid", "Geometric, front",
               "Origami", "Chick", "Window ledge"]
for i, n in enumerate(hand_glyphs):
    pair(f"B1H{i+1}", 1, n, f"{HAND}/m{i+1}i.png", f"{HAND}/m{i+1}p.png", face=("f", "r"))

# ---------- vector glyphs: what shipped, the colour idea, bird + pin sketches ----------
def svg(body, ink, size=200, mask_body=""):
    s = (f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 24 24">'
         f'<defs><mask id="m" maskUnits="userSpaceOnUse" x="-2" y="-2" width="28" height="28">'
         f'<rect x="-2" y="-2" width="28" height="28" fill="#fff"/>{mask_body}</mask></defs>'
         f'<g mask="url(#m)">{body}</g></svg>').replace("INK", ink)
    return s

def render(name, s):
    p = f"{VEC}/{name}.svg"
    open(p, "w").write(s)
    subprocess.run(["rsvg-convert", "-w", "200", "-h", "200", p, "-o", f"{IMG}/{name}.png"], check=True)

def robin(sh, outline_style='fill="INK"', breast=ORANGE):
    parts = "".join(f'<path d="M{p}" {outline_style}/>' for p in sh["outline"].split("M") if p.strip())
    body = parts + f'<path d="{sh["breast"]}" fill="{breast}"/>'
    if sh["feet"]: body += f'<path d="{sh["feet"]}" fill="none" stroke="INK" stroke-width="0.9" stroke-linecap="round"/>'
    x, y, r = sh["eye"]
    hole = f'<circle cx="{x}" cy="{y}" r="{r}" fill="#000"/>'
    if sh["cut"]: hole += f'<path d="{sh["cut"]}" stroke="#000" stroke-width="0.6" fill="none" stroke-linecap="round"/>'
    return body, hole

def shipped(id, key):
    for state, sk in (("fly", "flying"), ("perch", "perched")):
        body, hole = robin(shapes[key][sk])
        for v, ink in (("k", "#111"), ("w", "#fff")):
            render(f"{id}-{state}-{v}", svg(body, ink, mask_body=hole))

shipped("V1", "73ea489"); shipped("V2", "c17fd79"); shipped("V3", "current")
# V0: an approximation of the SF Symbol pin WindowPin drew (the web cannot draw SF Symbols).
pin = ('<g transform="rotate(40 12 12)">{s}<rect x="8.2" y="2.4" width="7.6" height="2.6" rx="1.1"/>'
       '<path d="M9.4 5 L9 10.6 H15 L14.6 5 Z"/><rect x="6.6" y="10.6" width="10.8" height="2.2" rx="1.1"/></g>'
       '<path d="M12 12.8 V21.6" transform="rotate(40 12 12)" stroke="INK" stroke-width="1.4" stroke-linecap="round"/>')
for v, ink in (("k", "#111"), ("w", "#fff")):
    render(f"V0-fly-{v}", svg(f'<g fill="none" stroke="INK" stroke-width="1.3" stroke-linejoin="round">' + pin.format(s="") + "</g>", ink))
    render(f"V0-perch-{v}", svg(f'<g fill="INK" stroke="INK" stroke-width="0.6" stroke-linejoin="round">' + pin.format(s="") + "</g>", ink))

# C3: the current robin in colour, like the Dock icon (slate bird, dark outline).
for state, sk in (("fly", "flying"), ("perch", "perched")):
    body, hole = robin(shapes["current"][sk], outline_style='fill="#5E6E80" stroke="#1B2430" stroke-width="0.7" stroke-linejoin="round"')
    body = body.replace('stroke="INK" stroke-width="0.9"', 'stroke="#1B2430" stroke-width="1.1"')
    render(f"C6H3-{state}-k", svg(body, "#111", mask_body=hole)); render(f"C6H3-{state}-w", svg(body, "#fff", mask_body=hole))

# C1 / C2: the Dock art itself, whole and cropped to the bird.
art.resize((200, 200), Image.LANCZOS).save(f"{IMG}/C6H1.png")
art.crop((330, 60, 860, 590)).resize((200, 200), Image.LANCZOS).save(f"{IMG}/C6H2.png")

# X: bird + pin sketches, all facing left like V3. 'perch' is the pin pushed in.
SURFACE = '<path d="M2 20.4 H22" stroke="INK" stroke-width="1.1" stroke-linecap="round"/>'
def below_cut(inner):  # hide whatever goes under the surface line
    return f'<clipPath id="c"><rect x="-4" y="-4" width="32" height="24.4"/></clipPath><g clip-path="url(#c)">{inner}</g>'
ball = ('<circle cx="12.4" cy="7.6" r="5.1" fill="INK"/>'
        '<path d="M7.4 7 L4.6 8 L7.5 8.9 Z" fill="INK"/>'
        '<path d="M16.6 5.2 L20.6 3.6 L19.6 7.4 Z" fill="INK"/>'
        f'<path d="M7.5 9.2 A5.1 5.1 0 0 0 12.4 12.7 L12.4 10.8 C10.6 10.8 9 10.2 7.5 9.2 Z" fill="{ORANGE}"/>'
        '<rect x="10.9" y="12.4" width="3" height="1.6" rx="0.5" fill="INK"/>'
        '<path d="M12.4 14 V22.5" stroke="INK" stroke-width="1.2" stroke-linecap="round"/>')
ball_eye = '<circle cx="10.2" cy="6.4" r="0.75" fill="#000"/>'
face = ('<circle cx="12" cy="8" r="5.8" fill="INK"/>'
        f'<path d="M6.9 10.6 A5.8 5.8 0 0 0 17.1 10.6 C15.6 11.6 13.9 12 12 12 C10.1 12 8.4 11.6 6.9 10.6 Z" fill="{ORANGE}"/>'
        '<rect x="10.5" y="13.4" width="3" height="1.6" rx="0.5" fill="INK"/>'
        '<path d="M12 15 V22.5" stroke="INK" stroke-width="1.2" stroke-linecap="round"/>')
face_holes = ('<circle cx="10" cy="7" r="0.8" fill="#000"/><circle cx="14" cy="7" r="0.8" fill="#000"/>'
              '<path d="M11 8.8 L13 8.8 L12 10.4 Z" fill="#000"/>')
diver = ('<ellipse cx="13" cy="11" rx="6" ry="3.6" fill="INK"/><circle cx="7.4" cy="9.8" r="2.7" fill="INK"/>'
         '<path d="M5.2 9.2 L0.6 10.6 L5.3 10.9 Z" fill="INK"/><path d="M18.2 10 L22.8 8.4 L22.2 11.6 L18.4 12 Z" fill="INK"/>'
         '<path d="M12.6 9.6 C14.6 7.4 17.2 6.4 19.6 6.6 C18.4 8.8 16.2 10.4 13.4 10.8 Z" fill="INK"/>'
         f'<path d="M5.6 11.6 C7.4 13.6 10 14.4 12.4 14.4 C10.6 13.4 9.4 12.2 8.6 10.6 Z" fill="{ORANGE}"/>')
diver_eye = '<circle cx="6.9" cy="9.2" r="0.6" fill="#000"/>'
tack = ('<rect x="8.4" y="10.4" width="7.2" height="2.2" rx="1" fill="INK"/><path d="M9.6 12.6 L9.2 15.6 H14.8 L14.4 12.6 Z" fill="INK"/>'
        '<rect x="7.6" y="15.4" width="8.8" height="1.6" rx="0.8" fill="INK"/><path d="M12 17 V22.5" stroke="INK" stroke-width="1.1" stroke-linecap="round"/>')
perchbird = ('<ellipse cx="12.6" cy="7.6" rx="3.4" ry="2.5" fill="INK"/><circle cx="9.6" cy="5.6" r="1.9" fill="INK"/>'
             '<path d="M8 5.2 L6.2 5.9 L8.1 6.4 Z" fill="INK"/><path d="M15.4 7 L19 5.6 L17.6 8.6 Z" fill="INK"/>'
             f'<path d="M8.8 7 C9.4 8.8 10.8 9.9 12.4 10 L11.6 8 Z" fill="{ORANGE}"/>'
             '<path d="M11.4 9.8 V10.6 M13.6 9.8 V10.6" stroke="INK" stroke-width="0.7"/>')
flyer = ('<ellipse cx="12.4" cy="5" rx="3.2" ry="2.1" fill="INK"/><circle cx="9.4" cy="4.2" r="1.7" fill="INK"/>'
         '<path d="M7.9 3.9 L6.2 4.5 L8 4.9 Z" fill="INK"/><path d="M15.2 4.6 L18.6 3.2 L17.6 6 Z" fill="INK"/>'
         '<path d="M11.4 4.4 C12.6 1.8 14.6 0.8 16.8 0.8 C15.8 2.8 14 4.2 12.4 4.8 Z" fill="INK"/>'
         f'<path d="M8.6 5.2 C9.2 6.6 10.4 7.2 11.8 7.2 L11.2 5.6 Z" fill="{ORANGE}"/>')
X = {
    "B6H1": ("Robin pushpin: the bird is the pin's head", ball, ball_eye, "rotate(-28 12.4 20.4) translate(0 2.6)", ball_eye),
    "B6H2": ("Head-on robin pin, WindowPin's motion", face, face_holes, "rotate(26 12 20.4) translate(0 2.6)", face_holes),
    "B6H3": ("Needle beak: dives in to perch", diver, diver_eye, "rotate(-52 12 11) translate(1.4 6.8)", diver_eye),
    "B6H4": ("A robin on a tack", flyer + tack, "", "", ""),
}
for id, (note, body, holes, push, _) in X.items():
    for v, ink in (("k", "#111"), ("w", "#fff")):
        if id == "B6H4":
            fly_body, perch_body, ph = flyer + tack, f'<g transform="rotate(-22 12 20.4) translate(0 2.4)">{perchbird}{tack}</g>', ""
            render(f"{id}-fly-{v}", svg(fly_body, ink)); render(f"{id}-perch-{v}", svg(below_cut(perch_body) + SURFACE, ink))
            continue
        render(f"{id}-fly-{v}", svg(body, ink, mask_body=holes))
        g = f'<g transform="{push}">{body}</g>'
        render(f"{id}-perch-{v}", svg(below_cut(g) + SURFACE, ink, mask_body=f'<g transform="{push}">{holes}</g>'))

for id, (note, *_) in X.items():
    glyphs.append(dict(id=id, round=6, note=note + " (hand sketch)", face=["l", "l"], tag=None, button="ring"))

colours = [
    dict(id="C6H1", note="The whole Dock painting in the disc", face=["r", "r"], kind="photo", photo="C6H1"),
    dict(id="C6H2", note="The Dock bird, cropped close", face=["r", "r"], kind="photo", photo="C6H2"),
    dict(id="C6H3", note="V3 in the Dock colours, on a light disc", face=["l", "l"], kind="c3"),
]

def disc(src, dst):
    """A generated button cut tight to its circle."""
    im = Image.open(src).convert("RGBA").convert("RGB")
    bg = im.getpixel((1, 1))
    box = ImageChops.difference(im, Image.new("RGB", im.size, bg)).convert("L").point(lambda v: 255 if v > 30 else 0).getbbox()
    im = im.crop(box); s = max(im.size)
    sq = Image.new("RGB", (s, s), bg); sq.paste(im, ((s - im.size[0]) // 2, (s - im.size[1]) // 2))
    sq.resize((200, 200), Image.LANCZOS).save(dst)

# Round 6: the same two briefs to four models (O, P, N, and F for Gemini 3.1 Flash Image).
for p in json.load(open(f"{R6}/pairs.json")):
    if p["kind"] == "pin":
        glyph_files(p["id"], "fly", f"{R6}/{p['id']}-fly.png"); glyph_files(p["id"], "perch", f"{R6}/{p['id']}-perch.png")
        glyphs.append(dict(id=p["id"], round=6, note=p["note"], face=["f", "f"], tag=None, button="ring"))
    else:
        for st in ("fly", "perch"): disc(f"{R6}/{p['id']}-{st}.png", f"{IMG}/{p['id']}-{st}.png")
        colours.append(dict(id=p["id"], note=p["note"], face=["f", "f"], kind="disc"))

data = dict(apps=apps, glyphs=glyphs, colours=colours)
page = open(f"{HERE}/page.html").read().replace("/*DATA*/", "window.ARCHIVE=" + json.dumps(data) + ";")
open(f"{HERE}/index.html", "w").write(page)
print(len(apps), "app icons,", len(glyphs), "glyph pairs,", len(colours), "colour buttons,", len(os.listdir(IMG)), "images")
