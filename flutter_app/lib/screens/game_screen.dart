import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import '../models/game.dart';
import '../services/websocket_service.dart';
import '../services/api_service.dart';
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

  @override
  void initState() {
    super.initState();
    _joinGame();
    _listenToGameUpdates();
  }

  @override
  void dispose() {
    _restartTimer?.cancel();
    super.dispose();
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
              );
            });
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
    if (requestedBy == widget.currentUserId) return;

    setState(() {
      _restartRequestFrom = requestedBy;
      _restartSecondsLeft = 30;
    });

    _restartTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() => _restartSecondsLeft--);
      if (_restartSecondsLeft <= 0) {
        _cancelRestartRequest();
      }
    });
  }

  void _cancelRestartRequest() {
    _restartTimer?.cancel();
    setState(() {
      _restartRequestFrom = null;
      _restartSecondsLeft = 30;
    });
  }

  void _makeMove(int position) {
    if (_game == null || _game!.status != 'active') return;
    if (_game!.currentTurn != widget.currentUserId) return;

    final wsService = context.read<WebSocketService>();
    wsService.makeMove(widget.gameId, position);
  }

  void _requestRestart() {
    final wsService = context.read<WebSocketService>();
    wsService.requestRestart(widget.gameId);

    SnackbarUtils.show(
      context,
      'Restart request sent',
      backgroundColor: Theme.of(context).colorScheme.primary,
      icon: Icons.refresh,
    );
  }

  void _respondToRestart(bool accept) {
    print('🔄 _respondToRestart called: accept=$accept, gameId=${widget.gameId}');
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
    
    print('🎮 Game Debug:');
    print('   Player1 ID: ${_game!.player1.id}');
    print('   Player2 ID: ${_game!.player2.id}');
    print('   Current User ID: ${widget.currentUserId}');
    print('   Current Turn: ${_game!.currentTurn}');
    print('   Is Player1: $isPlayer1');
    print('   Is My Turn: $isMyTurn');

    return Scaffold(
      appBar: AppBar(
        title: Text('vs ${opponent.username}'),
        actions: [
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
                  padding: const EdgeInsets.all(12),
                  color: Colors.blue,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Restart request ($_restartSecondsLeft s)',
                        style: const TextStyle(color: Colors.white),
                      ),
                      Row(
                        children: [
                          TextButton(
                            onPressed: () => _respondToRestart(false),
                            child: const Text('Decline',
                                style: TextStyle(color: Colors.white)),
                          ),
                          ElevatedButton(
                            onPressed: () => _respondToRestart(true),
                            child: const Text('Accept'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

              // Opponent info
              _buildPlayerInfo(opponent, _game!.currentTurn == opponent.id, false),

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

              // Current player info
              _buildPlayerInfo(currentPlayer, isMyTurn, true),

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
    );
  }

  Widget _buildPlayerInfo(GamePlayer player, bool isActive, bool isCurrentUser) {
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
              _formatTime(player.timeRemaining),
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: player.timeRemaining < 60 ? Colors.white : Colors.black,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
