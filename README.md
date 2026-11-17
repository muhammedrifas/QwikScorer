# QwikScorer

An offline Android scorer for soft-tennis-ball cricket, built with Flutter and Material 3. The home screen lists recent matches and tournaments. Tap **New match** to score immediately. The initial match is Team A against Team B, four overs per side, with wides and no-balls re-bowled. No setup fields are required.

## Run on Android

Use Flutter **3.47.9 stable** (Dart 3.13.7), a **JDK 17** development kit and the Android SDK. Android Gradle Plugin 9.1.0, Gradle 9.3.1 and Kotlin tooling 2.4.0 are pinned together. The Java Android host uses AGP’s built-in Kotlin support. Set up a USB-connected Android device or start an Android emulator. From the directory containing `pubspec.yaml`, run:

```sh
flutter doctor -v
flutter pub get
flutter analyze --suggestions
flutter run
```

The first build downloads the Flutter and Android build dependencies. The Gradle launcher verifies the wrapper JAR and distribution against pinned SHA-256 checksums. Android internet access supports optional live publishing. Setup and deployment instructions are in [LIVE.md](LIVE.md).

For an upgrade, extract this release into a fresh source directory. If you use release signing, retain your own keystore and signing properties. Install over the existing app with the same application ID and signature to migrate the previous scorecard. If Flutter picks a different Java runtime, point it to your JDK 17 installation with `flutter config --jdk-dir "/path/to/jdk-17"`, then check `flutter doctor -v`. Android Studio’s Gradle JDK should point to the same installation.

## Player directory and stats

Create players before forming teams. Search ignores case and repeated spaces. Renaming updates historical scorecards by profile ID. Removing a player hides them from new selections and keeps their past figures. The directory can restore a removed player. On upgrade, existing named players with the same normalized name share one identity. Unnamed placeholders remain match-specific until identified.

Frequency counts distinct matches on whose roster the player appears. Tournament team rosters carry forward to new fixtures. Adding a tournament member also makes that player available in existing unfinished fixtures for their team. Removing a member from a tournament roster changes future selection and preserves players already attached to matches.

Open **Player stats** on Home for overall figures or within a tournament for its leaderboard. Live innings, corrections, undo and deleted matches are reflected by replaying the stored match events. Batting strike rate uses total runs and balls faced. Bowling economy uses runs conceded and legal balls.

## Matches and tournaments

Home opens the match archive, including games in progress. **Finished only** filters the list. Opening a completed game gives access to the result, scorecard, delivery history and rematch action.

**New tournament** requires a team count. The title and team names are optional. Overs per innings defaults to four and can be set to 1–999. Use Copy match roster names to copy one name per line from fixtures with a recorded delivery. Within a tournament, use **New match** to choose any two participating teams and which bats first. Editing team names in match settings updates the tournament, its linked scorecards and future fixtures in one transaction. Older fixtures with ambiguous names can be linked to the correct tournament sides when opened. There is no fixture limit. A rematch created within a series stays in that series.

Delete an individual match with its bin button. A tournament’s bin button shows how many matches will be removed and asks for confirmation. Other tournaments and standalone matches are kept.

## Score a match

