import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/game.dart';
import '../services/websocket_service.dart';
import '../services/api_service.dart';
import '../services/hybrid_service.dart';
import '../services/firebase_service.dart';
import '../utils/snackbar_utils.dart';
import '../widgets/game_board.dart';
import '../widgets/move_history_panel.dart';

class GameScreen extends StatefulWidget {
  final String gameId;
  final String currentUserId;

  const GameScreen({
    super.key,
    required this.gameId,
    required this.currentUserId,
  });

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  Game? _game;
  bool _showMoveHistory = false;
  String? _connectionStatus;
  String? _restartRequestFrom;
  Timer? _restartTimer;
  int _restartSecondsLeft = 30;
  BuildContext? _gameOverDialogContext;
  StreamSubscription<Game?>? _gameStreamSubscription; // Para WebSocket
  StreamSubscription<Map<String, dynamic>>? _gameStreamSubscriptionFirebase; // Para Firebase
  Timer? _gameTimer; // Timer para contar hacia abajo
  bool _usingFirebase = false;
  int _player1DisplayTime = 0;
  int _player2DisplayTime = 0;
  DateTime? _currentPlayerStartTime; // From Firestore - when current player's turn started
  String? _disconnectedPlayerId; // ID of disconnected player
  DateTime? _disconnectedAt; // When disconnection was detected
  Timer? _disconnectionTimer; // Timer for 2-minute countdown
  int _disconnectionSecondsLeft = 120; // 2 minutes in seconds
  StreamSubscription<bool?>? _opponentStatusSubscription; // Monitor opponent's online status
  Timer? _opponentCheckTimer; // Periodic timer to check opponent status
  final _firestore = FirebaseFirestore.instance;
  Game? _lastStableGameState; // Last known stable game state for recovery
  bool _isRecovering = false; // Flag to prevent multiple recovery attempts

  @override
  void initState() {
    super.initState();
    // Set up error handling
    FlutterError.onError = (FlutterErrorDetails details) {
      if (mounted) {
        _handleCriticalError('Rendering error: ${details.exception}');
      }
    };
    
    try {
      _checkFirebaseAndJoin();
    } catch (e, stackTrace) {
      _handleCriticalError('Initialization error: $e');
    }
  }

  void _checkFirebaseAndJoin() {
    final hybridService = context.read<HybridService>();
    _usingFirebase = HybridService.useFirebase;
    
    if (_usingFirebase) {
      _joinGameFirebase();
    } else {
      _joinGame();
    }
    _listenToGameUpdates();
  }

  @override
  void dispose() {
    _restartTimer?.cancel();
    _gameTimer?.cancel();
    _disconnectionTimer?.cancel();
    _opponentCheckTimer?.cancel();
    _opponentStatusSubscription?.cancel();
    _gameStreamSubscription?.cancel();
    _gameStreamSubscriptionFirebase?.cancel();
    super.dispose();
  }

  void _joinGameFirebase() async {
    print('🎮 Joining/reconnecting to game with Firebase: ${widget.gameId}');
    final firebaseService = context.read<FirebaseService>();
    
    // Update user's lastSeen to mark them as reconnected
    try {
      await firebaseService.updateLastSeen();
      await firebaseService.setOnlineStatus(true);
      print('✅ Marked user as online and updated lastSeen');
    } catch (e) {
      print('⚠️ Could not update online status: $e');
    }
    
    // Cargar el juego inicial
    try {
      final game = await firebaseService.getGame(widget.gameId);
      if (game != null && mounted) {
        try {
          _validateGameData(game);
          setState(() {
            _game = game;
            _lastStableGameState = game; // Store as stable state
          });
          _initializeTimerState(game);
          
          // Immediately check opponent connection status
          if (game.status == 'active') {
            _checkOpponentConnection(game, firebaseService);
            
            // Show reconnection message
            SnackbarUtils.show(
              context,
              'Reconnected to game',
              backgroundColor: Colors.green,
              icon: Icons.check_circle,
              duration: const Duration(seconds: 2),
            );
          }
        } catch (e) {
          print('❌ Invalid game data on load: $e');
          _handleNonCriticalError('Invalid game data: $e');
        }
      } else {
        print('⚠️ Game not found or null');
        if (mounted) {
          SnackbarUtils.show(
            context,
            'Game not found',
            backgroundColor: Theme.of(context).colorScheme.error,
            icon: Icons.error_outline,
          );
          // Navigate back after a delay
          Future.delayed(const Duration(seconds: 2), () {
            if (mounted) {
              Navigator.of(context).pop();
            }
          });
        }
      }
    } catch (e) {
      print('❌ Error loading game: $e');
      _handleNonCriticalError('Failed to load game: $e');
    }
  }

  void _joinGame() {
    final wsService = context.read<WebSocketService>();
    final apiService = context.read<ApiService>();
    
    print('🎮 Joining game: ${widget.gameId}');
    print('🎮 WebSocket connected: ${wsService.isConnected}');
    
    // Ensure WebSocket is connected
    if (!wsService.isConnected && apiService.token != null) {
      print('🎮 Connecting WebSocket...');
      wsService.connect(apiService.token!);
      // Wait a bit for connection
      Future.delayed(const Duration(milliseconds: 500), () {
        print('🎮 Sending join_game message');
        wsService.joinGame(widget.gameId);
      });
    } else {
      print('🎮 Sending join_game message');
      wsService.joinGame(widget.gameId);
    }
  }

  void _listenToGameUpdates() {
    if (_usingFirebase) {
      _listenToGameUpdatesFirebase();
    } else {
      _listenToGameUpdatesWebSocket();
    }
  }

