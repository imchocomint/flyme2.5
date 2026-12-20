#!/usr/bin/env python3
"""
FlyMe2TheMoon - Automated Game Data Setup & Asset Extractor

Allows end-users to drop:
  1) An .ipa file (e.g. game_data/Fly2theMoon.ipa or *.ipa)
  2) An extracted folder (e.g. game_data/Payload/Fly2theMoon.app or game_data/...)
into the `game_data/` directory or project root.

This script automatically extracts, converts PVRTC textures (.pvr.ccz/.pvr),
unpacks texture atlases, extracts Box2D collision geometry, levels, audio,
and places all game assets into `project/assets/` and `project/data/`.
"""

import os
import re
import sys
import glob
import json
import zlib
import struct
import shutil
import zipfile
import plistlib
import subprocess

# Ensure dependencies are available
try:
    from PIL import Image
except ImportError:
    print("[*] Installing Pillow...")
    subprocess.check_call([sys.executable, "-m", "pip", "install", "Pillow"])
    from PIL import Image

try:
    import texture2ddecoder
except ImportError:
    print("[*] Installing texture2ddecoder...")
    subprocess.check_call([sys.executable, "-m", "pip", "install", "texture2ddecoder"])
    import texture2ddecoder

ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PROJECT_DIR = os.path.join(ROOT_DIR, "project")
ASSETS_DIR = os.path.join(PROJECT_DIR, "assets")
SPRITES_DIR = os.path.join(ASSETS_DIR, "sprites")
AUDIO_DIR = os.path.join(ASSETS_DIR, "audio")
DATA_DIR = os.path.join(PROJECT_DIR, "data")
LEVELS_DIR = os.path.join(DATA_DIR, "levels")
GAME_DATA_DIR = os.path.join(ROOT_DIR, "game_data")

def find_source_data():
    """
    Finds the original game data from:
      - .ipa or .zip archive in game_data/ or ROOT_DIR
      - Payload/Fly2theMoon.app or Fly2theMoon.app in game_data/ or source/
      - Direct loose files in game_data/ or any subfolder inside game_data/
    """
    # 1. Search if uncompressed data already exists in game_data/ or source/
    for search_root in [GAME_DATA_DIR, os.path.join(ROOT_DIR, "source")]:
        if not os.path.exists(search_root):
            continue
        for root, dirs, files in os.walk(search_root):
            if "roleConfig.json" in files or "edgeData.dat" in files:
                return root

    # 2. Check for any .ipa or .zip archive in game_data/ or ROOT_DIR
    archives = (
        glob.glob(os.path.join(GAME_DATA_DIR, "*.ipa")) +
        glob.glob(os.path.join(ROOT_DIR, "*.ipa")) +
        glob.glob(os.path.join(GAME_DATA_DIR, "*.zip")) +
        glob.glob(os.path.join(ROOT_DIR, "*.zip"))
    )
    for arc_path in archives:
        try:
            with zipfile.ZipFile(arc_path, "r") as z:
                names = z.namelist()
                has_payload = any("Payload/" in n or "roleConfig.json" in n for n in names)
                if not has_payload:
                    continue
                print(f"[+] Found game archive: {arc_path}")
                extract_tmp = os.path.join(GAME_DATA_DIR, "_extracted_app")
                os.makedirs(extract_tmp, exist_ok=True)
                for item in names:
                    if not item.endswith("/"):
                        z.extract(item, extract_tmp)
                for root, dirs, files in os.walk(extract_tmp):
                    if "roleConfig.json" in files or "edgeData.dat" in files:
                        return root
        except Exception:
            continue

    return None

def _decode_rgba4444(data: bytes, w: int, h: int) -> Image.Image:
    out = bytearray(w * h * 4)
    for i in range(w * h):
        val = struct.unpack_from("<H", data, i * 2)[0]
        r = ((val >> 12) & 0xF) * 17
        g = ((val >> 8) & 0xF) * 17
        b = ((val >> 4) & 0xF) * 17
        a = (val & 0xF) * 17
        out[i * 4 : i * 4 + 4] = bytes((r, g, b, a))
    return Image.frombytes("RGBA", (w, h), bytes(out))


def _decode_rgba5551(data: bytes, w: int, h: int) -> Image.Image:
    out = bytearray(w * h * 4)
    for i in range(w * h):
        val = struct.unpack_from("<H", data, i * 2)[0]
        r = (((val >> 11) & 0x1F) * 255) // 31
        g = (((val >> 6) & 0x1F) * 255) // 31
        b = (((val >> 1) & 0x1F) * 255) // 31
        a = 255 if (val & 1) else 0
        out[i * 4 : i * 4 + 4] = bytes((r, g, b, a))
    return Image.frombytes("RGBA", (w, h), bytes(out))


