const mongoose = require('mongoose');

const gameMoveSchema = new mongoose.Schema({
  row: {
    type: Number,
    required: true,
    min: 0,
    max: 2
  },
  col: {
    type: Number,
    required: true,
    min: 0,
    max: 2
  },
  symbol: {
    type: String,
    required: true,
    enum: ['PlayerSymbol.X', 'PlayerSymbol.O']
  },
  playerId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'User',
    required: true
  },
  timestamp: {
    type: Date,
    default: Date.now
  }
});

const gamePlayerSchema = new mongoose.Schema({
  id: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'User',
    required: true
  },
  username: {
    type: String,
    required: true
  },
  symbol: {
    type: String,
    required: true,
    enum: ['PlayerSymbol.X', 'PlayerSymbol.O']
  },
  timeRemaining: {
    type: Number,
    required: true
  },
  isConnected: {
    type: Boolean,
    default: true
  }
});

const gameSchema = new mongoose.Schema({
  players: [gamePlayerSchema],
  board: {
    type: [[String]], // 3x3 array of strings or null
    default: [
      [null, null, null],
      [null, null, null],
      [null, null, null]
    ]
  },
  status: {
    type: String,
    enum: ['GameStatus.waiting', 'GameStatus.inProgress', 'GameStatus.finished', 'GameStatus.paused'],
    default: 'GameStatus.waiting'
  },
  currentPlayerId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'User'
  },
  moves: [gameMoveSchema],
  result: {
    type: String,
    enum: ['GameResult.win', 'GameResult.lose', 'GameResult.draw', 'GameResult.forfeit']
  },
  winnerId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'User'
  },
  startedAt: Date,
  finishedAt: Date,
  gameDuration: {
    type: Number,
    required: true,
    enum: [300, 600, 900] // 5, 10, 15 minutes in seconds
  },
  restartRequested: {
    type: Boolean,
    default: false
  },
  restartRequesterId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'User'
  },
  restartRequestTime: Date,
  pausedAt: Date,
  pauseReason: String,
  disconnectionTimer: Date
}, {
  timestamps: true
});

// Index for efficient queries
gameSchema.index({ 'players.id': 1 });
gameSchema.index({ status: 1 });
gameSchema.index({ createdAt: -1 });

// Methods
gameSchema.methods.isPlayerInGame = function(playerId) {
  return this.players.some(player => player.id.toString() === playerId.toString());
};

gameSchema.methods.getPlayerBySymbol = function(symbol) {
  return this.players.find(player => player.symbol === symbol);
};

gameSchema.methods.getPlayerByUserId = function(userId) {
  return this.players.find(player => player.id.toString() === userId.toString());
};

gameSchema.methods.getOpponent = function(playerId) {
  return this.players.find(player => player.id.toString() !== playerId.toString());
};

gameSchema.methods.isValidMove = function(row, col) {
  return row >= 0 && row <= 2 && col >= 0 && col <= 2 && this.board[row][col] === null;
};

gameSchema.methods.makeMove = function(playerId, row, col) {
  try {
    // Validate it's the current player's turn
    if (this.currentPlayerId && this.currentPlayerId.toString() !== playerId.toString()) {
      return { success: false, message: 'Not your turn' };
    }
    
    // Validate the move position
    if (!this.isValidMove(row, col)) {
      return { success: false, message: 'Invalid move position' };
    }
    
    // Get player and their symbol
    const player = this.players.find(p => p.id.toString() === playerId.toString());
    if (!player) {
      return { success: false, message: 'Player not found in game' };
    }
    
    // Make the move
    this.board[row][col] = player.symbol;
    this.moves.push({
      row,
      col,
      symbol: player.symbol,
      playerId,
      timestamp: new Date()
    });
    
    // Update game status to in progress if it was waiting
    if (this.status === 'GameStatus.waiting') {
      this.status = 'GameStatus.inProgress';
      this.startedAt = new Date();
    }
    
    // Check for winner or draw
    const winner = this.checkWinner();
    if (winner) {
      this.status = 'GameStatus.finished';
      this.finishedAt = new Date();
      this.result = 'GameResult.win';
      this.winnerId = player.id;
    } else if (this.isBoardFull()) {
      this.status = 'GameStatus.finished';
      this.finishedAt = new Date();
      this.result = 'GameResult.draw';
    } else {
      // Switch to the other player
      const opponent = this.getOpponent(playerId);
      if (opponent) {
        this.currentPlayerId = opponent.id;
      }
    }
    
    return { success: true };
  } catch (error) {
    console.error('Error in makeMove:', error);
    return { success: false, message: 'Internal error processing move' };
  }
};

gameSchema.methods.checkWinner = function() {
  const board = this.board;
  
  // Check rows
  for (let i = 0; i < 3; i++) {
    if (board[i][0] && board[i][0] === board[i][1] && board[i][1] === board[i][2]) {
      return board[i][0];
    }
  }
  
  // Check columns
  for (let i = 0; i < 3; i++) {
    if (board[0][i] && board[0][i] === board[1][i] && board[1][i] === board[2][i]) {
      return board[0][i];
    }
  }
  
  // Check diagonals
  if (board[0][0] && board[0][0] === board[1][1] && board[1][1] === board[2][2]) {
    return board[0][0];
  }
  
  if (board[0][2] && board[0][2] === board[1][1] && board[1][1] === board[2][0]) {
    return board[0][2];
  }
  
  return null;
};

gameSchema.methods.isBoardFull = function() {
  return this.board.every(row => row.every(cell => cell !== null));
};

gameSchema.methods.isGameFinished = function() {
  return this.checkWinner() !== null || this.isBoardFull();
};

module.exports = mongoose.model('Game', gameSchema);