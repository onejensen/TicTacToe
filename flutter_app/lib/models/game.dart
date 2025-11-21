class GamePlayer {
  final String id;
  final String username;
  final String symbol;
  final int timeRemaining;

  GamePlayer({
    required this.id,
    required this.username,
    required this.symbol,
    required this.timeRemaining,
  });

  factory GamePlayer.fromJson(Map<String, dynamic> json) {
    return GamePlayer(
      id: json['id']?.toString() ?? json['_id']?.toString() ?? '',
      username: json['username'],
      symbol: json['symbol'],
      timeRemaining: json['timeRemaining'],
    );
  }
}

class GameMove {
  final String playerId;
  final int position;
  final DateTime timestamp;

  GameMove({
    required this.playerId,
    required this.position,
    required this.timestamp,
  });

  factory GameMove.fromJson(Map<String, dynamic> json) {
    return GameMove(
      playerId: json['player'],
      position: json['position'],
      timestamp: DateTime.parse(json['timestamp']),
    );
  }
}

class Game {
  final String id;
  final GamePlayer player1;
  final GamePlayer player2;
  final List<String> board;
  final String currentTurn;
  final String status;
  final String? winner;
  final String? result;
  final List<GameMove> moves;
  final DateTime? currentPlayerStartTime;
  final DateTime? gameStartTime;
  final int originalTimeLimit;

  Game({
    required this.id,
    required this.player1,
    required this.player2,
    required this.board,
    required this.currentTurn,
    required this.status,
    this.winner,
    this.result,
    required this.moves,
    this.currentPlayerStartTime,
    this.gameStartTime,
    this.originalTimeLimit = 600, // Default 10 minutes
  });

  factory Game.fromJson(Map<String, dynamic> json) {
    List<String> board;
    if (json['board'] != null && json['board'] is List) {
      board = List<String>.from(json['board'].map((e) {
        final str = e?.toString() ?? '';
        return (str.isEmpty || str == 'null' || str == 'undefined') ? '' : str;
      }));
      while (board.length < 9) {
        board.add('');
      }
      if (board.length > 9) {
        board = board.sublist(0, 9);
      }
    } else {
      board = ['', '', '', '', '', '', '', '', ''];
    }

    return Game(
      id: json['_id']?.toString() ?? json['id']?.toString() ?? '',
      player1: GamePlayer.fromJson(json['player1']),
      player2: GamePlayer.fromJson(json['player2']),
      board: board,
      currentTurn: json['currentTurn']?.toString() ?? '',
      status: json['status'] ?? 'pending',
      winner: json['winner']?.toString(),
      result: json['result'],
      moves: (json['moves'] as List?)
              ?.map((m) => GameMove.fromJson(m))
              .toList() ??
          [],
      currentPlayerStartTime: json['currentPlayerStartTime'] != null
          ? DateTime.parse(json['currentPlayerStartTime'])
          : null,
      gameStartTime: json['gameStartTime'] != null
          ? DateTime.parse(json['gameStartTime'])
          : null,
      originalTimeLimit: json['originalTimeLimit'] as int? ?? 600,
    );
  }
}
