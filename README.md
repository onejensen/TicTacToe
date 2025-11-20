# 🎮 Tic-Tac-Toe Multiplayer — Firebase Edition

The entire stack now runs on **Flutter + Firebase**. There is **no Node.js server** to start and **no MongoDB** to install—every invite, game, restart request, and timer is handled through Firebase Authentication + Cloud Firestore so reviewers only need to run the Flutter app.

## ✨ Highlights

- 🔐 Firebase Auth handles signup/login/reset (email & password).
- ☁️ Cloud Firestore stores users, invites, games, and timers.
- ⚡ Real-time gameplay via Firestore snapshot listeners.
- ⏱️ Server timestamps keep both players’ countdowns in sync.
- 🔄 Restart & abandon flows propagate through lobby and board.
- 📱 Works on Android, iOS, Web, Windows, macOS, Linux via Flutter.

## ☁️ Firebase First

| Capabilities | Where They Live |
| --- | --- |
| Users / login / reset | Firebase Authentication |
| Invitations | `gameInvites` collection |
| Games (board, moves, timers) | `games/{gameId}` documents |
| Restarts / abandon notices | Fields within each game document |
| Timers | `timeRemaining` + `currentPlayerStartTime` with server timestamps |

📖 See [`FIREBASE_SETUP.md`](./FIREBASE_SETUP.md) for the full configuration and [`FIREBASE_QUICK_START.md`](./FIREBASE_QUICK_START.md) for the reviewer checklist.

## 📋 Requirements

- Flutter 3.24 or newer
- Android Studio and/or Xcode (optional, for mobile builds)

> Node.js & MongoDB are **not** required anymore, unless you intentionally switch back to the legacy REST backend.

## 🚀 Getting Started

### Step 1: Clone the Repository

```bash
git clone https://gitea.kood.tech/juanjosecollgarcia/multiplayer
cd multiplayer
```

### Step 2: Configure Firebase (one time)

Follow the steps in [☁️ Firebase Setup](#️-firebase-setup) or the quick checklist in `FIREBASE_QUICK_START.md`.

### Step 3: Install Flutter dependencies

1. Navigate to the Flutter app directory:
   ```bash
   cd flutter_app
   ```

2. Install Flutter dependencies:
   ```bash
   flutter pub get
   ```

## 🖥️ Running on Desktop & Web

```bash
cd flutter_app
flutter run -d chrome      # Web (fastest feedback loop)
flutter run -d windows     # Windows desktop
flutter run -d macos       # macOS desktop
flutter run -d linux       # Linux desktop
```

> No backend URL required—everything goes through Firebase.

## 📱 Running on Mobile

### Android

1. Enable Developer Options → USB Debugging (or start an emulator).
2. Connect your device.
3. Verify with `flutter devices`.
4. `flutter run -d <deviceId>`

### iOS (macOS only)

1. `cd flutter_app/ios && pod install && cd ..`
2. Start the iOS Simulator (`open -a Simulator`) or plug in your iPhone.
3. `flutter run -d <deviceId>`

> For physical devices, make sure they stay online so Firestore listeners keep receiving updates.

> ⚠️ **Note**: For iOS, you'll need a Mac and an Apple Developer account (free account works for development).

## 🎯 Gameplay in a Nutshell

1. **Register / Log in** – Firebase Auth handles this for you.
2. **Search & Invite** – Use the lobby search to send an invite (`gameInvites`).
3. **Accept** – The invitee taps “Accept” and a `games/{gameId}` document is created.
4. **Play** – Moves update the shared Firestore doc; both clients see the board instantly.
5. **Timers** – Each turn stores `currentPlayerStartTime`; clients derive countdown from server time.
6. **Restart / Abandon** – Requests are saved inside the game doc and fan out to all listeners (Home + Game).

## 🏗️ Project Structure

```
multiplayer/
├── flutter_app/
│   ├── lib/
│   │   ├── screens/
│   │   ├── services/
│   │   │   ├── firebase_service.dart
│   │   │   └── hybrid_service.dart
│   │   ├── models/
│   │   └── utils/
│   ├── android/ios/macos/windows/web/   # Firebase configs per platform
│   └── pubspec.yaml
├── FIREBASE_SETUP.md
├── FIREBASE_QUICK_START.md
├── MIGRATION_STATUS.md
└── README.md
```

## 🔧 Troubleshooting

| Issue | Fix |
| --- | --- |
| “Firebase options cannot be null” | Confirm `firebase_options.dart` plus platform config files exist. |
| Timers desync between devices | Ensure both devices are on Firebase mode and have network access; timers rely on server timestamps. |
| Invites don’t appear | Verify Firestore security rules and that you’re authenticated; `gameInvites` listener only runs for logged-in users. |
| Restart dialog never shows | Keep both apps in foreground; HomeScreen listens for restart requests too. |
| “Not authenticated” | Log out/in or clear the app; check Firebase Auth email/password is enabled. |

## 🛠️ Development Tips

- `flutter run -d chrome` for fastest iteration.
- `flutter clean && flutter pub get` resolves dependency hiccups.
- Document new Firestore collections/fields in `MIGRATION_STATUS.md`.
- Use `flutter build web/apk/ios` when preparing releases—Firebase configs are bundled automatically.

## 📦 Building Artifacts

```bash
cd flutter_app
flutter build web --release
flutter build apk --release
flutter build ios --release   # open Runner.xcworkspace in Xcode to archive
```
