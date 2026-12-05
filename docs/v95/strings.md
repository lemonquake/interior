# 0.94: every on-screen string added

The owner's rule is no invented text. Everything below is new in 0.94 and can be renamed. The achievements,
contracts, awards and boards live in one file, `tools/progress/build_progress.py` (it writes
`game/assets/progress/progress.json`, which the game and the accounts server both read). The rest is in the scripts named.

## Profile tabs and pages (scripts/account/profile_ui.gd)

- Tabs: "Contracts", "Achievements", "Leaderboards" (beside the old ones)
- Under the name: the title worn (an achievement's name)
- Contracts: "Today", "This week", "None right now.", "One contract a day can be changed for another.", "You've changed a contract today.", "Change", "DONE"
- Level road: "Level road", "Each level pays %d coins. These levels also give an item.", "Next at level %d", "All reached", "Level %d", "Yours", "Next", "Locked"
- Achievements: "All" (the group filter) and the group names, "Unlocked", "Unlocked …" (with the date), tier names "Bronze" / "Silver" / "Gold" / "Platinum", "TITLE"
- Titles: "Title", "None", "Choose", "Choose a title", "Gold and Platinum achievements give titles.", "Close"
- Leaderboards: "This week", "All time", "Everyone", "Friends", "You", "Loading...", "Nobody on this board yet."
- Signed out: "Sign in to take on contracts and climb the level road.", "Sign in to unlock achievements and earn their coins and titles.", "Sign in to see the leaderboards and your place on them."

## Coins as they come, and the Coin Rewards screen (reward_toasts.gd, coin_rewards_ui.gd)

- Corner cards: "ACHIEVEMENT", "LEVEL %s", "LEVEL REWARD", "CONTRACT", "REWARDS OFF" with "The debug menu was used in this game."
- Coin Rewards headings: "COIN REWARDS", "This game", "The game you left", "Your last game"
- Modes: "Story Missions", "Survive the Night", "Survive the Night PvP"; results: "Won", "Lost", "Draw", "Finished", "Left"
- Lines: "Infected killed", "Headshots", "Special infected", "Bosses", "Players killed", "PvP headshots", "Revives", "Heals", "Pieces built", "Nights survived", "Chapters cleared", "Rounds won" (each "%s  ×%s"), "Level %s", "Level reward: %s", "Achievement: %s", "Contract finished" / "Contract: %s", "Win", "First win of the day", "Time played  %d min", "Party bonus", "+%s XP"
- "Nothing earned in this game.", "The debug menu was used in this game.", "Continue", "Close"

## Lobby, results and the game (lobby_ui.gd, squad_room.gd, session.gd, pvp.gd, hud.gd, pvp_hud.gd, watch.gd)

- Room buttons: "CUSTOMIZE", "SLEEPY STORE"
- Results: "Rejoin"; the Multiplayer screen while it goes back in: "Rejoining…"
- Party line when someone drops in: "%s joined the squad."
- The debrief's award cards: the award names below, and the winner's name
- Boards (chapter board, Survive board, PvP board): column "Ping"; under a name, the title worn
- Name tags over teammates: a second line with the title worn
- Squad room plates and lobby rows: the title worn, after the level
- Down: "Left / Right click: watch a teammate"; watching: "Watching %s   •   Left / Right click: another   •   Move: back"

## Website (website/index.html) and the release notes (tools/release/notes/0.94.0.md)

- Profiles list, new: "Coins as you play. Every kill, level, win and achievement pays the moment it happens."
- "161 achievements. The gold and platinum ones give a title you wear under your name."
- "Contracts and leaderboards. Daily and weekly contracts, and boards for the week or all time, with everyone or just your friends."
- Changed: "Seen by everyone. Your survivor, title, banner and frame follow you into every lobby, and a change shows at once."
- Changed: Quick Play "One button drops you into an open game that fits, even one already under way."
- Removed: "Progress that sticks. Earn XP and coins in every match and level up as you play."
- The 13 release-note lines, as in tools/release/notes/0.94.0.md.

## Awards at the end of a game (7)

"MVP", "Most kills", "Most headshots", "Most revives", "Most built", "Most damage", "Longest streak"

## Leaderboards (6)

"Infected kills", "Headshots", "Player kills", "Best night", "Wins", "Level"

## Contracts: daily (17), weekly (10)

| Daily | Coins | | Weekly | Coins |
|---|---|---|---|---|
| Kill 150 infected. | 100 | | Kill 1,500 infected. | 600 |
| Get 40 headshot kills. | 120 | | Get 300 headshot kills. | 600 |
| Kill 10 special infected. | 120 | | Kill 75 special infected. | 700 |
| Revive 3 teammates. | 100 | | Survive 15 nights in Survive the Night. | 800 |
| Survive 3 nights in Survive the Night. | 150 | | Clear 8 chapters in Story Missions. | 800 |
| Clear a chapter in Story Missions. | 150 | | Kill 60 players in PvP. | 800 |
| Kill 10 players in PvP. | 150 | | Revive 20 teammates. | 600 |
| Win 3 PvP rounds. | 120 | | Kill 3 bosses. | 900 |
| Build 60 pieces. | 100 | | Build 500 pieces. | 500 |
| Heal teammates 5 times. | 100 | | Win 5 games. | 1000 |
| Kill 15 infected with grenades. | 120 | |  |  |
| Kill 60 infected with shotguns. | 120 | |  |  |
| Kill 80 infected with rifles. | 100 | |  |  |
| Kill 80 infected with submachine guns. | 120 | |  |  |
| Kill 40 infected with pistols. | 130 | |  |  |
| Kill 30 infected with sniper rifles. | 130 | |  |  |
| Win a game. | 150 | |  |  |

## Achievements (161, 57 of them give a title)

| Group | Name | What it asks | Tier | Coins | Title |
|---|---|---|---|---|---|
| Infected | First Infected | Kill an infected. | bronze | 25 |  |
| Infected | 50 Infected | Kill 50 infected. | bronze | 25 |  |
| Infected | 250 Infected | Kill 250 infected. | silver | 75 |  |
| Infected | 1,000 Infected | Kill 1,000 infected. | silver | 75 |  |
| Infected | 2,500 Infected | Kill 2,500 infected. | gold | 200 | yes |
| Infected | 5,000 Infected | Kill 5,000 infected. | gold | 200 | yes |
| Infected | 10,000 Infected | Kill 10,000 infected. | platinum | 500 | yes |
| Infected | 25,000 Infected | Kill 25,000 infected. | platinum | 500 | yes |
| Infected | 10 Headshots | Kill 10 infected with a shot to the head. | bronze | 25 |  |
| Infected | 100 Headshots | Kill 100 infected with a shot to the head. | silver | 75 |  |
| Infected | 500 Headshots | Kill 500 infected with a shot to the head. | silver | 75 |  |
| Infected | 2,000 Headshots | Kill 2,000 infected with a shot to the head. | gold | 200 | yes |
| Infected | 5,000 Headshots | Kill 5,000 infected with a shot to the head. | platinum | 500 | yes |
| Infected | 10 Grenade Kills | Kill 10 infected with grenades. | bronze | 25 |  |
| Infected | 100 Grenade Kills | Kill 100 infected with grenades. | silver | 75 |  |
| Infected | 500 Grenade Kills | Kill 500 infected with grenades. | gold | 200 | yes |
| Infected | First Special | Kill a special infected. | bronze | 25 |  |
| Infected | 25 Specials | Kill 25 special infected. | silver | 75 |  |
| Infected | 100 Specials | Kill 100 special infected. | silver | 75 |  |
| Infected | 500 Specials | Kill 500 special infected. | gold | 200 | yes |
| Infected | 1,500 Specials | Kill 1,500 special infected. | platinum | 500 | yes |
| Specials | Runner | Kill a Runner. | bronze | 25 |  |
| Specials | 100 Runners | Kill 100 Runners. | gold | 200 | yes |
| Specials | Berserker | Kill a Berserker. | bronze | 25 |  |
| Specials | 25 Berserkers | Kill 25 Berserkers. | silver | 75 |  |
| Specials | Armored | Kill a Armored. | bronze | 25 |  |
| Specials | 50 Armoreds | Kill 50 Armoreds. | gold | 200 | yes |
| Specials | Jumper | Kill a Jumper. | bronze | 25 |  |
| Specials | 50 Jumpers | Kill 50 Jumpers. | gold | 200 | yes |
| Specials | Spitter | Kill a Spitter. | bronze | 25 |  |
| Specials | 50 Spitters | Kill 50 Spitters. | gold | 200 | yes |
| Specials | Screamer | Kill a Screamer. | bronze | 25 |  |
| Specials | 50 Screamers | Kill 50 Screamers. | gold | 200 | yes |
| Specials | Bloater | Kill a Bloater. | bronze | 25 |  |
| Specials | 50 Bloaters | Kill 50 Bloaters. | gold | 200 | yes |
| Specials | Iron Helmet | Kill a Iron Helmet. | bronze | 25 |  |
| Specials | 50 Iron Helmets | Kill 50 Iron Helmets. | gold | 200 | yes |
| Specials | Climber | Kill a Climber. | bronze | 25 |  |
| Specials | 50 Climbers | Kill 50 Climbers. | gold | 200 | yes |
| Specials | Charger | Kill a Charger. | bronze | 25 |  |
| Specials | 50 Chargers | Kill 50 Chargers. | gold | 200 | yes |
| Specials | Burrower | Kill a Burrower. | bronze | 25 |  |
| Specials | 50 Burrowers | Kill 50 Burrowers. | gold | 200 | yes |
| Specials | Breaker | Kill a Breaker. | bronze | 25 |  |
| Specials | 50 Breakers | Kill 50 Breakers. | gold | 200 | yes |
| Specials | Titan | Kill a Titan. | bronze | 25 |  |
| Specials | 10 Titans | Kill 10 Titans. | silver | 75 |  |
| Specials | Doctor Lucky | Kill Doctor Lucky. | bronze | 25 |  |
| Specials | Doctor Lucky 10 Times | Kill Doctor Lucky 10 times. | silver | 75 |  |
| Specials | Heavy-arm | Kill Heavy-arm. | silver | 75 |  |
| Specials | Heavy-arm Five Times | Kill Heavy-arm five times. | gold | 200 | yes |
| Specials | First Boss | Kill a boss. | bronze | 25 |  |
| Specials | 10 Bosses | Kill 10 bosses. | silver | 75 |  |
| Specials | 50 Bosses | Kill 50 bosses. | gold | 200 | yes |
| Story Missions | Cleared Store Road | Clear Store Road in Story Missions. | silver | 75 |  |
| Story Missions | Cleared Store Road on Hard | Clear Store Road in Story Missions on Hard. | gold | 200 | yes |
| Story Missions | Cleared PILCST | Clear PILCST in Story Missions. | silver | 75 |  |
| Story Missions | Cleared PILCST on Hard | Clear PILCST in Story Missions on Hard. | gold | 200 | yes |
| Story Missions | Cleared Outer Street | Clear Outer Street in Story Missions. | silver | 75 |  |
| Story Missions | Cleared Outer Street on Hard | Clear Outer Street in Story Missions on Hard. | gold | 200 | yes |
| Story Missions | Cleared the Hospital | Clear the Hospital in Story Missions. | silver | 75 |  |
| Story Missions | Cleared the Hospital on Hard | Clear the Hospital in Story Missions on Hard. | gold | 200 | yes |
| Story Missions | Cleared the Rip Room | Clear the Rip Room in Story Missions. | gold | 200 | yes |
| Story Missions | Cleared the Rip Room on Hard | Clear the Rip Room in Story Missions on Hard. | platinum | 500 | yes |
| Story Missions | 10 Chapters | Clear 10 chapters in Story Missions. | bronze | 25 |  |
| Story Missions | 50 Chapters | Clear 50 chapters in Story Missions. | silver | 75 |  |
| Survive the Night | Night 1 | Survive night 1 in one game of Survive the Night. | bronze | 25 |  |
| Survive the Night | Night 3 | Survive night 3 in one game of Survive the Night. | bronze | 25 |  |
| Survive the Night | Night 5 | Survive night 5 in one game of Survive the Night. | silver | 75 |  |
| Survive the Night | Night 7 | Survive night 7 in one game of Survive the Night. | silver | 75 |  |
| Survive the Night | Night 10 | Survive night 10 in one game of Survive the Night. | gold | 200 | yes |
| Survive the Night | Night 15 | Survive night 15 in one game of Survive the Night. | gold | 200 | yes |
| Survive the Night | Night 20 | Survive night 20 in one game of Survive the Night. | platinum | 500 | yes |
| Survive the Night | 10 Nights | Survive 10 nights in Survive the Night. | bronze | 25 |  |
| Survive the Night | 50 Nights | Survive 50 nights in Survive the Night. | silver | 75 |  |
| Survive the Night | 200 Nights | Survive 200 nights in Survive the Night. | gold | 200 | yes |
| Survive the Night | 25 Built | Build 25 pieces. | bronze | 25 |  |
| Survive the Night | 250 Built | Build 250 pieces. | silver | 75 |  |
| Survive the Night | 1,000 Built | Build 1,000 pieces. | silver | 75 |  |
| Survive the Night | 5,000 Built | Build 5,000 pieces. | gold | 200 | yes |
| Survive the Night | Sentry Gun | Put up a sentry gun. | bronze | 25 |  |
| Survive the Night | 25 Sentry Guns | Put up 25 sentry guns. | silver | 75 |  |
| Survive the Night | Floodlight | Put up a floodlight. | bronze | 25 |  |
| Survive the Night | 25 Floodlights | Put up 25 floodlights. | silver | 75 |  |
| Survive the Night | Spike Trap | Put up a spike trap. | bronze | 25 |  |
| Survive the Night | 50 Spike Traps | Put up 50 spike traps. | silver | 75 |  |
| Survive the Night | Supply Drop | Open a supply drop. | bronze | 25 |  |
| Survive the Night | 25 Supply Drops | Open 25 supply drops. | silver | 75 |  |
| PvP | First Player Kill | Kill a player in PvP. | bronze | 25 |  |
| PvP | 25 Player Kills | Kill 25 players in PvP. | silver | 75 |  |
| PvP | 100 Player Kills | Kill 100 players in PvP. | silver | 75 |  |
| PvP | 500 Player Kills | Kill 500 players in PvP. | gold | 200 | yes |
| PvP | 2,000 Player Kills | Kill 2,000 players in PvP. | platinum | 500 | yes |
| PvP | 10 PvP Headshots | Kill 10 players in PvP with a shot to the head. | bronze | 25 |  |
| PvP | 100 PvP Headshots | Kill 100 players in PvP with a shot to the head. | silver | 75 |  |
| PvP | 500 PvP Headshots | Kill 500 players in PvP with a shot to the head. | gold | 200 | yes |
| PvP | First PvP Win | Win a PvP match. | bronze | 25 |  |
| PvP | 10 PvP Wins | Win 10 PvP matches. | silver | 75 |  |
| PvP | 50 PvP Wins | Win 50 PvP matches. | silver | 75 |  |
| PvP | 100 PvP Wins | Win 100 PvP matches. | gold | 200 | yes |
| PvP | 10 Rounds Won | Win 10 PvP rounds. | bronze | 25 |  |
| PvP | 100 Rounds Won | Win 100 PvP rounds. | silver | 75 |  |
| PvP | Five in a Row | Kill five players in PvP without going down. | bronze | 25 |  |
| PvP | 25 Times Five in a Row | Kill five players in PvP without going down, 25 times. | silver | 75 |  |
| Squad | First Revive | Revive a teammate. | bronze | 25 |  |
| Squad | 25 Revives | Revive 25 teammates. | silver | 75 |  |
| Squad | 100 Revives | Revive 100 teammates. | silver | 75 |  |
| Squad | 500 Revives | Revive 500 teammates. | gold | 200 | yes |
| Squad | 10 Heals | Heal teammates 10 times. | bronze | 25 |  |
| Squad | 100 Heals | Heal teammates 100 times. | silver | 75 |  |
| Squad | 500 Heals | Heal teammates 500 times. | gold | 200 | yes |
| Squad | With Friends | Play a game in a party. | bronze | 25 |  |
| Squad | 25 Games With Friends | Play 25 games in a party. | silver | 75 |  |
| Career | First Game | Finish a game. | bronze | 25 |  |
| Career | 10 Games | Finish 10 games. | silver | 75 |  |
| Career | 50 Games | Finish 50 games. | silver | 75 |  |
| Career | 100 Games | Finish 100 games. | gold | 200 | yes |
| Career | 500 Games | Finish 500 games. | platinum | 500 | yes |
| Career | First Win | Win a game. | bronze | 25 |  |
| Career | 25 Wins | Win 25 games. | silver | 75 |  |
| Career | 100 Wins | Win 100 games. | gold | 200 | yes |
| Career | 1 Hour | Play for 1 hour. | bronze | 25 |  |
| Career | 10 Hours | Play for 10 hours. | silver | 75 |  |
| Career | 50 Hours | Play for 50 hours. | gold | 200 | yes |
| Career | 100 Hours | Play for 100 hours. | platinum | 500 | yes |
| Career | Story Missions | Finish a game of Story Missions. | bronze | 25 |  |
| Career | Survive the Night | Finish a game of Survive the Night. | bronze | 25 |  |
| Career | Survive the Night PvP | Finish a game of Survive the Night PvP. | bronze | 25 |  |
| Career | Level 5 | Reach level 5. | bronze | 25 |  |
| Career | Level 10 | Reach level 10. | bronze | 25 |  |
| Career | Level 20 | Reach level 20. | silver | 75 |  |
| Career | Level 30 | Reach level 30. | silver | 75 |  |
| Career | Level 40 | Reach level 40. | silver | 75 |  |
| Career | Level 50 | Reach level 50. | gold | 200 | yes |
| Career | Level 60 | Reach level 60. | gold | 200 | yes |
| Career | Level 70 | Reach level 70. | gold | 200 | yes |
| Career | Level 80 | Reach level 80. | platinum | 500 | yes |
| Career | Level 90 | Reach level 90. | platinum | 500 | yes |
| Career | Level 100 | Reach level 100. | platinum | 500 | yes |
| Career | First Purchase | Buy something in the Sleepy Store. | bronze | 25 |  |
| Career | 10 Store Items | Own 10 items from the Sleepy Store. | silver | 75 |  |
| Career | 25 Store Items | Own 25 items from the Sleepy Store. | silver | 75 |  |
| Career | 50 Store Items | Own 50 items from the Sleepy Store. | gold | 200 | yes |
| Career | First Contract | Finish a contract. | bronze | 25 |  |
| Career | 25 Contracts | Finish 25 contracts. | silver | 75 |  |
| Career | 100 Contracts | Finish 100 contracts. | gold | 200 | yes |
| Weapons | 100 With Pistols | Kill 100 infected with pistols. | bronze | 25 |  |
| Weapons | 1,000 With Pistols | Kill 1,000 infected with pistols. | silver | 75 |  |
| Weapons | 5,000 With Pistols | Kill 5,000 infected with pistols. | gold | 200 | yes |
| Weapons | 100 With Submachine Guns | Kill 100 infected with submachine guns. | bronze | 25 |  |
| Weapons | 1,000 With Submachine Guns | Kill 1,000 infected with submachine guns. | silver | 75 |  |
| Weapons | 5,000 With Submachine Guns | Kill 5,000 infected with submachine guns. | gold | 200 | yes |
| Weapons | 100 With Rifles | Kill 100 infected with rifles. | bronze | 25 |  |
| Weapons | 1,000 With Rifles | Kill 1,000 infected with rifles. | silver | 75 |  |
| Weapons | 5,000 With Rifles | Kill 5,000 infected with rifles. | gold | 200 | yes |
| Weapons | 100 With Shotguns | Kill 100 infected with shotguns. | bronze | 25 |  |
| Weapons | 1,000 With Shotguns | Kill 1,000 infected with shotguns. | silver | 75 |  |
| Weapons | 5,000 With Shotguns | Kill 5,000 infected with shotguns. | gold | 200 | yes |
| Weapons | 100 With Sniper Rifles | Kill 100 infected with sniper rifles. | bronze | 25 |  |
| Weapons | 1,000 With Sniper Rifles | Kill 1,000 infected with sniper rifles. | silver | 75 |  |
| Weapons | 5,000 With Sniper Rifles | Kill 5,000 infected with sniper rifles. | gold | 200 | yes |