def _decode_rgb565(data: bytes, w: int, h: int) -> Image.Image:
    out = bytearray(w * h * 4)
    for i in range(w * h):
        val = struct.unpack_from("<H", data, i * 2)[0]
        r = (((val >> 11) & 0x1F) * 255) // 31
        g = (((val >> 5) & 0x3F) * 255) // 63
        b = ((val & 0x1F) * 255) // 31
        out[i * 4 : i * 4 + 4] = bytes((r, g, b, 255))
    return Image.frombytes("RGBA", (w, h), bytes(out))


def decode_pvr_ccz_to_image(ccz_bytes: bytes) -> Image.Image:
    """
    Decompresses a .pvr.ccz/.pvr file, inspects its PVRv2 pixel format,
    and decodes RGBA8888 / 16-bit / PVRTC 2bpp / PVRTC 4bpp to a PIL Image.
    """
    if ccz_bytes[:4] == b"CCZ!" or ccz_bytes[:4] == b"!ZCC":
        pvr_bytes = zlib.decompress(ccz_bytes[16:])
    else:
        pvr_bytes = ccz_bytes

    # Parse PVR v2 header (52 bytes)
    header_len, h, w, mipmaps, flags, data_len, bpp, r_mask, g_mask, b_mask, a_mask, pvr_magic, num_surfs = struct.unpack('<IIIIIIIIIIIII', pvr_bytes[:52])
    pvr_data = pvr_bytes[header_len:header_len + data_len] if data_len > 0 else pvr_bytes[header_len:]
    fmt = flags & 0xFF

    if fmt == 0x12 or (bpp == 32 and fmt not in (0x18, 0x19)):
        return Image.frombytes("RGBA", (w, h), pvr_data[: w * h * 4], "raw", "RGBA")
    if fmt == 0x10:
        return _decode_rgba4444(pvr_data, w, h)
    if fmt == 0x11:
        return _decode_rgba5551(pvr_data, w, h)
    if fmt == 0x13:
        return _decode_rgb565(pvr_data, w, h)
    if fmt == 0x18:
        decoded = texture2ddecoder.decode_pvrtc(pvr_data, w, h, True)
        return Image.frombytes("RGBA", (w, h), decoded, "raw", "BGRA")

    # Default PVRTC 4bpp (fmt == 0x19)
    decoded = texture2ddecoder.decode_pvrtc(pvr_data, w, h, False)
    return Image.frombytes("RGBA", (w, h), decoded, "raw", "BGRA")


def extract_plist_atlas(plist_data: bytes, atlas_img: Image.Image, dest_dir: str):
    """
    Extracts all sub-textures from an atlas using TexturePacker plist metadata.
    Restores untrimmed canvas size and handles 90 degree CCW atlas rotation.
    """
    os.makedirs(dest_dir, exist_ok=True)
    pl = plistlib.loads(plist_data)
    frames = pl.get("frames", {})
    count = 0

    for frame_name, info in frames.items():
        frame_name_clean = frame_name.replace("\\", "/")
        out_path = os.path.join(dest_dir, frame_name_clean)
        os.makedirs(os.path.dirname(out_path), exist_ok=True)

        rect_str = info["frame"].replace("{", "").replace("}", "")
        x, y, w, h = [int(v) for v in rect_str.split(",")]

        src_str = info.get("sourceSize", info["frame"]).replace("{", "").replace("}", "")
        sw, sh = [int(v) for v in src_str.split(",")[:2]]

        if sw <= 0 or sh <= 0:
            Image.new("RGBA", (max(1, sw), max(1, sh)), (0, 0, 0, 0)).save(out_path)
            count += 1
            continue

        if w <= 0 or h <= 0:
            Image.new("RGBA", (sw, sh), (0, 0, 0, 0)).save(out_path)
            count += 1
            continue

        col_str = info.get("sourceColorRect", None)
        if col_str:
            cx, cy, cw, ch = [int(v) for v in col_str.replace("{", "").replace("}", "").split(",")]
        else:
            cx, cy, cw, ch = 0, 0, w, h

        rot = info.get("rotated", False)

        if rot:
            crop = atlas_img.crop((x, y, x + h, y + w)).transpose(Image.ROTATE_90)
        else:
            crop = atlas_img.crop((x, y, x + w, y + h))

        canvas = Image.new("RGBA", (sw, sh), (0, 0, 0, 0))
        canvas.paste(crop, (cx, cy))
        canvas.save(out_path)
        count += 1

    return count

