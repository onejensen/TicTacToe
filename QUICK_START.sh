#!/bin/bash

# Tic-Tac-Toe Multiplayer - Quick Start Script
# This script helps you set up and run the project quickly

echo "🎮 Tic-Tac-Toe Multiplayer - Quick Start"
echo "========================================"
echo ""

# Check if Node.js is installed
if ! command -v node &> /dev/null; then
    echo "❌ Node.js is not installed. Please install Node.js first."
    echo "   Download from: https://nodejs.org/"
    exit 1
fi

# Check if Flutter is installed
if ! command -v flutter &> /dev/null; then
    echo "❌ Flutter is not installed. Please install Flutter first."
    echo "   Download from: https://flutter.dev/docs/get-started/install"
    exit 1
fi

echo "✅ Node.js version: $(node --version)"
echo "✅ Flutter version: $(flutter --version | head -n 1)"
echo ""

# Setup Backend
echo "📦 Setting up backend..."
cd server

if [ ! -d "node_modules" ]; then
    echo "   Installing backend dependencies..."
    npm install
else
    echo "   ✅ Backend dependencies already installed"
fi

if [ ! -f ".env" ]; then
    echo "   Creating .env file..."
    cp .env.example .env
    echo "   ⚠️  Please edit server/.env with your configuration"
else
    echo "   ✅ .env file exists"
fi

cd ..

# Setup Flutter App
echo ""
echo "📱 Setting up Flutter app..."
cd flutter_app

echo "   Getting Flutter dependencies..."
flutter pub get

cd ..

echo ""
echo "✅ Setup complete!"
echo ""
echo "📋 Next steps:"
echo ""
echo "1. Configure backend:"
echo "   - Edit server/.env with your MongoDB URI and JWT secret"
echo "   - Start MongoDB if using local installation"
echo ""
echo "2. Start the backend server:"
echo "   cd server"
echo "   npm start"
echo ""
echo "3. Update Flutter app URLs (if needed):"
echo "   - Edit flutter_app/lib/services/api_service.dart"
echo "   - Edit flutter_app/lib/services/websocket_service.dart"
echo "   - Use 10.0.2.2 for Android emulator (default)"
echo "   - Use localhost for iOS simulator"
echo "   - Use your IP address for physical devices"
echo ""
echo "4. Run the Flutter app:"
echo "   cd flutter_app"
echo "   flutter run"
echo ""
echo "📖 For detailed instructions, see SETUP_GUIDE.md"
echo ""
