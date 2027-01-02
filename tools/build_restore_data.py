#!/usr/bin/env python3
"""Build shared part categories for Restore Vehicle.

The original Vehicle Repair Overhaul part lists live in client Lua, which a
dedicated server never loads.  This script merges those lists with the
generated KI5 repair catalogue into one shared lookup so client and server
classify installed vehicle parts identically.

Usage:
  build_restore_data.py [--vro-lists FILE] [--ki5-data FILE] [--output FILE]
"""
from __future__ import annotations

import argparse
import re
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
DEFAULT_VRO_LISTS = (
    Path.home()
    / ".local/share/Steam/steamapps/workshop/content/108600/2757712197/mods/"
    "Vehicle Repair Overhaul/42/media/lua/client/VRO_PartLists.lua"
)
DEFAULT_KI5_DATA = REPO / "42/media/lua/shared/VRO/KI5RepairData.lua"
DEFAULT_OUTPUT = REPO / "42/media/lua/shared/VRO/RestorePartData.lua"

# list name -> small-sheet units (1 Base.SheetMetal = 4 Base.SmallSheetMetal)
METAL = {
    "GasTank_All": 4,
    "GasTankSmall_All": 4,
    "Trailer_All": 8,
    "TrailerLids_All": 4,
    "Hood_All": 8,
    "MilitaryHood_All": 12,
    "SmallTrunk_All": 4,
    "Trunk_All": 8,
    "TrunkMilitary_All": 12,
    "TrunkDoor_All": 4,
    "TrunkDoorMilitary_All": 8,
    "Door_All": 4,
    "DoorMilitary_All": 12,
    "GloveBox_All": 1,
    "SmallBrake_All": 1,
    "Brake_All": 1,
    "MilitaryBrake_All": 1,
    "SmallSuspension_All": 1,
    "Suspension_All": 1,
    "MilitarySuspension_All": 2,
    "SmallMuffler_All": 1,
    "Muffler_All": 1,
    "RoofRack_All": 4,
    "Bullbar_All": 2,
    "SaddlebagsHard_All": 1,
    "Panels_All": 2,
    "Hubcaps_All": 1,
    "TankContainers_All": 8,
    "VehicleShovel_All": 8,
}
GLASS = {"Window_All", "MilitaryWindow_All"}
FABRIC = {"CarSeat_All", "CarSeatSmall_All", "SoftTops_All", "SaddlebagsSoft_All"}
ELECTRONICS = {
    "Radio_All": 2,
    "Light_All": 2,
    "MiscElectronics_All": 2,
    "Battery_All": 3,
    "LargeBattery_All": 6,
}
WOOD = {"WoodParts_All"}
TIRE = {"Tire_All", "MilitaryTire_All"}


def parse_vro_lists(path: Path) -> dict[str, list[str]]:
    text = path.read_text(encoding="utf-8-sig", errors="replace")
    lists: dict[str, list[str]] = {}
    for m in re.finditer(r"VRO\.PartLists\.(\w+)\s*=\s*\{(.*?)\}", text, re.S):
        names = re.findall(r'"([^"]+)"', m.group(2))
        lists[m.group(1)] = names
    return lists


def parse_ki5_data(path: Path) -> dict[str, list[str]]:
    text = path.read_text(encoding="utf-8-sig", errors="replace")
    lists: dict[str, list[str]] = {}
    for m in re.finditer(r'\["([^"]+)"\]\s*=\s*\{(.*?)\n    \},', text, re.S):
        names = re.findall(r'"([^"]+)"', m.group(2))
        lists[m.group(1)] = names
    return lists


def merge_lists(*sources: dict[str, list[str]]) -> dict[str, list[str]]:
    out: dict[str, list[str]] = {}
    for src in sources:
        for name, items in src.items():
            bucket = out.setdefault(name, [])
            seen = set(bucket)
            for item in items:
                if item not in seen:
                    bucket.append(item)
                    seen.add(item)
    return out


