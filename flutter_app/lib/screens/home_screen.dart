import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/user.dart';
import '../models/game_invite.dart';
import '../services/api_service.dart';
import '../services/hybrid_service.dart';
import '../services/firebase_service.dart';
import '../utils/snackbar_utils.dart';
import '../services/websocket_service.dart';
import 'search_users_screen.dart';
import 'game_screen.dart';
import 'login_screen.dart';

class HomeScreen extends StatefulWidget {
  final User user;

  const HomeScreen({super.key, required this.user});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  List<GameInvite> _invites = [];
  bool _isLoading = true;
  StreamSubscription<List<GameInvite>>? _invitesSubscription;
  StreamSubscription<Map<String, dynamic>?>? _acceptedInvitesSubscription;
  StreamSubscription<Map<String, dynamic>?>? _restartRequestsSubscription;
  StreamSubscription<Map<String, dynamic>?>? _abandonedGamesSubscription;
  Set<String> _processedInvites = {}; // Para evitar procesar la misma invitación múltiples veces
  Set<String> _processedRestartRequests = {}; // Para evitar procesar la misma solicitud de reinicio múltiples veces
  Set<String> _processedAbandonedGames = {}; // Para evitar procesar el mismo abandono múltiples veces
  Timer? _lastSeenTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _connectWebSocket();
    _setupInvitesStream();
    _setupAcceptedInvitesListener();
    _setupRestartRequestsListener();
    _setupAbandonedGamesListener();
    _setUserOnline();
    _startLastSeenTimer();
    _checkAndReconnectToActiveGames();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _lastSeenTimer?.cancel();
    _setUserOffline();
    _invitesSubscription?.cancel();
    _acceptedInvitesSubscription?.cancel();
    _restartRequestsSubscription?.cancel();
    _abandonedGamesSubscription?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    final hybridService = context.read<HybridService>();
    