def _load_atlas_image(app_dir: str, name: str):
    """Loads an atlas texture from PNG (CgBI-safe), .pvr.ccz, or .pvr."""
    import io
    png_path = os.path.join(app_dir, "extracted", f"{name}.png")
    ccz_path = os.path.join(app_dir, f"{name}.pvr.ccz")
    pvr_path = os.path.join(app_dir, f"{name}.pvr")
    raw_png = os.path.join(app_dir, f"{name}.png")

    if os.path.exists(png_path):
        return Image.open(png_path).convert("RGBA")
    if os.path.exists(ccz_path):
        with open(ccz_path, "rb") as f:
            return decode_pvr_ccz_to_image(f.read())
    if os.path.exists(pvr_path):
        with open(pvr_path, "rb") as f:
            return decode_pvr_ccz_to_image(f.read())
    if os.path.exists(raw_png):
        with open(raw_png, "rb") as f:
            pdata = f.read()
        if b"CgBI" in pdata[:64]:
            pdata = uncrush_cgbi(pdata)
        return Image.open(io.BytesIO(pdata)).convert("RGBA")
    return None


def setup_textures(app_dir: str):
    print("[*] Processing and extracting sprite atlases...")
    atlases = [
        # Gameplay world atlases stay at 1x to match edge_data and level XML coordinates
        ("TextureS1", None, "suite_1"),
        ("TextureS2", None, "suite_2"),
        ("TextureS3", None, "suite_3"),
        ("TextureS4", None, "suite_4"),
        ("FargroundsS1", None, "suite_1"),
        ("FargroundsS2", None, "suite_2"),
        ("FargroundsS3", None, "suite_3"),
        ("FargroundsS4", None, "suite_4"),
        ("DynamicObjectsLite", None, "dynamic"),
        ("CharActions", None, "character"),
        # UI atlases prefer -hd (640x960 Retina assets) with 1x fallback
        ("MainMenu-hd", "MainMenu", "ui"),
        ("LevelSelect-hd", "LevelSelect", "ui"),
        ("InGameUI-hd", "InGameUI", "ui"),
        ("Options-hd", "Options", "ui"),
        ("TextImages-hd", "TextImages", "ui"),
        ("Panel-hd", "Panel", "ui"),
        ("Loading-hd", "Loading", "ui"),
        ("Cg3-hd", "Cg3", "ui"),
        ("LiteVer-hd", "LiteVer", "ui"),
        ("TutorialUI-hd", "TutorialUI", "ui/tutorial"),
    ]

    for primary, fallback, subfolder in atlases:
        dest_dir = os.path.join(SPRITES_DIR, subfolder)
        name = primary
        plist_path = os.path.join(app_dir, f"{name}.plist")
        if not os.path.exists(plist_path) and fallback:
            name = fallback
            plist_path = os.path.join(app_dir, f"{name}.plist")
        if not os.path.exists(plist_path):
            continue

        with open(plist_path, "rb") as f:
            plist_data = f.read()

        atlas_img = _load_atlas_image(app_dir, name)
        if atlas_img:
            count = extract_plist_atlas(plist_data, atlas_img, dest_dir)
            print(f"  [+] {name} -> {count} sprites extracted to {subfolder}/")

def convert_edge_data(app_dir: str):
    print("[*] Converting collision edge data...")
    meta_path = os.path.join(app_dir, "edgeDataMeta.json")
    data_path = os.path.join(app_dir, "edgeData.dat")
    out_json = os.path.join(DATA_DIR, "edge_data.json")

    if not os.path.exists(meta_path) or not os.path.exists(data_path):
        print("  [-] edgeData not found in source directory.")
        return

    with open(meta_path, "r") as f:
        meta = json.load(f)

    edges = {}
    with open(data_path, "rb") as f:
        for edge_id, entry in meta.items():
            f.seek(entry["offset"])
            raw = f.read(entry["count"] * 8)
            pts = []
            for i in range(entry["count"]):
                px, py = struct.unpack("<ff", raw[i * 8 : (i + 1) * 8])
                pts.append([round(px, 3), round(py, 3)])
            edges[edge_id] = pts

    os.makedirs(DATA_DIR, exist_ok=True)
    with open(out_json, "w") as f:
        json.dump(edges, f)
    print(f"  [+] Saved {len(edges)} collision chains to project/data/edge_data.json")

