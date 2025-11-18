@echo off
REM Tic-Tac-Toe Multiplayer - Quick Start Script for Windows

echo 🎮 Tic-Tac-Toe Multiplayer - Quick Start
echo ========================================
echo.

REM Check if Node.js is installed
where node >nul 2>nul
if %ERRORLEVEL% NEQ 0 (
    echo ❌ Node.js is not installed. Please install Node.js first.
    echo    Download from: https://nodejs.org/
    pause
    exit /b 1
)

REM Check if Flutter is installed
where flutter >nul 2>nul
if %ERRORLEVEL% NEQ 0 (
    echo ❌ Flutter is not installed. Please install Flutter first.
    echo    Download from: https://flutter.dev/docs/get-started/install
    pause
    exit /b 1
)

echo ✅ Node.js is installed
echo ✅ Flutter is installed
echo.

REM Setup Backend
echo 📦 Setting up backend...
cd server

if not exist "node_modules" (
    echo    Installing backend dependencies...
    call npm install
) else (
    echo    ✅ Backend dependencies already installed
)

if not exist ".env" (
    echo    Creating .env file...
    copy .env.example .env
    echo    ⚠️  Please edit server\.env with your configuration
) else (
    echo    ✅ .env file exists
)

cd ..

REM Setup Flutter App
echo.
echo 📱 Setting up Flutter app...
cd flutter_app

echo    Getting Flutter dependencies...
call flutter pub get

cd ..

echo.
echo ✅ Setup complete!
echo.
echo 📋 Next steps:
echo.
echo 1. Configure backend:
echo    - Edit server\.env with your MongoDB URI and JWT secret
echo    - Start MongoDB if using local installation
echo.
echo 2. Start the backend server:
echo    cd server
echo    npm start
echo.
echo 3. Update Flutter app URLs (if needed):
echo    - Edit flutter_app\lib\services\api_service.dart
echo    - Edit flutter_app\lib\services\websocket_service.dart
echo    - Use 10.0.2.2 for Android emulator (default)
echo    - Use localhost for iOS simulator
echo    - Use your IP address for physical devices
echo.
echo 4. Run the Flutter app:
echo    cd flutter_app
echo    flutter run
echo.
echo 📖 For detailed instructions, see SETUP_GUIDE.md
echo.
pause