- Tap a run value for an ordinary delivery. **More** includes five and custom run counts. WD, NB and BYE each open a run picker. For a wide, enter only the runs beyond the fixed penalty.
- Manage names in **Home → Local players**. Use **Identify unnamed player** in match options to attribute an existing placeholder. Name editing is unavailable during bowler selection.
- **Match options → Add team players** shows up to 25 frequent profiles and searches the complete directory. New names also join the local directory. Use the player-selection icon beside either batter before the first delivery of either innings to choose that opener. During play, **Replace batter** transfers the current stint (including recorded deliveries) to the selected player. **Bench batter** brings someone in from the next ball and preserves both players’ figures.
- After the sixth legal ball the scoring pad asks who will bowl next. Reuse a previous bowler, select someone from the roster, create a new bowler, or explicitly continue with the current bowler.
- For catches, run-outs and stumpings, the wicket sheet accepts an optional existing or newly named fielder. **Mark all out** closes the innings on that wicket even when a partner remains. Undo reverses the wicket and the closure together.
- **Wicket** defaults to bowled with a new unnamed batter. Select **Run out** for the outgoing end, delivery type and completed runs. Stumped and hit-wicket dismissals can also be recorded on a wide. Dismissals, replacements and runs are one undoable delivery.
- Choose **Last man stands** at a wicket to leave the survivor batting alone. On a solo dismissal choose **No batters left** to end the innings. Optional individual team sizes automate these transitions, including one-player teams.
- Use the swap icon beside the batters for a manual strike change. **Bench a batter** allows a substitute or a returning benched player without adding a delivery or wicket. **Change bowler** reassigns the whole current over from its first delivery. At the over break it corrects the just-completed over. **Over cut** assigns only subsequent deliveries to the incoming bowler. Tap a roster chip to apply the selected action.
- An over contains six legal balls. Re-bowling changes affect future balls. Team sizes, over limit and the initial batting side can be changed before play. A manual declaration is available in Match options.
- The first innings closes on declaration, all out or the over limit. **Start chase** opens the second innings. Reaching the target ends the match immediately.
- **Undo** removes the most recent delivery and subsequent crease changes, then replays the retained stream. A wicket undo restores both batters. An undo at the start of a chase can roll back the last first-innings ball. A declaration also has a **Reopen innings** action.
- **Rematch with same teams** asks who bats first, creates a separate scorecard, retains named team members and match rules, and generates fresh unnamed players as needed.

## Attribution

| Delivery | Team runs | Batter runs / balls faced | Bowler runs | Legal balls |
| --- | --- | --- | --- | --- |
| Ordinary | Bat runs | Bat runs / 1 | Bat runs | 1 |
| Wide | 1 + additional | 0 / 0 | Entire total | 0 if re-bowled, else 1 |
| No-ball | 1 + bat runs | Bat runs / 1 | Entire total | 0 if re-bowled, else 1 |
| Bye | Bye runs | 0 / 1 | 0 | 1 |

Odd completed runs exchange ends. The fixed penalty is excluded from this calculation. On a run-out, completed runs are applied first, the dismissed player is replaced at their resulting end, and a completed over exchanges ends once more. A solo batter stays on strike. Run-outs add a team wicket and give the bowler no wicket credit.

## Local storage and source layout

Matches are stored separately in an app-private SQLite database. The archive index and the affected match records are committed in one transaction on a background platform queue. Home reads match summaries, and opening a scorecard replays that match. An existing v1 match is imported on first launch, using the import date for its history entry. Deletion and import markers persist across restarts. Android backup is disabled. Clearing app data or uninstalling removes the archive.

- `lib/domain/` contains immutable players, innings and events, the replay engine and lifecycle operations.
- `lib/state/` owns the visible match and serializes commits.
- `lib/data/` provides the storage interface and Android bridge.
- `lib/ui/` contains the scoring pad, entry sheets, match settings, ball log and scorecards.
- `test/` covers attribution, strike, dismissals, undo, team sizes, rematches, persisted replay, and the scoring UI.

## Check and package

```sh
flutter analyze --no-fatal-infos
flutter test
flutter build apk --debug
```

The installable development build is at `build/app/outputs/flutter-apk/app-debug.apk`. The included GitHub Actions workflow runs these checks and uploads that APK when run in a GitHub repository.

For a distributable release, create your Android signing keystore and create a private `android/key.properties` with `storeFile`, `storePassword`, `keyAlias` and `keyPassword`. Resolve a relative keystore path from the `android/` directory. Run `flutter build appbundle --release` to produce a signed Android App Bundle, or `flutter build apk --release` for a signed APK. Keep the keystore and password file outside version control.
