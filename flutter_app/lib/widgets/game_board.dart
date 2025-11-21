import 'package:flutter/material.dart';

class GameBoard extends StatelessWidget {
  final List<String> board;
  final Function(int) onCellTap;
  final bool enabled;

  const GameBoard({
    super.key,
    required this.board,
    required this.onCellTap,
    required this.enabled,
  });

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final screenWidth = MediaQuery.of(context).size.width;
    final isSmallScreen = screenHeight < 700 || screenWidth < 360;
    final isVerySmallScreen = screenHeight < 600 || screenWidth < 340;
    
    // Calculate responsive board size - leave more space for other elements
    final availableHeight = screenHeight - (isVerySmallScreen ? 400 : (isSmallScreen ? 450 : 500));
    final maxBoardSize = (screenWidth < availableHeight ? screenWidth : availableHeight) - (isVerySmallScreen ? 16 : (isSmallScreen ? 24 : 32));
    final boardSize = maxBoardSize.clamp(180.0, 400.0);
    
    return Container(
      width: boardSize,
      height: boardSize,
      margin: EdgeInsets.all(isSmallScreen ? 8 : 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 10,
            spreadRadius: 2,
          ),
        ],
      ),
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.all(isSmallScreen ? 4 : 8),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: isSmallScreen ? 4 : 8,
          mainAxisSpacing: isSmallScreen ? 4 : 8,
        ),
        itemCount: 9,
        itemBuilder: (context, index) {
          return _buildCell(index, isSmallScreen);
        },
      ),
    );
  }

  Widget _buildCell(int index, bool isSmallScreen) {
    final value = board[index];
    final isEmpty = value.isEmpty;

    return GestureDetector(
      onTap: enabled && isEmpty ? () => onCellTap(index) : null,
      child: Container(
        decoration: BoxDecoration(
          color: isEmpty
              ? (enabled ? Colors.blue.shade50 : Colors.grey.shade100)
              : Colors.white,
          borderRadius: BorderRadius.circular(isSmallScreen ? 6 : 8),
          border: Border.all(
            color: enabled && isEmpty ? Colors.blue : Colors.grey.shade300,
            width: isSmallScreen ? 1.5 : 2,
          ),
        ),
        child: Center(
          child: Text(
            value,
            style: TextStyle(
              fontSize: isSmallScreen ? 32 : 48,
              fontWeight: FontWeight.bold,
              color: value == 'X' ? Colors.blue : Colors.red,
            ),
          ),
        ),
      ),
    );
  }
}
