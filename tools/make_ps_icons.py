#!/usr/bin/env python3
"""Draw the PlayStation button prompts and write IconPrefsPS.ini into a game folder.

  make_ps_icons.py GAME_DIR [PREVIEW.png]

Everything is drawn here; no artwork is taken from the game or from Sony. SPDX-License-Identifier: MIT"""
import struct, sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

S, N = 512, 128
FIT = 68  # the game stretches any icon over a cell about two text lines high; its own icons leave the rest of that cell empty, so do these
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
DARK, EDGE, WHITE = (28, 30, 38, 255), (150, 156, 172, 255), (245, 246, 250, 255)

def canvas():
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0)); return im, ImageDraw.Draw(im)
def face(kind):
    im, d = canvas(); d.ellipse((16, 16, S-16, S-16), fill=DARK, outline=EDGE, width=16); w = 40
    if kind == "cross":
        for a in ((160, 160, 352, 352), (352, 160, 160, 352)): d.line(a, fill=(124, 178, 240, 255), width=w)
    if kind == "circle": d.ellipse((140, 140, 372, 372), outline=(240, 110, 108, 255), width=w)
    if kind == "square": d.rectangle((156, 156, 356, 356), outline=(226, 146, 206, 255), width=w)
    if kind == "triangle": d.line([(256, 122), (388, 344), (124, 344), (256, 122), (388, 344)], fill=(76, 206, 170, 255), width=w, joint="curve")
    return im
def text(d, s, box, size):
    f = ImageFont.truetype(FONT, size); d.text(((box[0]+box[2])/2, (box[1]+box[3])/2), s, font=f, fill=WHITE, anchor="mm")
def shoulder(s, trigger):
    im, d = canvas(); box = (24, 40, S-24, S-40) if trigger else (16, 124, S-16, S-124)
    d.rounded_rectangle(box, 130 if trigger else 80, fill=DARK, outline=EDGE, width=16); text(d, s, box, 210); return im
def stick(s, press):
    im, d = canvas(); d.ellipse((16, 16, S-16, S-16), fill=DARK, outline=EDGE, width=16); d.ellipse((96, 96, S-96, S-96), fill=(58, 61, 74, 255), outline=WHITE if press else EDGE, width=14)
    if s: text(d, s, (0, 0, S, S), 170)
    return im
def dpad(which):
    im, d = canvas(); arms = {"UP": (180, 24, 332, 206), "DOWN": (180, 306, 332, 488), "LEFT": (24, 180, 206, 332), "RIGHT": (306, 180, 488, 332)}
    d.rectangle((190, 190, 322, 322), fill=DARK)
    for k, b in arms.items(): d.rounded_rectangle(b, 34, fill=WHITE if k == which else DARK, outline=EDGE, width=14)
    return im
def options():
    im, d = canvas(); d.rounded_rectangle((150, 40, 362, S-40), 106, fill=DARK, outline=EDGE, width=16)
    for y in (186, 256, 326): d.line((206, y, 306, y), fill=WHITE, width=26)
    return im
def touchpad():
    im, d = canvas(); d.rounded_rectangle((16, 110, S-16, S-110), 70, fill=DARK, outline=EDGE, width=16); d.ellipse((216, 216, 296, 296), fill=WHITE); return im
def pad():
    im, d = canvas(); d.rounded_rectangle((20, 130, S-20, 350), 100, fill=DARK, outline=EDGE, width=16); d.ellipse((130, 200, 210, 280), fill=WHITE); d.ellipse((302, 200, 382, 280), fill=WHITE); return im

ICONS = {"Cross": face("cross"), "Circle": face("circle"), "Square": face("square"), "Triangle": face("triangle"),
         "L1": shoulder("L1", False), "R1": shoulder("R1", False), "L2": shoulder("L2", True), "R2": shoulder("R2", True),
         "L3": stick("L3", True), "R3": stick("R3", True), "Stick": stick("", False), "Options": options(), "Touchpad": touchpad(), "Pad": pad(),
         "Dpad": dpad(None), "Dpad_UP": dpad("UP"), "Dpad_DOWN": dpad("DOWN"), "Dpad_LEFT": dpad("LEFT"), "Dpad_RIGHT": dpad("RIGHT")}
