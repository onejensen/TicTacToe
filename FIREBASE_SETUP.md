# 🔥 Firebase Setup Guide

Complete guide to setting up Firebase for the Tic-Tac-Toe Multiplayer app. This guide covers all platforms (Android, iOS, Web) and includes detailed explanations of each step.

## 📋 Prerequisites

Before you begin, make sure you have:

- A Google account (to access Firebase Console)
- Flutter 3.24 or higher installed
- Android Studio (for Android development)
- Xcode (for iOS development, macOS only)

## 🎯 Overview

This app uses:
- **Firebase Authentication** - For user signup, login, and password reset
- **Cloud Firestore** - For storing users, game invitations, and game state
- **Real-time Listeners** - For instant updates across all connected clients

No Node.js server or MongoDB is required!

## 📱 Step-by-Step Setup

### Step 1: Create Firebase Project

1. Go to [Firebase Console](https://console.firebase.google.com/)
2. Click **"Add project"** (or **"Create a project"**)
3. Enter project name: `tictactoe-multiplayer` (or any name you prefer)
4. **Optional**: Disable Google Analytics for development (you can enable it later)
5. Click **"Create project"**
6. Wait for the project to be created, then click **"Continue"**

### Step 2: Add Android App

1. On the project overview page, click the **Android** 📱 icon
2. Fill in the app registration form:
   - **Android package name**: `com.example.tictactoe_multiplayer`
     > ⚠️ **Important**: This must match the package name in `flutter_app/android/app/build.gradle.kts`
   - **App nickname** (optional): `TicTacToe Multiplayer`
   - **Debug signing certificate SHA-1** (optional): Leave empty for now
3. Click **"Register app"**
4. **Download** the `google-services.json` file
5. **Place the file** in: `flutter_app/android/app/google-services.json`
   > Make sure the file is directly in the `app/` folder, not in a subfolder
6. Click **"Next"** → **"Next"** → **"Continue to console"**

### Step 3: Add iOS App (Optional - Only if developing for iOS)

1. On the project overview page, click the **iOS** 🍎 icon
2. Fill in the app registration form:
   - **iOS bundle ID**: `com.example.tictactoeMultiplayer`
     > ⚠️ **Important**: This must match the bundle identifier in `flutter_app/ios/Runner.xcodeproj`
   - **App nickname** (optional): `TicTacToe Multiplayer`
   - **App Store ID** (optional): Leave empty
3. Click **"Register app"**
4. **Download** the `GoogleService-Info.plist` file
5. **Place the file** in: `flutter_app/ios/Runner/GoogleService-Info.plist`
6. Open `flutter_app/ios/Runner.xcodeproj` in Xcode
7. Right-click on `Runner` in the project navigator → **"Add Files to Runner"**
8. Select `GoogleService-Info.plist` and make sure **"Copy items if needed"** is checked
9. Click **"Add"**

### Step 4: Enable Authentication

1. In Firebase Console, go to **Authentication** in the left sidebar
2. Click **"Get started"**
3. Go to the **"Sign-in method"** tab
4. Click on **"Email/Password"**
5. **Enable** the first toggle (Email/Password provider)
6. **Optional**: Enable "Email link (passwordless sign-in)" if you want passwordless authentication
7. Click **"Save"**

### Step 5: Create Firestore Database

1. In Firebase Console, go to **Firestore Database** in the left sidebar
2. Click **"Create database"**
3. Select **"Start in test mode"**
   > ⚠️ **Security Note**: Test mode allows read/write access for 30 days. For production, you must configure security rules (see Step 6).
4. Choose a **location** for your database:
   - Select the region closest to your users
   - This cannot be changed later, so choose carefully
5. Click **"Enable"**
6. Wait for the database to be created (this may take a minute)

### Step 6: Configure Firestore Security Rules

1. In Firestore Database, go to the **"Rules"** tab
2. Replace the default rules with these:

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    // Users: public read (for user search), write only by the user themselves
    match /users/{userId} {
      allow read: if true;
      allow write: if request.auth != null && request.auth.uid == userId;
    }
    
    // Game Invitations: read/write only for authenticated users
    match /gameInvites/{inviteId} {
      allow read, write: if request.auth != null;
    }
    
    // Games: read/write only for the players in the game
    match /games/{gameId} {
      allow read, write: if request.auth != null && 
        (resource.data.player1.id == request.auth.uid || 
         resource.data.player2.id == request.auth.uid);
    }
  }
}
```

3. Click **"Publish"** to save the rules

#### Rule Explanations

- **Users collection**: Anyone can read (needed for user search), but only the user themselves can write their own data
- **Game Invites collection**: Only authenticated users can read/write invitations
- **Games collection**: Only the two players in a game can read/write that game's data

### Step 7: Verify Configuration

Run the verification script to check if everything is set up correctly:

```bash
./check_firebase_setup.sh
```

Expected output:
```
✅ google-services.json found
✅ GoogleService-Info.plist found (or ⚠️ if iOS not configured)
```

### Step 8: Install Flutter Dependencies

1. Navigate to the Flutter app directory:
   ```bash
   cd flutter_app
   ```

2. Install dependencies:
   ```bash
   flutter pub get
   ```

### Step 9: Test Firebase Connection

1. Run the app:
   ```bash
   flutter run
   ```

2. Check the console output. You should see:
   ```
   ✅ Firebase initialized
   ```

3. Try registering a new user:
   - Open the app
   - Tap "Register"
   - Enter username, email, and password
   - Check Firebase Console → Authentication → Users to see the new user

## ✅ Verification Checklist

- [ ] Firebase project created
- [ ] Android app registered and `google-services.json` downloaded
- [ ] iOS app registered and `GoogleService-Info.plist` downloaded (if developing for iOS)
- [ ] Authentication enabled (Email/Password)
- [ ] Firestore database created
- [ ] Security rules configured and published
- [ ] `flutter pub get` executed successfully
- [ ] App runs without Firebase errors
- [ ] Can register a new user
- [ ] Can log in with registered user

## 🔧 Platform-Specific Notes

### Android

- The `google-services.json` file is automatically processed by the Google Services Gradle plugin
- Make sure `com.google.gms.google-services` plugin is applied in `build.gradle.kts`
- Package name must match exactly between Firebase Console and `build.gradle.kts`

### iOS

- The `GoogleService-Info.plist` must be added to Xcode project (not just copied to the folder)
- Make sure the bundle identifier matches between Firebase Console and Xcode project
- For physical devices, you may need to configure code signing in Xcode

### Web

- Web requires additional configuration (not covered in this guide)
- For now, the app is primarily tested on Android/iOS
- Web support can be added later by configuring Firebase Web SDK

## 🆘 Troubleshooting

### "google-services.json not found"

**Symptoms**: App crashes on startup with Firebase initialization error

**Solutions**:
1. Verify the file is at `flutter_app/android/app/google-services.json`
2. Check the package name matches: `com.example.tictactoe_multiplayer`
3. Run `flutter clean` and then `flutter pub get`
4. Rebuild the app: `flutter run`

### "FirebaseApp not initialized"

**Symptoms**: Firebase methods fail with "Firebase not initialized" error

**Solutions**:
1. Check that `google-services.json` exists and is in the correct location
2. Verify `Firebase.initializeApp()` is called in `main.dart`
3. Make sure `flutter pub get` was run after adding Firebase dependencies
4. Try `flutter clean && flutter pub get && flutter run`

### "Permission denied" in Firestore

**Symptoms**: Can't read/write to Firestore collections

**Solutions**:
1. Check Firestore security rules are published
2. Verify the user is authenticated (check Firebase Console → Authentication)
3. Make sure the rules match the expected structure (see Step 6)
4. Check the console for specific rule violations

### "Email/Password not enabled"

**Symptoms**: Registration/login fails with authentication error

**Solutions**:
1. Go to Firebase Console → Authentication → Sign-in method
2. Verify "Email/Password" is enabled (first toggle)
3. Click "Save" if you just enabled it
4. Try registering/logging in again

### Invites not appearing

**Symptoms**: Sent invitations don't show up on the recipient's device

**Solutions**:
1. Verify both users are logged in
2. Check Firestore Console → `gameInvites` collection to see if invites are being created
3. Verify Firestore security rules allow read access to `gameInvites`
4. Check the console logs for any Firestore errors
5. Make sure both devices have internet connection

### Timers not synchronized

**Symptoms**: Each player sees different timer values

**Solutions**:
1. Verify both devices have internet connection
2. Check that `currentPlayerStartTime` is being set in Firestore
3. Make sure both clients are using Firebase (check `hybrid_service.dart`)
4. Verify Firestore rules allow reading `games` collection

## 📚 Additional Resources

- [Firebase Documentation](https://firebase.google.com/docs)
- [FlutterFire Documentation](https://firebase.flutter.dev/)
- [Firestore Security Rules](https://firebase.google.com/docs/firestore/security/get-started)
- [Firebase Console](https://console.firebase.google.com/)

## 🎯 Next Steps

Once Firebase is set up:

1. **Test the app**: Register users, send invites, play games
2. **Monitor usage**: Check Firebase Console for active users and database usage
3. **Set up production rules**: Update Firestore security rules for production
4. **Configure billing** (if needed): Firebase has a generous free tier, but monitor usage

## 💡 Tips

- **Development vs Production**: Use test mode for development, but always configure proper security rules before going to production
- **Backup**: Firestore data is automatically backed up, but you can export data from Firebase Console
- **Monitoring**: Use Firebase Console → Firestore → Usage to monitor read/write operations
- **Costs**: Firebase free tier is generous for development. Monitor usage in Firebase Console → Usage and billing

---

**Need help?** Check the troubleshooting section above or refer to the [Firebase Documentation](https://firebase.google.com/docs).

