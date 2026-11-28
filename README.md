# QwikScorer

A fast Android cricket scorer for local soft-tennis-ball matches, built with Flutter and Material 3. Score without an internet connection, manage players and tournaments, and optionally share live scoreboards on the web.

Start a match immediately—no mandatory player names, team rosters or toss entry.

## Features

- **Quick scoring:** Runs, wides, no-balls, byes, wickets and optional fielding assists.
- **Flexible teams:** Unequal team sizes, unnamed players, optional last-man-standing batting and manual innings declarations.
- **Corrections and undo:** Undo deliveries, swap strike, correct batter attribution or reassign an over to another bowler.
- **Player directory:** Create reusable players, search while selecting teams, and view overall or tournament batting and bowling statistics.
- **Matches and tournaments:** Resume games, browse past scorecards, create rematches and group unlimited fixtures into tournaments.
- **Live sharing:** Share a match or tournament link with spectators. The web viewer displays automatically updated summaries, full scorecards and statistics.
- **Optional cloud backup:** Publish a private copy of players, tournaments and match records to Firebase.

## Live scoreboards

Live sharing uses Firebase Authentication, Realtime Database and Hosting. Scoring is saved locally first; when sharing is enabled, the app publishes updates while it is running and connected. Spectators can open the shared link in a browser without installing the app.

An internet connection is required to publish or receive updates. Local scoring continues without it.

## Scoring essentials

- **WD:** One penalty run plus additional runs, all charged as extras and conceded by the bowler.
- **NB:** One penalty extra plus bat runs. Bat runs and one ball faced are credited to the batter.
- **BYE:** Runs count as extras, not bowler runs. The delivery counts as a ball faced.
- **Strike:** Odd completed runs swap ends; completing an over swaps them again. A solo batter stays on strike.
- **Undo:** Removes the latest delivery and subsequent selections, then recalculates the score.
- **Replace batter / Change bowler:** Correct existing attribution for the current batting stint or selected over.
- **Bench batter / Over cut:** Change the player for subsequent deliveries while preserving earlier figures.

Each over contains six legal balls. Wides and no-balls are re-bowled unless that match setting is disabled. Leg-byes are not included.

## Players and tournaments

Manage reusable profiles under **Local players**. Renaming a profile updates linked historical scorecards; removing it from selection preserves past statistics.

Add team members from the directory or create new profiles while selecting players. Selected player chips remain visible alongside suggestions and search results.

Tournaments support configurable teams and overs, repeated fixtures, player statistics and copying the names of players from matches with recorded deliveries. Completed matches offer **Rematch with same teams**.

## Data and upgrades

Player profiles, matches and tournaments are stored in an app-private SQLite database. Clearing app data or uninstalling removes that local archive; Android system backup is disabled.

## Source layout

- `lib/domain/` — Match models, scoring rules and event replay.
- `lib/state/` — Match controllers and archive management.
- `lib/data/` — Local storage and Firebase publishing.
- `lib/ui/` — Scoring screens, player selection and scorecards.
- `live/` — Web scoreboard and Firebase database rules.
- `test/` — Scoring, persistence and UI tests.