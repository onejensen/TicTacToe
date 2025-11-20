# 🚀 Firebase Quick Start - Configuración Rápida

Sigue estos pasos para configurar Firebase en 5 minutos:

## Paso 1: Crear/Seleccionar Proyecto en Firebase

1. Ve a [Firebase Console](https://console.firebase.google.com/)
2. Si no tienes proyecto:
   - Haz clic en **"Add project"** o **"Crear un proyecto"**
   - Ingresa un nombre (ej: "tictactoe-multiplayer")
   - Desactiva Google Analytics (opcional, para desarrollo)
   - Haz clic en **"Create project"**
3. Si ya tienes proyecto, selecciónalo

## Paso 2: Agregar App Android

1. En la página principal del proyecto, haz clic en el ícono de **Android** 📱
2. Ingresa estos datos:
   - **Android package name**: `com.example.tictactoe_multiplayer`
   - **App nickname** (opcional): TicTacToe Multiplayer
   - **Debug signing certificate SHA-1** (opcional, déjalo vacío por ahora)
3. Haz clic en **"Register app"**
4. **Descarga** el archivo `google-services.json`
5. **Coloca el archivo** en: `flutter_app/android/app/google-services.json`

## Paso 3: Habilitar Authentication

1. En el menú lateral, ve a **Authentication** (o **Autenticación**)
2. Haz clic en **"Get started"** o **"Comenzar"**
3. Ve a la pestaña **"Sign-in method"** o **"Métodos de acceso"**
4. Haz clic en **"Email/Password"**
5. **Activa** "Email/Password" (el primer toggle)
6. Haz clic en **"Save"** o **"Guardar"**

## Paso 4: Crear Base de Datos Firestore

1. En el menú lateral, ve a **Firestore Database** (o **Base de datos Firestore**)
2. Haz clic en **"Create database"** o **"Crear base de datos"**
3. Selecciona **"Start in test mode"** (modo de prueba)
   - ⚠️ Esto permite lectura/escritura durante 30 días. Para producción necesitarás reglas más estrictas.
4. Elige una **ubicación** (elige la más cercana a ti)
5. Haz clic en **"Enable"** o **"Habilitar"**

## Paso 5: Configurar Reglas de Seguridad (Opcional pero Recomendado)

1. En Firestore Database, ve a la pestaña **"Rules"** o **"Reglas"**
2. Reemplaza las reglas con estas (copia y pega):

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    // Usuarios: lectura pública, escritura solo del propio usuario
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

3. Haz clic en **"Publish"** o **"Publicar"**

## Paso 6: Verificar Configuración

Ejecuta el script de verificación:

```bash
./check_firebase_setup.sh
```

Deberías ver:
```
✅ google-services.json encontrado
```

## Paso 7: Probar Firebase

1. Instala las dependencias (si no lo has hecho):
   ```bash
   cd flutter_app
   flutter pub get
   ```

2. Ejecuta la app:
   ```bash
   flutter run
   ```

3. En la consola deberías ver:
   ```
   ✅ Firebase initialized
   ```

## ✅ ¡Listo!

Firebase está configurado. Ahora puedes:

1. **Activar Firebase** cambiando `useFirebase = true` en `flutter_app/lib/services/hybrid_service.dart`
2. **Probar la autenticación** actualizando `login_screen.dart` para usar `FirebaseService`

## 🆘 Problemas Comunes

### Error: "google-services.json not found"
- Verifica que el archivo esté en `flutter_app/android/app/google-services.json`
- Verifica que el package name coincida: `com.example.tictactoe_multiplayer`

### Error: "FirebaseApp not initialized"
- Verifica que hayas ejecutado `flutter pub get`
- Verifica que el archivo `google-services.json` esté en la ubicación correcta
- Ejecuta `flutter clean` y luego `flutter pub get`

### Error de autenticación
- Verifica que Email/Password esté habilitado en Firebase Console
- Verifica las reglas de seguridad de Firestore

