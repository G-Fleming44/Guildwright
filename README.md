# Guildwright

Raid calendar, sign-ups, attendance, DKP, softres.it reserves, loot log and guild bank for World of Warcraft: Forever (interface 16001).

## Install

1. Download `Guildwright.zip` from the Releases page, unzip it, and put the `Guildwright` folder in `World of Warcraft\_forever_\Interface\AddOns\`.
2. Restart the game completely. A reload doesn't pick up a new folder.
3. Type `/guildwright`, or click the Guildwright button on the minimap.

Drag the minimap button to move it, or hide it with `/guildwright minimap`. Drag the bottom right corner of the window to resize it; right-click the corner for the normal size.

Everyone who wants to sign up in game or see DKP needs the addon. At least one officer with it must be online for data to sync.

### Coming from Guild Steward

This addon used to be called Guild Steward. To keep your data:

1. Leave the old `GuildSteward` folder in place and add the `Guildwright` folder next to it.
2. Log in once. A chat message confirms that your data was copied.
3. Log out, then delete the old `GuildSteward` folder.

The two versions don't sync with each other, so switch as a guild.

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

**Loot log:** epic items that guild members get in a scheduled raid are logged automatically, with a mark when the item was reserved. If an item is traded on, an officer can right-click it to correct the owner or remove it. Guilds using DKP have the DKP log instead.

## Attendance

Once a scheduled raid has started, everyone in the raid group is recorded automatically, as long as an officer with the addon is in it. Players on the bench count as having come.

- **Raid page:** shows who was there and who signed up but wasn't. Officers can right-click a player to correct it.
- **Members page:** the Raids column shows how many raid nights each member came to in the last 60 days. Raids that start within six hours of each other count as one night.

## Professions

The addon shares your two main professions with the guild. Search the Members page for a profession, or point at a member to see theirs.

## DKP

This part only shows while the guild's loot system is DKP. Switching to soft reserve hides it everywhere and keeps the balances, so switching back restores them.

- **Award:** raid page, Members page (click members to choose them) or DKP log.
- **Bench:** when players are on the bench, the award window can include them with your group.
- **Charge for loot:** right-click a player, "Charge DKP for an item", then shift-click the item.
- **Bidding:** see below.
- **Boss kills:** if you lead the raid, the addon offers the award after each kill. Nothing is given until you confirm.
- **Undo:** right-click an entry in the DKP log.

Entries are never overwritten, so two officers can award at the same moment without losing anything.

## Live bidding (DKP guilds)

1. An officer in the raid clicks **Start bidding** on the raid page, or types `/guildwright bid`, and shift-clicks the item.
2. A bidding window opens for everyone in the group who has the addon. Raiders without it can whisper the officer a number.
3. The highest bid wins, and nobody can bid more than they have. A bid in the last 10 seconds extends the time to 10 seconds.
4. When time is up, the officer clicks **Charge** to take the DKP, then hands out the item as usual. If the winner backs out, right-click their bid to remove it and the next bidder wins.

Everyone needs version 1.3.0 or later to see the window. Closed it by accident? `/guildwright bid` brings it back.

## Commands

`/guildwright` (or `/gwr`), and `/guildwright calendar`, `raids`, `members`, `dkp`, `loot`, `bank`, `settings`, `bid`, `minimap`, `sync`

## Who can do what

Raids, DKP, reserves, attendance, loot, settings and bank tabs are only accepted from officer ranks, checked against the guild roster on every player's computer. Members can only sign up themselves and share their own professions.

