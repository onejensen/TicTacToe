# 🚀 Firebase Quick Start Guide

Follow these steps to set up Firebase in 5 minutes:

## Step 1: Create/Select Project in Firebase

1. Go to [Firebase Console](https://console.firebase.google.com/)
2. If you don't have a project:
   - Click **"Add project"** or **"Create a project"**
   - Enter a name (e.g., "tictactoe-multiplayer")
   - Disable Google Analytics (optional, for development)
   - Click **"Create project"**
3. If you already have a project, select it

## Step 2: Add Android App

1. On the project homepage, click the **Android** 📱 icon
2. Enter these details:
   - **Android package name**: `com.example.tictactoe_multiplayer`
   - **App nickname** (optional): TicTacToe Multiplayer
   - **Debug signing certificate SHA-1** (optional, leave empty for now)
3. Click **"Register app"**
4. **Download** the `google-services.json` file
5. **Place the file** in: `flutter_app/android/app/google-services.json`

## Step 3: Enable Authentication

1. In the left sidebar, go to **Authentication**
2. Click **"Get started"**
3. Go to the **"Sign-in method"** tab
4. Click on **"Email/Password"**
5. **Enable** "Email/Password" (the first toggle)
6. Click **"Save"**

## Step 4: Create Firestore Database

1. In the left sidebar, go to **Firestore Database**
2. Click **"Create database"**
3. Select **"Start in test mode"**
   - ⚠️ This allows read/write for 30 days. For production, you'll need stricter rules.
4. Choose a **location** (choose the one closest to you)
5. Click **"Enable"**

## Step 5: Configure Security Rules (Optional but Recommended)

1. In Firestore Database, go to the **"Rules"** tab
2. Replace the rules with these (copy and paste):

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    // Users: public read, write only by the user themselves
    match /users/{userId} {
      allow read: if true;
      allow write: if request.auth != null && request.auth.uid == userId;
    }
    
    // Invitations: read/write only for authenticated users
    match /gameInvites/{inviteId} {
      allow read, write: if request.auth != null;
    }
    
    // Games: read/write only for the players
    match /games/{gameId} {
      allow read, write: if request.auth != null && 
        (resource.data.player1.id == request.auth.uid || 
         resource.data.player2.id == request.auth.uid);
    }
  }
}
```

3. Click **"Publish"**

## Step 6: Verify Configuration

Run the verification script:

```bash
./check_firebase_setup.sh
```

You should see:
```
✅ google-services.json found
```

## Step 7: Test Firebase

1. Install dependencies (if you haven't already):
   ```bash
   cd flutter_app
   flutter pub get
   ```

2. Run the app:
   ```bash
   flutter run
   ```

3. In the console you should see:
   ```
   ✅ Firebase initialized
   ```

## ✅ All Set!

Firebase is configured. The app is already using Firebase by default (see `hybrid_service.dart`).

You can now:
1. **Test authentication** by registering a new user
2. **Send game invitations** to other players
3. **Play games** with real-time synchronization

## 🆘 Common Issues

### Error: "google-services.json not found"
- Verify the file is in `flutter_app/android/app/google-services.json`
- Verify the package name matches: `com.example.tictactoe_multiplayer`

### Error: "FirebaseApp not initialized"
- Verify you've run `flutter pub get`
- Verify the `google-services.json` file is in the correct location
- Run `flutter clean` and then `flutter pub get`

### Authentication error
- Verify Email/Password is enabled in Firebase Console
- Verify Firestore security rules are published

### Invites not showing
- Make sure both users are logged in
- Check Firestore security rules allow read access to `gameInvites`
- Verify the app is using Firebase (check `hybrid_service.dart` has `useFirebase = true`)
