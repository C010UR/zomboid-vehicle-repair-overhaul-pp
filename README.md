# Vehicle Repair Overhaul ++

A Project Zomboid **Build 42.23+** mod that adds three practical vehicle services, plus a strict material overhaul and complete KI5 repair support for the original **Vehicle Repair Overhaul** mod. It uses vanilla/mod items and vehicle stats and adds no new items, perks or custom saved data.

The three vehicle services work by themselves. The repair material rules and KI5 repair lists activate when the original **Vehicle Repair Overhaul** mod is also enabled; load it before this mod (its normal position in the mod list).

## Features

### Repaint Vehicle...

Right-click a vehicle with alternate paint jobs and choose **Repaint Vehicle...**

- Browse the vehicle's skins with `<` and `>`, previewing each one directly on the vehicle.
- The preview is local to you and is not sent to other players.
- Closing the window, cancelling, walking away or the vehicle unloading restores the original skin.
- **Apply Paint** uses one full bucket of paint in any color and leaves an empty bucket. No paintbrush is needed.
- Burnt or smashed wrecks and vehicles without alternate paint jobs cannot be repainted.
- Normal vehicle color tinting is untouched and stays a separate vanilla/debug feature.

### Deep Clean & Derust Vehicle

Right-click a rusted or bloody vehicle and choose **Deep Clean & Derust Vehicle**.

- One timed scrub removes all rust, blood and grime.
- Needs 1.0 unit of water in carried containers and a cleaning tool such as a sponge, cloth, towel, mop or brush. The tool is kept.
- No Mechanics skill is required.

### Hidden Engine Quality

Every vehicle has a hidden 0–100 Engine Quality value. This mod lets you inspect and restore it without touching the Engine part's normal condition.

- **Mechanics 9:** select the Engine part in the Mechanics window to see its Engine Quality. Below Mechanics 9 it shows as `???`.
- **Mechanics 10:** right-click the Engine part and choose **Restore Engine Quality**.
- Needs an installed Engine part, a wrench and Spare Engine Parts.
- Each Spare Engine Part restores **+1 Engine Quality**, up to 100. Only the parts actually needed are used.
- Engine loudness and power are preserved. Vanilla **Repair Engine** still repairs the Engine part's condition as before.
- Modded vehicles whose Engine part has no removable inventory item are supported, just like vanilla vehicles.

### Strict Repair Materials & KI5 Support

When the original **Vehicle Repair Overhaul** mod is loaded, this mod replaces its overly permissive repair recipes with strict material rules:

- **Windows and windshields:** only **Glass Panels**. Welding, wood, adhesive and tape window repairs are removed.
- **Metal body and mechanical parts:** only **Sheet Metal** and **Small Sheet Metal**. Copper, gold, silver, armour plates, scrap, pipes, bars, planks and other body-repair materials are removed from hoods, doors, trunks, gas tanks, brakes, suspension, mufflers, roof racks, bullbars, panels, hubcaps, tank containers and similar parts.
- **Rubber tyres:** only **Glue**, **Fix A Flat**, **Tire Repair Strips**, **Tire Repair Rubber Solution** and **Tire Piece**. Duct tape, epoxy and fiberglass tape no longer repair tyres.
- Fabric, wood and electronics recipes are cleaned up to use their own sensible materials instead of metal scraps or random adhesives.
- Redundant adhesive/tape/welding alternatives for windows and metal parts are removed, and original VRO script fixings are hidden so the strict Lua recipes always apply.

**Full KI5 support:** the mod ships a generated catalogue covering **315 KI5 vehicles** from **47 workshop mods** (all installed local and server KI5 vehicles). It maps every current KI5 part item ID into VRO's repair lists, fixing the old trailing-digit item IDs and orphaned part IDs, so KI5 doors, windows, hoods, trunks, tyres, brakes, suspension, mufflers, seats, lights, armour, roof racks, bullbars and other parts are all repairable with the strict rules. The catalogue is regenerated with:

```bash
python3 tools/build_ki5_repair_catalog.py \
  --server-root ../BVDPZOCompat/.server-export
```

The generated `42/media/lua/shared/VRO/KI5RepairData.lua` is committed and must not be hand-edited. The repair rules live in `42/media/lua/shared/VRO/RepairRules.lua`.

## Good to know

- Requires Project Zomboid Build 42.23.0 or newer.
- The repair material overhaul and KI5 repair lists require the original **Vehicle Repair Overhaul** mod.
- Works in singleplayer and multiplayer. Install on both the server and clients; the server checks distance, tools and materials and applies all changes.
- Items are counted from your main inventory and carried bags.
- No custom state is saved. Repainting, rust, blood and engine quality all use native vehicle fields, so removing the mod is safe.
- Other mods that replace the vanilla Mechanics panel part-detail display may conflict with the Engine Quality readout. The other features use additive hooks.

## Configuration

Edit `42/media/lua/shared/VRO_Config.lua` to adjust paint uses required, water cost, action times, Mechanics levels for seeing and restoring Engine Quality, quality restored per part, interaction distance and the engine loudness setting.

## Files and publishing

```text
42/                     Mod source loaded by the game
tools/build_ki5_repair_catalog.py  Regenerates the KI5 repair catalogue from installed KI5 mods
publish/preview.png     512x512 Workshop preview
publish/workshop.txt    Workshop title, description, tags and visibility
scripts/sync_workshop.sh  Rebuilds the local Workshop staging folder
README.md
```

Run `scripts/sync_workshop.sh` to rebuild `~/Zomboid/Workshop/VehicleRepairOverhaulPP`. If this computer is subscribed to the Workshop copy, the script also refreshes that installed copy because the game checks Workshop before `~/Zomboid/mods`; it does not upload anything. When ready to publish, update the item from **Workshop** in the Project Zomboid main menu.
