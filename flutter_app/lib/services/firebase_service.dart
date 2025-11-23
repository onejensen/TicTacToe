import 'dart:math';
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/user.dart';
import '../models/game_invite.dart';
import '../models/game.dart';

class FirebaseService {
  final firebase_auth.FirebaseAuth _auth = firebase_auth.FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Helper para mensajes de error de Firebase Auth
  String _getAuthErrorMessage(String code) {
    switch (code) {
      case 'weak-password':
        return 'Password is too weak';
      case 'email-already-in-use':
        return 'Email is already registered';
      case 'user-not-found':
        return 'User not found';
      case 'wrong-password':
        return 'Incorrect password';
      case 'invalid-email':
        return 'Invalid email format';
      case 'user-disabled':
        return 'User account is disabled';
      case 'too-many-requests':
        return 'Too many requests. Please try again later';
      default:
        return 'Authentication failed: $code';
    }
  }

  // ========== AUTH METHODS ==========

  Future<Map<String, dynamic>> register(
      String username, String email, String password) async {
    try {
      // Crear usuario en Firebase Auth
      final userCredential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      
      final firebaseUser = userCredential.user;

      if (firebaseUser == null) {
        return {'success': false, 'error': 'Failed to create user'};
      }
      
      // Guardar información adicional en Firestore
      await _firestore.collection('users').doc(firebaseUser.uid).set({
        'username': username,
        'email': email,
        'isEmailVerified': false,
        'isOnline': false, // User starts offline until they log in
        'lastSeen': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
      });

      // Enviar email de verificación
      await firebaseUser.sendEmailVerification();

      return {
        'success': true,
        'user': User(
          id: firebaseUser.uid,
          username: username,
          email: email,
          isEmailVerified: false,
        ),
      };
    } on firebase_auth.FirebaseAuthException catch (e) {
      return {
        'success': false,
        'error': _getAuthErrorMessage(e.code),
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Registration failed: $e',
      };
    }
  }

  Future<Map<String, dynamic>> login(
      String emailOrUsername, String password) async {
    try {
      firebase_auth.User? user;

      // Primero intentar buscar por email
      try {
        final userCredential = await _auth.signInWithEmailAndPassword(
          email: emailOrUsername,
          password: password,
        );
        user = userCredential.user;
      } catch (e) {
        // Si falla, buscar por username en Firestore
        final query = await _firestore
            .collection('users')
            .where('username', isEqualTo: emailOrUsername)
            .limit(1)
            .get();

        if (query.docs.isEmpty) {
          return {'success': false, 'error': 'Invalid credentials'};
        }

        final userDoc = query.docs.first;
        final email = userDoc.data()['email'] as String;

        final userCredential = await _auth.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
        user = userCredential.user;
      }

      if (user == null) {
        return {'success': false, 'error': 'Invalid credentials'};
      }

      if (!user.emailVerified) {
        return {
          'success': false,
          'error': 'Please verify your email before logging in. Check your inbox for the verification email.',
          'requiresEmailVerification': true,
          'email': user.email,
        };
      }

      // Obtener datos del usuario desde Firestore
      final userDoc = await _firestore.collection('users').doc(user.uid).get();
      if (!userDoc.exists) {
        return {'success': false, 'error': 'User data not found'};
      }

      final userData = userDoc.data()!;

      // Set user as online when they log in
      await _firestore.collection('users').doc(user.uid).update({
        'isOnline': true,
        'lastSeen': FieldValue.serverTimestamp(),
      });

      return {
        'success': true,
        'user': User(
          id: user.uid,
          username: userData['username'],
          email: userData['email'],
          isEmailVerified: user.emailVerified,
          isOnline: true,
        ),
      };
    } on firebase_auth.FirebaseAuthException catch (e) {
      return {
        'success': false,
        'error': _getAuthErrorMessage(e.code),
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Login failed: $e',
      };
    }
  }

  Future<User?> getCurrentUser() async {
    final firebaseUser = _auth.currentUser;
    if (firebaseUser == null) return null;

    try {
      final userDoc = await _firestore.collection('users').doc(firebaseUser.uid).get();
      if (!userDoc.exists) return null;

      final userData = userDoc.data()!;
      return User(
        id: firebaseUser.uid,
        username: userData['username'],
        email: userData['email'],
        isEmailVerified: firebaseUser.emailVerified,
        isOnline: userData['isOnline'] as bool? ?? false,
      );
    } catch (e) {
      print('Error getting current user: $e');
      return null;
    }
  }

  Future<void> logout() async {
    final currentUser = _auth.currentUser;
    if (currentUser != null) {
      // Set user as offline when they log out
      await _firestore.collection('users').doc(currentUser.uid).update({
        'isOnline': false,
        'lastSeen': FieldValue.serverTimestamp(),
      });
    }
    await _auth.signOut();
  }