def uncrush_cgbi(png_data: bytes) -> bytes:
    """
    Converts Apple Xcode 'CgBI' crushed PNG into standard PNG.
    Removes CgBI chunk, decompresses raw deflate stream, swaps BGRA -> RGBA,
    and re-encodes as standard zlib-compressed PNG.
    """
    if png_data[:8] != b'\x89PNG\r\n\x1a\n':
        return png_data

    pos = 8
    chunks = []
    has_cgbi = False
    width, height = 0, 0
    idat_data = bytearray()

    while pos < len(png_data):
        length, ctype = struct.unpack('>I4s', png_data[pos:pos+8])
        data = png_data[pos+8:pos+8+length]
        pos += 12 + length

        if ctype == b'CgBI':
            has_cgbi = True
            continue
        elif ctype == b'IHDR':
            width, height = struct.unpack('>II', data[:8])
            chunks.append((ctype, data))
        elif ctype == b'IDAT':
            idat_data.extend(data)
        elif ctype == b'IEND':
            break
        else:
            chunks.append((ctype, data))

    if not has_cgbi or not idat_data:
        return png_data

    try:
        decomp = zlib.decompressobj(-zlib.MAX_WBITS)
        raw = decomp.decompress(bytes(idat_data)) + decomp.flush()

        row_bytes = 1 + width * 4
        unswapped = bytearray()
        for y in range(height):
            row = raw[y*row_bytes : (y+1)*row_bytes]
            filter_byte = row[0:1]
            pixel_data = bytearray(row[1:])
            # Swap B and R (BGRA -> RGBA)
            for i in range(0, len(pixel_data), 4):
                b = pixel_data[i]
                r = pixel_data[i+2]
                pixel_data[i] = r
                pixel_data[i+2] = b
            unswapped.extend(filter_byte)
            unswapped.extend(pixel_data)

        new_idat = zlib.compress(bytes(unswapped))
        out = bytearray(b'\x89PNG\r\n\x1a\n')
        for ctype, data in chunks:
            out.extend(struct.pack('>I4s', len(data), ctype))
            out.extend(data)
            out.extend(struct.pack('>I', zlib.crc32(ctype + data) & 0xffffffff))
            if ctype == b'IHDR':
                out.extend(struct.pack('>I4s', len(new_idat), b'IDAT'))
                out.extend(new_idat)
                out.extend(struct.pack('>I', zlib.crc32(b'IDAT' + new_idat) & 0xffffffff))
        out.extend(struct.pack('>I4s', 0, b'IEND'))
        out.extend(struct.pack('>I', zlib.crc32(b'IEND') & 0xffffffff))
        return bytes(out)
    except Exception:
        return png_data

def _mirror_horizontal(half_img: Image.Image) -> Image.Image:
    w, h = half_img.size
    full = Image.new("RGBA", (w * 2, h), (0, 0, 0, 0))
    full.paste(half_img, (0, 0))
    full.paste(half_img.transpose(Image.FLIP_LEFT_RIGHT), (w, 0))
    return full


def _compose_button(base_path: str, overlay_path: str, out_path: str):
    if not os.path.exists(base_path):
        return
    base = Image.open(base_path).convert("RGBA")
    if overlay_path and os.path.exists(overlay_path):
        ov = Image.open(overlay_path).convert("RGBA")
        # Scale overlay only if wider than 90% of base
        if ov.width > base.width * 0.9:
            scale = (base.width * 0.88) / ov.width
            ov = ov.resize((int(ov.width * scale), int(ov.height * scale)), Image.LANCZOS)
        ox = (base.width - ov.width) // 2
        oy = (base.height - ov.height) // 2
        base.paste(ov, (ox, oy), ov)
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    base.save(out_path)


