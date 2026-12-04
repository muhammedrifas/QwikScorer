# QwikScorer

A fast Android cricket scorer for local soft-tennis-ball matches, built with Flutter and Material 3. Manage players and tournaments, share live scoreboards, and back up or restore your scoring archive through Firebase.

Start scoring immediately—no mandatory player names, team rosters or toss entry. Local scoring works without an internet connection.

## Features

- **Quick scoring:** Runs, wides, no-balls, byes, wickets and optional fielding assists.
- **Flexible teams:** Unequal team sizes, unnamed players, last-man-standing batting and manual declarations.
- **Historical corrections:** Edit deliveries or correct player attribution in either innings, including completed matches. Scores and statistics recalculate.
- **Bulk bowler corrections:** Apply a change to one delivery, part or all of an over, a contiguous spell, or later deliveries credited to that bowler.
- **Player directory:** Reusable profiles, searchable selection, and overall or tournament batting and bowling statistics.
- **Matches and tournaments:** Resume games, browse scorecards, create rematches and group fixtures into tournaments.
- **Live scoreboards:** Share match or tournament links showing both teams, full scorecards and player statistics.
- **Cloud recovery:** Link an email/password account to back up your archive and restore it on another device.

## Live sharing and cloud access

Firebase Authentication, Realtime Database and Hosting support publishing and recovery. Scores are saved locally first; publishing requires an internet connection and the app to be running.

Spectators can open a shared link in a browser without installing the app. Anyone with the link can read its scoreboard.

On your original device, use **Cloud account & recovery → Link this device’s existing account** to add email/password access while retaining the existing Firebase identity. On a fresh installation, sign in and restore the cloud archive before scoring.

Use one scoring device at a time. Before switching devices, finish publishing on the first and restore the latest archive on the second. Concurrent changes are not automatically merged; conflicting uploads stop rather than overwrite a newer cloud revision.

## Scoring essentials

- **WD:** One penalty run plus additional runs, all recorded as extras and charged to the bowler.
- **NB:** One penalty extra plus bat runs. The batter receives the bat runs and one ball faced.
- **BYE:** Extras that count as a ball faced but are not charged to the bowler.
- **Strike:** Odd completed runs swap ends, as does completing an over. Solo batters stay on strike.
- **Undo:** Removes the latest delivery and subsequent selections, then recalculates the score.
- **Replace batter / Change bowler:** Correct existing attribution.
- **Bench batter / Over cut:** Change players for subsequent deliveries while preserving earlier figures.

Overs contain six legal balls. Wides and no-balls are re-bowled unless disabled in match settings. Leg-byes are not included.

## Corrections

Use **Correct players** beside an innings in the scorecard or ball log to fix batter or bowler attribution. Long-press a delivery to edit its runs, extras, players or wicket details.

Changing a delivery’s bowler offers a choice of how many recorded deliveries to update. Other edited fields apply only to the selected delivery. Changes that conflict with later events are rejected without discarding those events.

## Players and tournaments

Manage profiles under **Local players**. Renaming updates linked historical scorecards; removing a profile from selection preserves past figures. Selected player chips remain visible alongside suggestions and search results.

Tournaments support configurable teams and overs, repeated fixtures, player statistics and copying roster names from started matches. Completed matches offer **Rematch with same teams**.

Batting rankings use runs, strike rate and fewer innings. Bowling rankings use wickets, lower economy and lower bowling average.

## Data and recovery

The local archive is stored in an app-private SQLite database. Clearing app data or uninstalling removes it; Android system backup is disabled. Verify your linked account and cloud backup before relying on cloud recovery.

Ordinary cloud updates replace the current backup without creating another full recovery copy. Explicit cloud replacements preserve the previous cloud archive.

Historical corrections keep one match-only local snapshot per editing session, retaining up to 10 per match. Archive restores preserve the current local archive first. Existing full recovery snapshots remain available.

Install updates with the same Android application ID and signing key to retain local data.

## Source layout

- `lib/domain/` — Match models, scoring rules and event replay.
- `lib/state/` — Match controllers and archive management.
- `lib/data/` — Local storage, authentication and cloud publishing.
- `lib/ui/` — Scoring, corrections, player management and recovery screens.
- `live/` — Web scoreboard and Firebase database rules.
- `test/` — Scoring, persistence, recovery and UI tests.