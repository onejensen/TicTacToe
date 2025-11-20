# 🔥 Configuración de Firebase

Esta guía te ayudará a configurar Firebase para la aplicación Tic-Tac-Toe Multiplayer.

## 📋 Pasos de Configuración

### 1. Crear Proyecto en Firebase Console

1. Ve a [Firebase Console](https://console.firebase.google.com/)
2. Haz clic en "Add project" o selecciona un proyecto existente
3. Sigue los pasos para crear/configurar el proyecto

### 2. Configurar Android

1. En Firebase Console, ve a **Project Settings** (⚙️)
2. En la pestaña **General**, busca "Your apps"
3. Haz clic en el ícono de Android
4. Ingresa el **Package name**: `com.example.tictactoe_multiplayer`
5. Descarga el archivo `google-services.json`
6. Coloca el archivo en: `flutter_app/android/app/google-services.json`

### 3. Configurar iOS (opcional, solo si desarrollas para iOS)

1. En Firebase Console, agrega una app iOS
2. Ingresa el **Bundle ID** (puedes encontrarlo en `flutter_app/ios/Runner.xcodeproj`)
3. Descarga el archivo `GoogleService-Info.plist`
4. Coloca el archivo en: `flutter_app/ios/Runner/GoogleService-Info.plist`

### 4. Habilitar Authentication en Firebase

1. En Firebase Console, ve a **Authentication**
2. Haz clic en **Get started**
3. Habilita **Email/Password** como método de autenticación

### 5. Configurar Firestore Database

1. En Firebase Console, ve a **Firestore Database**
2. Haz clic en **Create database**
3. Selecciona **Start in test mode** (para desarrollo)
4. Elige una ubicación para tu base de datos
5. Haz clic en **Enable**

### 6. Configurar Reglas de Seguridad de Firestore

Para desarrollo, puedes usar estas reglas básicas (en **Firestore Database > Rules**):

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    // Usuarios: solo lectura pública, escritura solo del propio usuario
    match /users/{userId} {
      allow read: if true;
      allow write: if request.auth != null && request.auth.uid == userId;
    }
    
    // Invitaciones: lectura/escritura solo para usuarios autenticados
    match /gameInvites/{inviteId} {
      allow read, write: if request.auth != null;
    }
    
    // Partidas: lectura/escritura solo para los jugadores
    match /games/{gameId} {
      allow read, write: if request.auth != null && 
        (resource.data.player1.id == request.auth.uid || 
         resource.data.player2.id == request.auth.uid);
    }
  }
}
```

⚠️ **IMPORTANTE**: Estas reglas son para desarrollo. Para producción, deberás hacerlas más restrictivas.

### 7. Instalar Dependencias

```bash
cd flutter_app
flutter pub get
```

### 8. Verificar Configuración

Ejecuta la app:

```bash
flutter run
```

Si todo está bien configurado, deberías ver en la consola:
```
✅ Firebase initialized
```

## 🔄 Migración Gradual

La app está configurada para funcionar con **ambos sistemas** (backend Node.js y Firebase) en paralelo. Esto permite una migración gradual:

1. **Fase 1** (Actual): Backend Node.js + MongoDB
2. **Fase 2**: Firebase configurado pero no usado
3. **Fase 3**: Migrar funcionalidad por funcionalidad a Firebase
4. **Fase 4**: Eliminar código del backend antiguo

## 📝 Notas Importantes

- Los archivos `google-services.json` y `GoogleService-Info.plist` **NO** deben estar en el repositorio (agrega a `.gitignore`)
- Cada desarrollador debe descargar sus propios archivos de configuración desde Firebase Console
- Para producción, configura reglas de seguridad más estrictas en Firestore

## 🆘 Solución de Problemas

### Error: "FirebaseApp not initialized"
- Verifica que los archivos de configuración estén en las ubicaciones correctas
- Asegúrate de haber ejecutado `flutter pub get`
- Verifica que el package name en Firebase coincida con el de tu app

### Error: "MissingPluginException"
- Ejecuta `flutter clean` y luego `flutter pub get`
- Para Android: `cd android && ./gradlew clean`
- Para iOS: `cd ios && pod install`

### Error de autenticación
- Verifica que Email/Password esté habilitado en Firebase Console
- Verifica las reglas de seguridad de Firestore