    if (state == AppLifecycleState.paused || 
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      // App went to background
      _setUserOffline();
      _lastSeenTimer?.cancel();
    } else if (state == AppLifecycleState.resumed) {
      // App came to foreground - check for active games
      _setUserOnline();
      _startLastSeenTimer();
      _checkAndReconnectToActiveGames();
    }
  }

  Future<void> _setUserOnline() async {
    if (HybridService.useFirebase) {
      final hybridService = context.read<HybridService>();
      await hybridService.setOnlineStatus(true);
    }
  }

  Future<void> _setUserOffline() async {
    if (HybridService.useFirebase) {
      final hybridService = context.read<HybridService>();
      await hybridService.setOnlineStatus(false);
    }
  }

  void _startLastSeenTimer() {
    _lastSeenTimer?.cancel();
    if (HybridService.useFirebase) {
      final hybridService = context.read<HybridService>();
      // Update last seen every 30 seconds while app is active
      _lastSeenTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
        hybridService.updateLastSeen();
      });
    }
  }

  /// Check for active games on app start and auto-reconnect
  Future<void> _checkAndReconnectToActiveGames() async {
    if (!HybridService.useFirebase) return;
    
    try {
      final firebaseService = context.read<FirebaseService>();
      final activeGames = await firebaseService.getActiveGames();
      
      if (activeGames.isNotEmpty && mounted) {
        // Get the most recent active game
        final mostRecentGame = activeGames.first;
        final gameId = mostRecentGame['gameId'] as String?;
        final opponentUsername = mostRecentGame['opponentUsername'] as String? ?? 'Opponent';
        
        if (gameId != null) {
          print('🔄 Found active game on app start: $gameId');
          print('   Opponent: $opponentUsername');
          
          // Wait a bit for the UI to initialize
          await Future.delayed(const Duration(milliseconds: 500));
          
          if (mounted) {
            // Automatically navigate to the active game
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => GameScreen(
                  gameId: gameId,
                  currentUserId: widget.user.id,
                ),
              ),
            );
            
            // Show notification
            SnackbarUtils.show(
              context,
              'Reconnected to active game vs $opponentUsername',
              backgroundColor: Colors.green,
              icon: Icons.refresh,
              duration: const Duration(seconds: 3),
            );
          }
        }
      }
    } catch (e) {
      print('❌ Error checking for active games on startup: $e');
      // Don't show error to user - just log it
    }
  }

  void _setupInvitesStream() {
    final hybridService = context.read<HybridService>();
    final stream = hybridService.getPendingInvitesStream();
    
    if (stream != null) {
      // Usar stream de Firestore para actualizaciones en tiempo real
      _invitesSubscription = stream.listen(
        (invites) {
          if (mounted) {
            setState(() {
              _invites = invites;
              _isLoading = false;
            });
          }
        },
        onError: (error) {
          print('❌ Error en stream de invitaciones: $error');
          if (mounted) {
            setState(() => _isLoading = false);
          }
        },
      );
    } else {
      // Fallback a polling si no hay stream disponible
      _loadInvites();
      Future.delayed(const Duration(seconds: 5), _autoRefresh);
    }
  }

  void _autoRefresh() {
    if (mounted && !_isLoading && _invitesSubscription == null) {
      _loadInvites();
      Future.delayed(const Duration(seconds: 5), _autoRefresh);
    }
  }

  void _setupAcceptedInvitesListener() {
    final hybridService = context.read<HybridService>();
    if (HybridService.useFirebase) {
      final firebaseService = context.read<FirebaseService>();
      _acceptedInvitesSubscription = firebaseService.watchAcceptedSentInvites().listen(
        (data) {
          if (data != null && mounted) {
            final gameId = data['gameId'] as String?;
            final inviteId = data['inviteId'] as String?;
            
            // Evitar procesar la misma invitación múltiples veces
            if (inviteId != null && !_processedInvites.contains(inviteId)) {
              _processedInvites.add(inviteId);
              
              if (gameId != null) {
                print('🎮 Invitación aceptada! Navegando al juego: $gameId');
                // Navegar al juego
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => GameScreen(
                      gameId: gameId,
                      currentUserId: widget.user.id,
                    ),
                  ),
                ).then((_) {
                  // Limpiar el invite procesado cuando se regrese del juego
                  _processedInvites.remove(inviteId);
                });
              }
            }
          }
        },
        onError: (error) {
          print('❌ Error en stream de invitaciones aceptadas: $error');
        },
      );
    }
  }

  void _setupRestartRequestsListener() {
    final hybridService = context.read<HybridService>();
    if (HybridService.useFirebase) {
      final firebaseService = context.read<FirebaseService>();
      _restartRequestsSubscription = firebaseService.watchRestartRequestsForActiveGames().listen(
        (data) {
          if (data != null && mounted) {
            final gameId = data['gameId'] as String?;
            final opponentUsername = data['opponentUsername'] as String?;
            final expiresAt = data['expiresAt'] as DateTime?;
            
            // Verificar si la solicitud no ha expirado
            if (expiresAt != null && expiresAt.isBefore(DateTime.now())) {
              print('⚠️ Restart request expired');
              return;
            }
            
            // Evitar procesar la misma solicitud múltiples veces
            final requestKey = '$gameId-${data['requestedBy']}';
            if (!_processedRestartRequests.contains(requestKey)) {
              _processedRestartRequests.add(requestKey);
              
              if (gameId != null && opponentUsername != null) {
                print('🔄 Restart request received from $opponentUsername for game: $gameId');
                _showRestartRequestDialog(gameId, opponentUsername);
              }
            }
          }
        },
        onError: (error) {
          print('❌ Error en stream de solicitudes de reinicio: $error');
        },
      );
    }
  }

  void _showRestartRequestDialog(String gameId, String opponentUsername) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('🔄 Restart Request'),
        content: Text('$opponentUsername wants to restart the game!'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _processedRestartRequests.remove('$gameId-*');
            },
            child: const Text('Decline'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _processedRestartRequests.remove('$gameId-*');
              // Navegar al juego para que el usuario pueda ver y responder la solicitud
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => GameScreen(
                    gameId: gameId,
                    currentUserId: widget.user.id,
                  ),
                ),
              );
            },
            child: const Text('Go to Game'),
          ),
        ],
      ),
    );
  }

  @override
  void didUpdateWidget(HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Si no hay stream, recargar
    if (_invitesSubscription == null) {
      _loadInvites();
    }
  }

  void _connectWebSocket() {
    final wsService = context.read<WebSocketService>();
    final hybridService = context.read<HybridService>();
    
    // WebSocket solo funciona con backend antiguo (tiene token)
    // Con Firebase, las invitaciones se actualizan en tiempo real con Firestore streams
    if (!wsService.isConnected && hybridService.token != null) {
      wsService.connect(hybridService.token!);
    }

    // Listen for new invites, accepted invites, and restart requests
    wsService.messageStream.listen((message) {
      if (message['type'] == 'invitation') {
        // Only reload if this invite is for the current user
        final invitation = message['invitation'];
        if (invitation != null && invitation['toUserId'] == widget.user.id) {
          print('📨 Received invitation for current user, reloading invites...');
          _loadInvites();
        }
      } else if (message['type'] == 'invite_accepted') {
        _showInviteAcceptedDialog(
          message['acceptedBy'] ?? 'Player',
          message['gameId'] ?? '',
        );
      } else if (message['type'] == 'restart_requested') {
        // Para WebSocket - usar el método antiguo
        _showRestartRequestDialogWebSocket(
          message['requestedBy'] ?? 'Player',
          message['gameId'] ?? '',
        );
      }
    });
  }

  Future<void> _loadInvites() async {
    final hybridService = context.read<HybridService>();
    final invites = await hybridService.getPendingInvites();
    setState(() {
      _invites = invites;
      _isLoading = false;
    });
  }

  void _setupAbandonedGamesListener() {
    if (HybridService.useFirebase) {
      final firebaseService = context.read<FirebaseService>();
      _abandonedGamesSubscription = firebaseService.watchAbandonedGames().listen(
        (data) {
          if (data != null && mounted) {
            final gameId = data['gameId'] as String?;
            final opponentUsername = data['opponentUsername'] as String?;
            
            if (gameId != null && !_processedAbandonedGames.contains(gameId)) {
              _processedAbandonedGames.add(gameId);
              
              if (opponentUsername != null) {
                SnackbarUtils.show(
                  context,
                  '$opponentUsername abandoned the game',
                  backgroundColor: Colors.orange,
                  icon: Icons.info_outline,
                );
              }
            }
          }
        },
        onError: (error) {
          print('❌ Error en stream de juegos abandonados: $error');
        },
      );
    }
  }

  Future<void> _respondToInvite(GameInvite invite, bool accept) async {
    final hybridService = context.read<HybridService>();
    final result = await hybridService.respondToInvite(invite.id, accept);
    

    print('📨 Invite response: $result');

    if (result['success']) {
      if (accept && result['gameId'] != null) {
        print('✅ Navigating to game: ${result['gameId']}');
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => GameScreen(
              gameId: result['gameId'],
              currentUserId: widget.user.id,
            ),
          ),
        );
        // Reload invites when returning from game
        _loadInvites();
      } else {
        print('⚠️ No gameId in response or declined');
        _loadInvites();
      }
    } else {
      print('❌ Invite response failed: ${result['message']}');
      SnackbarUtils.show(
        context,
        result['message'],
        backgroundColor: Theme.of(context).colorScheme.error,
        icon: Icons.error_outline,
      );
    }
  }

  void _showInviteAcceptedDialog(String acceptedBy, String gameId) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('🎉 Invite Accepted!'),
        content: Text('$acceptedBy accepted your game invite!'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Later'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => GameScreen(
                    gameId: gameId,
                    currentUserId: widget.user.id,
                  ),
                ),
              );
            },
            child: const Text('Join Game'),
          ),
        ],
      ),
    );
  }

  // Método para WebSocket (backend antiguo)
  void _showRestartRequestDialogWebSocket(String requestedBy, String gameId) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('🔄 Restart Request'),
        content: Text('$requestedBy wants to restart the game!'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Ignore'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              // Accept the restart request first
              final wsService = context.read<WebSocketService>();
              wsService.respondToRestart(gameId, true);
              
              // Wait a bit for the restart to process, then navigate to game
              await Future.delayed(const Duration(milliseconds: 500));
              
              if (!mounted) return;
              
              // Navigate to game screen (same as accepting an invitation)
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => GameScreen(
                    gameId: gameId,
                    currentUserId: widget.user.id,
                  ),
                ),
              );
              // Reload invites when returning from game
              _loadInvites();
            },
            child: const Text('Join & Accept'),
          ),
        ],
      ),
    );
  }

  Future<void> _logout() async {
    final hybridService = context.read<HybridService>();
    final wsService = context.read<WebSocketService>();
    
    wsService.disconnect();
    await hybridService.logout();
    
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tic-Tac-Toe'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _logout,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await _loadInvites();
        },
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    color: Colors.blue.shade50,
                    child: Row(
                      children: [
                        CircleAvatar(
                          child: Text(widget.user.username[0].toUpperCase()),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.user.username,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                widget.user.email,
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: Colors.grey,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!widget.user.isEmailVerified)
                          const Chip(
                            label: Text('Unverified'),
                            backgroundColor: Colors.orange,
                          ),
                      ],
                    ),
                  ),
                  // Sección de invitaciones
                  Container(
                    padding: const EdgeInsets.all(12),
                    color: Colors.blue.shade50,
                    child: Row(
                      children: [
                        const Icon(Icons.mail, color: Colors.blue),
                        const SizedBox(width: 8),
                        const Text(
                          'Pending Invites',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: _invites.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.inbox,
                                    size: 64, color: Colors.grey.shade400),
                                const SizedBox(height: 16),
                                Text(
                                  'No pending invites',
                                  style: TextStyle(
                                    fontSize: 18,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ListView.builder(
                            itemCount: _invites.length,
                            itemBuilder: (context, index) {
                              final invite = _invites[index];
                              return Card(
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 8,
                                ),
                                child: ListTile(
                                  leading: CircleAvatar(
                                    child: Text(invite.fromUsername[0]
                                        .toUpperCase()),
                                  ),
                                  title: Text(invite.fromUsername),
                                  subtitle: Text(
                                    'Invited you to play (${invite.timeLimitDisplay})',
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.check,
                                            color: Colors.green),
                                        onPressed: () =>
                                            _respondToInvite(invite, true),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.close,
                                            color: Colors.red),
                                        onPressed: () =>
                                            _respondToInvite(invite, false),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const SearchUsersScreen()),
          );
          // Reload invites when returning from search
          _loadInvites();
        },
        icon: const Icon(Icons.search),
        label: const Text('Find Opponent'),
      ),
    );
  }
}
