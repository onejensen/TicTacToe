import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import 'dart:math';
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
  int _player1BaseTime = 0;
  int _player2BaseTime = 0;
  DateTime? _currentTurnStartTime;
  int _serverTimeOffsetMillis = 0;

  @override
  void initState() {
    super.initState();
    _checkFirebaseAndJoin();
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
    _gameStreamSubscription?.cancel();
    _gameStreamSubscriptionFirebase?.cancel();
    super.dispose();
  }

  void _joinGameFirebase() async {
    print('🎮 Joining game with Firebase: ${widget.gameId}');
    final firebaseService = context.read<FirebaseService>();
    
    // Cargar el juego inicial
    final game = await firebaseService.getGame(widget.gameId);
    if (game != null && mounted) {
      setState(() {
        _game = game;
      });
      _initializeTimerState(game);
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
            setState(() {
              _game = game;
            });
            _initializeTimerState(game);
            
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
              setState(() {
                _game = restartedGame;
                _connectionStatus = null;
              });
            } catch (e) {
              print('❌ Error parsing restarted game: $e');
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
    setState(() {
      _restartRequestFrom = null;
      _restartSecondsLeft = 30;
    });
  }

  void _initializeTimerState(Game game) {
    _player1BaseTime = game.player1.timeRemaining;
    _player2BaseTime = game.player2.timeRemaining;
    _currentTurnStartTime =
        game.currentPlayerStartTime ?? game.gameStartTime ?? DateTime.now();
    if (_currentTurnStartTime != null) {
      _serverTimeOffsetMillis =
          DateTime.now().millisecondsSinceEpoch -
              _currentTurnStartTime!.millisecondsSinceEpoch;
    } else {
      _serverTimeOffsetMillis = 0;
    }
    _player1DisplayTime = _player1BaseTime;
    _player2DisplayTime = _player2BaseTime;
    if (game.status == 'active') {
      _startGameTimer();
    } else {
      _gameTimer?.cancel();
    }
  }

  void _startGameTimer() {
    // Cancelar timer anterior si existe
    _gameTimer?.cancel();
    
    if (_game == null || _game!.status != 'active') {
      return;
    }
    
    print('⏰ Starting timer for game: ${_game!.id}');
    _updateDisplayedTimes();
    _gameTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _game == null || _game!.status != 'active') {
        timer.cancel();
        return;
      }
      _updateDisplayedTimes();
    });
  }

  void _updateDisplayedTimes() {
    if (_game == null || _game!.status != 'active') return;

    final nowMillis = DateTime.now().millisecondsSinceEpoch;
    final startMillis =
        (_currentTurnStartTime ?? DateTime.now()).millisecondsSinceEpoch;
    final serverNowMillis = nowMillis - _serverTimeOffsetMillis;
    int elapsed = ((serverNowMillis - startMillis) / 1000).floor();
    if (elapsed < 0) elapsed = 0;

    int player1Time = _player1BaseTime;
    int player2Time = _player2BaseTime;

    if (_game!.currentTurn == _game!.player1.id) {
      player1Time = max(0, _player1BaseTime - elapsed);
    } else {
      player2Time = max(0, _player2BaseTime - elapsed);
    }

    setState(() {
      _player1DisplayTime = player1Time;
      _player2DisplayTime = player2Time;
    });

    final isPlayer1 = _game!.player1.id == widget.currentUserId;
    final isMyTurn = _game!.currentTurn == widget.currentUserId;
    final currentPlayerTime = isPlayer1 ? player1Time : player2Time;

    if (isMyTurn && currentPlayerTime <= 0) {
      _gameTimer?.cancel();
      _handleTimeout();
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

    if (_usingFirebase) {
      _makeMoveFirebase(position);
    } else {
      final wsService = context.read<WebSocketService>();
      wsService.makeMove(widget.gameId, position);
    }
  }

  Future<void> _makeMoveFirebase(int position) async {
    print('🎯 Making move at position: $position');
    final firebaseService = context.read<FirebaseService>();
    final result = await firebaseService.makeMove(widget.gameId, position);
    
    print('🎯 Move result: $result');
    
    if (!mounted) return;
    
    if (!result['success']) {
      print('❌ Move failed: ${result['message']}');
      SnackbarUtils.show(
        context,
        result['message'] ?? 'Failed to make move',
        backgroundColor: Theme.of(context).colorScheme.error,
        icon: Icons.error_outline,
      );
    } else {
      print('✅ Move successful, waiting for stream update...');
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
    final firebaseService = context.read<FirebaseService>();
    final result = await firebaseService.requestRestart(widget.gameId);
    
    print('🔄 Restart request result: $result');
    
    if (!mounted) return;
    
    if (result['success']) {
      print('✅ Restart request sent successfully');
      SnackbarUtils.show(
        context,
        'Restart request sent',
        backgroundColor: Theme.of(context).colorScheme.primary,
        icon: Icons.refresh,
      );
    } else {
      print('❌ Failed to request restart: ${result['message']}');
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
    final result = await firebaseService.respondToRestart(widget.gameId, accept);
    
    print('🔄 Restart response result: $result');
    
    if (!mounted) return;
    
    _cancelRestartRequest();
    
    // Close game over dialog if open
    if (_gameOverDialogContext != null) {
      Navigator.of(_gameOverDialogContext!).pop();
      _gameOverDialogContext = null;
    }
    
    if (result['success']) {
      if (accept) {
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
            }
          }
        });
        
        SnackbarUtils.show(
          context,
          'Game restarted!',
          backgroundColor: Colors.green,
          icon: Icons.refresh,
        );
      }
    } else {
      SnackbarUtils.show(
        context,
        result['message'] ?? 'Failed to respond to restart',
        backgroundColor: Theme.of(context).colorScheme.error,
        icon: Icons.error_outline,
      );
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
    if (_game == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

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
          Column(
            children: [
              // Connection status
              if (_connectionStatus != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  color: Colors.orange,
                  child: Text(
                    _connectionStatus!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              
              // Restart request banner
              if (_restartRequestFrom != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  color: Colors.blue,
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Restart request ($_restartSecondsLeft s)',
                              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                            Text(
                              'from $_restartRequestFrom',
                              style: const TextStyle(color: Colors.white70, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Dismiss',
                        icon: const Icon(Icons.close, color: Colors.white),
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
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        ),
                        child: const Text('Decline'),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () {
                          print('🔄 Accept button pressed');
                          _respondToRestart(true);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        ),
                        child: const Text('Accept'),
                      ),
                    ],
                  ),
                ),

              // Opponent info (sin timer, solo nombre)
              _buildPlayerInfo(opponent, _game!.currentTurn == opponent.id, false, showTimer: false),

              // Game board
              Expanded(
                child: Center(
                  child: GameBoard(
                    board: _game!.board,
                    onCellTap: _makeMove,
                    enabled: isMyTurn && _game!.status == 'active',
                  ),
                ),
              ),

              // Current player info (sin timer, solo nombre)
              _buildPlayerInfo(currentPlayer, isMyTurn, true, showTimer: false),
              
              if (_game!.status == 'active' && _game!.currentTurn == widget.currentUserId)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    border: Border(
                      top: BorderSide(color: Colors.blue.shade300),
                      bottom: BorderSide(color: Colors.blue.shade300),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.timer, color: Colors.blue),
                      const SizedBox(width: 8),
                      Text(
                        'Your time: ${_formatTime(myDisplayTime)}',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: myDisplayTime < 60 ? Colors.red : Colors.blue,
                        ),
                      ),
                    ],
                  ),
                ),
              
              // Timer del oponente (solo se muestra si es su turno)
              if (_game!.status == 'active' && _game!.currentTurn != widget.currentUserId)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    border: Border(
                      top: BorderSide(color: Colors.grey.shade300),
                      bottom: BorderSide(color: Colors.grey.shade300),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.timer, color: Colors.grey),
                      const SizedBox(width: 8),
                      Text(
                        '${opponent.username}\'s time: ${_formatTime(opponentDisplayTime)}',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: opponentDisplayTime < 60 ? Colors.red : Colors.grey.shade700,
                        ),
                      ),
                    ],
                  ),
                ),

              // Turn indicator
              Container(
                padding: const EdgeInsets.all(16),
                color: isMyTurn ? Colors.green.shade100 : Colors.grey.shade200,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      isMyTurn ? Icons.touch_app : Icons.hourglass_empty,
                      color: isMyTurn ? Colors.green : Colors.grey,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      isMyTurn ? 'Your Turn' : 'Opponent\'s Turn',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: isMyTurn ? Colors.green : Colors.grey,
                      ),
                    ),
                  ],
                ),
              ),
            ],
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

  Widget _buildPlayerInfo(GamePlayer player, bool isActive, bool isCurrentUser, {bool showTimer = true}) {
    final displayTime = _getDisplayTimeForPlayer(player);
    return Container(
      padding: const EdgeInsets.all(16),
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
            backgroundColor: isActive ? Colors.blue : Colors.grey,
            child: Text(
              player.symbol,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isCurrentUser ? 'You (${player.username})' : player.username,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (isActive)
                  const Text(
                    'Thinking...',
                    style: TextStyle(color: Colors.blue, fontSize: 12),
                  ),
              ],
            ),
          ),
          // Solo mostrar el timer si showTimer es true (por defecto true para compatibilidad)
          if (showTimer)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: player.timeRemaining < 60 ? Colors.red : Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isActive ? Colors.blue : Colors.grey,
                  width: 2,
                ),
              ),
              child: Text(
                _formatTime(displayTime),
                style: TextStyle(
                  fontSize: 20,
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
