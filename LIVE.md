# Publish live scoreboards

Offline scoring, the directory, tournaments and stats work before Firebase is configured. A scorer can publish individual matches or tournaments. Anyone with the spectator URL can read the scores in a browser. Treat the URL as shareable, including player display names.

## Connect a Firebase project

1. Create a Firebase project on Spark. Create its default Realtime Database and register a Web app. Copy the Web API key and the exact regional database URL from Firebase. Enable **Authentication → Sign-in method → Anonymous**.
2. Install the Firebase CLI and sign in with the project owner account. From the QwikScorer project root run `firebase deploy --only database,hosting --project YOUR_PROJECT_ID`. This installs the bundled database rules and static viewer on the project's default Hosting site. Use a dedicated project because this deploy replaces that database's rules and Hosting release.
3. Open `https://YOUR_PROJECT_ID.web.app/__/firebase/init.json` and verify that its databaseURL matches the database used by the app. Use the default instance linked to this project.
4. Build and install the app with these public configuration values. Keep your existing Android signing key for an upgrade.

```sh
flutter build apk --release \
  --dart-define=FIREBASE_API_KEY=YOUR_WEB_API_KEY \
  --dart-define=FIREBASE_DATABASE_URL=https://YOUR_DATABASE_HOST \
  --dart-define=CREASE_VIEWER_URL=https://YOUR_PROJECT_ID.web.app
```

5. In a match, choose **Match options → Share live scoreboard**. In a tournament, use the share icon. Tap **Publish scoreboard**, wait for **Published**, then copy the spectator link. Open it in a second browser. Record a ball, undo it and check both innings views and player stats.
6. To keep a private cloud copy, choose **Also back up all matches and players privately** in the same sheet. The copy includes the archive index (profiles, tournament squads and fixtures) and versioned match JSON under `private/SCORER_UID`. A project administrator can export those records in Firebase Console. Automated cross-phone restore and scorer handoff are outside this release.

## Ownership and connection behavior

The scorer uses a device-local anonymous Firebase account only when enabling cloud features. The app stores its refresh credential in Android app-private storage with device backup disabled. Deleting app data loses the scorer's access to that anonymous identity. A project administrator retains access through Firebase. Spectator links contain a random 128-bit share ID and give read access to that scope. Root and collection listing are denied. Database rules authorize writes by the Firebase UID, independently of possession of the link.

SQLite is authoritative. Network errors never roll back scoring. A background worker inside the running app coalesces changes and retries after disconnection. Sharing choices persist. Opening the app republishes the current scores after it was closed offline. Spectators see the last published state while the scorer is offline. A shared tournament automatically includes subsequent fixtures. Deleting a match or tournament clears its published data on the next successful sync. Offline removals take effect online after that sync.

## Free-tier sizing

Count simultaneous viewing tabs and devices, including other connected clients. The Spark Realtime Database limits are 100 concurrent connections, 1 GB stored and 10 GB downloaded per month. Viewer traffic depends on update payloads, open tabs, match frequency, reconnections and protocol overhead. Most updates send only changed fields within a shared scope. A changed match sends its compact scorecard and changed aggregate stats. Whole ball logs are restricted to the optional private copy. Monitor actual concurrent connections and download bytes during a pilot.

[Realtime Database limits](https://firebase.google.com/docs/database/usage/limits) · [Database billing](https://firebase.google.com/docs/database/usage/billing) · [Firebase pricing](https://firebase.google.com/pricing)
