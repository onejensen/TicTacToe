import 'package:firebase_core/firebase_core.dart';
import 'api_service.dart';
import 'firebase_service.dart';
import '../models/user.dart';
import '../models/game_invite.dart';

/// Servicio híbrido que permite usar Firebase o el backend antiguo
/// según configuración. Por defecto usa el backend antiguo para no romper nada.
class HybridService {
  final ApiService _apiService;
  final FirebaseService _firebaseService;
  
  // Cambiar a true para usar Firebase, false para usar backend antiguo
  static const bool useFirebase = true; // Activado para probar Firebase
  
  HybridService(this._apiService, this._firebaseService);
  
  // Verificar si Firebase está disponible
  bool get _isFirebaseAvailable {
    try {
      return Firebase.apps.isNotEmpty;
    } catch (e) {
      return false;
    }
  }
  
  bool get shouldUseFirebase => useFirebase && _isFirebaseAvailable;

  // ========== AUTH METHODS ==========
  
  Future<Map<String, dynamic>> register(
      String username, String email, String password) async {
    if (shouldUseFirebase) {
      return await _firebaseService.register(username, email, password);
    }
    return await _apiService.register(username, email, password);
  }

  Future<Map<String, dynamic>> login(
      String emailOrUsername, String password) async {
    if (shouldUseFirebase) {
      return await _firebaseService.login(emailOrUsername, password);
    }
    return await _apiService.login(emailOrUsername, password);
  }

  Future<User?> getProfile() async {
    if (shouldUseFirebase) {
      return await _firebaseService.getProfile();
    }
    return await _apiService.getProfile();
  }

  Future<void> logout() async {
    if (shouldUseFirebase) {
      await _firebaseService.logout();
    } else {
      await _apiService.clearToken();
    }
  }

  Future<Map<String, dynamic>> resendVerificationEmail([String? email]) async {
    if (shouldUseFirebase) {
      return await _firebaseService.resendVerificationEmail();
    }
    if (email != null) {
      return await _apiService.resendVerificationEmail(email);
    }
    return {'success': false, 'message': 'Email is required'};
  }

  Future<Map<String, dynamic>> requestPasswordReset(String email) async {
    if (shouldUseFirebase) {
      return await _firebaseService.requestPasswordReset(email);
    }
    return await _apiService.requestPasswordReset(email);
  }

  // ========== USER METHODS ==========

  Future<List<User>> searchUsers(String query) async {
    if (shouldUseFirebase) {
      return await _firebaseService.searchUsers(query);
    }
    return await _apiService.searchUsers(query);
  }

  /// Set user online status
  Future<void> setOnlineStatus(bool isOnline) async {
    if (shouldUseFirebase) {
      await _firebaseService.setOnlineStatus(isOnline);
    }
  }

  /// Update last seen timestamp
  Future<void> updateLastSeen() async {
    if (shouldUseFirebase) {
      await _firebaseService.updateLastSeen();
    }
  }

  /// Stream to watch a user's online status
  Stream<bool?>? watchUserOnlineStatus(String userId) {
    if (shouldUseFirebase) {
      return _firebaseService.watchUserOnlineStatus(userId);
    }
    return null;
  }

  // ========== GAME INVITE METHODS ==========

  Future<Map<String, dynamic>> sendGameInvite(
      String toUserId, int timeLimit) async {
    if (shouldUseFirebase) {
      return await _firebaseService.sendGameInvite(toUserId, timeLimit);
    }
    return await _apiService.sendGameInvite(toUserId, timeLimit);
  }

  Future<List<GameInvite>> getPendingInvites() async {
    if (shouldUseFirebase) {
      return await _firebaseService.getPendingInvites();
    }
    return await _apiService.getPendingInvites();
  }

  Stream<List<GameInvite>>? getPendingInvitesStream() {
    if (shouldUseFirebase) {
      return _firebaseService.getPendingInvitesStream();
    }
    return null; // El backend antiguo no tiene streams
  }

  Future<Map<String, dynamic>> respondToInvite(
      String inviteId, bool accept) async {
    if (shouldUseFirebase) {
      return await _firebaseService.respondToInvite(inviteId, accept);
    }
    return await _apiService.respondToInvite(inviteId, accept);
  }

  // ========== TOKEN (para compatibilidad con WebSocket antiguo) ==========
  
  String? get token {
    if (shouldUseFirebase) {
      // Firebase Auth maneja tokens internamente
      return null;
    }
    return _apiService.token;
  }
}

