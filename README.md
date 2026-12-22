# Potion Belt

A transparent on-screen list of your consumables for **World of Warcraft: Forever**: icon, name and how many are left in your bags.

> **Still in development.** Potion Belt is new and has barely been tested in game. Bugs, wrong counts, missing buffs and wishes are all welcome in the [issues](https://github.com/nkumnberlin/consume-manager/issues). See [Feedback](#feedback) for what helps most.

| | Version | Where |
|---|---|---|
| **Current release** | 0.11.0 | [CurseForge](https://www.curseforge.com/projects/1885233) (waiting for approval), tag [`v0.11.0`](https://github.com/nkumnberlin/consume-manager/tree/v0.11.0) |
| **In development** | next version | branch `main` |

## Features

- **Your own list**: type an item's name or ID, shift-click an item, or drag it into the options window. The count comes from your bags; items with the same name are added up.
- **Click to use**: while the list is locked, left-click an item to use it, also in combat. Oils, stones and poisons go straight on your weapon: left-click for the main hand, right-click for the off hand. Can be switched off; then the locked list lets clicks through.
- **Cooldown sweep** on the icon, including the global cooldown: click again once it's gone. The game takes one click per use, addons can't queue one.
- **Three profiles**: Solo, Party and Raid, each with its own items, saved per character. Pick one with the button above the list, or let Potion Belt switch when your group type changes (on by default).
- **Hide button** above the list, works in combat too. The gear next to it opens the options.
- **X button** next to the gear: hides everything, the minimap button too, after you confirm. `/pb show` brings it back. Works in combat; `/pb show` then waits for the end of the fight.
- **Buff and time left** (optional): a green frame and the remaining time while the item's buff is active. The time turns yellow in the last minute and red in the last 10 seconds.
- **Food**: shows the "Well Fed" buff. Potion Belt learns which buff belongs to a food the first time you eat it.
- **Weapon effects** (oils, sharpening stones, poisons, Spellstone and Firestone, imbue scrolls, fishing lures): shows if it is on your weapon and the time left, also when you applied it earlier.
- **Flasks in their own group** (optional): flasks on top, then a gold bar, then elixirs, potions and everything else, with group titles if you like. If an item lands in the wrong group, click the flask icon next to it in the options; Shift-click goes back to automatic.
- **Two styles**: a list, or a bar of icons with the count on each icon. Icons per line can be set.
- **Display options with a live preview**: scale, background, icon size, font size, spacing, item names, items with 0.
- **Low count warning**: yellow at 3 or fewer (adjustable or off), red at 0.
- **Move mode**: while the list is unlocked it has a gold frame and a tab with a **Lock** button. Drag it into place and click Lock.
- **Minimap button**: left-click opens the options, right-click locks or unlocks the list, drag it around the minimap. Can be hidden.

## Languages

The interface is in English and German and follows the game's language. Other client languages get the English interface. Item names always come from the game.

## Install

Version 0.11.0 is on [CurseForge](https://www.curseforge.com/projects/1885233), but can only be downloaded there once CurseForge has approved the project.

To install by hand, download this repository (Code › Download ZIP) and put its files into a folder named `ConsumeManager` (the addon's old name, still used for the folder) in your Forever client's AddOns folder, so that this file exists:

```
World of Warcraft\_forever_\Interface\AddOns\ConsumeManager\ConsumeManager.toc
```

Then restart the game.

## Commands

`/pb` and `/consumemanager` work the same as `/cm`.

| Command | What it does |
|---|---|
| `/cm` | Open the options |
| `/cm add <name>` | Track a consumable (name, item ID or shift-click) |
| `/cm remove <name or number>` | Stop tracking it |
| `/cm profile <solo\|party\|raid>` | Switch the profile |
| `/cm auto [on\|off]` | Switch the profile with your group type |
| `/cm hide`, `/cm show` | Hide or show the list; `show` also undoes the X button |
| `/cm minimap` | Show or hide the minimap button |
| `/cm list` | Show the list in chat |
| `/cm lock`, `/cm unlock` | Lock or move the list |
| `/cm reset` | Put the list back in the middle |
| `/cm help` | List all commands |

## How it works

- **Using items**: each row is one of the game's secure buttons. The game doesn't let addons change those in combat, so a new layout or profile is applied after the fight. Counts and times keep updating.
- **Buffs out of combat** are read from the game, with the exact time left.
- **Buffs in combat**: Forever doesn't let addons read auras there. Potion Belt starts a timer from your own cast, with the duration it learned earlier or the one in the spell's tooltip, and corrects it after the fight.
- **Food**: "Well Fed" is a different spell from the food itself. When you eat, Potion Belt watches for 45 seconds for a new buff that has a known "Well Fed" name or the duration from the food's tooltip, and remembers it for that food.
- **Oils, sharpening stones, poisons, Spellstone and Firestone** put an enchant on the weapon, not a buff on you. Potion Belt reads it from the weapon, also in combat. The effect of each item comes from the game's data (build 1.60.1). With the same one on both weapons, the time that runs out first is shown.
- **Flasks** are recognized by the game's item category or by the word "Flask" in the name (also in German and Russian).

## Limits

- In combat the buff time is an estimate. If a buff is removed early, the list shows that only after the fight.
- A food shows its buff only after you have eaten it once with Potion Belt running.
- Shaman weapon spells (Windfury, Rockbiter …) aren't shown: the list holds items only.
- Only your bags are counted, not the bank.

## Feedback

Open an [issue](https://github.com/nkumnberlin/consume-manager/issues). What helps most:

- your **game language** and the **Potion Belt version** (in the game's AddOns list),
- **which item**, and what you did and expected,
- whether it happened **in combat** or not,
- a **screenshot**, and any **BugSack** error.

## Development and releases

Work happens on `main`; nothing is released from there. A version is released only after it was tested in game: `main` is pushed to the `release` branch, the GitHub Action in `.github/workflows/tag-release.yml` creates the tag `v<version>` from `ConsumeManager.toc`, and CurseForge packages it from there (see `.pkgmeta`: one `ConsumeManager` folder, without the repo docs).

## License

MIT, see [LICENSE](LICENSE).