def build_composite_ui_assets():
    print("[*] Building composite UI panels and labeled buttons...")
    ui_dir = os.path.join(SPRITES_DIR, "ui")
    btn_dir = os.path.join(ui_dir, "buttons")
    os.makedirs(btn_dir, exist_ok=True)

    # Stitch Panel-hd halves into panel_standard.png (top + bottom) and panel_tall.png (top + mid + bottom)
    top_p = os.path.join(ui_dir, "panelTopHalf.png")
    mid_p = os.path.join(ui_dir, "panelMiddleHalf.png")
    bot_p = os.path.join(ui_dir, "panelBottomHalf.png")
    if os.path.exists(top_p) and os.path.exists(bot_p):
        top = _mirror_horizontal(Image.open(top_p).convert("RGBA"))
        bot = _mirror_horizontal(Image.open(bot_p).convert("RGBA"))
        std = Image.new("RGBA", (top.width, top.height + bot.height), (0, 0, 0, 0))
        std.paste(top, (0, 0))
        std.paste(bot, (0, top.height))
        std.save(os.path.join(ui_dir, "panel_standard.png"))
        if os.path.exists(mid_p):
            mid = _mirror_horizontal(Image.open(mid_p).convert("RGBA"))
            # Use 2 middle slices (580x736) so Pause/Options/Victory menus fit comfortably between top/bottom filigree
            tall = Image.new("RGBA", (top.width, top.height + mid.height * 2 + bot.height), (0, 0, 0, 0))
            tall.paste(top, (0, 0))
            tall.paste(mid, (0, top.height))
            tall.paste(mid, (0, top.height + mid.height))
            tall.paste(bot, (0, top.height + mid.height * 2))
            tall.save(os.path.join(ui_dir, "panel_tall.png"))

    tut_half = os.path.join(ui_dir, "tutorialPanelHalf.png")
    if os.path.exists(tut_half):
        _mirror_horizontal(Image.open(tut_half).convert("RGBA")).save(os.path.join(ui_dir, "panel_tutorial.png"))

    mm_up = os.path.join(ui_dir, "mainMenuBtnUp.png")
    mm_dn = os.path.join(ui_dir, "mainMenuBtnDown.png")
    btn_up = os.path.join(ui_dir, "btn1Up.png")
    btn_dn = os.path.join(ui_dir, "btn1Down.png")
    ls_up = os.path.join(ui_dir, "lvlSel", "btnUp.png")
    ls_dn = os.path.join(ui_dir, "lvlSel", "btnDown.png")
    opt_up = os.path.join(ui_dir, "optionsBtnUp.png")
    opt_dn = os.path.join(ui_dir, "optionsBtnDown.png")

    composites = [
        ("play_up.png", mm_up, os.path.join(ui_dir, "mainMenu", "playText.png")),
        ("play_down.png", mm_dn, os.path.join(ui_dir, "mainMenu", "playText.png")),
        ("scores_up.png", mm_up, os.path.join(ui_dir, "mainMenu", "scoresText.png")),
        ("scores_down.png", mm_dn, os.path.join(ui_dir, "mainMenu", "scoresText.png")),
        ("options_up.png", mm_up, os.path.join(ui_dir, "mainMenu", "optsText.png")),
        ("options_down.png", mm_dn, os.path.join(ui_dir, "mainMenu", "optsText.png")),
        ("lvlselect_up.png", mm_up, None),
        ("lvlselect_down.png", mm_dn, None),
        ("resume_up.png", btn_up, os.path.join(ui_dir, "inGame", "resumeText.png")),
        ("resume_down.png", btn_dn, os.path.join(ui_dir, "inGame", "resumeText.png")),
        ("restart_up.png", btn_up, os.path.join(ui_dir, "inGame", "restartText.png")),
        ("restart_down.png", btn_dn, os.path.join(ui_dir, "inGame", "restartText.png")),
        ("quit_up.png", btn_up, os.path.join(ui_dir, "inGame", "quitText.png")),
        ("quit_down.png", btn_dn, os.path.join(ui_dir, "inGame", "quitText.png")),
        ("ok_up.png", btn_up, os.path.join(ui_dir, "inGame", "okText.png")),
        ("ok_down.png", btn_dn, os.path.join(ui_dir, "inGame", "okText.png")),
        ("pause_lvlselect_up.png", btn_up, os.path.join(ui_dir, "lvlSel", "backText.png")),
        ("pause_lvlselect_down.png", btn_dn, os.path.join(ui_dir, "lvlSel", "backText.png")),
        ("next_up.png", btn_up, os.path.join(ui_dir, "inGame", "okText.png")),
        ("next_down.png", btn_dn, os.path.join(ui_dir, "inGame", "okText.png")),
        ("start_up.png", ls_up, os.path.join(ui_dir, "lvlSel", "startText.png")),
        ("start_down.png", ls_dn, os.path.join(ui_dir, "lvlSel", "startText.png")),
        ("back_up.png", ls_up, os.path.join(ui_dir, "lvlSel", "backText.png")),
        ("back_down.png", ls_dn, os.path.join(ui_dir, "lvlSel", "backText.png")),
        ("music_on_up.png", opt_up, os.path.join(ui_dir, "options", "musicOnText.png")),
        ("music_on_down.png", opt_dn, os.path.join(ui_dir, "options", "musicOnText.png")),
        ("music_off_up.png", opt_up, os.path.join(ui_dir, "options", "musicOffText.png")),
        ("music_off_down.png", opt_dn, os.path.join(ui_dir, "options", "musicOffText.png")),
        ("sound_on_up.png", opt_up, os.path.join(ui_dir, "options", "soundOnText.png")),
        ("sound_on_down.png", opt_dn, os.path.join(ui_dir, "options", "soundOnText.png")),
        ("sound_off_up.png", opt_up, os.path.join(ui_dir, "options", "soundOffText.png")),
        ("sound_off_down.png", opt_dn, os.path.join(ui_dir, "options", "soundOffText.png")),
        ("credits_up.png", opt_up, os.path.join(ui_dir, "options", "creditsText.png")),
        ("credits_down.png", opt_dn, os.path.join(ui_dir, "options", "creditsText.png")),
        ("reset_up.png", opt_up, os.path.join(ui_dir, "options", "resetGameText.png")),
        ("reset_down.png", opt_dn, os.path.join(ui_dir, "options", "resetGameText.png")),
        ("yes_up.png", btn_up, os.path.join(ui_dir, "options", "yesText.png")),
        ("yes_down.png", btn_dn, os.path.join(ui_dir, "options", "yesText.png")),
        ("no_up.png", btn_up, os.path.join(ui_dir, "options", "noText.png")),
        ("no_down.png", btn_dn, os.path.join(ui_dir, "options", "noText.png")),
        ("options_back_up.png", opt_up, os.path.join(ui_dir, "options", "backText.png")),
        ("options_back_down.png", opt_dn, os.path.join(ui_dir, "options", "backText.png")),
        ("pause_up.png", os.path.join(ui_dir, "pauseBtnUp.png"), os.path.join(ui_dir, "pauseBtnText.png")),
        ("pause_down.png", os.path.join(ui_dir, "pauseBtnDown.png"), os.path.join(ui_dir, "pauseBtnText.png")),
    ]
    for fname, base_p, ov_p in composites:
        _compose_button(base_p, ov_p, os.path.join(btn_dir, fname))
    print(f"  [+] Built {len(composites)} composite UI buttons and stitched panels.")


