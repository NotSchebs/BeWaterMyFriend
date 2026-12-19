"""App icons (block 4, 16 Dec 2026; reworked 18 Dec): the default icon (white belt, with iOS dark and
tinted versions, all white belt since 19 Dec), one per coloured belt (free, earned; black = the old
default with red ends, like a BJJ black belt), two Dan icons, and the Premium light, gold and ink
icons. Writes SVGs, renders them with Quick Look, compresses them with pngquant (if installed;
about half the size, no visible banding) and puts each into SipSensei/Assets.xcassets/<Name>.appiconset.

usage: python3 make_icon_variants.py   (from the Design folder)
"""
import json
import os
import shutil
import subprocess
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.join(HERE, "..", "SipSensei", "Assets.xcassets")

# Belt colours from Views/Belts.swift (Belt.color), the second tail a bit darker. Black is the
# make_app_icon.py default (black band, red ends), so it isn't listed here.
BELTS = {
    "Yellow": ("#F5C430", "#D9A91C", "#262626"),
    "Orange": ("#F28C29", "#D27216", "#FFFFFF"),
    "Green": ("#3BA65C", "#2C8A4A", "#FFFFFF"),
    "Blue": ("#2E70DE", "#2159B8", "#FFFFFF"),
    "Purple": ("#8F45AD", "#74358E", "#FFFFFF"),
    "Brown": ("#8C592B", "#6F4520", "#FFFFFF"),
}

VARIANTS = {f"AppIcon{name}Belt": {"band": band, "tails": [band, tail2], "eyes": eyes, "bandStroke": "#0A1C40"}
            for name, (band, tail2, eyes) in BELTS.items()}
# Blue tails on the blue background need an edge.
VARIANTS["AppIconBlueBelt"]["tailStroke"] = "#BFD8FF"
GOLD = "#E0B84D"
VARIANTS.update({
    "AppIconBlackBelt": {},
    # 1st–5th Dan: black with gold stripes; 6th–10th Dan: red with gold edges (BeltPattern).
    "AppIconDan": {"band": "#1C1C1C", "tails": ["#1C1C1C", "#000000"], "bandStripes": [GOLD, 3],
                   "tailStroke": GOLD, "edgeWidth": 16},
    "AppIconRedDan": {"band": "#CC2624", "tails": ["#CC2624", "#A81E1C"], "bandStroke": "#F2C740",
                      "tailStroke": "#F2C740", "edgeWidth": 16},
    "AppIconLight": {"bg": ["#FBF8F1", "#F3EEE3", "#E2D9C6"], "waves": "#2E63BE", "wavesOpacity": 0.07, "shadow": "#8A8070"},
    "AppIconGold": {"bg": ["#F1D27A", "#D2A040", "#8C6118"], "waves": "#FFF6DA", "wavesOpacity": 0.12,
                    "shadow": "#5A3C08", "outline": "#3A2606", "seal": "#9E1F1A"},
    "AppIconInk": {"bg": ["#F7F3EA", "#EEE7D8", "#DCD2BE"], "waves": "#1A1A1A", "wavesOpacity": 0.06,
                   "water": ["#9AA3AD", "#4E5863"], "outline": "#111111", "shadow": "#8A8070",
                   "band": "#111111", "tails": ["#111111", "#333333"], "seal": "#B8302A"},
})

# The default icon: a white belt, also in its iOS dark and tinted versions (user, 19 Dec).
WHITE = {"band": "#F7F7F7", "tails": ["#F7F7F7", "#DCDCDC"], "eyes": "#262626", "bandStroke": "#0A1C40",
         "tailStroke": "#0A1C40", "edgeWidth": 10}
DARK = {"bg": ["#222833", "#141820", "#07090D"], "waves": "#8FA3C7", "wavesOpacity": 0.05, "shadow": "#000000",
        "body": "#2A3242", "outline": "#8FB8F0"}
TINTED = {"bg": ["#000000", "#000000", "#000000"], "wavesOpacity": 0.0, "water": ["#D0D0D0", "#A0A0A0"],
          "body": "#FFFFFF", "outline": "#5A5A5A", "shadow": "#000000", "band": "#3A3A3A",
          "tails": ["#8A8A8A", "#6A6A6A"], "seal": "#7A7A7A", "sealText": "#000000"}
DARK = {**DARK, **WHITE}
TINTED = {**TINTED, "band": "#E6E6E6", "tails": ["#E6E6E6", "#BDBDBD"], "eyes": "#1A1A1A", "bandStroke": "#5A5A5A",
          "tailStroke": "#5A5A5A", "edgeWidth": 10}


def image(file, appearance=None):
    entry = {"filename": file, "idiom": "universal", "platform": "ios", "size": "1024x1024"}
    if appearance:
        entry["appearances"] = [{"appearance": "luminosity", "value": appearance}]
    return entry


def render(tmp, colours, png):
    svg = os.path.join(tmp, "icon.svg")
    subprocess.run(["python3", os.path.join(HERE, "make_app_icon.py"), svg, HERE, json.dumps(colours)], check=True,
                   stdout=subprocess.DEVNULL)
    subprocess.run(["qlmanage", "-t", "-s", "1024", "-o", tmp, svg], check=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    # Quick Look keeps an alpha channel; App Store icons must be opaque, so flatten with sips.
    shutil.copy(os.path.join(tmp, "icon.svg.png"), png)
    subprocess.run(["sips", "-s", "format", "jpeg", png, "--out", png + ".jpg"], check=True, stdout=subprocess.DEVNULL)
    subprocess.run(["sips", "-s", "format", "png", png + ".jpg", "--out", png], check=True, stdout=subprocess.DEVNULL)
    os.remove(png + ".jpg")
    if shutil.which("pngquant"):
        subprocess.run(["pngquant", "--quality", "80-95", "--speed", "1", "--force", "--output", png, png], check=True)
    else:
        print("pngquant not found: icon left uncompressed (brew install pngquant)")


ICONS = {"AppIcon": [("AppIcon.png", WHITE, None), ("AppIconDark.png", DARK, "dark"), ("AppIconTinted.png", TINTED, "tinted")]}
ICONS.update({name: [("AppIcon.png", colours, None)] for name, colours in VARIANTS.items()})

with tempfile.TemporaryDirectory() as tmp:
    for name, images in ICONS.items():
        folder = os.path.join(ASSETS, f"{name}.appiconset")
        os.makedirs(folder, exist_ok=True)
        for file, colours, _ in images:
            render(tmp, colours, os.path.join(folder, file))
        contents = {"images": [image(f, a) for f, _, a in images], "info": {"author": "xcode", "version": 1}}
        json.dump(contents, open(os.path.join(folder, "Contents.json"), "w"), indent=2)
        print(name)
