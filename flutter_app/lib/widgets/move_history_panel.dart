import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/game.dart';

class MoveHistoryPanel extends StatelessWidget {
  final List<GameMove> moves;
  final GamePlayer player1;
  final GamePlayer player2;
  final VoidCallback onClose;

  const MoveHistoryPanel({
    super.key,
    required this.moves,
    required this.player1,
    required this.player2,
    required this.onClose,
  });

  String _getPlayerName(String playerId) {
    if (playerId == player1.id) return player1.username;
    if (playerId == player2.id) return player2.username;
    return 'Unknown';
  }

  String _getSymbol(String playerId) {
    if (playerId == player1.id) return player1.symbol;
    if (playerId == player2.id) return player2.symbol;
    return '?';
  }

  String _getPositionLabel(int position) {
    final row = position ~/ 3 + 1;
    final col = position % 3 + 1;
    return 'Row $row, Col $col';
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isSmallScreen = screenWidth < 360;
    final panelWidth = isSmallScreen ? (screenWidth * 0.85).toDouble() : 280.0;
    
    return Container(
      width: panelWidth,
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 10,
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: EdgeInsets.all(isSmallScreen ? 12 : 16),
            decoration: BoxDecoration(
              color: Colors.blue,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 4,
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Move History',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: isSmallScreen ? 16 : 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close, color: Colors.white, size: isSmallScreen ? 20 : 24),
                  onPressed: onClose,
                ),
              ],
            ),
          ),
          Expanded(
            child: moves.isEmpty
                ? Center(
                    child: Text(
                      'No moves yet',
                      style: TextStyle(
                        color: Colors.grey,
                        fontSize: isSmallScreen ? 13 : 14,
                      ),
                    ),
                  )
                : ListView.builder(
                    itemCount: moves.length,
                    itemBuilder: (context, index) {
                      final move = moves[index];
                      final moveNumber = index + 1;
                      final playerName = _getPlayerName(move.playerId);
                      final symbol = _getSymbol(move.playerId);
                      final position = _getPositionLabel(move.position);
                      final time = DateFormat('HH:mm:ss').format(move.timestamp);

                      return ListTile(
                        dense: isSmallScreen,
                        leading: CircleAvatar(
                          radius: isSmallScreen ? 16 : 20,
                          backgroundColor:
                              symbol == 'X' ? Colors.blue : Colors.red,
                          child: Text(
                            symbol,
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: isSmallScreen ? 14 : 16,
                            ),
                          ),
                        ),
                        title: Text(
                          'Move $moveNumber: $playerName',
                          style: TextStyle(fontSize: isSmallScreen ? 13 : 14),
                        ),
                        subtitle: Text(
                          '$position\n$time',
                          style: TextStyle(fontSize: isSmallScreen ? 11 : 12),
                        ),
                        isThreeLine: true,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