def copy_portraits_and_ui(app_dir: str):
    print("[*] Copying character portrait and UI graphics (uncrushing CgBI PNGs)...")
    portraits_dir = os.path.join(SPRITES_DIR, "portraits")
    ui_dir = os.path.join(SPRITES_DIR, "ui")
    os.makedirs(portraits_dir, exist_ok=True)
    os.makedirs(ui_dir, exist_ok=True)

    faces = glob.glob(os.path.join(app_dir, "face*.png"))
    for f in faces:
        raw = open(f, "rb").read()
        uncrushed = uncrush_cgbi(raw)
        dest = os.path.join(portraits_dir, os.path.basename(f))
        with open(dest, "wb") as out_f:
            out_f.write(uncrushed)
    print(f"  [+] Uncrushed and copied {len(faces)} portrait PNGs to assets/sprites/portraits/")

    ui_files = [
        ("mainBg2-hd.png", "mainBg2.png"),
        ("mainTitle2-hd.png", "mainTitle2.png"),
        ("cg2-hd.png", "cg2.png"),
        ("obvLogo-hd.png", "obvLogo.png"),
        ("mihoyo-hd.png", "mihoyo.png"),
        ("finishText-hd.png", "finishText.png"),
        ("creditsTop-hd.png", "creditsTop.png"),
        ("creditsBottom-hd.png", "creditsBottom.png"),
        ("creditsSleep-hd.png", "creditsSleep.png"),
        ("creditsText1-hd.png", "creditsText1.png"),
        ("creditsText2-hd.png", "creditsText2.png"),
        ("creditsText3-hd.png", "creditsText3.png"),
        ("creditsText4-hd.png", "creditsText4.png"),
        ("creditsText5-hd.png", "creditsText5.png"),
        ("creditsText6-hd.png", "creditsText6.png"),
        ("Panel-hd.png", "Panel.png"),
        ("buttonUp-hd.png", "buttonUp.png"),
        ("buttonDown-hd.png", "buttonDown.png"),
        ("TutorialUI-hd.png", "TutorialUI.png"),
        ("font0-hd.png", "font0.png"),
    ]
    copied_ui = 0
    for primary, fallback in ui_files:
        src = os.path.join(app_dir, primary)
        out_name = primary
        if not os.path.exists(src):
            src = os.path.join(app_dir, fallback)
            out_name = fallback
        if os.path.exists(src):
            raw = open(src, "rb").read()
            uncrushed = uncrush_cgbi(raw)
            with open(os.path.join(ui_dir, out_name), "wb") as out_f:
                out_f.write(uncrushed)
            copied_ui += 1
    # Plists
    for p in ["Panel-hd.plist", "Panel.plist", "TutorialUI-hd.plist", "TutorialUI.plist"]:
        src = os.path.join(app_dir, p)
        if os.path.exists(src):
            shutil.copy(src, os.path.join(ui_dir, p))
    print(f"  [+] Uncrushed and copied {copied_ui} UI element files to assets/sprites/ui/")
    build_composite_ui_assets()