  void _listenToGameUpdatesFirebase() {
    final firebaseService = context.read<FirebaseService>();
    
    print('🎮 Setting up Firestore listener for game: ${widget.gameId}');
    _gameStreamSubscriptionFirebase = firebaseService.watchGameWithRestartRequests(widget.gameId).listen(
      (data) {
        print('🎮 Stream event received for game: ${widget.gameId}');
        if (mounted) {
          final game = data['game'] as Game?;
          final restartRequest = data['restartRequest'] as Map<String, dynamic>?;
          
            if (game != null) {
            try {
              // Validate game data for corruption
              _validateGameData(game);
              
              // Check for opponent disconnection
              _checkOpponentConnection(game, firebaseService);
              
              print('🎮 Game state updated from Firestore:');
            print('   Board: ${game.board}');
            print('   Status: ${game.status}');
            print('   Current Turn: ${game.currentTurn}');
            print('   Player1: ${game.player1.username} (${game.player1.id}) - Time: ${game.player1.timeRemaining}s');
            print('   Player2: ${game.player2.username} (${game.player2.id}) - Time: ${game.player2.timeRemaining}s');
            print('   Board cells: ${game.board}');
            print('   Is current user turn: ${game.currentTurn == widget.currentUserId}');
            print('   Result: ${game.result}');
            
            // Verificar si el juego fue abandonado
            if (game.status == 'completed' && game.result == 'abandoned') {
              print('⚠️ Game was abandoned! Navigating to home...');
              // Cerrar cualquier diálogo abierto
              if (_gameOverDialogContext != null) {
                Navigator.of(_gameOverDialogContext!).pop();
                _gameOverDialogContext = null;
              }
              // Navegar a la pantalla principal
              if (mounted) {
                Navigator.of(context).popUntil((route) => route.isFirst);
              }
              return;
            }
            
            // Verificar si el juego fue reiniciado (tablero vacío y estado activo)
            final wasCompleted = _game?.status == 'completed';
            final isNowActive = game.status == 'active';
            final boardIsEmpty = game.board.every((cell) => cell.isEmpty);
            
            if (wasCompleted && isNowActive && boardIsEmpty) {
              print('🔄 Game was restarted! Clearing local state and updating...');
              // Cerrar diálogo de fin de juego si está abierto
              if (_gameOverDialogContext != null) {
                Navigator.of(_gameOverDialogContext!).pop();
                _gameOverDialogContext = null;
              }
              // Cancelar cualquier solicitud de reinicio activa
              _cancelRestartRequest();
            }
            
            // Actualizar el juego y reiniciar el timer con los nuevos valores
            print('📊 Game update received:');
            print('   Player1 timeRemaining: ${game.player1.timeRemaining}');
            print('   Player2 timeRemaining: ${game.player2.timeRemaining}');
            print('   Status: ${game.status}');
            print('   Current turn: ${game.currentTurn}');
            
            setState(() {
              _game = game;
              // Store stable game state for recovery
              _lastStableGameState = game;
            });
            
            // Update timer state (this will update currentPlayerStartTime and display)
            _initializeTimerState(game);
            
            // Ensure timer is running if game is active
            if (game.status == 'active' && _gameTimer == null) {
              print('⏰ Timer not running for active game, starting it...');
              _startGameTimer();
            }
            
            // Verificar si hay una solicitud de reinicio
            if (restartRequest != null) {
              final requestedBy = restartRequest['requestedBy'] as String?;
              print('🔄 Restart request detected: requestedBy=$requestedBy, currentUserId=${widget.currentUserId}');
              if (requestedBy != null && requestedBy != widget.currentUserId) {
                // El otro jugador solicitó reinicio
                // Solo manejar si no hay una solicitud activa o es diferente
                if (_restartRequestFrom == null || _restartRequestFrom != requestedBy) {
                  print('🔄 Handling restart request from: $requestedBy');
                  _handleRestartRequest(requestedBy);
                } else {
                  print('ℹ️ Restart request already being handled');
                }
              } else if (requestedBy == widget.currentUserId) {
                print('ℹ️ Restart request is from current user, waiting for opponent...');
              }
            } else if (_restartRequestFrom != null) {
              // La solicitud de reinicio fue cancelada o aceptada
              print('🔄 Restart request was cancelled or accepted');
              _cancelRestartRequest();
            }
            
            // Si el juego terminó, mostrar diálogo (solo si no hay solicitud de reinicio activa)
            if (game.status == 'completed' &&
                _gameOverDialogContext == null &&
                _restartRequestFrom == null) {
              _showGameOverDialogFromGame(game);
            }
            } catch (e, stackTrace) {
              print('❌ Error processing game data: $e');
              print('   Stack trace: $stackTrace');
              
              // Try to determine if it's critical or non-critical
              final errorStr = e.toString().toLowerCase();
              final isCritical = errorStr.contains('invalid') || 
                                errorStr.contains('corruption') ||
                                errorStr.contains('empty') ||
                                errorStr.contains('null');
              
              if (isCritical) {
                _handleCriticalError('Data corruption detected: $e');
              } else {
                // Non-critical error - attempt recovery
                _handleNonCriticalError('Error processing game update: $e');
              }
            }
          } else {
            print('⚠️ Game is null in stream');
          }
        } else {
          print('⚠️ Widget not mounted, ignoring update');
        }
      },
      onError: (error) {
        print('❌ Error en stream de juego: $error');
        print('   Stack trace: ${StackTrace.current}');
        
        // Stream errors are usually non-critical - attempt recovery
        _handleNonCriticalError('Connection error: $error');
      },
      cancelOnError: false, // No cancelar el stream si hay un error
    );
    print('✅ Firestore listener set up successfully');
  }

  void _listenToGameUpdatesWebSocket() {
    final wsService = context.read<WebSocketService>();

    wsService.gameStateStream.listen((game) {
      if (mounted) {
        print('🎮 Game state updated from stream:');
        print('   Board: ${game.board}');
        print('   Board length: ${game.board.length}');
        print('   Board all empty: ${game.board.every((cell) => cell.isEmpty)}');
        print('   Status: ${game.status}');
        print('   Current Turn: ${game.currentTurn}');
        print('   Player1 Time: ${game.player1.timeRemaining}');
        print('   Player2 Time: ${game.player2.timeRemaining}');
        
        // Force update state
        setState(() {
          _game = game;
        });
        _initializeTimerState(game);
        
        // If board is not empty but status is active, something is wrong
        if (game.status == 'active' && !game.board.every((cell) => cell.isEmpty)) {
          print('⚠️ WARNING: Game is active but board is not empty!');
        }
      }
    });

    wsService.messageStream.listen((message) {
      final type = message['type'];

      switch (type) {
        case 'player_disconnected':
          setState(() {
            _connectionStatus = 'Opponent disconnected. Waiting to reconnect...';
          });
          break;
        case 'player_reconnected':
          setState(() => _connectionStatus = null);
          break;
        case 'game_over':
          _showGameOverDialog(message);
          break;
        case 'game_restarted':
          // Game was restarted, force immediate state update
          _cancelRestartRequest();
          
          // Close game over dialog if open
          if (_gameOverDialogContext != null) {
            Navigator.of(_gameOverDialogContext!).pop();
            _gameOverDialogContext = null;
          }
          
          // If game data is in the message, update immediately
          if (message['game'] != null) {
            try {
              final restartedGame = Game.fromJson(message['game']);
              print('🔄 Force updating game state from game_restarted:');
              print('   Board: ${restartedGame.board}');
              print('   Status: ${restartedGame.status}');
              
              // Validate game data before using it
              _validateGameData(restartedGame);
              
              setState(() {
                _game = restartedGame;
                _connectionStatus = null;
              });
            } catch (e, stackTrace) {
              print('❌ Error parsing restarted game: $e');
              print('   Stack trace: $stackTrace');
              
              // Parsing errors are usually non-critical - attempt recovery
              _handleNonCriticalError('Error parsing game data: $e');
            }
          } else {
            // Force state update by clearing connection status
            setState(() {
              _connectionStatus = null;
            });
          }
          
          SnackbarUtils.show(
            context,
            'Game restarted!',
            backgroundColor: Colors.green,
            icon: Icons.refresh,
          );
          break;
        case 'time_update':
          // Update timer for both players
          if (message['player1Time'] != null && message['player2Time'] != null && _game != null) {
            setState(() {
              _game = Game(
                id: _game!.id,
                player1: GamePlayer(
                  id: _game!.player1.id,
                  username: _game!.player1.username,
                  symbol: _game!.player1.symbol,
                  timeRemaining: message['player1Time'],
                ),
                player2: GamePlayer(
                  id: _game!.player2.id,
                  username: _game!.player2.username,
                  symbol: _game!.player2.symbol,
                  timeRemaining: message['player2Time'],
                ),
                board: _game!.board,
                currentTurn: _game!.currentTurn,
                status: _game!.status,
                winner: _game!.winner,
                result: _game!.result,
                moves: _game!.moves,
                currentPlayerStartTime: _game!.currentPlayerStartTime,
                gameStartTime: _game!.gameStartTime,
              );
            });
            if (_game != null) {
              _initializeTimerState(_game!);
            }
          }
          break;
        case 'restart_requested':
          _handleRestartRequest(message['requestedBy']);
          break;
        case 'restart_expired':
          _cancelRestartRequest();
          SnackbarUtils.show(
            context,
            'Restart request expired',
            backgroundColor: Theme.of(context).colorScheme.error,
            icon: Icons.hourglass_bottom,
          );
          break;
        case 'restart_declined':
          _cancelRestartRequest();
          SnackbarUtils.show(
            context,
            'Restart request declined',
            backgroundColor: Theme.of(context).colorScheme.error,
            icon: Icons.block,
          );
          break;
        case 'error':
          SnackbarUtils.show(
            context,
            message['message'],
            backgroundColor: Theme.of(context).colorScheme.error,
            icon: Icons.error_outline,
          );
          break;
      }
    });
  }