# Joy1..Joy12 in the order the port reports its buttons (hle_sdl12.c, vpad_map)
USE = {"Joy1": "Square", "Joy2": "Cross", "Joy3": "Circle", "Joy4": "Triangle", "Joy5": "L1", "Joy6": "R1", "Joy7": "L2", "Joy8": "R2",
       "Joy9": "Options", "Joy10": "Touchpad", "Joy11": "L3", "Joy12": "R3", "AButton": "Cross", "JumpButton": "Cross", "BButton": "Circle",
       "XButton": "Square", "MeleeButton": "Square", "YButton": "Triangle", "StartButton": "Options", "JournalButton": "Options",
       "BackButton": "Touchpad", "PowersButton": "Touchpad", "WhiteButton": "R1", "BlackButton": "L1", "LeftFlipper": "L2", "RightFlipper": "R2",
       "Enter": "Cross", "Escape": "Circle",  # only the profile name screen shows these two
       "Joystick": "Stick", "Gamepad": "Pad", "DPad": "Dpad", "DPadUp": "Dpad_UP", "DPadDown": "Dpad_DOWN", "DPadLeft": "Dpad_LEFT", "DPadRight": "Dpad_RIGHT",
       **{k: "Stick" for k in ("JoyX", "JoyY", "JoyZ", "JoyRotX", "JoyRotY", "JoyRotZ", "JoySlider0", "JoySlider1")}}

def dds(im):
    r, g, b, a = im.split(); data = Image.merge("RGBA", (b, g, r, a)).tobytes()
    head = struct.pack("<4s7I44x", b"DDS ", 124, 0x100F, N, N, N*4, 0, 0) + struct.pack("<2I4s5I", 32, 0x41, b"\0"*4, 32, 0xFF0000, 0xFF00, 0xFF, 0xFF000000) + struct.pack("<5I", 0x1000, 0, 0, 0, 0)
    assert len(head) == 128; return head + data
def tga(im):
    r, g, b, a = im.transpose(Image.FLIP_TOP_BOTTOM).split()
    return struct.pack("<3B5x4H2B", 0, 0, 2, 0, 0, N, N, 32, 8) + Image.merge("RGBA", (b, g, r, a)).tobytes()

game = Path(sys.argv[1]) / "WorkResource/Textures/Icons"; out = game / "PS_Icons"; out.mkdir(exist_ok=True)
def fit(im):
    cell = Image.new("RGBA", (N, N), (0, 0, 0, 0)); at = (N - FIT) // 2 - 2
    cell.paste(im.resize((FIT, FIT), Image.LANCZOS), (at, at)); return cell
small = {k: fit(v) for k, v in ICONS.items()}
for name, im in small.items():
    (out / f"PS_{name}.dds").write_bytes(dds(im)); (out / f"PS_{name}.tga").write_bytes(tga(im))
lines = []
for line in (game / "UI_Icons/IconPrefsPC.ini").read_text("latin-1").splitlines():
    key = line.split(",")[0].strip()
    lines.append(f"{key}, WorkResource\\Textures\\icons\\PS_Icons\\PS_{USE[key]}.tga" if key in USE else line)
(game / "UI_Icons/IconPrefsPS.ini").write_text("\r\n".join(lines) + "\r\n", "latin-1", newline="")
if len(sys.argv) > 2:
    sheet = Image.new("RGBA", (10*140, 2*140), (70, 58, 40, 255))
    for i, im in enumerate(ICONS.values()): s = im.resize((120, 120), Image.LANCZOS); sheet.paste(s, (i % 10*140+10, i//10*140+10), s)
    sheet.save(sys.argv[2])
print(f"{len(small)} icons, {len([1 for l in lines if 'PS_Icons' in l])} prompts")
