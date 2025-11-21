import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';

/// Utilidad para probar la configuración de Firebase
class FirebaseTest {
  /// Verifica que Firebase esté inicializado correctamente
  static Future<bool> testInitialization() async {
    try {
      if (Firebase.apps.isEmpty) {
        print('❌ Firebase no está inicializado');
        return false;
      }
      print('✅ Firebase está inicializado');
      return true;
    } catch (e) {
      print('❌ Error verificando Firebase: $e');
      return false;
    }
  }

  /// Prueba la conexión a Firestore
  static Future<bool> testFirestore() async {
    try {
      final firestore = FirebaseFirestore.instance;
      // Intentar leer una colección (aunque esté vacía)
      await firestore.collection('_test').limit(1).get();
      print('✅ Firestore está conectado');
      return true;
    } catch (e) {
      final errorMsg = e.toString();
      if (errorMsg.contains('Unable to resolve host') || 
          errorMsg.contains('UNAVAILABLE') ||
          errorMsg.contains('UnknownHostException')) {
        print('❌ Error conectando a Firestore: Problema de red/DNS');
        print('   💡 Solución: Verifica la conexión a internet del emulador/dispositivo');
        print('   💡 En Android Studio: AVD Manager → Cold Boot Now');
        print('   💡 O ejecuta: adb shell "ping -c 1 8.8.8.8" para probar conectividad');
      } else {
        print('❌ Error conectando a Firestore: $e');
      }
      return false;
    }
  }

  /// Prueba Firebase Auth
  static Future<bool> testAuth() async {
    try {
      final auth = FirebaseAuth.instance;
      // Solo verificar que el servicio esté disponible
      print('✅ Firebase Auth está disponible');
      print('   Usuario actual: ${auth.currentUser?.email ?? "No hay usuario"}');
      return true;
    } catch (e) {
      print('❌ Error verificando Firebase Auth: $e');
      return false;
    }
  }

  /// Ejecuta todas las pruebas
  static Future<Map<String, bool>> runAllTests() async {
    print('\n🔥 Ejecutando pruebas de Firebase...\n');
    
    final results = <String, bool>{};
    
    results['Initialization'] = await testInitialization();
    results['Firestore'] = await testFirestore();
    results['Auth'] = await testAuth();
    
    print('\n📊 Resultados:');
    results.forEach((key, value) {
      print('   ${value ? "✅" : "❌"} $key');
    });
    
    final allPassed = results.values.every((v) => v);
    print('\n${allPassed ? "✅ Todas las pruebas pasaron" : "❌ Algunas pruebas fallaron"}\n');
    
    return results;
  }
}

