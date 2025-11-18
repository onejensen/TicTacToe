// Check if there's a winner
const checkWinner = (board) => {
  const winPatterns = [
    [0, 1, 2], [3, 4, 5], [6, 7, 8], // rows
    [0, 3, 6], [1, 4, 7], [2, 5, 8], // columns
    [0, 4, 8], [2, 4, 6]             // diagonals
  ];

  for (const pattern of winPatterns) {
    const [a, b, c] = pattern;
    if (board[a] && board[a] === board[b] && board[a] === board[c]) {
      return { winner: board[a], pattern };
    }
  }

  return null;
};

// Check if board is full (draw)
const isBoardFull = (board) => {
  return board.every(cell => cell !== '');
};

// Validate move
const isValidMove = (board, position) => {
  return position >= 0 && position < 9 && board[position] === '';
};

module.exports = { checkWinner, isBoardFull, isValidMove };
