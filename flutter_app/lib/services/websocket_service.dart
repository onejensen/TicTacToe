import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../models/game.dart';

class WebSocketService {
  // Change this to your backend WebSocket URL
  static const String wsUrl = 'ws://localhost:3000';

  WebSocketChannel? _channel;
  final _gameStateController = StreamController<Game>.broadcast();
  final _messageController = StreamController<Map<String, dynamic>>.broadcast();
  bool _isConnected = false;

  Stream<Game> get gameStateStream => _gameStateController.stream;
  Stream<Map<String, dynamic>> get messageStream => _messageController.stream;
  bool get isConnected => _isConnected;

  void connect(String token) {
    try {
      print('🔌 Connecting to WebSocket: $wsUrl');
      _channel = WebSocketChannel.connect(Uri.parse(wsUrl));
      _isConnected = true;

      // Authenticate
      print('🔌 Sending auth message');
      _channel!.sink.add(jsonEncode({
        'type': 'auth',
        'token': token,
      }));

      // Listen to messages
      _channel!.stream.listen(
        (message) {
          print('🔌 Received message: $message');
          final data = jsonDecode(message);
          _handleMessage(data);
        },
        onError: (error) {
          print('❌ WebSocket error: $error');
          _isConnected = false;
        },
        onDone: () {
          print('🔌 WebSocket closed');
          _isConnected = false;
        },
      );
    } catch (e) {
      print('❌ Connection error: $e');
      _isConnected = false;
    }
  }

  void _handleMessage(Map<String, dynamic> data) {
    final type = data['type'];

    switch (type) {
      case 'game_state':
      case 'move_made':
      case 'game_restarted':
        if (data['game'] != null) {
          print('🔄 Received game update: $type');
          print('🔄 Board state: ${data['game']['board']}');
          print('🔄 Game status: ${data['game']['status']}');
          _gameStateController.add(Game.fromJson(data['game']));
        }
        break;
      case 'game_over':
        if (data['game'] != null) {
          _gameStateController.add(Game.fromJson(data['game']));
        }
        break;
    }

    _messageController.add(data);
  }

  void joinGame(String gameId) {
    print('🎮 Joining game via WebSocket: $gameId');
    _send({
      'type': 'join_game',
      'payload': {'gameId': gameId},
    });
  }

  void makeMove(String gameId, int position) {
    _send({
      'type': 'make_move',
      'payload': {
        'gameId': gameId,
        'position': position,
      },
    });
  }

  void requestRestart(String gameId) {
    _send({
      'type': 'request_restart',
      'payload': {'gameId': gameId},
    });
  }

  void respondToRestart(String gameId, bool accept) {
    print('🔄 Sending restart response: gameId=$gameId, accept=$accept');
    _send({
      'type': 'respond_restart',
      'payload': {
        'gameId': gameId,
        'accept': accept,
      },
    });
  }

  void _send(Map<String, dynamic> data) {
    if (_channel != null && _isConnected) {
      _channel!.sink.add(jsonEncode(data));
    }
  }

  void disconnect() {
    _channel?.sink.close();
    _isConnected = false;
  }

  void dispose() {
    disconnect();
    _gameStateController.close();
    _messageController.close();
  }
}