def convert_bgm_music(app_dir: str):
    print("[*] Converting BGM audio tracks (.caf -> .wav)...")
    caf_files = glob.glob(os.path.join(app_dir, "*.caf"))
    if not caf_files:
        print("  [-] No .caf files found.")
        return

    os.makedirs(AUDIO_DIR, exist_ok=True)
    for caf in caf_files:
        name = os.path.splitext(os.path.basename(caf))[0]
        out_wav = os.path.join(AUDIO_DIR, f"{name}.wav")
        try:
            data = bytearray(open(caf, "rb").read())
            pakt_idx = data.find(b"pakt")
            data_idx = data.find(b"data")
            if pakt_idx != -1 and data_idx != -1:
                audio_len = len(data) - (data_idx + 16)
                num_packets = audio_len // 34
                struct.pack_into(">q", data, pakt_idx + 12, num_packets)
            tmp_caf = os.path.join(AUDIO_DIR, f"tmp_{name}.caf")
            with open(tmp_caf, "wb") as f:
                f.write(data)

            # Try ffmpeg first
            res = subprocess.run(["ffmpeg", "-y", "-i", tmp_caf, out_wav], capture_output=True, text=True)
            if os.path.exists(tmp_caf):
                os.remove(tmp_caf)

            if res.returncode == 0:
                print(f"  [+] Converted BGM: {name}.wav ({os.path.getsize(out_wav) // 1024} KB)")
            else:
                print(f"  [-] ffmpeg conversion failed for {name}: {res.stderr[:100]}")
        except Exception as e:
            print(f"  [-] Error converting {caf}: {e}")

def copy_localization_and_scripts(app_dir: str):
    print("[*] Setting up dialogue strings and level scripts...")
    os.makedirs(DATA_DIR, exist_ok=True)

    # 1. Search for strings.json in .lproj directories or root
    strings_copied = False
    for lproj in ["en.lproj", "zh-Hans.lproj", "ja.lproj"]:
        s_path = os.path.join(app_dir, lproj, "strings.json")
        if os.path.exists(s_path):
            with open(s_path, "r", encoding="utf-8", errors="ignore") as f:
                raw = f.read().replace("\\'", "'")
                raw = re.sub(r',\s*([}\]])', r'\1', raw)
                try:
                    data = json.loads(raw)
                    lang_name = lproj.replace(".lproj", "")
                    out_p = os.path.join(DATA_DIR, f"strings_{lang_name}.json")
                    with open(out_p, "w", encoding="utf-8") as out_f:
                        json.dump(data, out_f, indent=2, ensure_ascii=False)
                    if lproj == "en.lproj":
                        with open(os.path.join(DATA_DIR, "strings.json"), "w", encoding="utf-8") as out_f:
                            json.dump(data, out_f, indent=2, ensure_ascii=False)
                        strings_copied = True
                except Exception as e:
                    print(f"  [-] Failed to parse {s_path}: {e}")

    if not strings_copied:
        root_str = os.path.join(app_dir, "strings.json")
        if os.path.exists(root_str):
            with open(root_str, "r", encoding="utf-8", errors="ignore") as f:
                raw = f.read().replace("\\'", "'")
                raw = re.sub(r',\s*([}\]])', r'\1', raw)
                data = json.loads(raw)
                with open(os.path.join(DATA_DIR, "strings.json"), "w", encoding="utf-8") as out_f:
                    json.dump(data, out_f, indent=2, ensure_ascii=False)

    # 1b. Convert ui.strings (binary plist) for UI text labels
    for lproj in ["en.lproj", "zh-Hans.lproj", "ja.lproj"]:
        ui_str_path = os.path.join(app_dir, lproj, "ui.strings")
        if os.path.exists(ui_str_path):
            try:
                with open(ui_str_path, "rb") as f:
                    ui_data = plistlib.load(f)
                lang_name = lproj.replace(".lproj", "")
                with open(os.path.join(DATA_DIR, f"ui_strings_{lang_name}.json"), "w", encoding="utf-8") as out_f:
                    json.dump(ui_data, out_f, indent=2, ensure_ascii=False)
                if lproj == "en.lproj":
                    with open(os.path.join(DATA_DIR, "ui_strings.json"), "w", encoding="utf-8") as out_f:
                        json.dump(ui_data, out_f, indent=2, ensure_ascii=False)
            except Exception as e:
                print(f"  [-] Failed to parse {ui_str_path}: {e}")

    # 2. Parse Lua level scripts into JSON sequences
    try:
        from parse_scripts import parse_lua_file
    except ImportError:
        # Fallback to loading from tools dir
        import importlib.util
        spec = importlib.util.spec_from_file_location("parse_scripts", os.path.join(os.path.dirname(__file__), "parse_scripts.py"))
        parse_mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(parse_mod)
        parse_lua_file = parse_mod.parse_lua_file

    lua_files = glob.glob(os.path.join(LEVELS_DIR, "Level_*.lua"))
    parsed_count = 0
    for lf in lua_files:
        name = os.path.splitext(os.path.basename(lf))[0]
        out_json = os.path.join(LEVELS_DIR, f"{name}_script.json")
        with open(lf, "r", encoding="latin1") as f:
            content = f.read()
        parsed = parse_lua_file(content)
        with open(out_json, "w", encoding="utf-8") as f:
            json.dump(parsed, f, indent=2)
        parsed_count += 1
    print(f"  [+] Generated {parsed_count} JSON cutscene and dialogue scripts.")

