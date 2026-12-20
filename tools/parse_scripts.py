#!/usr/bin/env python3
"""
Parses FlyMe2TheMoon Level_*.lua files into structured JSON cutscene/dialogue sequences.
"""

import os
import re
import json
import glob

def parse_lua_file(lua_text):
    # Separate intro, onRoleReachedMoon and onRoleDied by finding function definitions
    pos_moon = lua_text.find('onRoleReachedMoon')
    pos_died = lua_text.find('onRoleDied')

    positions = []
    if pos_moon != -1:
        positions.append(('moon', pos_moon))
    if pos_died != -1:
        positions.append(('died', pos_died))
    positions.sort(key=lambda x: x[1])

    intro_code = lua_text[:positions[0][1]] if positions else lua_text
    reached_moon_code = ""
    died_code = ""

    for i, (kind, pos) in enumerate(positions):
        next_pos = positions[i + 1][1] if i + 1 < len(positions) else len(lua_text)
        block = lua_text[pos:next_pos]
        if kind == 'moon':
            reached_moon_code = block
        elif kind == 'died':
            died_code = block

    def extract_events(block):
        events = []
        # Pattern to extract commands in sequence
        pattern = re.compile(
            r'dialog\.(show|showMinTime|showFixedTime)\s*\(\s*["\']([^"\']+)["\']\s*,\s*([a-zA-Z0-9_]+)(?:\s*,\s*([0-9\.]+))?\s*\)|'
            r'sound\.play\s*\(\s*["\']?([0-9a-zA-Z\-_]+)["\']?\s*\)|'
            r'camera\.gotoPosition\s*\(\s*([0-9\.\-]+)\s*,\s*([0-9\.\-]+)\s*\)|'
            r'camera\.gotoRole\s*\(\s*\)|'
            r'camera\.gotoMoon\s*\(\s*\)|'
            r'script\.delay\s*\(\s*([0-9\.]+)\s*\)|'
            r'role\.lookLeftRight\s*\(\s*\)|'
            r'game\.setUserInputEnabled\s*\(\s*(true|false)\s*\)'
        )

        for match in pattern.finditer(block):
            full = match.group(0)
            if match.group(1): # dialog
                dtype = match.group(1)
                key = match.group(2)
                face = match.group(3)
                extra = match.group(4)
                ev = {"type": "dialog", "key": key, "face": face}
                if extra:
                    if dtype == "showMinTime":
                        ev["min_time"] = float(extra)
                    elif dtype == "showFixedTime":
                        ev["fixed_time"] = float(extra)
                events.append(ev)
            elif match.group(5): # sound
                events.append({"type": "sound", "id": match.group(5)})
            elif match.group(6): # camera gotoPosition
                events.append({"type": "camera_pos", "x": float(match.group(6)), "y": float(match.group(7))})
            elif "gotoRole" in full:
                events.append({"type": "camera_role"})
            elif "gotoMoon" in full:
                events.append({"type": "camera_moon"})
            elif match.group(8): # delay
                events.append({"type": "delay", "seconds": float(match.group(8))})
            elif "lookLeftRight" in full:
                events.append({"type": "role_look"})
            elif match.group(9): # setUserInputEnabled
                events.append({"type": "input", "enabled": match.group(9) == "true"})
        return events

    return {
        "intro": extract_events(intro_code),
        "on_win": extract_events(reached_moon_code),
        "on_die": extract_events(died_code)
    }

def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    levels_dir = os.path.join(root, "project", "data", "levels")
    lua_files = glob.glob(os.path.join(levels_dir, "Level_*.lua"))
    count = 0
    for lf in sorted(lua_files):
        base = os.path.basename(lf)
        name = os.path.splitext(base)[0]
        out_json = os.path.join(levels_dir, f"{name}_script.json")
        with open(lf, "r", encoding="latin1") as f:
            content = f.read()
        parsed = parse_lua_file(content)
        with open(out_json, "w", encoding="utf-8") as f:
            json.dump(parsed, f, indent=2)
        count += 1
    print(f"[+] Parsed {count} Lua level scripts into JSON cutscene sequences.")

if __name__ == "__main__":
    main()
