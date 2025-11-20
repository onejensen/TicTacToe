import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_core/firebase_core.dart';
import 'screens/login_screen.dart';
import 'screens/home_screen.dart';
import 'services/api_service.dart';
import 'services/websocket_service.dart';
import 'services/firebase_service.dart';
import 'services/hybrid_service.dart';
import 'utils/firebase_test.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Inicializar Firebase solo en plataformas móviles (Android/iOS)
  // Para web, Firebase necesita configuración adicional que no tenemos todavía
  if (!kIsWeb) {
    try {
      await Firebase.initializeApp();
      print('✅ Firebase initialized');
      // Ejecutar pruebas de Firebase para verificar configuración
      await FirebaseTest.runAllTests();
    } catch (e) {
      print('⚠️ Firebase initialization failed (this is OK if you haven\'t added config files yet): $e');
      print('   Para configurar Firebase, sigue las instrucciones en FIREBASE_QUICK_START.md');
    }
  } else {
    print('ℹ️  Firebase no se inicializa en web (requiere configuración adicional)');
    print('   Para probar Firebase, ejecuta la app en Android o iOS');
  }
  
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<ApiService>(create: (_) => ApiService()),
        Provider<WebSocketService>(create: (_) => WebSocketService()),
        Provider<FirebaseService>(create: (_) => FirebaseService()),
        Provider<HybridService>(create: (_) => HybridService(
          ApiService(),
          FirebaseService(),
        )),
      ],
      child: MaterialApp(
        title: 'Tic-Tac-Toe Multiplayer',
        theme: ThemeData(
          primarySwatch: Colors.blue,
          useMaterial3: true,
        ),
        home: const SplashScreen(),
        debugShowCheckedModeBanner: false,
      ),
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _checkAuth();
  }

  Future<void> _checkAuth() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('auth_token');

    await Future.delayed(const Duration(seconds: 1));

    if (!mounted) return;

    if (token != null) {
      final apiService = context.read<ApiService>();
      final user = await apiService.getProfile();
      
      if (user != null) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => HomeScreen(user: user)),
        );
        return;
      }
    }

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: CircularProgressIndicator(),
      ),
    );
  }
}
