const mongoose = require('mongoose');

const moveSchema = new mongoose.Schema({
  player: { type: mongoose.Schema.Types.ObjectId, ref: 'User' },
  position: { type: Number, required: true },
  timestamp: { type: Date, default: Date.now }
});

const gameSchema = new mongoose.Schema({
  player1: {
    id: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    username: String,
    symbol: { type: String, default: 'X' },
    timeRemaining: { type: Number, required: true } // in seconds
  },
  player2: {
    id: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    username: String,
    symbol: { type: String, default: 'O' },
    timeRemaining: { type: Number, required: true }
  },
  board: {
    type: [String],
    default: ['', '', '', '', '', '', '', '', '']
  },
  currentTurn: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'User'
  },
  status: {
    type: String,
    enum: ['pending', 'active', 'paused', 'completed'],
    default: 'pending'
  },
  winner: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'User'
  },
  result: {
    type: String,
    enum: ['win', 'draw', 'timeout', 'disconnect']
  },
  moves: [moveSchema],
  restartRequest: {
    requestedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User' },
    requestedAt: Date,
    expiresAt: Date
  },
  currentPlayerStartTime: Date,
  disconnectedPlayer: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'User'
  },
  disconnectedAt: Date,
  createdAt: {
    type: Date,
    default: Date.now
  },
  completedAt: Date,
  originalTimeLimit: {
    type: Number,
    default: 600 // Default 10 minutes in seconds
  }
});

module.exports = mongoose.model('Game', gameSchema);
