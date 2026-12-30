#!/usr/bin/env python3
"""Build the KI5 vehicle repair catalogue for Vehicle Repair Overhaul ++.

The original Vehicle Repair Overhaul ships hand-expanded part lists using old
KI5 item ids (some with trailing durability digits).  This scans every
installed KI5 vehicle script, resolves its templates, and produces a Lua table
of current part item types grouped into the repair lists VRO already uses.
At runtime VRO++ merges these lists into VRO.PartLists, so every KI5 vehicle
part resolves to a repair recipe without touching the Workshop mod itself.

Usage:
  build_ki5_repair_catalog.py [--local-root DIR] [--server-root DIR]
                              [--vro-lists FILE] [--report FILE]
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from collections import defaultdict
from dataclasses import dataclass, field
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
DEFAULT_LOCAL = Path.home() / ".local/share/Steam/steamapps/workshop/content/108600"
DEFAULT_GAME_SCRIPTS = (
    Path.home()
    / ".local/share/Steam/steamapps/common/ProjectZomboid/projectzomboid/media/scripts"
)
DEFAULT_VRO_LISTS = (
    Path.home()
    / ".local/share/Steam/steamapps/workshop/content/108600/2757712197/mods/"
    "Vehicle Repair Overhaul/42/media/lua/client/VRO_PartLists.lua"
)
DEFAULT_OUTPUT = REPO / "42/media/lua/shared/VRO/KI5RepairData.lua"


@dataclass
class Node:
    kind: str
    name: str
    props: dict[str, str] = field(default_factory=dict)
    templates: list[str] = field(default_factory=list)
    children: list["Node"] = field(default_factory=list)
    file: str = ""


def strip_comments(text: str) -> str:
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    text = re.sub(r"//[^\n]*", "", text)
    return text


def parse_script(path: Path) -> list[Node]:
    root = Node("root", "")
    stack = [root]
    pending_header: str | None = None
    for raw in strip_comments(path.read_text(errors="replace")).splitlines():
        line = raw.strip()
        if not line:
            continue
        while line.startswith("}"):
            if len(stack) > 1:
                stack.pop()
            line = line[1:].strip()
            if not line:
                break
        if not line:
            continue

        def push_header(header: str) -> None:
            parts = header.split()
            if not parts:
                return
            if parts[0] == "template" and len(parts) >= 3:
                kind, name = "template " + parts[1], parts[2]
            elif len(parts) >= 2:
                kind, name = parts[0], parts[1]
            else:
                kind, name = parts[0], ""
            node = Node(kind, name, file=str(path))
            stack[-1].children.append(node)
            stack.append(node)

        if line == "{":
            if pending_header is not None:
                push_header(pending_header)
                pending_header = None
            else:
                node = Node("block", "", file=str(path))
                stack[-1].children.append(node)
                stack.append(node)
            continue
        if line.endswith("{"):
            push_header(line[:-1].strip())
            continue
        if "=" not in line and not line.startswith("{") and not line.startswith("}"):
            pending_header = line
            continue
        closing = 0
        while line.endswith("}"):
            closing += 1
            line = line[:-1].strip()
        if "=" in line:
            key, val = line.split("=", 1)
            key = key.strip()
            val = val.strip().rstrip(",;").strip()
            if key:
                if key in ("template", "template!"):
                    stack[-1].templates.append(val)
                else:
                    stack[-1].props[key] = val
        for _ in range(closing):
            if len(stack) > 1:
                stack.pop()
    return root.children


def read_mod_info(mod_dir: Path) -> dict[str, str]:
    info: dict[str, str] = {}
    for candidate in sorted(mod_dir.rglob("mod.info")):
        for line in candidate.read_text(errors="replace").splitlines():
            if "=" in line and not line.lstrip().startswith("#"):
                k, v = line.split("=", 1)
                info.setdefault(k.strip(), v.strip())
        if info:
            break
    return info


def collect_ki5_mods(roots: list[Path]):
    seen: set[tuple[str, str]] = set()
    for root in roots:
        if not root.exists():
            continue
        for content in sorted(root.iterdir()):
            if not content.is_dir():
                continue
            for mod_info in content.rglob("mod.info"):
                mod_dir = mod_info.parent
                info = read_mod_info(mod_dir)
                if not info:
                    continue
                key = (content.name, info.get("id", str(mod_dir)))
                if key in seen:
                    continue
                strong_author = "ki5" in (info.get("author", "") + " " + info.get("authors", "")).lower()
                strong_name = "ki5" in (info.get("name", "") + " " + info.get("id", "")).lower()
                if not (strong_author or strong_name):
                    continue
                scripts = [p for p in mod_dir.rglob("*.txt") if "scripts" in p.parts]
                if not scripts:
                    continue
                seen.add(key)
                yield content.name, mod_dir, info, scripts


def version_rank(node: Node) -> tuple[int, ...]:
    m = re.search(r"/42(?:\.(\d+))?/", node.file)
    return (42, int(m.group(1) or 0)) if m else (0, 0)


def walk_templates(node: Node, templates: dict[str, Node], seen: set[str]):
    yield node
    for c in node.children:
        yield c
    for v in node.templates:
        for name in re.split(r"[\s,;]+", v.strip()):
            if not name or name in seen:
                continue
            t = templates.get(name)
            if t:
                seen.add(name)
                yield from walk_templates(t, templates, seen)


def load_vro_lists(path: Path | None):
    """Return (lists, normalized alias map) from the installed original VRO."""
    if not path or not path.exists():
        return {}, {}
    text = path.read_text(errors="replace")
    lists: dict[str, list[str]] = {}
    for m in re.finditer(r"VRO\.PartLists\.(\w+)\s*=\s*\{(.*?)\n\s*\}", text, re.S):
        lists[m.group(1)] = list(dict.fromkeys(re.findall(r'"([^"]+)"', m.group(2))))
    aliases: dict[str, set[str]] = defaultdict(set)
    for name, items in lists.items():
        for item in items:
            # Old KI5 item scripts appended a durability/type digit (1/2/3/8)
            # to the item id; current scripts omit it.
            aliases[re.sub(r"\d+$", "", item)].add(name)
    return lists, aliases


# Item types that are not vehicle repair parts even though a KI5 script
# references them as a dummy/placeholder itemType.
EXCLUDED_ITEM_TYPES = {
    "Base.Wrench",
    "Base.LeatherStrips",
    "Base.FireDeptHosesMedium",
    "Base.89defenderMilitary",  # KI5 typo (real id is ...MilitaryTire)
    "TiredamnCraft.SmallTire",  # KI5 typo (Tire;damnCraft.SmallTire)
    "nil",
    "nill",
    "itemTypes",
}

# Current KI5 items that have no analyzer match in the installed VRO lists.
MANUAL_LISTS = {
    "Base.92fordCVPICabBarrier": {"Bullbar_All"},
    "Base.99fordCVPICabBarrier": {"Bullbar_All"},
    "Base.M35A2BumperRear1": {"Bullbar_All"},
    "Base.E150ChassisFur": {"Panels_All"},
    "Base.E150DoorFur": {"Door_All"},
    "Base.E150HoodFur": {"Hood_All"},
    "Base.E150LegFur": {"Panels_All"},
    "Base.E150TrunkDoorFur": {"TrunkDoor_All"},
    "Radio.HamRadio2": {"Radio_All"},
    "Base.PropaneTank": {"TankContainers_All"},
    "Base.Generator": {"MiscElectronics_All"},
    "Base.Generator_Blue": {"MiscElectronics_All"},
    "Base.Generator_Old": {"MiscElectronics_All"},
    "Base.Generator_Yellow": {"MiscElectronics_All"},
    "Base.PetrolCan": {"TankContainers_All"},
    "USMIL.GasCan0": {"TankContainers_All"},
    "USMIL.WaterCan0": {"TankContainers_All"},
    "USMIL.emptyGasCan0": {"TankContainers_All"},
    "USMIL.emptyWaterCan0": {"TankContainers_All"},
    "Base.CampingTentKit2_Packed": {"SoftTops_All"},
    "Base.HideTent_Packed": {"SoftTops_All"},
    "Base.ImprovisedTentKit_Packed": {"SoftTops_All"},
    "Base.TentBlue_Packed": {"SoftTops_All"},
    "Base.TentBrown_Packed": {"SoftTops_All"},
    "Base.TentGreen_Packed": {"SoftTops_All"},
    "Base.TentYellow_Packed": {"SoftTops_All"},
}


def fallback_lists(item: str, parts: set[str]) -> set[str]:
    """Best-effort classification when the original VRO list file is absent."""
    names = " ".join(sorted(parts)).lower()
    low = item.lower()
    if "tire" in names:
        if "runflat" in low or "military" in low:
            return {"MilitaryTire_All", "FixAFlat_All"}
        return {"Tire_All", "FixAFlat_All"}
    if "windshield" in names or "window" in names or "sunroof" in names:
        return {"Window_All"}
    if "engine door" in names or "enginedoor" in names:
        return {"Hood_All"}
    if "trunkdoor" in names or "toolboxlid" in names or "storagedoor" in names:
        return {"TrunkDoor_All"}
    if "door" in names or "hatch" in names:
        return {"Door_All"}
    if "seat" in names or "gunner" in names or "stretcher" in names:
        return {"CarSeat_All"}
    if "bumper" in names or "bullbar" in names or "barrier" in names:
        return {"Bullbar_All"}
    if "roofrack" in names or "trunkrack" in names or "headacherack" in names:
        return {"RoofRack_All"}
    if "brake" in names:
        return {"Brake_All"}
    if "suspension" in names:
        return {"Suspension_All"}
    if "muffler" in names or "exhaust" in names:
        return {"SmallMuffler_All"} if "small" in low else {"Muffler_All"}
    if "gastank" in names or "fueltank" in names:
        return {"GasTankSmall_All"} if "small" in low else {"GasTank_All"}
    if "glovebox" in names or "centerconsole" in names:
        return {"GloveBox_All"}
    if "roof" in names or "tarp" in names or "cover" in names or "vinyl" in names or "softtop" in names:
        return {"SoftTops_All"}
    if any(k in names for k in (
        "spoiler", "lip", "mudflap", "sidestep", "sideskirt", "snorkel", "grille",
        "bugguard", "rollbar", "stakes", "flares", "visor", "bodykit", "fender",
        "panel", "hoodvent", "wiper", "hubcap",
    )):
        return {"Panels_All"}
    if "armor" in names or "armour" in names:
        return {"MilitaryHood_All"}
    if "trunk" in names or "storage" in names or "toolbox" in names or "gunrack" in names:
        return {"SmallTrunk_All"} if any(k in names for k in ("toolbox", "gunrack", "mount", "storage")) else {"Trunk_All"}
    if "light" in names:
        return {"Light_All"}
    if "radio" in names:
        return {"Radio_All"}
    if "battery" in names:
        return {"Battery_All"}
    if "hood" in names:
        return {"WoodParts_All"} if "wood" in names else {"Hood_All"}
    return set()


def collect_ki5(roots: list[Path], game_scripts: Path):
    templates: dict[str, Node] = {}
    if game_scripts and game_scripts.exists():
        for script in game_scripts.rglob("*.txt"):
            try:
                tops = parse_script(script)
            except OSError:
                continue
            for top in tops:
                if top.kind == "module":
                    for n in top.children:
                        if n.kind == "template vehicle":
                            templates[n.name] = n

    raw: list[tuple[str, str, Node, Path]] = []
    for wsid, mod_dir, info, scripts in collect_ki5_mods(roots):
        for script in scripts:
            try:
                tops = parse_script(script)
            except OSError:
                continue
            for top in tops:
                if top.kind == "module":
                    for n in top.children:
                        if n.kind == "template vehicle":
                            templates[n.name] = n
                        elif n.kind == "vehicle":
                            raw.append((wsid, info.get("id", mod_dir.name), n, mod_dir))

    by_id: dict[str, tuple[str, str, Node, Path]] = {}
    for item in raw:
        wsid, modid, node, mod_dir = item
        script_id = node.name if node.name.startswith("Base.") else "Base." + node.name
        prev = by_id.get(script_id)
        if prev is None or version_rank(node) > version_rank(prev[2]):
            by_id[script_id] = item
    mods = {(wsid, modid) for _script_id, (wsid, modid, _node, _mod_dir) in by_id.items()}
    workshop_ids = {wsid for wsid, _modid in mods}
    return by_id, templates, workshop_ids, mods


def lua_quote(s: str) -> str:
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--local-root", type=Path, default=DEFAULT_LOCAL)
    ap.add_argument("--server-root", type=Path, default=None)
    ap.add_argument("--game-scripts", type=Path, default=DEFAULT_GAME_SCRIPTS)
    ap.add_argument("--vro-lists", type=Path, default=DEFAULT_VRO_LISTS)
    ap.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    ap.add_argument("--report", type=Path, default=REPO / "reports" / "ki5_repair_coverage.json")
    args = ap.parse_args()

    _old_lists, aliases = load_vro_lists(args.vro_lists)
    roots = [args.local_root]
    if args.server_root:
        roots.append(args.server_root)

    by_id, templates, workshop_ids, mod_ids = collect_ki5(roots, args.game_scripts)

    item_parts: dict[str, set[str]] = defaultdict(set)
    all_items: set[str] = set()
    part_refs = 0
    for _sid, (_wsid, _modid, node, _mod_dir) in sorted(by_id.items()):
        for n in walk_templates(node, templates, {node.name}):
            if n.kind != "part" or "itemType" not in n.props:
                continue
            for token in re.split(r"[;,]", n.props["itemType"]):
                token = token.strip()
                if not token:
                    continue
                all_items.add(token)
                item_parts[token].add(n.name)

    lists: dict[str, set[str]] = defaultdict(set)
    excluded: dict[str, list[dict]] = {"excluded": [], "invalid": [], "unmapped": []}
    for item in sorted(all_items):
        if not re.match(r"^[A-Za-z0-9_]+\.[A-Za-z0-9_]+$", item):
            excluded["invalid"].append({"item": item, "parts": sorted(item_parts[item])})
            continue
        if item in EXCLUDED_ITEM_TYPES:
            excluded["excluded"].append({"item": item, "parts": sorted(item_parts[item])})
            continue
        if item in MANUAL_LISTS:
            targets = set(MANUAL_LISTS[item])
        else:
            targets = set(aliases.get(re.sub(r"\d+$", "", item), ()))
        if not targets:
            targets = fallback_lists(item, item_parts[item])
        if not targets:
            excluded["unmapped"].append({"item": item, "parts": sorted(item_parts[item])})
            continue
        if targets & {"Tire_All", "MilitaryTire_All", "FixAFlat_All"}:
            targets.add("FixAFlat_All")
            if "Tire_All" not in targets and "MilitaryTire_All" not in targets:
                if "runflat" in item.lower() or "military" in item.lower():
                    targets.add("MilitaryTire_All")
                else:
                    targets.add("Tire_All")
        for name in targets:
            lists[name].add(item)

    # Only emit lists VRO recipes actually know about.
    known = {
        "GasTank_All", "GasTankSmall_All", "Trailer_All", "TrailerLids_All",
        "Hood_All", "MilitaryHood_All", "WoodParts_All", "SmallTrunk_All",
        "Trunk_All", "TrunkMilitary_All", "TrunkDoor_All",
        "TrunkDoorMilitary_All", "Door_All", "DoorMilitary_All", "GloveBox_All",
        "CarSeat_All", "CarSeatSmall_All", "Tire_All", "MilitaryTire_All",
        "SmallBrake_All", "Brake_All", "MilitaryBrake_All", "Battery_All",
        "LargeBattery_All", "SmallSuspension_All", "Suspension_All",
        "MilitarySuspension_All", "SmallMuffler_All", "Muffler_All",
        "Window_All", "MilitaryWindow_All", "Radio_All", "Light_All",
        "MiscElectronics_All", "RoofRack_All", "Bullbar_All",
        "SaddlebagsHard_All", "SaddlebagsSoft_All", "SoftTops_All",
        "Panels_All", "Hubcaps_All", "TankContainers_All", "VehicleShovel_All",
        "FixAFlat_All",
    }
    output_lists = {k: sorted(v) for k, v in lists.items() if k in known and v}
    unknown_lists = sorted(k for k in lists if k not in known and lists[k])
    if unknown_lists:
        print("WARNING unknown VRO lists:", unknown_lists, file=sys.stderr)

    args.output.parent.mkdir(parents=True, exist_ok=True)
    lines = [
        "-- GENERATED by tools/build_ki5_repair_catalog.py. Do not edit by hand.",
        "VRO_KI5RepairData = {",
        "  version = 1,",
        f"  vehicles = {len(by_id)},",
        f"  mods = {len(workshop_ids)},",
        f"  modIds = {len(mod_ids)},",
        f"  itemTypes = {len(all_items) - sum(len(v) for v in excluded.values())},",
        f"  entries = {sum(len(v) for v in output_lists.values())},",
        "  lists = {",
    ]
    for name in sorted(output_lists):
        items = output_lists[name]
        lines.append(f"    [{lua_quote(name)}] = {{")
        for i in range(0, len(items), 4):
            chunk = ", ".join(lua_quote(x) for x in items[i : i + 4])
            lines.append(f"      {chunk},")
        lines.append("    },")
    lines += ["  },", "}", "return VRO_KI5RepairData", ""]
    args.output.write_text("\n".join(lines))

    report = {
        "vehicles": len(by_id),
        "mods": len(workshop_ids),
        "modIds": len(mod_ids),
        "item_types_total": len(all_items),
        "item_types_mapped": len(all_items) - sum(len(v) for v in excluded.values()),
        "list_counts": {k: len(v) for k, v in sorted(output_lists.items())},
        "excluded": excluded,
        "unknown_lists": unknown_lists,
        "vro_alias_reference": str(args.vro_lists) if args.vro_lists.exists() else None,
    }
    args.report.parent.mkdir(parents=True, exist_ok=True)
    args.report.write_text(json.dumps(report, indent=2) + "\n")

    print(
        f"KI5 repair catalogue: {len(by_id)} vehicles from {len(workshop_ids)} workshop mods ({len(mod_ids)} mod ids); "
        f"{report['item_types_mapped']}/{len(all_items)} item types mapped; "
        f"{len(excluded['excluded'])} excluded, {len(excluded['unmapped'])} unmapped, "
        f"{len(excluded['invalid'])} invalid"
    )
    print("lists:", ", ".join(f"{k}={len(v)}" for k, v in sorted(output_lists.items())))
    for kind, rows in excluded.items():
        for row in rows:
            print(f"  {kind}: {row['item']} ({','.join(row['parts'][:4])})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