  /// Set user online status
  Future<void> setOnlineStatus(bool isOnline) async {
    final currentUser = _auth.currentUser;
    if (currentUser == null) return;

    try {
      await _firestore.collection('users').doc(currentUser.uid).update({
        'isOnline': isOnline,
        'lastSeen': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      print('Error setting online status: $e');
    }
  }

  /// Update last seen timestamp (call periodically while app is active)
  Future<void> updateLastSeen() async {
    final currentUser = _auth.currentUser;
    if (currentUser == null) return;

    try {
      await _firestore.collection('users').doc(currentUser.uid).update({
        'lastSeen': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      print('Error updating last seen: $e');
    }
  }

  /// Stream to watch a user's online status
  Stream<bool?> watchUserOnlineStatus(String userId) {
    return _firestore
        .collection('users')
        .doc(userId)
        .snapshots()
        .map((doc) => doc.data()?['isOnline'] as bool?);
  }

  Future<Map<String, dynamic>> resendVerificationEmail() async {
    try {
      final firebaseUser = _auth.currentUser;
      if (firebaseUser == null) {
        return {'success': false, 'message': 'Not logged in'};
      }

      await firebaseUser.sendEmailVerification();
      return {'success': true, 'message': 'Verification email sent successfully'};
    } catch (e) {
      return {'success': false, 'message': 'Failed to resend verification email: $e'};
    }
  }

  Future<Map<String, dynamic>> requestPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
      return {
        'success': true,
        'message': 'If the email exists, a reset link has been sent'
      };
    } on firebase_auth.FirebaseAuthException catch (e) {
      return {
        'success': false,
        'message': _getAuthErrorMessage(e.code),
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Failed to send reset email: $e',
      };
    }
  }

  // ========== USER METHODS ==========

  Future<List<User>> searchUsers(String query) async {
    try {
      if (query.isEmpty) return [];

      final querySnapshot = await _firestore
          .collection('users')
          .where('username', isGreaterThanOrEqualTo: query)
          .where('username', isLessThan: query + '\uf8ff')
          .limit(10)
          .get();

      return querySnapshot.docs.map((doc) {
        final data = doc.data();
        return User(
          id: doc.id,
          username: data['username'],
          email: data['email'],
          isEmailVerified: data['isEmailVerified'] ?? false,
          isOnline: data['isOnline'] as bool? ?? false,
        );
      }).toList();
    } catch (e) {
      print('Search error: $e');
      return [];
    }
  }

  Future<User?> getProfile() async {
    return await getCurrentUser();
  }

  // ========== GAME INVITE METHODS ==========

  Future<Map<String, dynamic>> sendGameInvite(
      String toUserId, int timeLimit) async {
    try {
      final currentUser = _auth.currentUser;
      if (currentUser == null) {
        return {'success': false, 'message': 'Not authenticated'};
      }

      if (currentUser.uid == toUserId) {
        return {'success': false, 'message': 'Cannot invite yourself'};
      }

      // Verificar que el usuario existe
      final toUserDoc = await _firestore.collection('users').doc(toUserId).get();
      if (!toUserDoc.exists) {
        return {'success': false, 'message': 'User not found'};
      }

      // Verificar si ya existe una invitación pendiente (solo de mí hacia el otro usuario)
      final existingInviteFromMe = await _firestore
          .collection('gameInvites')
          .where('from', isEqualTo: currentUser.uid)
          .where('to', isEqualTo: toUserId)
          .where('status', isEqualTo: 'pending')
          .limit(1)
          .get();

      if (existingInviteFromMe.docs.isNotEmpty) {
        // Verificar si la invitación es muy antigua (más de 5 minutos) y eliminarla
        final inviteDoc = existingInviteFromMe.docs.first;
        final inviteData = inviteDoc.data();
        final createdAt = inviteData['createdAt'] as Timestamp?;
        
        if (createdAt != null) {
          final fiveMinutesAgo = DateTime.now().subtract(const Duration(minutes: 5));
          if (createdAt.toDate().isBefore(fiveMinutesAgo)) {
            // Invitación antigua, eliminarla y permitir enviar una nueva
            await inviteDoc.reference.delete();
            print('🗑️ Deleted old pending invite');
          } else {
            return {'success': false, 'message': 'Invite already sent to this user'};
          }
        } else {
          return {'success': false, 'message': 'Invite already sent to this user'};
        }
      }

      // También verificar si hay una invitación pendiente del otro usuario hacia mí
      final existingInviteToMe = await _firestore
          .collection('gameInvites')
          .where('from', isEqualTo: toUserId)
          .where('to', isEqualTo: currentUser.uid)
          .where('status', isEqualTo: 'pending')
          .limit(1)
          .get();

      if (existingInviteToMe.docs.isNotEmpty) {
        // Si el otro usuario ya me invitó, aceptar automáticamente su invitación
        final theirInviteDoc = existingInviteToMe.docs.first;
        final theirInviteId = theirInviteDoc.id;
        
        // Aceptar la invitación existente
        final acceptResult = await respondToInvite(theirInviteId, true);
        
        if (acceptResult['success']) {
          return {
            'success': true,
            'message': 'Invite accepted automatically - game created!',
            'gameId': acceptResult['gameId'],
            'autoAccepted': true,
          };
        } else {
          return {'success': false, 'message': 'This user has already sent you an invite. Check your invites tab.'};
        }
      }

      // Limpiar invitaciones antiguas entre estos dos usuarios (aceptadas o declinadas hace más de 1 hora)
      final oneHourAgo = DateTime.now().subtract(const Duration(hours: 1));
      final oldInvites = await _firestore
          .collection('gameInvites')
          .where('from', isEqualTo: currentUser.uid)
          .where('to', isEqualTo: toUserId)
          .where('status', whereIn: ['accepted', 'declined'])
          .get();

      for (var doc in oldInvites.docs) {
        final data = doc.data();
        final createdAt = data['createdAt'] as Timestamp?;
        if (createdAt != null && createdAt.toDate().isBefore(oneHourAgo)) {
          await doc.reference.delete();
        }
      }

      final inviteRef = await _firestore.collection('gameInvites').add({
        'from': currentUser.uid,
        'to': toUserId,
        'timeLimit': timeLimit,
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
        'notified': false,
      });

      return {
        'success': true,
        'message': 'Invite sent successfully',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Failed to send invite: $e',
      };
    }
  }

  Stream<List<GameInvite>> getPendingInvitesStream() {
    final currentUser = _auth.currentUser;
    if (currentUser == null) {
      return Stream.value([]);
    }

    // Usar solo los filtros where (sin orderBy) para evitar necesidad de índice compuesto
    // Ordenaremos en memoria después
    print('🔍 Setting up pending invites stream for user: ${currentUser.uid}');
    return _firestore
        .collection('gameInvites')
        .where('to', isEqualTo: currentUser.uid)
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .asyncMap((snapshot) async {
      print('📡 Invites snapshot received: ${snapshot.docs.length} documents');
      final invites = <GameInvite>[];
      for (var doc in snapshot.docs) {
        final data = doc.data();
        print('📨 Processing invite: ${doc.id}, from: ${data['from']}');
        
        final fromUserDoc = await _firestore
            .collection('users')
            .doc(data['from'] as String)
            .get();
        
        if (!fromUserDoc.exists) {
          print('⚠️ User not found for invite: ${data['from']}');
          continue;
        }
        
        final fromUserData = fromUserDoc.data()!;
        final createdAt = data['createdAt'] as Timestamp?;

        invites.add(GameInvite(
          id: doc.id,
          fromUserId: data['from'] as String,
          fromUsername: fromUserData['username'],
          fromEmail: fromUserData['email'],
          timeLimit: data['timeLimit'] as int,
          status: data['status'] as String,
          createdAt: createdAt?.toDate() ?? DateTime.now(),
        ));
        print('✅ Added invite from: ${fromUserData['username']}');
      }
      // Ordenar en memoria por fecha de creación (más reciente primero)
      invites.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      print('📋 Total invites after processing: ${invites.length}');
      return invites;
    });
  }

  /// Stream para escuchar invitaciones enviadas que fueron aceptadas
  /// Esto permite notificar al usuario que envió la invitación cuando es aceptada
  Stream<Map<String, dynamic>?> watchAcceptedSentInvites() {
    final currentUser = _auth.currentUser;
    if (currentUser == null) {
      return Stream.value(null);
    }

    return _firestore
        .collection('gameInvites')
        .where('from', isEqualTo: currentUser.uid)
        .where('status', isEqualTo: 'accepted')
        .snapshots()
        .asyncMap((snapshot) async {
      // Solo procesar si hay documentos nuevos aceptados
      if (snapshot.docs.isEmpty) return null;

      // Buscar la primera invitación aceptada válida
      for (var inviteDoc in snapshot.docs) {
        final inviteData = inviteDoc.data();
        final gameId = inviteData['gameId'] as String?;
        final notified = inviteData['notified'] as bool? ?? false;

        if (gameId == null || notified) {
          continue;
        }

        // Verificar estado del juego
        final gameDoc = await _firestore.collection('games').doc(gameId).get();
        if (!gameDoc.exists) {
          // Marcar como notificada para no procesarla nuevamente
          await inviteDoc.reference.update({'notified': true});
          continue;
        }

        final gameData = gameDoc.data()!;
        final status = gameData['status'] as String? ?? 'pending';

        if (status != 'active') {
          // Juego ya finalizado, marcar como notificado para no reabrirlo
          await inviteDoc.reference.update({
            'notified': true,
            'status': status,
          });
          continue;
        }

        // Marcar como notificada para evitar que vuelva a abrirse en futuros logins
        await inviteDoc.reference.update({'notified': true});

        return {
          'gameId': gameId,
          'inviteId': inviteDoc.id,
        };
      }

      return null;
    });
  }

  Future<List<GameInvite>> getPendingInvites() async {
    final currentUser = _auth.currentUser;
    if (currentUser == null) return [];

    try {
      // Usar solo los filtros where (sin orderBy) para evitar necesidad de índice compuesto
      // Ordenaremos en memoria después
      final snapshot = await _firestore
          .collection('gameInvites')
          .where('to', isEqualTo: currentUser.uid)
          .where('status', isEqualTo: 'pending')
          .get();

      final invites = <GameInvite>[];
      for (var doc in snapshot.docs) {
        final data = doc.data();
        final fromUserDoc = await _firestore
            .collection('users')
            .doc(data['from'] as String)
            .get();

        if (!fromUserDoc.exists) continue;

        final fromUserData = fromUserDoc.data()!;
        final createdAt = data['createdAt'] as Timestamp?;

        invites.add(GameInvite(
          id: doc.id,
          fromUserId: data['from'] as String,
          fromUsername: fromUserData['username'],
          fromEmail: fromUserData['email'],
          timeLimit: data['timeLimit'] as int,
          status: data['status'] as String,
          createdAt: createdAt?.toDate() ?? DateTime.now(),
        ));
      }
      // Ordenar en memoria por fecha de creación (más reciente primero)
      invites.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return invites;
    } catch (e) {
      print('Get invites error: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>> respondToInvite(
      String inviteId, bool accept) async {
    try {
      final currentUser = _auth.currentUser;
      if (currentUser == null) {
        return {'success': false, 'message': 'Not authenticated'};
      }

      final inviteDoc =
          await _firestore.collection('gameInvites').doc(inviteId).get();
      if (!inviteDoc.exists) {
        return {'success': false, 'message': 'Invite not found'};
      }

      final inviteData = inviteDoc.data()!;
      if (inviteData['to'] != currentUser.uid) {
        return {'success': false, 'message': 'Not authorized'};
      }

      if (inviteData['status'] != 'pending') {
        return {'success': false, 'message': 'Invite already responded'};
      }

      if (accept) {
        // Primero crear el juego para tener el gameId
        // Obtener datos de usuarios
        final fromUserDoc = await _firestore
            .collection('users')
            .doc(inviteData['from'] as String)
            .get();
        final currentUserDoc = await _firestore
            .collection('users')
            .doc(currentUser.uid)
            .get();

        if (!fromUserDoc.exists || !currentUserDoc.exists) {
          return {'success': false, 'message': 'User data not found'};
        }

        final fromUserData = fromUserDoc.data()!;
        final currentUserData = currentUserDoc.data()!;
        final timeLimit = inviteData['timeLimit'] as int;

        // Crear nueva partida
            final gameRef = await _firestore.collection('games').add({
              'player1': {
                'id': inviteData['from'],
                'username': fromUserData['username'],
                'symbol': 'X',
                'timeRemaining': timeLimit,
              },
              'player2': {
                'id': currentUser.uid,
                'username': currentUserData['username'],
                'symbol': 'O',
                'timeRemaining': timeLimit,
              },
              'board': ['', '', '', '', '', '', '', '', ''],
              'currentTurn': inviteData['from'],
              'status': 'active',
              'moves': [],
              'originalTimeLimit': timeLimit,
              'gameStartTime': FieldValue.serverTimestamp(), // Timestamp de inicio del juego
              'currentPlayerStartTime': FieldValue.serverTimestamp(), // Timestamp de inicio del turno actual
              'createdAt': FieldValue.serverTimestamp(),
            });

        // Actualizar estado del invite y guardar el gameId
        await _firestore.collection('gameInvites').doc(inviteId).update({
          'status': 'accepted',
          'gameId': gameRef.id, // Guardar el gameId en la invitación
          'notified': false, // Permite que el remitente sea notificado una vez
        });

        return {
          'success': true,
          'message': 'Invite accepted',
          'gameId': gameRef.id,
        };
      } else {
        await _firestore.collection('gameInvites').doc(inviteId).update({
          'status': 'declined',
        });

        return {
          'success': true,
          'message': 'Invite declined',
        };
      }
    } catch (e) {
      return {
        'success': false,
        'message': 'Failed to respond to invite: $e',
      };
    }
  }

  // ========== GAME METHODS ==========

  Stream<Game?> watchGame(String gameId) {
    print('🔍 Setting up Firestore stream for game: $gameId');
    return _firestore.collection('games').doc(gameId).snapshots().map((doc) {
      print('📡 Firestore snapshot received for game: $gameId, exists: ${doc.exists}');
      if (!doc.exists) {
        print('⚠️ Game document does not exist');
        return null;
      }
      try {
        final game = _gameFromFirestore(doc);
        print('✅ Game parsed successfully: board=${game.board}, status=${game.status}, currentTurn=${game.currentTurn}');
        return game;
      } catch (e) {
        print('❌ Error parsing game from Firestore: $e');
        return null;
      }
    });
  }

  /// Stream que incluye tanto el juego como las solicitudes de reinicio
  Stream<Map<String, dynamic>> watchGameWithRestartRequests(String gameId) {
    print('🔍 Setting up Firestore stream with restart requests for game: $gameId');
    return _firestore.collection('games').doc(gameId).snapshots().map((doc) {
      print('📡 Firestore snapshot received for game: $gameId, exists: ${doc.exists}');
      if (!doc.exists) {
        print('⚠️ Game document does not exist');
        return {'game': null, 'restartRequest': null};
      }
      try {
        final game = _gameFromFirestore(doc);
        final data = doc.data() as Map<String, dynamic>;
        final restartRequest = data['restartRequest'] as Map<String, dynamic>?;
        
        print('✅ Game parsed successfully: board=${game.board}, status=${game.status}, currentTurn=${game.currentTurn}');
        if (restartRequest != null) {
          print('🔄 Restart request found: requestedBy=${restartRequest['requestedBy']}');
        }
        
        return {
          'game': game,
          'restartRequest': restartRequest,
        };
      } catch (e) {
        print('❌ Error parsing game from Firestore: $e');
        return {'game': null, 'restartRequest': null};
      }
    });
  }

  Future<Game?> getGame(String gameId) async {
    try {
      final doc = await _firestore.collection('games').doc(gameId).get();
      if (!doc.exists) return null;
      return _gameFromFirestore(doc);
    } catch (e) {
      print('Get game error: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>> makeMove(String gameId, int position) async {
    try {
      final currentUser = _auth.currentUser;
      if (currentUser == null) {
        return {'success': false, 'message': 'Not authenticated'};
      }

      final gameDoc = await _firestore.collection('games').doc(gameId).get();
      if (!gameDoc.exists) {
        return {'success': false, 'message': 'Game not found'};
      }

      final gameData = gameDoc.data()!;
      final board = List<String>.from(gameData['board'] as List);

      // Validar que es el turno del jugador
      if (gameData['currentTurn'] != currentUser.uid) {
        return {'success': false, 'message': 'Not your turn'};
      }

      // Validar que la posición está vacía
      if (position < 0 || position >= 9 || board[position].isNotEmpty) {
        return {'success': false, 'message': 'Invalid move'};
      }

      // Determinar símbolo
      final isPlayer1 = gameData['player1']['id'] == currentUser.uid;
      final symbol = isPlayer1 ? 'X' : 'O';

      // Hacer el movimiento
      board[position] = symbol;

      // Agregar movimiento al historial
      // NOTA: No podemos usar FieldValue.serverTimestamp() dentro de arrays
      // Usamos Timestamp.now() en su lugar
      final moves = List<Map<String, dynamic>>.from(gameData['moves'] ?? []);
      moves.add({
        'player': currentUser.uid,
        'position': position,
        'timestamp': Timestamp.now(),
      });

      // Verificar ganador
      final winnerSymbol = _checkWinner(board);
      final isDraw = winnerSymbol == null && board.every((cell) => cell.isNotEmpty);

      // Calcular tiempo transcurrido desde el inicio del turno actual
      // Si hay una desconexión activa, NO deducir tiempo (juego pausado)
      final currentPlayerStartTime = gameData['currentPlayerStartTime'] as Timestamp?;
      final disconnectionStartTime = gameData['disconnectionStartTime'] as Timestamp?;
      final disconnectedPlayerId = gameData['disconnectedPlayerId'] as String?;
      final timeLimit = gameData['originalTimeLimit'] as int? ?? 600;
      int elapsedSeconds = 0;
      
      print('🔍 makeMove - Checking disconnection state:');
      print('   disconnectedPlayerId: $disconnectedPlayerId');
      print('   disconnectionStartTime: $disconnectionStartTime');
      print('   currentPlayerStartTime: $currentPlayerStartTime');
      
      if (currentPlayerStartTime != null && disconnectionStartTime == null) {
        // No hay desconexión - calcular tiempo normal
        elapsedSeconds = DateTime.now().difference(currentPlayerStartTime.toDate()).inSeconds;
        elapsedSeconds = max(0, elapsedSeconds); // Ensure non-negative
        print('   ✅ No disconnection - elapsed time: ${elapsedSeconds}s');
      } else if (disconnectionStartTime != null) {
        // Hay una desconexión activa - NO deducir tiempo (juego pausado)
        elapsedSeconds = 0;
        print('   ⏸️ Game paused due to disconnection - no time deducted');
      }
      
      // Actualizar tiempo restante del jugador actual antes de cambiar turno
      final currentPlayerTimeRemaining = isPlayer1 
          ? (gameData['player1']['timeRemaining'] as int? ?? timeLimit) - elapsedSeconds
          : (gameData['player2']['timeRemaining'] as int? ?? timeLimit) - elapsedSeconds;
      
      print('   Current player time remaining after move: ${currentPlayerTimeRemaining}s');
      
      // Actualizar juego
      final updateData = <String, dynamic>{
        'board': board,
        'moves': moves,
      };
      
      // Actualizar tiempo del jugador actual
      if (isPlayer1) {
        updateData['player1.timeRemaining'] = currentPlayerTimeRemaining > 0 ? currentPlayerTimeRemaining : 0;
      } else {
        updateData['player2.timeRemaining'] = currentPlayerTimeRemaining > 0 ? currentPlayerTimeRemaining : 0;
      }

      if (winnerSymbol != null) {
        // Hay ganador - el ganador es el jugador actual porque hizo el movimiento ganador
        print('🏆 Winner detected: ${currentUser.uid}');
        updateData['status'] = 'completed';
        updateData['winner'] = currentUser.uid;
        updateData['result'] = 'win';
        updateData['completedAt'] = FieldValue.serverTimestamp();
      } else if (isDraw) {
        // Empate
        print('🤝 Draw detected');
        updateData['status'] = 'completed';
        updateData['result'] = 'draw';
        updateData['completedAt'] = FieldValue.serverTimestamp();
      } else {
        // Cambiar turno
        final nextPlayer = isPlayer1
            ? gameData['player2']['id']
            : gameData['player1']['id'];
        print('🔄 Changing turn from ${currentUser.uid} to $nextPlayer');
        updateData['currentTurn'] = nextPlayer;
        updateData['currentPlayerStartTime'] = FieldValue.serverTimestamp(); // Resetear tiempo de inicio del turno
      }

      print('📝 Updating game in Firestore: $updateData');
      await _firestore.collection('games').doc(gameId).update(updateData);
      print('✅ Game updated successfully in Firestore');

      return {
        'success': true,
        'message': 'Move made successfully',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Failed to make move: $e',
      };
    }
  }

  Game _gameFromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final board = List<String>.from(data['board'] as List? ?? []);
    // Asegurar que el board tiene 9 elementos
    while (board.length < 9) {
      board.add('');
    }
    if (board.length > 9) {
      board.removeRange(9, board.length);
    }

    final player1Data = data['player1'] as Map<String, dynamic>;
    final player2Data = data['player2'] as Map<String, dynamic>;
    final currentPlayerStartTime =
        (data['currentPlayerStartTime'] as Timestamp?)?.toDate();
    final gameStartTime =
        (data['gameStartTime'] as Timestamp?)?.toDate();
    
    // Get timeRemaining values, with fallback to originalTimeLimit if missing or 0
    final originalTimeLimit = data['originalTimeLimit'] as int? ?? 600;
    
    // Debug: Print raw values from Firestore
    print('🔍 Reading timeRemaining from Firestore:');
    print('   player1Data keys: ${player1Data.keys}');
    print('   player2Data keys: ${player2Data.keys}');
    print('   player1Data[timeRemaining]: ${player1Data['timeRemaining']} (type: ${player1Data['timeRemaining']?.runtimeType})');
    print('   player2Data[timeRemaining]: ${player2Data['timeRemaining']} (type: ${player2Data['timeRemaining']?.runtimeType})');
    print('   originalTimeLimit: $originalTimeLimit');
    
    var player1TimeRemaining = player1Data['timeRemaining'];
    var player2TimeRemaining = player2Data['timeRemaining'];
    
    // Convert to int if it's not already (handles cases where it might be a different type)
    int? p1TimeInt;
    int? p2TimeInt;
    
    if (player1TimeRemaining == null) {
      p1TimeInt = null;
    } else if (player1TimeRemaining is num) {
      p1TimeInt = player1TimeRemaining.toInt();
    } else if (player1TimeRemaining is int) {
      p1TimeInt = player1TimeRemaining;
    } else {
      try {
        p1TimeInt = int.parse(player1TimeRemaining.toString());
      } catch (e) {
        p1TimeInt = null;
      }
    }
    
    if (player2TimeRemaining == null) {
      p2TimeInt = null;
    } else if (player2TimeRemaining is num) {
      p2TimeInt = player2TimeRemaining.toInt();
    } else if (player2TimeRemaining is int) {
      p2TimeInt = player2TimeRemaining;
    } else {
      try {
        p2TimeInt = int.parse(player2TimeRemaining.toString());
      } catch (e) {
        p2TimeInt = null;
      }
    }
    
    // Use the stored value if valid (> 0), otherwise use originalTimeLimit
    final p1Time = (p1TimeInt != null && p1TimeInt > 0) 
        ? p1TimeInt
        : originalTimeLimit;
    final p2Time = (p2TimeInt != null && p2TimeInt > 0) 
        ? p2TimeInt
        : originalTimeLimit;
    
    if (p1TimeInt == null || p1TimeInt <= 0 || p2TimeInt == null || p2TimeInt <= 0) {
      print('⚠️ Warning: Invalid timeRemaining values in Firestore.');
      print('   Player1: raw=$player1TimeRemaining, parsed=$p1TimeInt, using=$p1Time');
      print('   Player2: raw=$player2TimeRemaining, parsed=$p2TimeInt, using=$p2Time');
      print('   originalTimeLimit=$originalTimeLimit');
      print('   ✅ Applied fallback: Player1=$p1Time, Player2=$p2Time');
    } else {
      print('✅ Valid timeRemaining values: Player1=$p1Time, Player2=$p2Time');
    }

    final moves = (data['moves'] as List?)
            ?.map((m) => GameMove(
                  playerId: m['player'],
                  position: m['position'],
                  timestamp: (m['timestamp'] as Timestamp?)?.toDate() ??
                      DateTime.now(),
                ))
            .toList() ??
        [];

    // Final validation - ensure times are never 0
    final finalP1Time = p1Time > 0 ? p1Time : originalTimeLimit;
    final finalP2Time = p2Time > 0 ? p2Time : originalTimeLimit;
    
    if (finalP1Time != p1Time || finalP2Time != p2Time) {
      print('🔧 Final correction applied: Player1=$p1Time -> $finalP1Time, Player2=$p2Time -> $finalP2Time');
    }
    
    return Game(
      id: doc.id,
      player1: GamePlayer(
        id: player1Data['id'],
        username: player1Data['username'],
        symbol: player1Data['symbol'],
        timeRemaining: finalP1Time,
      ),
      player2: GamePlayer(
        id: player2Data['id'],
        username: player2Data['username'],
        symbol: player2Data['symbol'],
        timeRemaining: finalP2Time,
      ),
      board: board,
      currentTurn: data['currentTurn'] ?? '',
      status: data['status'] ?? 'pending',
      winner: data['winner'],
      result: data['result'],
      moves: moves,
      currentPlayerStartTime: currentPlayerStartTime,
      gameStartTime: gameStartTime,
      originalTimeLimit: originalTimeLimit,
    );
  }

  // Lógica de verificación de ganador
  List<List<int>> _winPatterns = [
    [0, 1, 2], [3, 4, 5], [6, 7, 8], // Filas
    [0, 3, 6], [1, 4, 7], [2, 5, 8], // Columnas
    [0, 4, 8], [2, 4, 6], // Diagonales
  ];

  String? _checkWinner(List<String> board) {
    for (var pattern in _winPatterns) {
      final a = board[pattern[0]];
      final b = board[pattern[1]];
      final c = board[pattern[2]];

      if (a.isNotEmpty && a == b && b == c) {
        return a;
      }
    }
    return null;
  }

  // ========== RESTART METHODS ==========

  Future<Map<String, dynamic>> requestRestart(String gameId) async {
    try {
      print('🔄 requestRestart called for game: $gameId');
      final currentUser = _auth.currentUser;
      if (currentUser == null) {
        print('❌ Not authenticated');
        return {'success': false, 'message': 'Not authenticated'};
      }

      print('🔄 Getting game document...');
      final gameDoc = await _firestore.collection('games').doc(gameId).get();
      if (!gameDoc.exists) {
        print('❌ Game not found');
        return {'success': false, 'message': 'Game not found'};
      }

      final gameData = gameDoc.data()!;
      final status = gameData['status'] as String?;
      print('🔄 Game status: $status');
      
      // Permitir reinicio incluso si el juego está activo (para desarrollo/testing)
      // if (status != 'completed') {
      //   return {'success': false, 'message': 'Can only restart completed games'};
      // }

      print('🔄 Updating game with restart request...');
      await _firestore.collection('games').doc(gameId).update({
        'restartRequest': {
          'requestedBy': currentUser.uid,
          'requestedAt': FieldValue.serverTimestamp(),
          'expiresAt': Timestamp.fromDate(DateTime.now().add(Duration(seconds: 30))),
        },
      });

      print('✅ Restart request saved to Firestore');
      return {'success': true, 'message': 'Restart requested'};
    } catch (e) {
      print('❌ Error requesting restart: $e');
      return {'success': false, 'message': 'Failed to request restart: $e'};
    }
  }

  Future<Map<String, dynamic>> respondToRestart(
      String gameId, bool accept) async {
    try {
      final currentUser = _auth.currentUser;
      if (currentUser == null) {
        return {'success': false, 'message': 'Not authenticated'};
      }

      final gameDoc = await _firestore.collection('games').doc(gameId).get();
      if (!gameDoc.exists) {
        return {'success': false, 'message': 'Game not found'};
      }

      final gameData = gameDoc.data()!;
      final restartRequest = gameData['restartRequest'] as Map<String, dynamic>?;

      if (restartRequest == null) {
        return {'success': false, 'message': 'No restart request found'};
      }

      if (accept) {
        final timeLimit = gameData['originalTimeLimit'] as int? ?? 600;
        final player1Id = (gameData['player1'] as Map<String, dynamic>)['id'] as String;
        final player1Data = gameData['player1'] as Map<String, dynamic>;
        final player2Data = gameData['player2'] as Map<String, dynamic>;
        
        print('🔄 Restarting game: clearing board, resetting status, moves, etc.');
        print('   Player1 ID: $player1Id');
        print('   Time limit: $timeLimit');
        
        // Actualizar el juego completamente - usar set con merge para asegurar que se limpia todo
        // Realizar una única actualización atómica para evitar estados intermedios
        await _firestore.collection('games').doc(gameId).update({
          'board': ['', '', '', '', '', '', '', '', ''],
          'currentTurn': player1Id,
          'status': 'active',
          'moves': <Map<String, dynamic>>[],
          'gameStartTime': FieldValue.serverTimestamp(), // Resetear tiempo de inicio del juego
          'currentPlayerStartTime': FieldValue.serverTimestamp(), // Resetear tiempo de inicio del turno
          'player1': {
            'id': player1Data['id'],
            'username': player1Data['username'],
            'symbol': player1Data['symbol'],
            'timeRemaining': timeLimit,
          },
          'player2': {
            'id': player2Data['id'],
            'username': player2Data['username'],
            'symbol': player2Data['symbol'],
            'timeRemaining': timeLimit,
          },
          // Eliminar campos de la partida anterior en la misma operación
          'winner': FieldValue.delete(),
          'result': FieldValue.delete(),
          'restartRequest': FieldValue.delete(),
          'completedAt': FieldValue.delete(),
        });

        print('✅ Game restarted in Firestore - board cleared, status=active, moves=[], timers reset');
        return {'success': true, 'message': 'Game restarted'};
      } else {
        await _firestore.collection('games').doc(gameId).update({
          'restartRequest': FieldValue.delete(),
        });

        return {'success': true, 'message': 'Restart declined'};
      }
    } catch (e) {
      return {'success': false, 'message': 'Failed to respond to restart: $e'};
    }
  }

  /// Stream para escuchar solicitudes de reinicio en juegos activos del usuario
  /// Esto permite notificar al usuario cuando está en la página principal
  Stream<Map<String, dynamic>?> watchRestartRequestsForActiveGames() {
    final currentUser = _auth.currentUser;
    if (currentUser == null) {
      return Stream.value(null);
    }

    print('🔍 Setting up listener for restart requests in active games');
    
    // Escuchar todos los juegos donde el usuario es player1 o player2 y el estado es active o completed
    return _firestore
        .collection('games')
        .where('status', whereIn: ['active', 'completed'])
        .snapshots()
        .asyncMap((snapshot) async {
      for (var doc in snapshot.docs) {
        final data = doc.data();
        final player1Id = (data['player1'] as Map<String, dynamic>)['id'] as String;
        final player2Id = (data['player2'] as Map<String, dynamic>)['id'] as String;
        
        // Verificar si el usuario es parte de este juego
        if (player1Id != currentUser.uid && player2Id != currentUser.uid) {
          continue;
        }
        
        // Verificar si hay una solicitud de reinicio
        final restartRequest = data['restartRequest'] as Map<String, dynamic>?;
        if (restartRequest != null) {
          final requestedBy = restartRequest['requestedBy'] as String?;
          
          // Solo procesar si la solicitud NO es del usuario actual
          if (requestedBy != null && requestedBy != currentUser.uid) {
            // Obtener información del oponente (quien solicitó el reinicio)
            final opponentData = requestedBy == player1Id 
                ? (data['player1'] as Map<String, dynamic>)
                : (data['player2'] as Map<String, dynamic>);
            
            print('🔄 Restart request found in game ${doc.id} from ${opponentData['username']}');
            
            return {
              'gameId': doc.id,
              'requestedBy': requestedBy,
              'opponentUsername': opponentData['username'] as String,
              'expiresAt': (restartRequest['expiresAt'] as Timestamp?)?.toDate(),
            };
          }
        }
      }
      
      return null;
    });
  }

  /// Actualizar los timers del juego en Firestore
  Future<void> updateGameTimers(String gameId, int player1Time, int player2Time) async {
    try {
      await _firestore.collection('games').doc(gameId).update({
        'player1.timeRemaining': player1Time,
        'player2.timeRemaining': player2Time,
      });
    } catch (e) {
      print('Error updating timers: $e');
    }
  }

  /// Adjust turn start time after reconnection to preserve timer accuracy
  /// This adds the disconnection duration to the current turn start time
  Future<void> adjustTurnStartTimeAfterReconnection(String gameId, int disconnectionDurationSeconds) async {
    try {
      final gameDoc = await _firestore.collection('games').doc(gameId).get();
      if (!gameDoc.exists) {
        print('❌ Game not found: $gameId');
        return;
      }

      final gameData = gameDoc.data()!;
      final currentPlayerStartTime = gameData['currentPlayerStartTime'] as Timestamp?;
      
      if (currentPlayerStartTime == null) {
        print('⚠️ No currentPlayerStartTime found, cannot adjust');
        return;
      }

      // Calculate new start time by adding the disconnection duration
      final oldStartTime = currentPlayerStartTime.toDate();
      final newStartTime = oldStartTime.add(Duration(seconds: disconnectionDurationSeconds));
      
      print('🔧 Adjusting turn start time in Firestore:');
      print('   Old: $oldStartTime');
      print('   New: $newStartTime');
      print('   Adjustment: +${disconnectionDurationSeconds}s');

      await _firestore.collection('games').doc(gameId).update({
        'currentPlayerStartTime': Timestamp.fromDate(newStartTime),
      });
      
      print('✅ Turn start time adjusted in Firestore');
    } catch (e) {
      print('❌ Error adjusting turn start time: $e');
    }
  }

  /// Set or clear disconnection state in Firestore
  /// When a player disconnects, stores the disconnection timestamp
  /// When they reconnect, clears the disconnection state
  Future<void> setDisconnectionState(String gameId, String? disconnectedPlayerId, DateTime? disconnectionTime) async {
    try {
      if (disconnectedPlayerId != null && disconnectionTime != null) {
        // Player disconnected - store disconnection state
        await _firestore.collection('games').doc(gameId).update({
          'disconnectedPlayerId': disconnectedPlayerId,
          'disconnectionStartTime': Timestamp.fromDate(disconnectionTime),
        });
        print('🔌 Disconnection state stored in Firestore: player=$disconnectedPlayerId, time=$disconnectionTime');
      } else {
        // Player reconnected - clear disconnection state
        await _firestore.collection('games').doc(gameId).update({
          'disconnectedPlayerId': FieldValue.delete(),
          'disconnectionStartTime': FieldValue.delete(),
        });
        print('✅ Disconnection state cleared from Firestore');
      }
    } catch (e) {
      print('❌ Error setting disconnection state: $e');
    }
  }

  /// Terminar el juego por timeout
  Future<void> endGameByTimeout(String gameId, String winnerId) async {
    try {
      await _firestore.collection('games').doc(gameId).update({
        'status': 'completed',
        'winner': winnerId,
        'result': 'timeout',
        'completedAt': FieldValue.serverTimestamp(),
      });
      print('✅ Game $gameId ended by timeout, winner: $winnerId');
    } catch (e) {
      print('Error ending game by timeout: $e');
    }
  }

  /// Terminar el juego por desconexión del oponente
  Future<void> endGameByDisconnect(String gameId, String winnerId) async {
    try {
      await _firestore.collection('games').doc(gameId).update({
        'status': 'completed',
        'winner': winnerId,
        'result': 'disconnect',
        'completedAt': FieldValue.serverTimestamp(),
      });
      print('✅ Game $gameId ended by disconnect, winner: $winnerId');
    } catch (e) {
      print('Error ending game by disconnect: $e');
    }
  }

  /// Abandonar un juego activo
  /// Marca el juego como completado con el oponente como ganador
  Future<Map<String, dynamic>> abandonGame(String gameId) async {
    try {
      final currentUser = _auth.currentUser;
      if (currentUser == null) {
        return {'success': false, 'message': 'Not authenticated'};
      }

      final gameDoc = await _firestore.collection('games').doc(gameId).get();
      if (!gameDoc.exists) {
        return {'success': false, 'message': 'Game not found'};
      }

      final gameData = gameDoc.data()!;
      final status = gameData['status'] as String?;
      
      if (status != 'active') {
        return {'success': false, 'message': 'Game is not active'};
      }

      final player1Data = gameData['player1'] as Map<String, dynamic>;
      final player2Data = gameData['player2'] as Map<String, dynamic>;
      final player1Id = player1Data['id'] as String;
      final player2Id = player2Data['id'] as String;

      // Determinar quién es el ganador (el oponente)
      final winnerId = currentUser.uid == player1Id ? player2Id : player1Id;
      final abandonedByUsername = currentUser.uid == player1Id 
          ? player1Data['username'] as String
          : player2Data['username'] as String;

      await _firestore.collection('games').doc(gameId).update({
        'status': 'completed',
        'winner': winnerId,
        'result': 'abandoned',
        'abandonedBy': currentUser.uid,
        'abandonedByUsername': abandonedByUsername,
        'completedAt': FieldValue.serverTimestamp(),
      });

      print('✅ Game $gameId abandoned by ${currentUser.uid}, winner: $winnerId');
      return {'success': true, 'message': 'Game abandoned'};
    } catch (e) {
      print('❌ Error abandoning game: $e');
      return {'success': false, 'message': 'Failed to abandon game: $e'};
    }
  }

  /// Stream para detectar cuando un juego es abandonado
  Stream<Map<String, dynamic>?> watchAbandonedGames() {
    final currentUser = _auth.currentUser;
    if (currentUser == null) {
      return Stream.value(null);
    }

    print('🔍 Setting up listener for abandoned games');
    
    return _firestore
        .collection('games')
        .where('status', isEqualTo: 'completed')
        .where('result', isEqualTo: 'abandoned')
        .snapshots()
        .asyncMap((snapshot) async {
      for (var doc in snapshot.docs) {
        final data = doc.data();
        final player1Id = (data['player1'] as Map<String, dynamic>)['id'] as String;
        final player2Id = (data['player2'] as Map<String, dynamic>)['id'] as String;
        final abandonedBy = data['abandonedBy'] as String?;
        final abandonedByUsername = data['abandonedByUsername'] as String?;
        
        // Verificar si el usuario actual es parte de este juego
        if (player1Id != currentUser.uid && player2Id != currentUser.uid) {
          continue;
        }
        
        // Solo notificar si NO fue el usuario actual quien abandonó
        if (abandonedBy != null && abandonedBy != currentUser.uid && abandonedByUsername != null) {
          print('🔄 Game ${doc.id} was abandoned by $abandonedByUsername');
          
          return {
            'gameId': doc.id,
            'opponentUsername': abandonedByUsername,
          };
        }
      }
      return null;
    });
  }

  /// Obtener juegos activos del usuario actual
  /// Solo incluye juegos con status='active' (no completados)
  /// Los juegos completados NO se muestran, incluso si tienen restartRequest
  Future<List<Map<String, dynamic>>> getActiveGames() async {
    final currentUser = _auth.currentUser;
    if (currentUser == null) return [];

    try {
      print('🔍 Getting active games for user: ${currentUser.uid}');
      
      // Buscar SOLO juegos activos (status='active')
      // Los juegos completados NO deben aparecer en esta lista
      final allActiveGames = await _firestore
          .collection('games')
          .where('status', isEqualTo: 'active')
          .get();

      final activeGames = <Map<String, dynamic>>[];
      
      for (var doc in allActiveGames.docs) {
        final data = doc.data();
        final status = data['status'] as String?;
        
        // Verificación doble: solo incluir juegos activos
        if (status != 'active') {
          print('⚠️ Skipping game ${doc.id} with status: $status');
          continue;
        }
        
        // Verificar que el juego no esté completado (verificación adicional)
        final result = data['result'] as String?;
        final winner = data['winner'] as String?;
        final completedAt = data['completedAt'];
        if (result != null || winner != null || completedAt != null) {
          print('⚠️ Skipping game ${doc.id} - appears to be completed (result: $result, winner: $winner, completedAt: $completedAt)');
          // Limpiar el status incorrecto en Firestore
          try {
            await _firestore.collection('games').doc(doc.id).update({
              'status': 'completed',
            });
            print('🧹 Fixed game ${doc.id} - set status to completed');
          } catch (e) {
            print('⚠️ Could not fix game ${doc.id}: $e');
          }
          continue;
        }
        
        // Verificar que el tablero no esté completo (todos los espacios ocupados)
        final board = data['board'] as List?;
        if (board != null) {
          final boardList = List<String>.from(board);
          final isBoardFull = boardList.every((cell) => cell.isNotEmpty);
          if (isBoardFull) {
            // Tablero completo pero sin ganador = empate, debería estar completado
            print('⚠️ Skipping game ${doc.id} - board is full but status is active (should be draw)');
            try {
              await _firestore.collection('games').doc(doc.id).update({
                'status': 'completed',
                'result': 'draw',
                'completedAt': FieldValue.serverTimestamp(),
              });
              print('🧹 Fixed game ${doc.id} - set to draw');
            } catch (e) {
              print('⚠️ Could not fix game ${doc.id}: $e');
            }
            continue;
          }
        }
        
        final player1Data = data['player1'] as Map<String, dynamic>?;
        final player2Data = data['player2'] as Map<String, dynamic>?;
        
        if (player1Data == null || player2Data == null) {
          print('⚠️ Skipping game ${doc.id} - missing player data');
          continue;
        }
        
        final player1Id = player1Data['id'] as String?;
        final player2Id = player2Data['id'] as String?;
        
        // Verificar si el usuario actual es parte de este juego
        if (player1Id == currentUser.uid) {
          activeGames.add({
            'gameId': doc.id,
            'opponentId': player2Id,
            'opponentUsername': player2Data['username'] as String? ?? 'Unknown',
            'createdAt': (data['createdAt'] as Timestamp?)?.toDate(),
          });
          print('✅ Added active game ${doc.id} vs ${player2Data['username']}');
        } else if (player2Id == currentUser.uid) {
          activeGames.add({
            'gameId': doc.id,
            'opponentId': player1Id,
            'opponentUsername': player1Data['username'] as String? ?? 'Unknown',
            'createdAt': (data['createdAt'] as Timestamp?)?.toDate(),
          });
          print('✅ Added active game ${doc.id} vs ${player1Data['username']}');
        }
      }
      
      // Ordenar por fecha de creación (más reciente primero)
      activeGames.sort((a, b) {
        final aDate = a['createdAt'] as DateTime? ?? DateTime(1970);
        final bDate = b['createdAt'] as DateTime? ?? DateTime(1970);
        return bDate.compareTo(aDate);
      });
      
      print('✅ Found ${activeGames.length} active games (excluding completed games)');
      return activeGames;
    } catch (e) {
      print('❌ Error getting active games: $e');
      return [];
    }
  }
}

