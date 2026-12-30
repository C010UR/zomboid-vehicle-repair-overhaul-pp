# Vehicle Repair Overhaul ++

A Project Zomboid **Build 42.23+** mod that adds three practical vehicle services. It uses vanilla vehicles, items and stats, and adds no new items, perks, recipes or custom saved data.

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

## Good to know

- Requires Project Zomboid Build 42.23.0 or newer.
- Works in singleplayer and multiplayer. Install on both the server and clients; the server checks distance, tools and materials and applies all changes.
- Items are counted from your main inventory and carried bags.
- No custom state is saved. Repainting, rust, blood and engine quality all use native vehicle fields, so removing the mod is safe.
- Other mods that replace the vanilla Mechanics panel part-detail display may conflict with the Engine Quality readout. The other features use additive hooks.

## Configuration

Edit `42/media/lua/shared/VRO_Config.lua` to adjust paint uses required, water cost, action times, Mechanics levels for seeing and restoring Engine Quality, quality restored per part, interaction distance and the engine loudness setting.

## Files and publishing

```text
42/                     Mod source loaded by the game
publish/preview.png     512x512 Workshop preview
publish/preview.svg     Source artwork for the preview
publish/workshop.txt    Workshop title, description, tags and visibility
scripts/sync_workshop.sh  Rebuilds the local Workshop staging folder
README.md
```

Run `scripts/sync_workshop.sh` to rebuild `~/Zomboid/Workshop/VehicleRepairOverhaulPP`, then update the item from **Workshop** in the Project Zomboid main menu.
