# 🔥 Pasos para Configurar Firebase - Guía Interactiva

## ✅ Paso 1: Crear/Seleccionar Proyecto
- [ ] Abre https://console.firebase.google.com/
- [ ] Crea proyecto nuevo o selecciona existente
- [ ] Nombre sugerido: `tictactoe-multiplayer`

**Cuando termines, escribe "listo" o "siguiente"**

---

## ✅ Paso 2: Agregar App Android
1. En la página principal del proyecto, busca el ícono de **Android** 📱
2. Haz clic en él
3. Ingresa estos datos exactos:
   - **Android package name**: `com.example.tictactoe_multiplayer`
   - **App nickname** (opcional): TicTacToe Multiplayer
   - **Debug signing certificate SHA-1**: Déjalo vacío por ahora
4. Haz clic en **"Register app"** o **"Registrar app"**
5. **IMPORTANTE**: Descarga el archivo `google-services.json`
6. **NO cierres la página todavía** - necesitamos colocar el archivo

**Cuando descargues el archivo, escribe "descargado"**

---

## ✅ Paso 3: Colocar Archivo de Configuración
Una vez que descargues `google-services.json`:

1. Colócalo en esta ubicación exacta:
   ```
   flutter_app/android/app/google-services.json
   ```

2. Verifica que esté en el lugar correcto ejecutando:
   ```bash
   ./check_firebase_setup.sh
   ```

**Cuando coloques el archivo, escribe "colocado"**

---

## ✅ Paso 4: Habilitar Authentication
1. En el menú lateral izquierdo, busca **"Authentication"** o **"Autenticación"**
2. Haz clic en **"Get started"** o **"Comenzar"**
3. Ve a la pestaña **"Sign-in method"** o **"Métodos de acceso"**
4. Haz clic en **"Email/Password"**
5. **Activa** el primer toggle (Email/Password)
6. Haz clic en **"Save"** o **"Guardar"**

**Cuando termines, escribe "auth listo"**

---

## ✅ Paso 5: Crear Firestore Database
1. En el menú lateral, busca **"Firestore Database"** o **"Base de datos Firestore"**
2. Haz clic en **"Create database"** o **"Crear base de datos"**
3. Selecciona **"Start in test mode"** (modo de prueba)
   - ⚠️ Esto permite lectura/escritura durante 30 días
4. Elige una **ubicación** (elige la más cercana a ti, ej: `us-central` o `europe-west`)
5. Haz clic en **"Enable"** o **"Habilitar"**
6. Espera a que se cree (puede tardar unos segundos)

**Cuando termine, escribe "firestore listo"**

---

## ✅ Paso 6: Configurar Reglas de Seguridad (Opcional pero Recomendado)
1. En Firestore Database, ve a la pestaña **"Rules"** o **"Reglas"**
2. Reemplaza TODO el contenido con estas reglas:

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

**Cuando termines, escribe "reglas listo"**

---

## ✅ Paso 7: Verificar y Probar
Ejecuta estos comandos:

```bash
# Verificar configuración
./check_firebase_setup.sh

# Instalar dependencias (si no lo has hecho)
cd flutter_app
flutter pub get

# Probar la app
flutter run
```

Deberías ver en la consola:
```
✅ Firebase initialized
```

**Cuando veas el mensaje de éxito, escribe "funciona"**

---

## 🎉 ¡Listo!

Una vez que todo funcione, podrás:
1. Activar Firebase cambiando `useFirebase = true` en `hybrid_service.dart`
2. Probar la autenticación con Firebase
3. Usar Firestore para almacenar datos