def build_items(lists: dict[str, list[str]]) -> dict[str, dict[str, object]]:
    items: dict[str, dict[str, object]] = {}
    # Assign broad metal first, then specific categories so a specific list wins
    # if a modded item ever appears in both.
    ordered: list[tuple[str, dict[str, object]]] = []
    for list_name in sorted(METAL):
        ordered.append((list_name, {"kind": "metal", "sheetUnits": METAL[list_name]}))
    for list_name in sorted(GLASS):
        ordered.append((list_name, {"kind": "glass"}))
    for list_name in sorted(FABRIC):
        ordered.append((list_name, {"kind": "fabric"}))
    for list_name in sorted(ELECTRONICS):
        ordered.append((list_name, {"kind": "electronics", "scrap": ELECTRONICS[list_name]}))
    for list_name in sorted(WOOD):
        ordered.append((list_name, {"kind": "wood"}))
    for list_name in sorted(TIRE):
        ordered.append((list_name, {"kind": "tire"}))

    unknown_lists = sorted(
        set(lists)
        - set(METAL)
        - GLASS
        - FABRIC
        - set(ELECTRONICS)
        - WOOD
        - TIRE
        - {"FixAFlat_All"}
    )
    if unknown_lists:
        print("Ignoring unclassified part lists: " + ", ".join(unknown_lists))

    for list_name, info in ordered:
        for item in lists.get(list_name, []):
            items[item] = dict(info)
    return items


def lua_string(value: str) -> str:
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'


def info_key(info: dict[str, object]) -> tuple[str, int]:
    kind = str(info["kind"])
    if kind == "metal":
        return (kind, int(info["sheetUnits"]))
    if kind == "electronics":
        return (kind, int(info["scrap"]))
    return (kind, 0)


def info_lua(key: tuple[str, int]) -> str:
    kind, value = key
    if kind == "metal":
        return f'{{ kind = "metal", sheetUnits = {value} }}'
    if kind == "electronics":
        return f'{{ kind = "electronics", scrap = {value} }}'
    return f'{{ kind = "{kind}" }}'


def write_output(path: Path, items: dict[str, dict[str, object]], list_count: int) -> None:
    infos: dict[tuple[str, int], str] = {}
    for item in sorted(items):
        key = info_key(items[item])
        if key not in infos:
            if key[1]:
                infos[key] = f"info_{key[0]}_{key[1]}"
            else:
                infos[key] = f"info_{key[0]}"

    lines = [
        "-- GENERATED by tools/build_restore_data.py. Do not edit by hand.",
        "-- Shared Restore Vehicle part categories merged from VRO part lists and the KI5 catalogue.",
    ]
    for key in sorted(infos):
        lines.append(f"local {infos[key]} = {info_lua(key)}")
    lines.extend([
        "",
        "return {",
        "  version = 1,",
        f"  lists = {list_count},",
        f"  itemCount = {len(items)},",
        "  items = {",
    ])
    for item in sorted(items):
        info = infos[info_key(items[item])]
        lines.append(f"    [{lua_string(item)}] = {info},")
    lines.extend(["  },", "}", ""])
    path.write_text("\n".join(lines), encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--vro-lists", type=Path, default=DEFAULT_VRO_LISTS)
    parser.add_argument("--ki5-data", type=Path, default=DEFAULT_KI5_DATA)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    args = parser.parse_args()

    if not args.vro_lists.is_file():
        raise SystemExit(f"VRO part lists not found: {args.vro_lists}")
    if not args.ki5_data.is_file():
        raise SystemExit(f"KI5 data not found: {args.ki5_data}")

    merged = merge_lists(parse_vro_lists(args.vro_lists), parse_ki5_data(args.ki5_data))
    items = build_items(merged)
    write_output(args.output, items, len(merged))
    print(f"Wrote {args.output}: {len(items)} items from {len(merged)} part lists")


if __name__ == "__main__":
    main()