def copy_levels_and_scripts(app_dir: str):
    print("[*] Copying level XML and Lua scripts...")
    os.makedirs(LEVELS_DIR, exist_ok=True)
    level_files = glob.glob(os.path.join(app_dir, "Level_[0-9][0-9][0-9]"))
    for lf in level_files:
        name = os.path.basename(lf)
        shutil.copy(lf, os.path.join(LEVELS_DIR, f"{name}.xml"))

    lua_files = glob.glob(os.path.join(app_dir, "Level_[0-9][0-9][0-9].lua"))
    for lf in lua_files:
        shutil.copy(lf, os.path.join(LEVELS_DIR, os.path.basename(lf)))

    print(f"  [+] Copied {len(level_files)} XML levels and {len(lua_files)} Lua scripts.")

    # Copy config JSONs
    for jf in ["roleConfig.json", "strings.json", "LevelDependency.json", "LevelSelectData.json", "levelScore.json"]:
        src = os.path.join(app_dir, jf)
        if os.path.exists(src):
            shutil.copy(src, os.path.join(DATA_DIR, jf))

def copy_audio_files(app_dir: str):
    print("[*] Copying audio sound effects...")
    os.makedirs(AUDIO_DIR, exist_ok=True)
    wavs = glob.glob(os.path.join(app_dir, "*.wav"))
    for w in wavs:
        shutil.copy(w, os.path.join(AUDIO_DIR, os.path.basename(w)))
    print(f"  [+] Copied {len(wavs)} audio WAV files.")

def main():
    print("==================================================")
    print("   FlyMe2TheMoon - Automated Asset Setup Tool     ")
    print("==================================================")

    os.makedirs(GAME_DATA_DIR, exist_ok=True)
    app_dir = find_source_data()

    if not app_dir:
        print("\n[!] ERROR: No original game data found!")
        print("\nPlease do one of the following:")
        print(f"  1) Drop your 'Fly2theMoon.ipa' file into:\n     {GAME_DATA_DIR}")
        print(f"  2) Or extract your IPA and drop 'Payload/Fly2theMoon.app' into:\n     {GAME_DATA_DIR}")
        print("\nThen run this script again:\n  python tools/setup_game_data.py (or run setup_game_data.bat)")
        sys.exit(1)

    print(f"[+] Using source game data from: {app_dir}")
    setup_textures(app_dir)
    copy_portraits_and_ui(app_dir)
    convert_edge_data(app_dir)
    copy_levels_and_scripts(app_dir)
    copy_localization_and_scripts(app_dir)
    copy_audio_files(app_dir)
    convert_bgm_music(app_dir)

    print("\n==================================================")
    print("   Setup Complete! All assets are ready.          ")
    print("   You can now run FlyMe2TheMoon in Godot!        ")
    print("==================================================")

if __name__ == "__main__":
    main()
