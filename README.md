# Shamananigans — FarseerHelper (WoW 12.1.7)

Lightweight, zero-dependency World of Warcraft (Patch 12.1.7 / Midnight Season 2) helper addon for **Farseer Elemental Shaman**, built to sit alongside **EllesmereUI Cooldown Manager (CDM)** and handle compound decision logic.

## Implemented Features
1. **Cooldown Alignment ("Hold Ascendance for Stormkeeper"):** Fires when Ascendance is ready (or `< 2s` remaining) and Stormkeeper has `<= 10s` remaining on cooldown.
2. **Master of the Elements (MotE) Overwrite Protection:**
   - Displays **"Spend MotE (Earth Shock / Earthquake)"** while Master of the Elements is active.
   - Displays **"Lava Burst Capped"** only when Lava Burst is at max charges and MotE is *not* active.
3. **Dynamic Maelstrom Cap Alert:** Queries `UnitPowerMax("player", Enum.PowerType.Maelstrom)` dynamically (handling Farseer's **Primordial Capacity** +25 cap) and alerts within 20 Maelstrom of max cap.
4. **Flame Shock & Compact Status Strip:**
   - Flags missing or `<= 6s` **Flame Shock** on your attackable target (calling out pre-Ascendance refreshes when Ascendance is ready).
   - Optional compact status strip showing **Ancestral Influence** stacks (`Anc`), **Stormkeeper** buff charges / cooldown (`SK`, supporting 3 charges with S2 4-piece), and **Ancestral Swiftness** cooldown (`AS`).
5. **Smart Visibility & 12.1.7 Safety:** Activates only on Elemental Shaman, displays only in combat or when targeting a living hostile/attackable unit, and guards all `C_Spell`, `C_UnitAuras`, and `UnitPower` reads with `issecretvalue()` checks.

## Installation
Copy or symlink the `FarseerHelper/` folder into your WoW Retail AddOns directory:
```text
World of Warcraft/_retail_/Interface/AddOns/FarseerHelper/
```
Then run `/reload` in-game.

## Slash Commands
- `/fh unlock` — Unlock the alert frame and drag to position
- `/fh lock` — Lock the frame and save its position
- `/fh reset` — Reset frame position to default
- `/fh mode [st|aoe|auto]` — Switch between Single-Target, Mythic+/AoE (suppresses Lava Burst cap & non-boss trash Flame Shock nags, emphasizes Earthquake), or `auto` (default: AoE in dungeons/M+, ST in raids/open world)
- `/fh status` — Toggle the compact Mode / Ancestor / Stormkeeper / Ancestral Swiftness status strip
- `/fh test` — Cycle through preview alerts and status strip out of combat
- `/fh debug` — Print live cooldowns, MotE status, Maelstrom, Flame Shock, Ancestors, and 12.1.7 secret-value flags
