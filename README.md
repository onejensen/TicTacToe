# 🎮 Tic-Tac-Toe Multiplayer

A real-time multiplayer Tic-Tac-Toe game built with Flutter and Node.js. Challenge your friends, play online, and enjoy smooth gameplay with synchronized timers and instant updates!

## ✨ Features

- 🔐 **User Authentication** - Secure registration and login with email verification
- 👥 **Find Players** - Search and invite other players to games
- ⚡ **Real-Time Gameplay** - WebSocket-powered instant updates
- ⏱️ **Synchronized Timers** - Both players see the same countdown
- 🔄 **Play Again** - Request rematches after games end
- 📱 **Cross-Platform** - Works on Windows, macOS, Linux, Android, and iOS

## 🔥 Firebase Migration (Nuevo)

La app ahora soporta **Firebase** como alternativa al backend Node.js/MongoDB. Esto permite que los reviewers no necesiten instalar nada - solo la app funcionará directamente.

📖 **Ver [FIREBASE_SETUP.md](./FIREBASE_SETUP.md) para instrucciones completas de configuración.**

### Ventajas de Firebase:
- ✅ No requiere instalar Node.js ni MongoDB
- ✅ Funciona directamente desde la app
- ✅ Base de datos en la nube (accesible desde cualquier lugar)
- ✅ Autenticación integrada
- ✅ Tiempo real con Firestore listeners

### Estado de la Migración:
- ✅ Firebase configurado en Flutter
- ✅ Servicios de Firebase creados
- ⏳ Migración gradual en progreso (backend antiguo sigue funcionando)

## 📋 Prerequisitess

Before you start, make sure you have these installed:

