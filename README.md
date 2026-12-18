# Simple Perks

**36 perks in 4 trees. One screen, native effects, no framework.**

A small, self-contained perk system for [OpenMW](https://openmw.org). You get one perk point per level and spend it on four trees (Warrior, Mage, Rogue and Artisan) laid out around a single screen. Every perk is built on the engine's own mechanics: fixed bonuses are real abilities in your magic window, and the rest goes through OpenMW's combat, spell and skill handlers. Nothing is faked with scripts that fight the engine.

![The perk screen](docs/screenshot.png)

## Features

- **One screen, all four trees,** a key press away. Hover a perk to see what it does, what it needs and what it unlocks.
- **One point per level.** A level 10 character has 9 points. Ranks are skill-gated, so you can't take a perk before you're ready for it.
- **Requirements use base skills.** Fortify spells, potions and items do not count, so you can't buy a perk with a drink.
- **Pick, then confirm.** Left click adds a rank, right click removes a pending one. Nothing is final until you press **Confirm**.
- **Native and compatible.** Flat bonuses are vanilla abilities. Damage and spell changes go through OpenMW's handlers, so they stack with enchantments, birthsigns, potions and other mods instead of overwriting them.
- **Safe to add or remove.** It works on an existing save, and the character's abilities are rebuilt from your choices every time you load.

## The trees

Each tree has 16 ranks. Every tree opens out from its first perk: a perk unlocks the ones connected further out, and every rank asks for a minimum base skill.

### Warrior

| Perk | Ranks | Effect |
|---|---|---|
| Veteran | 2 | +15 maximum Fatigue, then -5% physical damage taken |
| One-Handed | 3 | +5 / 10 / 15% damage with one-handed weapons |
| Two-Handed | 3 | +5 / 10 / 15% damage with two-handed weapons |
| Armor Training | 3 | -4 / 8 / 12% physical damage taken in medium or heavy armor |
| Shieldbearer | 1 | +10 Block |
| Riposte | 1 | After a block, your next one-handed hit within 3 s deals +25% damage |
| Bulwark | 1 | With a shield and medium or heavy armor: half the knockdown chance, -15% damage from projectiles |
| Juggernaut | 1 | In heavy armor, full-strength two-handed hits have a 15% chance to knock the target down |
| Relentless | 1 | Each consecutive hit on the same target deals +5% damage, up to +15% |

### Mage

| Perk | Ranks | Effect |
|---|---|---|
| Arcane Training | 2 | +20 maximum Magicka, then +5 to all six schools |
| Ruin | 3 | +5 / 10 / 15% magnitude on your Destruction spells |
| Mender | 3 | +5 / 10 / 15% magnitude on your Restoration spells |
| Summoner | 3 | Summons and bound weapons last +25 / 50 / 75% longer |
| Mesmer | 1 | Your Illusion effects on others last 25% longer |
| Warding | 1 | +25% magnitude on your Shield and elemental shield spells |
| Mystic Ward | 1 | +25% magnitude on your Reflect and Spell Absorption spells (capped at 90) |
| Spellpierce | 1 | Your hostile spells cannot be reflected or absorbed |
| Mage Armor | 1 | Without armor or shield: -15% physical damage and -15% harmful spell magnitude taken |

### Rogue

| Perk | Ranks | Effect |
|---|---|---|
| Cunning | 2 | 5% chance to dodge melee hits and arrows, then each dodge restores 10 Fatigue |
| Precision | 3 | +5 / 10 / 15% damage with short blades and ranged weapons |
| Light Armor | 3 | -4 / 8 / 12% physical damage taken in light armor |
| Vanish | 3 | Killing an enemy that was not in combat grants 20 / 35 / 50% Chameleon for 5 s |
| Locksmith | 1 | +15 Security |
| Weak Spot | 1 | Short blade and ranged hits have a 15% chance to ignore armor |
| Finishing Blow | 1 | Targets below 25% health take +50% damage from short blades and ranged weapons |
| Brawler | 1 | Full-strength punches have a 20% chance to knock the target down |
| Death from Above | 1 | Hits made while airborne deal +25% damage |

### Artisan

| Perk | Ranks | Effect |
|---|---|---|
| Artisan's Touch | 2 | +5 Armorer, Alchemy, Enchant, Mercantile and Speechcraft, then they improve 10% faster |
| Potent Draughts | 3 | Beneficial potions you drink last +10 / 20 / 30% longer (Restore effects excluded) |
| Silver Tongue | 3 | Each successful persuasion grants +2 / 4 / 6 extra disposition |
| Empowered | 3 | Your enchanted items are +5 / 10 / 15% stronger |
| Purity | 1 | Harmful effects of ingredients and potions you consume are 50% weaker |
| Tempered | 1 | Weapon above 90% condition: +10% damage. Armor above 90%: -5% damage taken |
| Haggler | 1 | +15 Mercantile |
| Soul Feeder | 1 | Hits with an enchanted weapon have a 10% chance to restore 5% of its charge |
| Master Artisan | 1 | +50 carry capacity |

## Requirements

- **OpenMW 0.52** or newer.
- **[UI Toolkit](https://www.nexusmods.com/morrowind/mods/60303)** (required): buttons and tooltips.
- **[Stats Window Extender](https://www.nexusmods.com/morrowind/mods/57727)** (optional, recommended): adds a **Perks** button to the character window.
- **[Inventory Extender Redone](https://www.nexusmods.com/morrowind/mods/60835)** (optional): without Stats Window Extender, the Perks button goes to the bottom bar of the inventory instead.

Without either, the perk screen still opens with its hotkey.

## Installation

1. Extract the archive into your mods folder, for example `Mods/SimplePerks`.
2. Add the folder as a data path and enable both content files in the OpenMW launcher, or in `openmw.cfg`:

   ```
   data="C:/Games/Mods/SimplePerks"
   content=SimplePerks.omwaddon
   content=SimplePerks.omwscripts
   ```

3. Load them **after** UI Toolkit, Stats Window Extender and Inventory Extender Redone.

## How to use

1. Press **P**, or click **Perks** in the character window (which also shows your free points). The game pauses while the screen is open. The key can be changed in **Options > Scripts > Simple Perks**.
2. Hover a perk to read it. Left click adds a rank, right click removes a pending one.
3. Press **Confirm** (or Enter) to keep your choices, or **Undo** (or Backspace) to drop the pending ones.
4. **Close** goes back to the inventory; **P** or the right mouse button goes back to the game.

Fixed bonuses, such as Fatigue, Magicka and skill points, show up in the stats window as soon as the game is unpaused.

## Adding, removing and updating

- **Existing saves:** your character starts with no perks and all the points for their current level.
- **Removing the mod:** disable **both** files. Removing only the `.omwscripts` leaves the perk abilities on your character with nothing to manage them.
- **Enabling it again:** if you saved while the mod was off, your choices are gone and all points are free again. Nothing breaks: it works like a reset.
- **Updating:** perks that no longer exist are dropped, and ranks above a new maximum are trimmed.

## Compatibility

- Works alongside level-up and skill mods such as NCG and Skill Evolution. Points come only from your character level, whatever system raises it.
- Perks are only checked against your base skills, so leveling mods that change skill progression are fine.
- Other mods that add to the character window (through Stats Window Extender) are fine: each one gets its own box.
- Other mods that change combat or spells through OpenMW's Lua handlers stack with this one instead of overwriting it.
- **Other perk systems** (such as the Perks Framework and the mods built on it) run alongside it, but their bonuses add up with these, so the balance is no longer what either was designed for. Using one perk system is recommended.
- If another mod also uses **P**, change the key in **Options > Scripts > Simple Perks**.
- Perks can't be chosen in werewolf form.

## Known issues

- Fixed bonuses (Fatigue, Magicka, skill points) only show in the stats window once the game is unpaused, since the engine applies abilities on the next game frame.
- A few perks rely on engine details that have had little play-testing so far: **Potent Draughts** and **Purity** (whether drinking a potion goes through OpenMW's spell handler), **Vanish** (whether the target counts as out of combat on the killing blow) and **Silver Tongue**. If one of them does nothing for you, please report it.

## Credits

- The [OpenMW](https://openmw.org) team, for the engine and its Lua API.
- [UI Toolkit](https://www.nexusmods.com/morrowind/mods/60303), [Stats Window Extender](https://www.nexusmods.com/morrowind/mods/57727) and [Inventory Extender Redone](https://www.nexusmods.com/morrowind/mods/60835), whose APIs the perk screen and buttons are built on.
- [delta_plugin](https://gitlab.com/bmwinger/delta-plugin), used to build the plugin.
- Perk icons are the game's own skill, attribute and magic effect icons.

## For modders

Other scripts can read the player's perks through the `SimplePerks` interface:

```lua
local I = require('openmw.interfaces')
local rank = I.SimplePerks.getRank('relentless')   -- 0 if not taken
I.SimplePerks.open()                                -- opens the perk screen
```

The `tools/` folder rebuilds the generated files: `render_background.py` (needs Pillow) draws the background and writes `scripts/SimplePerks/layout.lua` from `tools/layout.json`, and `make_plugin.py` (needs [delta_plugin](https://gitlab.com/bmwinger/delta-plugin)) writes `SimplePerks.omwaddon`. You don't need either to play.

## License

[MIT](LICENSE)
