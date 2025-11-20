#!/bin/bash

echo "🔥 Verificando configuración de Firebase..."
echo ""

# Colores
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Verificar archivo de Android
ANDROID_CONFIG="flutter_app/android/app/google-services.json"
if [ -f "$ANDROID_CONFIG" ]; then
    echo -e "${GREEN}✅ google-services.json encontrado${NC}"
else
    echo -e "${RED}❌ google-services.json NO encontrado${NC}"
    echo "   Ubicación esperada: $ANDROID_CONFIG"
fi

# Verificar archivo de iOS
IOS_CONFIG="flutter_app/ios/Runner/GoogleService-Info.plist"
if [ -f "$IOS_CONFIG" ]; then
    echo -e "${GREEN}✅ GoogleService-Info.plist encontrado${NC}"
else
    echo -e "${YELLOW}⚠️  GoogleService-Info.plist NO encontrado (solo necesario para iOS)${NC}"
fi

echo ""
echo "📋 Próximos pasos:"
echo "1. Ve a https://console.firebase.google.com/"
echo "2. Crea un proyecto o selecciona uno existente"
echo "3. Agrega una app Android con package name: com.example.tictactoe_multiplayer"
echo "4. Descarga google-services.json y colócalo en: flutter_app/android/app/"
echo "5. Habilita Authentication (Email/Password) en Firebase Console"
echo "6. Crea una base de datos Firestore en modo test"
echo ""
echo "📖 Para más detalles, ver: FIREBASE_SETUP.md"

