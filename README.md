# Vehicle Repair Overhaul ++

<p align="center">
  <img src="publish/preview.png" width="320" alt="Vehicle Repair Overhaul ++">
</p>

Adds four practical vehicle services to the Mechanics window in **Project Zomboid Build 42**, tightens **Vehicle Repair Overhaul**'s repair material rules, and adds complete repair coverage for over 300 KI5 vehicles. Uses only vanilla and existing mod items with no new items, perks or custom save data.

## What it does

Open any vehicle's **Mechanics** window and right-click to access the new services:

- **Repaint Vehicle** — browse a vehicle's alternate paint jobs with a live local preview on the car, then apply one full bucket of any paint. Cancelling leaves the vehicle unchanged.
- **Deep Clean & Derust** — scrub away rust, blood and grime using 1.0 unit of water and any sponge, cloth, towel, mop or brush.
- **Restore Vehicle** — brings every installed part back to **100% condition** in one job. Requires Mechanics 10, Welding 8, Electrical 4, Tailoring 4, matching tools (kept) and recipe-based materials.
- **Engine Quality** — view hidden Engine Quality at **Mechanics 9**, and restore it up to 100 at **Mechanics 10** using a wrench and Spare Engine Parts (+1 per part).
- **Strict Repair Materials & Full KI5 Support** *(when Vehicle Repair Overhaul is also enabled)* — windows require Glass Panels, metal parts require Steel Sheets, and tires require proper tire repair items, with generated repair coverage for 315 KI5 vehicles across 47 mods.

## Requirements

- **Project Zomboid Build 42** (`42.23.0+`)
- The four vehicle services work standalone.
- **Vehicle Repair Overhaul** *(optional, load before this mod)* — enables the stricter repair material rules and KI5 repair lists.
- Works in singleplayer and multiplayer (install on both server and client).

## Configuration & Workshop staging

- Edit `42/media/lua/shared/VRO_Config.lua` to tune skill requirements, water/paint costs, action times and interaction distance.
- Run `scripts/sync_workshop.sh` to rebuild the local Workshop staging folder under `~/Zomboid/Workshop/VehicleRepairOverhaulPP`.

---

> **AI Disclosure:** This mod was written entirely by AI, with no human-written code.
