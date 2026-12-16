"""Alternate app icons (block 4, 16 Dec 2026): one per coloured belt (free, earned) and the
Premium dark, gold and ink icons. Writes SVGs, renders them with Quick Look and puts each
into SipSensei/Assets.xcassets/<Name>.appiconset.

usage: python3 make_icon_variants.py   (from the Design folder)
"""
import json
import os
import shutil
import subprocess
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.join(HERE, "..", "SipSensei", "Assets.xcassets")

# Belt colours from Views/Belts.swift (Belt.color), the second tail a bit darker.
BELTS = {
    "Yellow": ("#F5C430", "#D9A91C", "#262626"),
    "Orange": ("#F28C29", "#D27216", "#FFFFFF"),
    "Green": ("#3BA65C", "#2C8A4A", "#FFFFFF"),
    "Blue": ("#2E70DE", "#2159B8", "#FFFFFF"),
    "Purple": ("#8F45AD", "#74358E", "#FFFFFF"),
    "Brown": ("#8C592B", "#6F4520", "#FFFFFF"),
    "Black": ("#1C1C1C", "#000000", "#FFFFFF"),
}

VARIANTS = {f"AppIcon{name}Belt": {"band": band, "tails": [band, tail2], "eyes": eyes, "bandStroke": "#0A1C40"}
            for name, (band, tail2, eyes) in BELTS.items()}
# Blue tails on the blue background need an edge.
VARIANTS["AppIconBlueBelt"]["tailStroke"] = "#BFD8FF"
VARIANTS.update({
    "AppIconDark": {"bg": ["#222833", "#141820", "#07090D"], "waves": "#8FA3C7", "wavesOpacity": 0.05, "shadow": "#000000"},
    "AppIconGold": {"bg": ["#F1D27A", "#D2A040", "#8C6118"], "waves": "#FFF6DA", "wavesOpacity": 0.12,
                    "shadow": "#5A3C08", "outline": "#3A2606", "seal": "#9E1F1A"},
    "AppIconInk": {"bg": ["#F7F3EA", "#EEE7D8", "#DCD2BE"], "waves": "#1A1A1A", "wavesOpacity": 0.06,
                   "water": ["#9AA3AD", "#4E5863"], "outline": "#111111", "shadow": "#8A8070",
                   "band": "#111111", "tails": ["#111111", "#333333"], "seal": "#B8302A"},
})

CONTENTS = {"images": [{"filename": "AppIcon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
            "info": {"author": "xcode", "version": 1}}

with tempfile.TemporaryDirectory() as tmp:
    for name, colours in VARIANTS.items():
        svg = os.path.join(tmp, f"{name}.svg")
        subprocess.run(["python3", os.path.join(HERE, "make_app_icon.py"), svg, HERE, json.dumps(colours)], check=True,
                       stdout=subprocess.DEVNULL)
        subprocess.run(["qlmanage", "-t", "-s", "1024", "-o", tmp, svg], check=True,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        folder = os.path.join(ASSETS, f"{name}.appiconset")
        os.makedirs(folder, exist_ok=True)
        # Quick Look keeps an alpha channel; App Store icons must be opaque, so flatten with sips.
        png = os.path.join(folder, "AppIcon.png")
        shutil.copy(os.path.join(tmp, f"{name}.svg.png"), png)
        subprocess.run(["sips", "-s", "format", "jpeg", png, "--out", png + ".jpg"], check=True, stdout=subprocess.DEVNULL)
        subprocess.run(["sips", "-s", "format", "png", png + ".jpg", "--out", png], check=True, stdout=subprocess.DEVNULL)
        os.remove(png + ".jpg")
        json.dump(CONTENTS, open(os.path.join(folder, "Contents.json"), "w"), indent=2)
        print(name)
