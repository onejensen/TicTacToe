# 📊 Estado de la Migración a Firestore

## ✅ Completado

### 1. Configuración Base de Firebase
- ✅ Dependencias de Firebase agregadas a `pubspec.yaml`
- ✅ Configuración de Android actualizada (`build.gradle.kts`, `settings.gradle.kts`)
- ✅ Firebase inicializado en `main.dart` (con manejo de errores si no está configurado)
- ✅ Documentación de configuración creada (`FIREBASE_SETUP.md`)

### 2. Servicios Creados
- ✅ `FirebaseService` - Servicio completo con todas las funcionalidades:
  - Autenticación (registro, login, logout, verificación de email, reset de contraseña)
  - Búsqueda de usuarios
  - Invitaciones de juego (con streams en tiempo real)
  - Gestión de partidas (crear, obtener, hacer movimientos)
  - Solicitudes de reinicio de partida
- ✅ `HybridService` - Servicio híbrido para migración gradual (no usado todavía)

### 3. Documentación
- ✅ `FIREBASE_SETUP.md` - Guía completa de configuración
- ✅ README actualizado con información sobre Firebase

## ⏳ Pendiente (Migración Gradual)

### Fase 1: Configuración Manual (TÚ)
1. Crear proyecto en Firebase Console
2. Descargar `google-services.json` y colocarlo en `flutter_app/android/app/`
3. Descargar `GoogleService-Info.plist` y colocarlo en `flutter_app/ios/Runner/` (si desarrollas para iOS)
4. Habilitar Authentication (Email/Password) en Firebase Console
5. Crear base de datos Firestore en modo test
6. Configurar reglas de seguridad básicas

### Fase 2: Migrar Autenticación
- [ ] Actualizar `login_screen.dart` para usar `FirebaseService` o `HybridService`
- [ ] Actualizar `register_screen.dart` para usar Firebase
- [ ] Actualizar `password_recovery_screen.dart` para usar Firebase
- [ ] Actualizar `SplashScreen` en `main.dart` para verificar auth de Firebase

### Fase 3: Migrar Búsqueda de Usuarios
- [ ] Actualizar `search_users_screen.dart` para usar Firebase
- [ ] Probar búsqueda en tiempo real con Firestore

### Fase 4: Migrar Invitaciones
- [ ] Actualizar pantallas que usan invitaciones para usar `FirebaseService`
- [ ] Usar streams de Firestore para actualizaciones en tiempo real
- [ ] Eliminar dependencia de WebSocket para invitaciones

### Fase 5: Migrar Partidas
- [ ] Actualizar `game_screen.dart` para usar Firestore listeners
- [ ] Migrar lógica de movimientos a Firestore
- [ ] Migrar timers sincronizados (puede requerir Cloud Functions)
- [ ] Migrar reinicio de partidas

### Fase 6: Backend Node.js (Opcional)
- [ ] Migrar backend a Firebase Admin SDK (si quieres mantener WebSockets)
- [ ] O eliminar backend completamente si todo funciona con Firestore

### Fase 7: Limpieza
- [ ] Eliminar `ApiService` y `WebSocketService` si ya no se usan
- [ ] Eliminar dependencias de `http` y `web_socket_channel` si no se necesitan
- [ ] Actualizar documentación final

## 🔄 Cómo Activar Firebase

Para activar Firebase en la app, hay dos opciones:

### Opción 1: Usar HybridService (Recomendado para migración gradual)
1. Abre `flutter_app/lib/services/hybrid_service.dart`
2. Cambia `useFirebase = true`
3. Actualiza las pantallas para usar `HybridService` en lugar de `ApiService`

### Opción 2: Usar FirebaseService directamente
1. Actualiza las pantallas para usar `FirebaseService` directamente
2. Más rápido pero requiere cambiar todas las pantallas a la vez

## 📝 Notas Importantes

- **La app sigue funcionando con el backend antiguo** - No se rompió nada
- Firebase está configurado pero **no activado por defecto**
- Puedes probar Firebase sin afectar el funcionamiento actual
- Los archivos de configuración de Firebase (`google-services.json`, `GoogleService-Info.plist`) deben agregarse manualmente y NO deben estar en git

## 🎯 Próximos Pasos Recomendados

1. **Configura Firebase** siguiendo `FIREBASE_SETUP.md`
2. **Prueba la autenticación** cambiando `useFirebase = true` en `HybridService` y actualizando `login_screen.dart`
3. **Migra funcionalidad por funcionalidad** probando cada parte antes de continuar
4. **Una vez todo funcione con Firebase**, elimina el código del backend antiguo

## 🆘 Si Algo Sale Mal

- La app seguirá funcionando con el backend antiguo
- Puedes revertir cualquier cambio fácilmente
- Firebase solo se activa si `useFirebase = true` en `HybridService`
- Si Firebase no está configurado, la app simplemente no lo inicializará (ver `main.dart`)