### For All Platforms
- **Node.js** (version 18 or higher) - [Download here](https://nodejs.org/) - *Solo necesario si usas el backend antiguo*
- **MongoDB** - [Download here](https://www.mongodb.com/try/download/community) - *Solo necesario si usas el backend antiguo*
- **Flutter** (version 3.24 or higher) - [Installation guide](https://docs.flutter.dev/get-started/install)

### For Mobile Development
- **Android Studio** (for Android) - [Download here](https://developer.android.com/studio)
- **Xcode** (for iOS, macOS only) - Available on the Mac App Store

### Quick Check
You can verify your installations by running:
```bash
node --version    # Should show v18.x.x or higher
mongod --version  # Should show MongoDB version
flutter --version # Should show Flutter 3.24.x or higher
```

## 🚀 Getting Started

### Step 1: Clone the Repository

```bash
git clone https://gitea.kood.tech/juanjosecollgarcia/multiplayer
cd join-the-fun
```

### Step 2: Set Up the Backend

1. Navigate to the server directory:
   ```bash
   cd server
   ```

2. Install dependencies:
   ```bash
   npm install
   ```

3. Create a `.env` file in the `server` directory:
   ```bash
   # On Windows (PowerShell)
   New-Item .env
   
   # On macOS/Linux
   touch .env
   ```

4. Add the following configuration to your `.env` file:
   ```env
   PORT=3000
   MONGODB_URI=mongodb://localhost:27017/tictactoe
   JWT_SECRET=your-super-secret-jwt-key-change-this-in-production
   APP_BASE_URL=http://localhost:3000
   
   # Optional: Email configuration (for email verification)
   # If you don't set these, verification links will be printed in the console
   SMTP_HOST=smtp.gmail.com
   SMTP_PORT=587
   SMTP_USER=your-email@gmail.com
   SMTP_PASS=your-app-password
   EMAIL_FROM=your-email@gmail.com
   ```

   > 💡 **Tip**: For development, you can skip the SMTP settings. The backend will print verification links in the console instead of sending emails.

5. Start MongoDB:
   ```bash
   # On macOS/Linux
   mongod
   
   # On Windows
   # MongoDB usually runs as a service, or you can start it from MongoDB Compass
   ```

6. Start the backend server:
   ```bash
   npm start
   # Or for development with auto-reload:
   npm run dev
   ```

   You should see: `🚀 Server running on port 3000` and `✅ Connected to MongoDB`

### Step 3: Set Up the Flutter App

1. Navigate to the Flutter app directory:
   ```bash
   cd ../flutter_app
   ```

2. Install Flutter dependencies:
   ```bash
   flutter pub get
   ```

## 🖥️ Running on PC (Windows, macOS, Linux)

### Option 1: Run in Chrome (Easiest for Testing)

```bash
cd flutter_app
flutter run -d chrome
```

This will open the game in your default Chrome browser. Perfect for quick testing!

### Option 2: Run as Desktop App

**Windows:**
```bash
cd flutter_app
flutter run -d windows
```

**macOS:**
```bash
cd flutter_app
flutter run -d macos
```

**Linux:**
```bash
cd flutter_app
flutter run -d linux
```

> ⚠️ **Note**: Make sure your backend server is running on `http://localhost:3000` before starting the Flutter app!

## 📱 Running on Mobile

### Android

1. **Enable Developer Options** on your Android device:
   - Go to Settings → About Phone
   - Tap "Build Number" 7 times
   - Go back to Settings → Developer Options
   - Enable "USB Debugging"

2. **Connect your device** via USB, or start an emulator from Android Studio

3. **Check connected devices**:
   ```bash
   flutter devices
   ```

4. **Run the app**:
   ```bash
   cd flutter_app
   flutter run
   ```

   Flutter will automatically detect your device or emulator.

> 💡 **Tip**: If you're testing on a physical device, make sure your phone and computer are on the same Wi-Fi network, and update the `baseUrl` in `flutter_app/lib/services/api_service.dart` to use your computer's local IP address instead of `localhost`.

### iOS (macOS only)

1. **Open Xcode** and accept the license agreement if prompted

2. **Install CocoaPods dependencies**:
   ```bash
   cd flutter_app/ios
   pod install
   cd ../..
   ```

3. **Connect your iPhone** or start the iOS Simulator:
   ```bash
   open -a Simulator
   ```

4. **Run the app**:
   ```bash
   cd flutter_app
   flutter run
   ```

> ⚠️ **Note**: For iOS, you'll need a Mac and an Apple Developer account (free account works for development).

## 🎯 How to Play

1. **Register an Account**
   - Open the app and tap "Register"
   - Enter your username, email, and password
   - Check your email (or the backend console) for the verification link
   - Click the verification link to activate your account

2. **Login**
   - Enter your email/username and password
   - You'll be taken to the game lobby

3. **Find Players**
   - Tap the "Find Players" tab
   - Search for other players by username
   - Send an invitation to start a game

4. **Accept Invitations**
   - Check the "Invitations" tab for incoming game requests
   - Tap "Accept" to start playing

5. **Play the Game**
   - Take turns placing X's and O's
   - The timer counts down for both players
   - Win by getting three in a row!

6. **Play Again**
   - After a game ends, tap "Request Restart"
   - Your opponent can accept or decline
   - If accepted, a fresh game starts automatically

## 🏗️ Project Structure

```
join-the-fun/
├── flutter_app/          # Flutter frontend application
│   ├── lib/
│   │   ├── models/       # Data models (User, Game, etc.)
│   │   ├── screens/     # UI screens
│   │   ├── services/    # API and WebSocket services
│   │   └── utils/       # Utility functions
│   └── pubspec.yaml     # Flutter dependencies
│
├── server/              # Node.js backend server
│   ├── src/
│   │   ├── controllers/ # Request handlers
│   │   ├── models/      # MongoDB schemas
│   │   ├── routes/      # API routes
│   │   ├── websocket/   # WebSocket handlers
│   │   └── server.js    # Main server file
│   └── package.json     # Node.js dependencies
│
└── README.md            # This file!
```

## 🔧 Troubleshooting

### Backend Issues

**"Cannot connect to MongoDB"**
- Make sure MongoDB is running: `mongod` or check MongoDB Compass
- Verify your `MONGODB_URI` in the `.env` file is correct
- On Windows, MongoDB might be running as a service - check Services

**"Port 3000 already in use"**
- Change the `PORT` in your `.env` file to another port (e.g., `3001`)
- Update the `baseUrl` in `flutter_app/lib/services/api_service.dart` to match

**"JWT_SECRET is not defined"**
- Make sure you created the `.env` file in the `server` directory
- Add `JWT_SECRET=any-random-string-here` to your `.env` file

### Flutter Issues

**"No devices found"**
- For Android: Enable USB debugging and connect your device
- For iOS: Make sure Xcode is installed and you've accepted the license
- Run `flutter doctor` to check for issues

**"Failed to fetch" or connection errors**
- Make sure the backend server is running (`npm start` in the `server` directory)
- Check that the `baseUrl` in `api_service.dart` matches your backend port
- For mobile devices, use your computer's IP address instead of `localhost`

**"Package not found" errors**
- Run `flutter pub get` in the `flutter_app` directory
- Try `flutter clean` and then `flutter pub get` again

### Game Issues

**"Not authenticated" error**
- Make sure you're logged in
- Try logging out and logging back in
- Check that your JWT token is valid (it expires after some time)

**Timer not syncing between players**
- Make sure both players are connected to the game
- Check the backend console for WebSocket connection messages
- Try refreshing the game screen

**Game board not resetting after restart**
- This is a known issue that should be fixed, but if it persists:
  - Both players should leave and rejoin the game
  - Or restart the backend server

## 🛠️ Development Tips

- **Hot Reload**: Press `r` in the terminal while the Flutter app is running to hot reload
- **Hot Restart**: Press `R` for a full restart
- **Backend Auto-Reload**: Use `npm run dev` instead of `npm start` for automatic restarts on code changes
- **View Logs**: Check both the Flutter console and the backend terminal for helpful debug messages

## 📦 Building for Production

### Web
```bash
cd flutter_app
flutter build web --release
```

The built files will be in `flutter_app/build/web/`

### Android APK
```bash
cd flutter_app
flutter build apk --release
```

The APK will be in `flutter_app/build/app/outputs/flutter-apk/app-release.apk`

### iOS
```bash
cd flutter_app
flutter build ios --release
```

Then open `flutter_app/ios/Runner.xcworkspace` in Xcode to archive and distribute.

## 🤝 Contributing

Found a bug or have a feature idea? Feel free to open an issue or submit a pull request!

## 📄 License

This project is open source and available under the MIT License.

---

**Happy Gaming! 🎉**

If you run into any issues not covered here, check the console logs for both the backend and Flutter app - they usually contain helpful error messages that can point you in the right direction.
