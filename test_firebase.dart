import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

void main() async {
  print('\n🔥 Probando configuración de Firebase...\n');
  
  try {
    // Inicializar Firebase
    await Firebase.initializeApp();
    print('✅ Firebase inicializado correctamente');
    
    // Probar Firestore
    try {
      final firestore = FirebaseFirestore.instance;
      await firestore.collection('_test').limit(1).get();
      print('✅ Firestore conectado correctamente');
    } catch (e) {
      print('⚠️  Firestore: $e');
    }
    
    // Probar Auth
    try {
      final auth = FirebaseAuth.instance;
      print('✅ Firebase Auth disponible');
      print('   Usuario actual: ${auth.currentUser?.email ?? "No hay usuario"}');
    } catch (e) {
      print('⚠️  Auth: $e');
    }
    
    print('\n🎉 ¡Firebase está configurado y funcionando!\n');
  } catch (e) {
    print('❌ Error: $e');
    print('\n⚠️  Verifica que google-services.json esté en flutter_app/android/app/');
  }
}