  void _handleRestartRequest(String requestedBy) {
    print('🔄 _handleRestartRequest called: requestedBy=$requestedBy, currentUserId=${widget.currentUserId}');
    if (requestedBy == widget.currentUserId) {
      print('⚠️ Ignoring restart request from self');
      return;
    }

    // Cerrar diálogo de game over si está abierto para permitir interacción
    if (_gameOverDialogContext != null) {
      print('🔄 Closing game over dialog to show restart banner');
      Navigator.of(_gameOverDialogContext!).pop();
      _gameOverDialogContext = null;
    }

    // Cancelar timer anterior si existe
    _restartTimer?.cancel();

    // Lock game state and timers - stop the game timer
    _gameTimer?.cancel();
    print('🔒 Locking game state and timers due to restart request');

    print('🔄 Setting restart request state');
    setState(() {
      _restartRequestFrom = requestedBy;
      _restartSecondsLeft = 30;
    });

    _restartTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() {
          _restartSecondsLeft--;
          if (_restartSecondsLeft <= 0) {
            _cancelRestartRequest();
            timer.cancel();
          }
        });
      } else {
        timer.cancel();
      }
    });
    print('✅ Restart request banner should now be visible');
  }

  void _cancelRestartRequest() {
    _restartTimer?.cancel();
    final wasLocked = _restartRequestFrom != null;
    
    setState(() {
      _restartRequestFrom = null;
      _restartSecondsLeft = 30;
    });
    
    // Unlock game state and timers - restart the game timer if game is active
    if (wasLocked && _game != null && _game!.status == 'active') {
      print('🔓 Unlocking game state and timers - restarting timer');
      _startGameTimer();
    }
  }

  void _initializeTimerState(Game game) {
    try {
      // Validate game data first
      _validateGameData(game);
      
      // Check if turn changed
      final previousTurn = _game?.currentTurn;
      final currentTurn = game.currentTurn;
      final turnChanged = previousTurn != null && previousTurn != currentTurn;
      final isFirstInit = _game == null;
      
      // If turn changed, immediately set start time to NOW (don't wait for Firestore)
      // This ensures the timer starts counting immediately
      if (turnChanged) {
        _currentPlayerStartTime = DateTime.now();
        print('🔄 Turn changed: ${previousTurn} -> ${currentTurn}');
        print('   Setting turn start time to NOW (immediate)');
      } else if (game.currentPlayerStartTime != null) {
        // Use Firestore's timestamp if available (for accuracy)
        _currentPlayerStartTime = game.currentPlayerStartTime;
      } else if (_currentPlayerStartTime == null) {
        // Fallback if not set yet (first init)
        _currentPlayerStartTime = DateTime.now();
      }
      // If turn didn't change, keep existing _currentPlayerStartTime
      
      print('⏰ Timer state updated:');
      print('   Player1 timeRemaining: ${game.player1.timeRemaining}s');
      print('   Player2 timeRemaining: ${game.player2.timeRemaining}s');
      print('   Current turn: ${game.currentTurn}');
      print('   Turn started at: $_currentPlayerStartTime');
      
      // Update display immediately
      _updateDisplayedTimes(game);
      
      if (game.status == 'active') {
        _startGameTimer();
      } else {
        _gameTimer?.cancel();
      }
    } catch (e, stackTrace) {
      print('❌ Error initializing timer state: $e');
      print('   Stack trace: $stackTrace');
      
      // Timer errors are usually non-critical - try to recover
      _handleNonCriticalError('Timer initialization error: $e', showFeedback: false);
    }
  }
  
  void _updateDisplayedTimes(Game game) {
    if (game.status != 'active') return;
    
    // If restart request is active, lock timers (don't update)
    if (_restartRequestFrom != null) {
      print('🔒 Timer locked due to restart request - not updating');
      return;
    }
    
    // If opponent is disconnected, lock timers (don't update)
    if (_disconnectedPlayerId != null) {
      print('🔒 Timer locked due to opponent disconnection - not updating');
      return;
    }
    
    // Calculate elapsed time since current player's turn started
    int elapsed = 0;
    if (_currentPlayerStartTime != null) {
      elapsed = DateTime.now().difference(_currentPlayerStartTime!).inSeconds;
      elapsed = max(0, elapsed); // Ensure non-negative
    }
    
    // Get player IDs
    final player1Id = game.player1.id;
    final player2Id = game.player2.id;
    final currentTurnId = game.currentTurn;
    
    // Calculate displayed times:
    // - Active player: timeRemaining - elapsed (counts down)
    // - Inactive player: timeRemaining (paused)
    int player1Time = game.player1.timeRemaining;
    int player2Time = game.player2.timeRemaining;
    
    if (currentTurnId == player1Id) {
      // Player 1's turn - count down their timer
      player1Time = max(0, game.player1.timeRemaining - elapsed);
      // Player 2's timer is paused
      player2Time = game.player2.timeRemaining;
    } else if (currentTurnId == player2Id) {
      // Player 2's turn - count down their timer
      player2Time = max(0, game.player2.timeRemaining - elapsed);
      // Player 1's timer is paused
      player1Time = game.player1.timeRemaining;
    }
    
    // Update UI
    setState(() {
      _player1DisplayTime = player1Time;
      _player2DisplayTime = player2Time;
    });
    
    // Check for timeout
    final isPlayer1 = game.player1.id == widget.currentUserId;
    final isMyTurn = game.currentTurn == widget.currentUserId;
    final currentPlayerTime = isPlayer1 ? player1Time : player2Time;
    
    if (isMyTurn && currentPlayerTime <= 0 && elapsed >= 1) {
      print('⏰ Timeout detected!');
      _gameTimer?.cancel();
      _handleTimeout();
    }
  }

  void _startGameTimer() {
    // Cancel previous timer if exists
    _gameTimer?.cancel();
    
    if (_game == null || _game!.status != 'active') {
      return;
    }
    
    print('⏰ Starting timer for game: ${_game!.id}');
    
    // Update immediately (don't wait for first update)
    _updateDisplayedTimes(_game!);
    
    // Start periodic timer to update display every 100ms for smooth updates
    // We calculate elapsed time locally using Firestore's currentPlayerStartTime
    _gameTimer = Timer.periodic(const Duration(milliseconds: 100), (timer) {
      if (!mounted || _game == null || _game!.status != 'active') {
        timer.cancel();
        _gameTimer = null;
        return;
      }
      
      // Update display using current game state
      _updateDisplayedTimes(_game!);
    });
  }

  // Removed _updateDisplayedTimes - we just use Firestore values directly

  void _checkOpponentConnection(Game game, FirebaseService firebaseService) {
    if (game.status != 'active') {
      // Game is not active, cancel all timers
      _opponentStatusSubscription?.cancel();
      _opponentCheckTimer?.cancel();
      if (_disconnectionTimer != null) {
        _disconnectionTimer?.cancel();
        _disconnectionTimer = null;
        setState(() {
          _disconnectedPlayerId = null;
          _disconnectedAt = null;
          _disconnectionSecondsLeft = 120;
          _connectionStatus = null;
        });
      }
      return;
    }

    // Get opponent ID
    final opponentId = game.player1.id == widget.currentUserId 
        ? game.player2.id 
        : game.player1.id;
    
    // Cancel existing subscriptions/timers
    _opponentStatusSubscription?.cancel();
    _opponentCheckTimer?.cancel();
    
    // Check immediately first
    _checkOpponentStatusImmediately(opponentId, game);
    
    // Monitor opponent's online status continuously
    _opponentStatusSubscription = firebaseService.watchUserOnlineStatus(opponentId).listen((isOnline) {
      if (!mounted) return;
      _checkOpponentStatusImmediately(opponentId, game);
    });
    
    // Also periodically check lastSeen (every 5 seconds for faster detection)
    _opponentCheckTimer = Timer.periodic(const Duration(seconds: 5), (timer) {
      if (!mounted || _game == null || _game!.status != 'active') {
        timer.cancel();
        return;
      }
      _checkOpponentStatusImmediately(opponentId, _game!);
    });
  }

  void _checkOpponentStatusImmediately(String opponentId, Game game) {
    if (!mounted || game.status != 'active') return;
    
    final now = DateTime.now();
    final wasDisconnected = _disconnectedPlayerId != null;
    
    _firestore.collection('users').doc(opponentId).get().then((doc) {
      if (!mounted || !doc.exists) return;
      
      final userData = doc.data();
      final isOnline = userData?['isOnline'] as bool? ?? false;
      final lastSeen = (userData?['lastSeen'] as Timestamp?)?.toDate();
      
      if (lastSeen != null) {
        final timeSinceLastSeen = now.difference(lastSeen).inSeconds;
        
        // If opponent is offline or hasn't been seen for more than 30 seconds, consider them disconnected
        if ((!isOnline || timeSinceLastSeen > 30) && !wasDisconnected) {
          _handleOpponentDisconnection(opponentId, game);
        } else if (isOnline && timeSinceLastSeen <= 30 && wasDisconnected) {
          // Opponent reconnected
          _handleOpponentReconnection();
        }
      } else if (!isOnline && !wasDisconnected) {
        // No lastSeen but offline - treat as disconnected
        _handleOpponentDisconnection(opponentId, game);
      }
    });
  }

  void _handleOpponentDisconnection(String opponentId, Game game) {
    print('🔌 Opponent disconnected: $opponentId');
    
    // Stop game timer
    _gameTimer?.cancel();
    
    // Set disconnection state
    setState(() {
      _disconnectedPlayerId = opponentId;
      _disconnectedAt = DateTime.now();
      _disconnectionSecondsLeft = 120; // 2 minutes
      _connectionStatus = 'Opponent disconnected. Waiting for reconnection...';
    });
    
    // Start 2-minute countdown
    _disconnectionTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      
      setState(() {
        _disconnectionSecondsLeft--;
        
        final minutes = _disconnectionSecondsLeft ~/ 60;
        final seconds = _disconnectionSecondsLeft % 60;
        _connectionStatus = 'Opponent disconnected. Reconnecting in ${minutes}:${seconds.toString().padLeft(2, '0')}...';
      });
      
      if (_disconnectionSecondsLeft <= 0) {
        timer.cancel();
        _disconnectionTimer = null;
        _handleDisconnectionTimeout(game);
      }
    });
  }

  void _handleOpponentReconnection() {
    print('✅ Opponent reconnected - resuming game automatically');
    
    // Cancel disconnection timer
    _disconnectionTimer?.cancel();
    _disconnectionTimer = null;
    
    // Resume game immediately - no replay request needed
    setState(() {
      _disconnectedPlayerId = null;
      _disconnectedAt = null;
      _disconnectionSecondsLeft = 120;
      _connectionStatus = null;
    });
    
    // Restart game timer
    if (_game != null && _game!.status == 'active') {
      _startGameTimer();
    }
    
    // Show brief message that opponent reconnected
    SnackbarUtils.show(
      context,
      'Opponent reconnected - game resumed',
      backgroundColor: Colors.green,
      icon: Icons.wifi,
      duration: const Duration(seconds: 2),
    );
  }

  Future<void> _handleDisconnectionTimeout(Game game) async {
    print('⏰ Disconnection timeout - ending game');
    
    if (!_usingFirebase || _game == null) return;
    
    // Current player wins by opponent disconnect
    final firebaseService = context.read<FirebaseService>();
    try {
      await firebaseService.endGameByDisconnect(widget.gameId, widget.currentUserId);
      print('✅ Game ended by disconnect timeout');
    } catch (e) {
      print('❌ Error ending game by disconnect: $e');
    }
  }

  /// Handle non-critical errors - attempt to recover by reloading game state
  /// Shows visual feedback to the player
  Future<void> _handleNonCriticalError(String errorMessage, {bool showFeedback = true}) async {
    print('⚠️ Non-critical error: $errorMessage');
    
    if (!mounted || _isRecovering) return;
    
    setState(() {
      _isRecovering = true;
    });
    
    // Show visual feedback
    if (showFeedback && mounted) {
      SnackbarUtils.show(
        context,
        'An error occurred. Attempting to recover...',
        backgroundColor: Colors.orange,
        icon: Icons.warning_amber_rounded,
        duration: const Duration(seconds: 3),
      );
    }
    
    try {
      // Attempt to reload game state from Firestore
      if (_usingFirebase) {
        final firebaseService = context.read<FirebaseService>();
        final game = await firebaseService.getGame(widget.gameId);
        
        if (game != null && mounted) {
          try {
            // Validate the reloaded game
            _validateGameData(game);
            
            // Restore to stable state
            setState(() {
              _game = game;
              _lastStableGameState = game; // Update stable state
              _isRecovering = false;
            });
            
            // Reinitialize timer state
            _initializeTimerState(game);
            
            // Show success feedback
            if (mounted && showFeedback) {
              SnackbarUtils.show(
                context,
                'Game state recovered successfully',
                backgroundColor: Colors.green,
                icon: Icons.check_circle,
                duration: const Duration(seconds: 2),
              );
            }
            
            print('✅ Game state recovered successfully');
            return;
          } catch (e) {
            print('❌ Reloaded game data is also invalid: $e');
            // If reloaded data is also invalid, it's a critical error
            setState(() {
              _isRecovering = false;
            });
            _handleCriticalError('Data corruption persists after reload: $e');
            return;
          }
        }
      }
      
      // If we have a last stable state, try to restore it
      if (_lastStableGameState != null && mounted) {
        try {
          _validateGameData(_lastStableGameState!);
          
          setState(() {
            _game = _lastStableGameState;
            _isRecovering = false;
          });
          
          _initializeTimerState(_lastStableGameState!);
          
          if (mounted && showFeedback) {
            SnackbarUtils.show(
              context,
              'Restored to last stable game state',
              backgroundColor: Colors.blue,
              icon: Icons.restore,
              duration: const Duration(seconds: 2),
            );
          }
          
          print('✅ Restored to last stable game state');
          return;
        } catch (e) {
          print('❌ Last stable state is also invalid: $e');
          setState(() {
            _isRecovering = false;
          });
          _handleCriticalError('Cannot recover from error: $e');
          return;
        }
      }
      
      // If we can't recover, it's a critical error
      setState(() {
        _isRecovering = false;
      });
      _handleCriticalError('Unable to recover game state: $errorMessage');
    } catch (e, stackTrace) {
      print('❌ Error during recovery attempt: $e');
      print('   Stack trace: $stackTrace');
      if (mounted) {
        setState(() {
          _isRecovering = false;
        });
      }
      _handleCriticalError('Recovery failed: $e');
    }
  }

  /// Handle critical errors (data corruption, rendering failures)
  /// Redirects player to game lobby
  void _handleCriticalError(String errorMessage) {
    print('🚨 CRITICAL ERROR: $errorMessage');
    
    if (!mounted) return;
    
    // Cancel all timers and subscriptions
    _restartTimer?.cancel();
    _gameTimer?.cancel();
    _disconnectionTimer?.cancel();
    _opponentCheckTimer?.cancel();
    _opponentStatusSubscription?.cancel();
    _gameStreamSubscription?.cancel();
    _gameStreamSubscriptionFirebase?.cancel();
    
    // Close any open dialogs
    if (_gameOverDialogContext != null) {
      Navigator.of(_gameOverDialogContext!).pop();
      _gameOverDialogContext = null;
    }
    
    // Show error dialog and redirect to lobby
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.error_outline, color: Colors.red),
            SizedBox(width: 8),
            Text('Critical Error'),
          ],
        ),
        content: Text(
          'A critical error occurred:\n\n$errorMessage\n\nYou will be redirected to the game lobby.',
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop(); // Close dialog
              _redirectToLobby();
            },
            child: const Text('Go to Lobby'),
          ),
        ],
      ),
    );
  }

  /// Redirect to game lobby (home screen)
  void _redirectToLobby() {
    if (!mounted) return;
    
    try {
      // Navigate back to home screen (lobby)
      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (e) {
      print('❌ Error redirecting to lobby: $e');
      // If navigation fails, try pushReplacement
      try {
        Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
      } catch (e2) {
        print('❌ Failed to redirect: $e2');
      }
    }
  }

  /// Validate game data for corruption
  void _validateGameData(Game game) {
    // Check for null or invalid data
    if (game.id.isEmpty) {
      throw Exception('Game ID is empty');
    }
    
    if (game.player1.id.isEmpty || game.player2.id.isEmpty) {
      throw Exception('Player IDs are invalid');
    }
    
    if (game.board.length != 9) {
      throw Exception('Board has invalid size: ${game.board.length}');
    }
    
    // Check for invalid board values
    for (var i = 0; i < game.board.length; i++) {
      final cell = game.board[i];
      if (cell != '' && cell != 'X' && cell != 'O') {
        throw Exception('Invalid board value at position $i: $cell');
      }
    }
    
    // Check for invalid time values
    if (game.player1.timeRemaining < 0 || game.player2.timeRemaining < 0) {
      throw Exception('Invalid time remaining values');
    }
    
    // Check for invalid status
    final validStatuses = ['pending', 'active', 'completed', 'paused'];
    if (!validStatuses.contains(game.status)) {
      throw Exception('Invalid game status: ${game.status}');
    }
    
    // Check for invalid currentTurn
    if (game.status == 'active' && 
        game.currentTurn != game.player1.id && 
        game.currentTurn != game.player2.id) {
      throw Exception('Invalid current turn: ${game.currentTurn}');
    }
  }

  Future<void> _updateTimersInFirestore() async {
    if (!_usingFirebase || _game == null) return;
    
    try {
      final firebaseService = context.read<FirebaseService>();
      await firebaseService.updateGameTimers(
        widget.gameId,
        _game!.player1.timeRemaining,
        _game!.player2.timeRemaining,
      );
    } catch (e) {
      print('❌ Error updating timers in Firestore: $e');
    }
  }

  Future<void> _handleTimeout() async {
    if (!_usingFirebase || _game == null) return;
    
    final isPlayer1 = _game!.player1.id == widget.currentUserId;
    final winnerId = isPlayer1 ? _game!.player2.id : _game!.player1.id;
    
    try {
      final firebaseService = context.read<FirebaseService>();
      await firebaseService.endGameByTimeout(widget.gameId, winnerId);
      print('✅ Game ended by timeout, winner: $winnerId');
      
      // El stream de Firestore actualizará automáticamente el estado del juego
      // y mostrará el diálogo de fin de juego
    } catch (e) {
      print('❌ Error handling timeout: $e');
    }
  }

  void _makeMove(int position) {
    if (_game == null || _game!.status != 'active') return;
    if (_game!.currentTurn != widget.currentUserId) return;
    
    // Lock: Don't allow moves when restart request is active
    if (_restartRequestFrom != null) {
      print('🔒 Move blocked - restart request is active');
      SnackbarUtils.show(
        context,
        'Cannot make moves while restart request is pending',
        backgroundColor: Theme.of(context).colorScheme.error,
        icon: Icons.lock,
      );
      return;
    }
    
    // Lock: Don't allow moves when opponent is disconnected
    if (_disconnectedPlayerId != null) {
      print('🔒 Move blocked - opponent is disconnected');
      SnackbarUtils.show(
        context,
        'Cannot make moves while opponent is disconnected',
        backgroundColor: Theme.of(context).colorScheme.error,
        icon: Icons.wifi_off,
      );
      return;
    }

    if (_usingFirebase) {
      _makeMoveFirebase(position);
    } else {
      final wsService = context.read<WebSocketService>();
      wsService.makeMove(widget.gameId, position);
    }
  }

  Future<void> _makeMoveFirebase(int position) async {
    if (_game == null) return;
    
    try {
      print('🎯 Making move at position: $position');
      
      // Optimistically update the board and switch turn immediately
      // This makes the UI feel instant, then Firestore will confirm/update
      final currentTurnId = _game!.currentTurn;
      final player1Id = _game!.player1.id;
      final player2Id = _game!.player2.id;
      final isPlayer1 = currentTurnId == player1Id;
      final nextTurnId = isPlayer1 ? player2Id : player1Id;
      final symbol = isPlayer1 ? _game!.player1.symbol : _game!.player2.symbol;
      
      // Update board immediately
      final newBoard = List<String>.from(_game!.board);
      newBoard[position] = symbol;
      
      // Calculate elapsed time and update timeRemaining
      int elapsed = 0;
      if (_currentPlayerStartTime != null) {
        elapsed = DateTime.now().difference(_currentPlayerStartTime!).inSeconds;
        elapsed = max(0, elapsed);
      }
      
      // Update timeRemaining for the player who just moved
      int newP1Time = _game!.player1.timeRemaining;
      int newP2Time = _game!.player2.timeRemaining;
      if (isPlayer1) {
        newP1Time = max(0, _game!.player1.timeRemaining - elapsed);
      } else {
        newP2Time = max(0, _game!.player2.timeRemaining - elapsed);
      }
      
      // Store current state as stable before optimistic update
      final previousStableState = _lastStableGameState;
      
      // Optimistically update game state
      setState(() {
        _game = Game(
          id: _game!.id,
          player1: GamePlayer(
            id: _game!.player1.id,
            username: _game!.player1.username,
            symbol: _game!.player1.symbol,
            timeRemaining: newP1Time,
          ),
          player2: GamePlayer(
            id: _game!.player2.id,
            username: _game!.player2.username,
            symbol: _game!.player2.symbol,
            timeRemaining: newP2Time,
          ),
          board: newBoard,
          currentTurn: nextTurnId,
          status: _game!.status,
          winner: _game!.winner,
          result: _game!.result,
          moves: _game!.moves,
          currentPlayerStartTime: DateTime.now(), // Set immediately for new turn
          gameStartTime: _game!.gameStartTime,
          originalTimeLimit: _game!.originalTimeLimit,
        );
      });
      
      // Immediately reset timer start time for the new turn
      _currentPlayerStartTime = DateTime.now();
      _updateDisplayedTimes(_game!);
      
      // Ensure timer is running immediately
      if (_game!.status == 'active' && (_gameTimer == null || !_gameTimer!.isActive)) {
        _startGameTimer();
      }
      
      print('✅ Move applied optimistically, turn switched to: $nextTurnId');
      
      // Now send to Firestore (it will confirm/update via stream)
      final firebaseService = context.read<FirebaseService>();
      final result = await firebaseService.makeMove(widget.gameId, position);
      
      print('🎯 Move result: $result');
      
      if (!mounted) return;
      
      if (!result['success']) {
        print('❌ Move failed: ${result['message']}');
        // Revert optimistic update - reload from Firestore
        try {
          final game = await firebaseService.getGame(widget.gameId);
          if (game != null && mounted) {
            try {
              _validateGameData(game);
              setState(() {
                _game = game;
                _lastStableGameState = game;
              });
              _initializeTimerState(game);
            } catch (e) {
              // If reloaded game is invalid, restore previous stable state
              if (previousStableState != null) {
                setState(() {
                  _game = previousStableState;
                });
                _initializeTimerState(previousStableState);
              }
              _handleNonCriticalError('Invalid game state after move: $e');
            }
          } else if (previousStableState != null && mounted) {
            // Restore previous stable state
            setState(() {
              _game = previousStableState;
            });
            _initializeTimerState(previousStableState);
          }
        } catch (e) {
          print('❌ Error recovering from failed move: $e');
          _handleNonCriticalError('Failed to recover from move error: $e');
        }
        
        SnackbarUtils.show(
          context,
          result['message'] ?? 'Failed to make move',
          backgroundColor: Theme.of(context).colorScheme.error,
          icon: Icons.error_outline,
        );
      } else {
        print('✅ Move successful, Firestore will confirm via stream...');
      }
    } catch (e, stackTrace) {
      print('❌ Error making move: $e');
      print('   Stack trace: $stackTrace');
      _handleNonCriticalError('Error making move: $e');
    }
  }

  void _requestRestart() {
    if (_usingFirebase) {
      _requestRestartFirebase();
    } else {
      final wsService = context.read<WebSocketService>();
      wsService.requestRestart(widget.gameId);

      SnackbarUtils.show(
        context,
        'Restart request sent',
        backgroundColor: Theme.of(context).colorScheme.primary,
        icon: Icons.refresh,
      );
    }
  }

  Future<void> _requestRestartFirebase() async {
    print('🔄 Requesting restart for game: ${widget.gameId}');
    
    // Lock game state and timers immediately when sending restart request
    _gameTimer?.cancel();
    print('🔒 Locking game state and timers - restart request being sent');
    
    final firebaseService = context.read<FirebaseService>();
    final result = await firebaseService.requestRestart(widget.gameId);
    
    print('🔄 Restart request result: $result');
    
    if (!mounted) return;
    
    if (result['success']) {
      print('✅ Restart request sent successfully');
      // Set local state to show we're waiting for opponent
      setState(() {
        _restartRequestFrom = widget.currentUserId; // Mark that we sent the request
      });
      SnackbarUtils.show(
        context,
        'Restart request sent',
        backgroundColor: Theme.of(context).colorScheme.primary,
        icon: Icons.refresh,
      );
    } else {
      print('❌ Failed to request restart: ${result['message']}');
      // Unlock if request failed
      if (_game != null && _game!.status == 'active') {
        _startGameTimer();
      }
      SnackbarUtils.show(
        context,
        result['message'] ?? 'Failed to request restart',
        backgroundColor: Theme.of(context).colorScheme.error,
        icon: Icons.error_outline,
      );
    }
  }

  void _respondToRestart(bool accept) {
    print('🔄 _respondToRestart called: accept=$accept, gameId=${widget.gameId}');
    if (_usingFirebase) {
      _respondToRestartFirebase(accept);
    } else {
      final wsService = context.read<WebSocketService>();
      wsService.respondToRestart(widget.gameId, accept);
      _cancelRestartRequest();
      
      // Close game over dialog if open
      if (_gameOverDialogContext != null) {
        Navigator.of(_gameOverDialogContext!).pop();
        _gameOverDialogContext = null;
      }
      
      if (accept) {
        print('✅ Restart accepted, clearing game state...');
        // Clear current game state immediately
        setState(() {
          _game = null;
          _connectionStatus = null;
        });
        
        // Force rejoin the game to get fresh state
        Future.delayed(const Duration(milliseconds: 800), () {
          print('🔄 Rejoining game after restart...');
          wsService.joinGame(widget.gameId);
        });
      }
    }
  }

  Future<void> _respondToRestartFirebase(bool accept) async {
    print('🔄 _respondToRestartFirebase called: accept=$accept');
    final firebaseService = context.read<FirebaseService>();
    
    if (!mounted) return;
    
    _cancelRestartRequest();
    
    // Close game over dialog if open
    if (_gameOverDialogContext != null) {
      Navigator.of(_gameOverDialogContext!).pop();
      _gameOverDialogContext = null;
    }
    
    if (accept) {
      // Accept restart - proceed with normal restart logic
      final result = await firebaseService.respondToRestart(widget.gameId, accept);
      
      print('🔄 Restart response result: $result');
      
      if (!mounted) return;
      
      if (result['success']) {
        print('✅ Restart accepted, clearing local state and reloading game...');
        // Limpiar el estado local inmediatamente
        setState(() {
          _game = null;
          _connectionStatus = null;
        });
        
        // Recargar el juego desde Firestore después de un breve delay
        // para asegurar que Firestore haya actualizado
        Future.delayed(const Duration(milliseconds: 500), () async {
          if (mounted) {
            print('🔄 Reloading game after restart...');
            final game = await firebaseService.getGame(widget.gameId);
            if (game != null && mounted) {
              print('✅ Game reloaded: board=${game.board}, status=${game.status}');
              setState(() {
                _game = game;
              });
              // Initialize timer state for the restarted game
              _initializeTimerState(game);
            }
          }
        });
        
        SnackbarUtils.show(
          context,
          'Game restarted!',
          backgroundColor: Colors.green,
          icon: Icons.refresh,
        );
      } else {
        SnackbarUtils.show(
          context,
          result['message'] ?? 'Failed to respond to restart',
          backgroundColor: Theme.of(context).colorScheme.error,
          icon: Icons.error_outline,
        );
      }
    } else {
      // Reject restart - treat as abandonment
      print('❌ Restart rejected - treating as game abandonment');
      final abandonResult = await firebaseService.abandonGame(widget.gameId);
      
      if (!mounted) return;
      
      if (abandonResult['success']) {
        // Navigate back to home - opponent will be notified via watchAbandonedGames
        SnackbarUtils.show(
          context,
          'Game abandoned',
          backgroundColor: Colors.orange,
          icon: Icons.exit_to_app,
        );
        
        // Navigate to home after a brief delay
        Future.delayed(const Duration(milliseconds: 500), () {
          if (mounted) {
            Navigator.of(context).popUntil((route) => route.isFirst);
          }
        });
      } else {
        SnackbarUtils.show(
          context,
          abandonResult['message'] ?? 'Failed to abandon game',
          backgroundColor: Theme.of(context).colorScheme.error,
          icon: Icons.error_outline,
        );
      }
    }
  }

  void _showGameOverDialogFromGame(Game game) {
    final result = game.result;
    final winner = game.winner;
    
    String title;
    String content;

    if (result == 'win') {
      if (winner == widget.currentUserId) {
        title = '🎉 You Won!';
        content = 'Congratulations!';
      } else {
        title = '😔 You Lost';
        content = 'Better luck next time!';
      }
    } else if (result == 'draw') {
      title = '🤝 Draw';
      content = 'It\'s a tie!';
    } else if (result == 'timeout') {
      if (winner == widget.currentUserId) {
        title = '⏰ Opponent Timeout';
        content = 'You won by timeout!';
      } else {
        title = '⏰ Time\'s Up';
        content = 'You lost by timeout!';
      }
    } else {
      title = '🔌 Disconnected';
      content = winner == widget.currentUserId
          ? 'You won by opponent disconnect'
          : 'You lost by disconnect';
    }

    // Store dialog context so we can close it when restart is accepted
    _gameOverDialogContext = context;
    
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        _gameOverDialogContext = dialogContext;
        return AlertDialog(
          title: Text(title),
          content: Text(content),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                _gameOverDialogContext = null;
                Navigator.pop(context);
              },
              child: const Text('Back to Home'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                _gameOverDialogContext = null;
                _requestRestart();
              },
              child: const Text('Request Restart'),
            ),
          ],
        );
      },
    );
  }

  void _showGameOverDialog(Map<String, dynamic> message) {
    final result = message['result'];
    final winner = message['winner'];
    
    String title;
    String content;

    if (result == 'win') {
      if (winner == widget.currentUserId) {
        title = '🎉 You Won!';
        content = 'Congratulations!';
      } else {
        title = '😔 You Lost';
        content = 'Better luck next time!';
      }
    } else if (result == 'draw') {
      title = '🤝 Draw';
      content = 'It\'s a tie!';
    } else if (result == 'timeout') {
      if (winner == widget.currentUserId) {
        title = '⏰ Opponent Timeout';
        content = 'You won by timeout!';
      } else {
        title = '⏰ Time\'s Up';
        content = 'You lost by timeout!';
      }
    } else {
      title = '🔌 Disconnected';
      content = winner == widget.currentUserId
          ? 'You won by opponent disconnect'
          : 'You lost by disconnect';
    }

    // Store dialog context so we can close it when restart is accepted
    _gameOverDialogContext = context;
    
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        _gameOverDialogContext = dialogContext;
        return AlertDialog(
          title: Text(title),
          content: Text(content),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                _gameOverDialogContext = null;
                Navigator.pop(context);
              },
              child: const Text('Back to Home'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                _gameOverDialogContext = null;
                _requestRestart();
              },
              child: const Text('Request Restart'),
            ),
          ],
        );
      },
    );
  }

  String _formatTime(int seconds) {
    final minutes = seconds ~/ 60;
    final secs = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  int _getDisplayTimeForPlayer(GamePlayer player) {
    if (_game == null) return player.timeRemaining;
    if (player.id == _game!.player1.id) {
      return _player1DisplayTime;
    }
    return _player2DisplayTime;
  }

  @override
  Widget build(BuildContext context) {
    // Wrap in error boundary for rendering failures
    try {
      if (_game == null) {
        // Show recovery message if recovering
        if (_isRecovering) {
          return Scaffold(
            body: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 16),
                  Text(
                    'Recovering game state...',
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ],
              ),
            ),
          );
        }
        return const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        );
      }
      
      return _buildGameContent(context);
    } catch (e, stackTrace) {
      print('❌ Error in build: $e');
      print('   Stack trace: $stackTrace');
      
      // Try to recover first
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          // If we have a stable state, try to recover
          if (_lastStableGameState != null) {
            _handleNonCriticalError('Rendering error: $e');
          } else {
            // No stable state - critical error
            _handleCriticalError('Rendering failure: $e');
          }
        }
      });
      
      // Show recovery UI
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.warning_amber_rounded, size: 48, color: Colors.orange),
              const SizedBox(height: 16),
              const Text('An error occurred. Attempting to recover...'),
              const SizedBox(height: 8),
              const CircularProgressIndicator(),
            ],
          ),
        ),
      );
    }
  }

  Widget _buildGameContent(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final screenWidth = MediaQuery.of(context).size.width;
    final isSmallScreen = screenHeight < 700 || screenWidth < 360;
    final isVerySmallScreen = screenHeight < 600 || screenWidth < 340;

    final isPlayer1 = _game!.player1.id == widget.currentUserId;
    final currentPlayer = isPlayer1 ? _game!.player1 : _game!.player2;
    final opponent = isPlayer1 ? _game!.player2 : _game!.player1;
    final isMyTurn = _game!.currentTurn == widget.currentUserId;
    final myDisplayTime = isPlayer1 ? _player1DisplayTime : _player2DisplayTime;
    final opponentDisplayTime = isPlayer1 ? _player2DisplayTime : _player1DisplayTime;
    
    print('🎮 Game Debug:');
    print('   Player1 ID: ${_game!.player1.id}');
    print('   Player2 ID: ${_game!.player2.id}');
    print('   Current User ID: ${widget.currentUserId}');
    print('   Current Turn: ${_game!.currentTurn}');
    print('   Is Player1: $isPlayer1');
    print('   Is My Turn: $isMyTurn');

    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) async {
        if (didPop) return;
        
        // Mostrar diálogo de confirmación al abandonar el juego
        final shouldPop = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('⚠️ Abandon Game?'),
            content: const Text(
              'Are you sure you want to abandon this game? '
              'Your opponent will win automatically and the game will end for both players.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Abandon Game'),
              ),
            ],
          ),
        );
        
        if (shouldPop == true && mounted) {
          // Abandonar el juego
          if (_usingFirebase) {
            final firebaseService = context.read<FirebaseService>();
            final result = await firebaseService.abandonGame(widget.gameId);
            if (result['success'] && mounted) {
              // Navegar a la pantalla principal
              Navigator.of(context).popUntil((route) => route.isFirst);
            }
          } else {
            Navigator.of(context).pop();
          }
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text('vs ${opponent.username}'),
          actions: [
          // Botón de reinicio (solo si el juego está activo o completado)
          if (_game != null && (_game!.status == 'active' || _game!.status == 'completed'))
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Request Restart',
              onPressed: () {
                _requestRestart();
              },
            ),
          IconButton(
            icon: Icon(_showMoveHistory ? Icons.close : Icons.history),
            onPressed: () {
              setState(() => _showMoveHistory = !_showMoveHistory);
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              // Always use scrollable layout for better fit
              final availableHeight = constraints.maxHeight;
              final needsScroll = availableHeight < 800 || isSmallScreen;
              
              final content = SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: availableHeight,
                  ),
                  child: IntrinsicHeight(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Recovery status
                        if (_isRecovering)
                          Container(
                            width: double.infinity,
                            padding: EdgeInsets.all(isSmallScreen ? 8 : 12),
                            color: Colors.blue,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SizedBox(
                                  width: isSmallScreen ? 14 : 16,
                                  height: isSmallScreen ? 14 : 16,
                                  child: const CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                  ),
                                ),
                                SizedBox(width: isSmallScreen ? 6 : 8),
                                Text(
                                  'Recovering game state...',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: isSmallScreen ? 12 : 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        
                        // Connection status
                        if (_connectionStatus != null && !_isRecovering)
                          Container(
                            width: double.infinity,
                            padding: EdgeInsets.all(isSmallScreen ? 8 : 12),
                            color: Colors.orange,
                            child: Text(
                              _connectionStatus!,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: isSmallScreen ? 12 : 14,
                              ),
                            ),
                          ),
                        
                        // Restart request banner
                        if (_restartRequestFrom != null)
                          Container(
                            width: double.infinity,
                            padding: EdgeInsets.symmetric(
                              horizontal: isSmallScreen ? 8 : 12,
                              vertical: isSmallScreen ? 6 : 8,
                            ),
                            color: Colors.blue,
                            child: isVerySmallScreen
                              ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Restart request ($_restartSecondsLeft s)',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: isSmallScreen ? 13 : 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              'from $_restartRequestFrom',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: isSmallScreen ? 11 : 12,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                IconButton(
                                  tooltip: 'Dismiss',
                                  icon: const Icon(Icons.close, color: Colors.white, size: 20),
                                  onPressed: () {
                                    print('🔄 Dismiss restart request (no response)');
                                    _cancelRestartRequest();
                                  },
                                ),
                                TextButton(
                                  onPressed: () {
                                    print('🔄 Decline button pressed');
                                    _respondToRestart(false);
                                  },
                                  style: TextButton.styleFrom(
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  ),
                                  child: const Text('Decline', style: TextStyle(fontSize: 12)),
                                ),
                                const SizedBox(width: 4),
                                ElevatedButton(
                                  onPressed: () {
                                    print('🔄 Accept button pressed');
                                    _respondToRestart(true);
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.green,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  ),
                                  child: const Text('Accept', style: TextStyle(fontSize: 12)),
                                ),
                              ],
                            ),
                          ],
                        )
                      : Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Restart request ($_restartSecondsLeft s)',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: isSmallScreen ? 14 : 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    'from $_restartRequestFrom',
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: isSmallScreen ? 11 : 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Dismiss',
                              icon: Icon(Icons.close, color: Colors.white, size: isSmallScreen ? 20 : 24),
                              onPressed: () {
                                print('🔄 Dismiss restart request (no response)');
                                _cancelRestartRequest();
                              },
                            ),
                            TextButton(
                              onPressed: () {
                                print('🔄 Decline button pressed');
                                _respondToRestart(false);
                              },
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.white,
                                padding: EdgeInsets.symmetric(
                                  horizontal: isSmallScreen ? 12 : 16,
                                  vertical: isSmallScreen ? 6 : 8,
                                ),
                              ),
                              child: Text('Decline', style: TextStyle(fontSize: isSmallScreen ? 12 : 14)),
                            ),
                            SizedBox(width: isSmallScreen ? 4 : 8),
                            ElevatedButton(
                              onPressed: () {
                                print('🔄 Accept button pressed');
                                _respondToRestart(true);
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.green,
                                foregroundColor: Colors.white,
                                padding: EdgeInsets.symmetric(
                                  horizontal: isSmallScreen ? 12 : 16,
                                  vertical: isSmallScreen ? 6 : 8,
                                ),
                              ),
                              child: Text('Accept', style: TextStyle(fontSize: isSmallScreen ? 12 : 14)),
                            ),
                          ],
                        ),
                          ),

                        // Opponent info (sin timer, solo nombre)
                        _buildPlayerInfo(opponent, _game!.currentTurn == opponent.id, false, showTimer: false, isSmallScreen: isSmallScreen),

                        // Game board
                        Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: isSmallScreen ? 4 : 8,
                            horizontal: isSmallScreen ? 4 : 8,
                          ),
                          child: Center(
                            child: GameBoard(
                              board: _game!.board,
                              onCellTap: _makeMove,
                              enabled: isMyTurn && _game!.status == 'active',
                            ),
                          ),
                        ),

                        // Current player info (sin timer, solo nombre)
                        _buildPlayerInfo(currentPlayer, isMyTurn, true, showTimer: false, isSmallScreen: isSmallScreen),
                        
                        // Current player's timer only
                        if (_game!.status == 'active')
                          Container(
                            padding: EdgeInsets.all(isSmallScreen ? 8 : 12),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade50,
                              border: Border(
                                top: BorderSide(color: Colors.grey.shade300),
                                bottom: BorderSide(color: Colors.grey.shade300),
                              ),
                            ),
                            child: Container(
                              padding: EdgeInsets.all(isSmallScreen ? 8 : 12),
                              decoration: BoxDecoration(
                                color: isMyTurn ? Colors.blue.shade50 : Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isMyTurn ? Colors.blue.shade300 : Colors.grey.shade300,
                                  width: isSmallScreen ? 1.5 : 2,
                                ),
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    'Your Time',
                                    style: TextStyle(
                                      fontSize: isSmallScreen ? 12 : 14,
                                      color: Colors.grey.shade700,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  SizedBox(height: isSmallScreen ? 6 : 8),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.timer,
                                        color: isMyTurn ? Colors.blue : Colors.grey,
                                        size: isSmallScreen ? 20 : 24,
                                      ),
                                      SizedBox(width: isSmallScreen ? 6 : 8),
                                      Text(
                                        _formatTime(myDisplayTime),
                                        style: TextStyle(
                                          fontSize: isSmallScreen ? 24 : 32,
                                          fontWeight: FontWeight.bold,
                                          color: myDisplayTime < 60 
                                              ? Colors.red 
                                              : (isMyTurn ? Colors.blue : Colors.grey.shade700),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (isMyTurn)
                                    Padding(
                                      padding: EdgeInsets.only(top: isSmallScreen ? 6 : 8),
                                      child: Text(
                                        'Counting down...',
                                        style: TextStyle(
                                          fontSize: isSmallScreen ? 11 : 12,
                                          color: Colors.blue.shade700,
                                          fontStyle: FontStyle.italic,
                                        ),
                                      ),
                                    )
                                  else
                                    Padding(
                                      padding: EdgeInsets.only(top: isSmallScreen ? 6 : 8),
                                      child: Text(
                                        'Waiting for opponent...',
                                        style: TextStyle(
                                          fontSize: isSmallScreen ? 11 : 12,
                                          color: Colors.grey.shade600,
                                          fontStyle: FontStyle.italic,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),

                        // Turn indicator
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: isSmallScreen ? 8 : 16,
                            vertical: isSmallScreen ? 8 : 12,
                          ),
                          color: isMyTurn ? Colors.green.shade100 : Colors.grey.shade200,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                isMyTurn ? Icons.touch_app : Icons.hourglass_empty,
                                color: isMyTurn ? Colors.green : Colors.grey,
                                size: isSmallScreen ? 18 : 24,
                              ),
                              SizedBox(width: isSmallScreen ? 6 : 8),
                              Text(
                                isMyTurn ? 'Your Turn' : 'Opponent\'s Turn',
                                style: TextStyle(
                                  fontSize: isSmallScreen ? 13 : 18,
                                  fontWeight: FontWeight.bold,
                                  color: isMyTurn ? Colors.green : Colors.grey,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ], // Column children
                  ), // Column
                ), // IntrinsicHeight
              ), // ConstrainedBox
              ); // SingleChildScrollView
              
              return content;
            },
          ),

          // Move history panel
          if (_showMoveHistory)
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              child: MoveHistoryPanel(
                moves: _game!.moves,
                player1: _game!.player1,
                player2: _game!.player2,
                onClose: () => setState(() => _showMoveHistory = false),
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildPlayerInfo(GamePlayer player, bool isActive, bool isCurrentUser, {bool showTimer = true, bool isSmallScreen = false}) {
    final displayTime = _getDisplayTimeForPlayer(player);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isSmallScreen ? 8 : 16,
        vertical: isSmallScreen ? 8 : 12,
      ),
      decoration: BoxDecoration(
        color: isActive ? Colors.blue.shade50 : Colors.grey.shade100,
        border: Border(
          top: BorderSide(color: Colors.grey.shade300),
          bottom: BorderSide(color: Colors.grey.shade300),
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: isSmallScreen ? 18 : 24,
            backgroundColor: isActive ? Colors.blue : Colors.grey,
            child: Text(
              player.symbol,
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: isSmallScreen ? 16 : 20,
              ),
            ),
          ),
          SizedBox(width: isSmallScreen ? 8 : 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isCurrentUser ? 'You (${player.username})' : player.username,
                  style: TextStyle(
                    fontSize: isSmallScreen ? 14 : 16,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (isActive)
                  Text(
                    'Thinking...',
                    style: TextStyle(
                      color: Colors.blue,
                      fontSize: isSmallScreen ? 11 : 12,
                    ),
                  ),
              ],
            ),
          ),
          // Solo mostrar el timer si showTimer es true (por defecto true para compatibilidad)
          if (showTimer)
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: isSmallScreen ? 12 : 16,
                vertical: isSmallScreen ? 6 : 8,
              ),
              decoration: BoxDecoration(
                color: player.timeRemaining < 60 ? Colors.red : Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isActive ? Colors.blue : Colors.grey,
                  width: isSmallScreen ? 1.5 : 2,
                ),
              ),
              child: Text(
                _formatTime(displayTime),
                style: TextStyle(
                  fontSize: isSmallScreen ? 16 : 20,
                  fontWeight: FontWeight.bold,
                  color: displayTime < 60 ? Colors.white : Colors.black,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
