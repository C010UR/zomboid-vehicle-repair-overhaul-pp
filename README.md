# Vehicle Repair Overhaul ++

A small Project Zomboid **Build 42.23+** mod that adds three vehicle services using vanilla vehicles, items, and native vehicle stats. No new items, perks, recipes, or custom saved data are added.

## Features

### Repaint Vehicle…
Right-click a vehicle with more than one scripted skin and choose **Repaint Vehicle...**

- Browse the vehicle's alternate skins with `<` and `>`; each click previews the skin directly on the vehicle.
- The preview is local to you and is never sent to other players. Closing the window, pressing Cancel, walking away, or the vehicle unloading restores the original skin.
- **Apply Paint** consumes one **full** bucket of paint (10/10 uses) of any color and leaves an empty paint bucket in its place. No paintbrush is needed.
- Paint color does not restrict which skin you can choose.
- Burnt/smashed wrecks and vehicles without alternate skins cannot be repainted.
- Vehicle HSV color tinting is untouched and remains a separate vanilla/debug feature.

### Deep Clean & Derust Vehicle
Right-click a rusted or bloody vehicle and choose **Deep Clean & Derust Vehicle**.

- One timed scrub removes all rust (sets the native rust value to 0) and all blood/grime overlays.
- Requires **1.0 unit of water** in carried containers and a non-broken cleaning tool with the vanilla `CLEAN_STAINS` tag (sponge, dish cloth, bath towel, mop, brush, etc.). The tool is kept.
- No Mechanics skill is required.

### Hidden Engine Quality
Vanilla's hidden 0–100 **Engine Quality** (the starting/power roll) can now be inspected and restored without touching the Engine part's normal condition.

- **Mechanics 9:** select the Engine part in the Mechanics window to see its Engine Quality. Below Mechanics 9 it displays as `???`.
- **Mechanics 10:** right-click the Engine part in the Mechanics window and choose **Restore Engine Quality**.
- Requires an installed Engine part, a wrench, and Spare Engine Parts (`Base.EngineParts`).
- Each Spare Engine Part restores **+1 Engine Quality**, up to 100. Only the parts actually needed are consumed.
- Engine loudness and power are preserved. Vanilla **Repair Engine** still repairs the Engine part's condition as before.
- Restoring quality is a timed engine-bay action and follows the vanilla path/hood behavior.
- Custom vehicles whose Engine part has no removable inventory item are supported, as with vanilla vehicles.

## Requirements and notes

- Build 42.23.0 or newer.
- Items are counted in your main inventory and in carried bags.
- Multiplayer is supported: install the mod on both the server and clients. Supply checks, distance checks, and all state changes are validated and applied by the server. Previewing a skin is client-local until Apply is confirmed.
- No custom state is saved: repaint skins, rust, blood, and engine quality are all native vehicle fields, so removing the mod is safe.
- Compatibility note: the Engine Quality readout in the Mechanics window is implemented by replacing the 42.23 `ISVehicleMechanics:renderPartDetail` method. Other mods that replace the same method may conflict with the level-gated readout; the rest of the mod uses additive wrappers around `ISVehicleMenu.FillMenuOutsideVehicle` and `ISVehicleMechanics:doPartContextMenu`.

## Configuration

Edit `42/media/lua/shared/VRO_Config.lua` to tune paint uses, water cost, action durations, Mechanics thresholds, quality restored per part, interaction range, and the engine-loudness preservation constant.

## Project layout

```
42/                                  Mod source loaded by the game
  mod.info
  media/lua/...
publish/                              Workshop submission assets
  preview.png                        512x512 Workshop preview
  preview.svg                        Source artwork for the preview
  workshop.txt                       Workshop title, description, tags, visibility
scripts/
  sync_workshop.sh                   Rebuilds the local Workshop staging folder
README.md
```

## Workshop publishing

1. Run `scripts/sync_workshop.sh`. This rebuilds `~/Zomboid/Workshop/VehicleRepairOverhaulPP` with `workshop.txt`, `preview.png`, and a clean copy of the mod under `Contents/mods/VehicleRepairOverhaulPP` (the mod source is copied without repository/workshop assets).
2. In Project Zomboid, open **Workshop** from the main menu and select **Vehicle Repair Overhaul ++**.
3. Review the details and upload. `publish/workshop.txt` intentionally has no `id=`, so the first upload creates a new Workshop item. Change `visibility` from `unlisted` to `public` when you are ready for it to be listed.
