# 🔥 Configuración de Firebase - Guía Visual

## 📋 Checklist de Configuración

Sigue estos pasos en orden:

### ✅ Paso 1: Crear Proyecto en Firebase
- [ ] Ir a https://console.firebase.google.com/
- [ ] Crear nuevo proyecto o seleccionar existente
- [ ] Nombre del proyecto: `tictactoe-multiplayer` (o el que prefieras)

### ✅ Paso 2: Agregar App Android
- [ ] Clic en ícono Android 📱
- [ ] Package name: `com.example.tictactoe_multiplayer`
- [ ] Descargar `google-services.json`
- [ ] Colocar en: `flutter_app/android/app/google-services.json`

### ✅ Paso 3: Habilitar Authentication
- [ ] Ir a Authentication → Sign-in method
- [ ] Activar "Email/Password"
- [ ] Guardar

### ✅ Paso 4: Crear Firestore Database
- [ ] Ir a Firestore Database
- [ ] Crear base de datos
- [ ] Modo: **Test mode** (para desarrollo)
- [ ] Elegir ubicación
- [ ] Habilitar

### ✅ Paso 5: Configurar Reglas de Seguridad
- [ ] Ir a Firestore → Rules
- [ ] Copiar reglas desde `FIREBASE_QUICK_START.md`
- [ ] Publicar

### ✅ Paso 6: Verificar
```bash
./check_firebase_setup.sh
```

### ✅ Paso 7: Probar
```bash
cd flutter_app
flutter pub get
flutter run
```

Deberías ver en la consola:
```
✅ Firebase initialized
```

## 🎯 Después de Configurar

Una vez que Firebase esté configurado, puedes:

1. **Probar la conexión** descomentando la línea en `main.dart`:
   ```dart
   await FirebaseTest.runAllTests();
   ```

2. **Activar Firebase** cambiando en `hybrid_service.dart`:
   ```dart
   static const bool useFirebase = true;
   ```

3. **Probar autenticación** actualizando `login_screen.dart` para usar `FirebaseService`

## 📞 ¿Necesitas Ayuda?

- Ver `FIREBASE_QUICK_START.md` para instrucciones detalladas
- Ver `FIREBASE_SETUP.md` para información completa
- Ejecutar `./check_firebase_setup.sh` para verificar estado

