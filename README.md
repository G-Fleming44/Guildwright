# Guild Steward

Raid calendar, sign-ups, DKP, softres.it reserves and guild bank for World of Warcraft: Forever (interface 16001).

## Install

1. Download `GuildSteward.zip` from the Releases page, unzip it, and put the `GuildSteward` folder in `World of Warcraft\_forever_\Interface\AddOns\`.
2. Restart the game completely. A reload doesn't pick up a new folder.
3. Type `/steward`, or click the Guild Steward button on the minimap.

Drag the minimap button to move it, or hide it with `/steward minimap`. Drag the bottom right corner of the window to resize it; right-click the corner for the normal size.

Everyone who wants to sign up in game or see DKP needs the addon. At least one officer with it must be online for data to sync.

## First steps for the guild master

1. **Settings:** choose DKP or Soft reserve, set the standard DKP amounts, and choose which ranks can manage raids and DKP. Until you change it, that's you and the rank below you.
2. **DKP log > Import (DKP guilds):** bring over existing balances as `Name, DKP` lines.
3. **Calendar:** click a day to create a raid.
4. **Guild bank:** open the bank in game once, then tick the tabs you want members to see. Nothing is shared until you do.

## Raids with softres.it

Addons can't open websites, so reserves arrive by copy and paste:

1. Paste your softres.it link into the raid when you create it, so members can copy it from the raid page.
2. When reserving is over, use the Gargul or CSV export on softres.it and copy all of it.
3. On the raid page, click **Import softres.it** and paste.

Reserves are matched by full name, or by first name when only one person has it. Rows marked "Not in guild" can be linked by hand: right-click, "This is...".

## DKP

This part only shows while the guild's loot system is DKP. Switching to soft reserve hides it everywhere and keeps the balances, so switching back restores them.

- **Award:** raid page, Members page (click members to choose them) or DKP log.
- **Charge for loot:** right-click a player, "Charge DKP for an item", then shift-click the item.
- **Boss kills:** if you lead the raid, the addon offers the award after each kill. Nothing is given until you confirm.
- **Undo:** right-click an entry in the DKP log.

Entries are never overwritten, so two officers can award at the same moment without losing anything.

## Commands

`/steward` (or `/gst`), and `/steward calendar`, `raids`, `members`, `dkp`, `bank`, `settings`, `minimap`, `sync`

## Who can do what

Raids, DKP, reserves, settings and bank tabs are only accepted from officer ranks, checked against the guild roster on every player's computer. Members can only sign up themselves.

## Adding new raids

Edit the `INSTANCES` list at the top of `Raids.lua`.

## Making a release

1. Change the version in `GuildSteward.toc` and `Core.lua`, and add it to `CHANGELOG.md`.
2. Commit, then push a matching tag: `git tag v1.2.0 && git push origin main v1.2.0`.

GitHub then builds the zip and publishes it on the Releases page.
