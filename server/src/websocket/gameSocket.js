const jwt = require('jsonwebtoken');
const Game = require('../models/Game');
const User = require('../models/User');
const { checkWinner, isBoardFull, isValidMove } = require('../utils/gameLogic');

const clients = new Map(); // userId -> WebSocket
const gameTimers = new Map(); // gameId -> interval
const gamePlayersConnected = new Map(); // gameId -> Set of connected player IDs

// Helper function to convert game object for frontend
const prepareGameForFrontend = (game) => {
  const gameData = game.toObject ? game.toObject() : game;
  gameData.player1.id = gameData.player1.id.toString();
  gameData.player2.id = gameData.player2.id.toString();
  gameData.currentTurn = gameData.currentTurn.toString();
  if (gameData.winner) gameData.winner = gameData.winner.toString();
  if (gameData.disconnectedPlayer) gameData.disconnectedPlayer = gameData.disconnectedPlayer.toString();
  
  // Ensure board is always an array of 9 strings
  if (!Array.isArray(gameData.board) || gameData.board.length !== 9) {
    gameData.board = ['', '', '', '', '', '', '', '', ''];
  }
  
  // Ensure moves is always an array
  if (!Array.isArray(gameData.moves)) {
    gameData.moves = [];
  }
  
  return gameData;
};

const initWebSocket = (wss) => {
  wss.on('connection', (ws, req) => {
    console.log('🔌 New WebSocket connection');

    // Try to authenticate using token in query string (for early auth on connect)
    try {
      const url = new URL(req.url, 'http://localhost');
      const token = url.searchParams.get('token');
      if (token) {
        const decoded = jwt.verify(token, process.env.JWT_SECRET);
        ws.userId = decoded.userId;
        clients.set(decoded.userId, ws);
        ws.send(JSON.stringify({ type: 'auth_success', userId: decoded.userId }));
        console.log(`✅ User ${decoded.userId} authenticated (query)`);
        // Mark user online
        User.findByIdAndUpdate(decoded.userId, { isOnline: true, lastLogin: new Date() }).catch(() => {});
      }
    } catch (e) {
      // ignore query auth errors; client can still send auth message
    }

    ws.on('message', async (message) => {
      try {
        const data = JSON.parse(message);
        await handleMessage(ws, data);
      } catch (error) {
        console.error('WebSocket message error:', error);
        ws.send(JSON.stringify({ type: 'error', message: 'Invalid message format' }));
      }
    });

    ws.on('close', () => {
      // Handle disconnection
      for (const [userId, client] of clients.entries()) {
        if (client === ws) {
          // Remove user from all game connected players sets
          for (const [gameId, connectedSet] of gamePlayersConnected.entries()) {
            connectedSet.delete(userId);
            // If set is empty, remove it
            if (connectedSet.size === 0) {
              gamePlayersConnected.delete(gameId);
            }
          }
          handleDisconnection(userId);
          clients.delete(userId);
          break;
        }
      }
    });
  });
};

const handleMessage = async (ws, data) => {
  const { type, token, payload } = data;

  // Authenticate
  if (type === 'auth') {
    try {
      const decoded = jwt.verify(token, process.env.JWT_SECRET);
      ws.userId = decoded.userId;
      clients.set(decoded.userId, ws);
      ws.send(JSON.stringify({ type: 'auth_success', userId: decoded.userId }));
      console.log(`✅ User ${decoded.userId} authenticated`);
      try {
        await User.findByIdAndUpdate(decoded.userId, { isOnline: true, lastLogin: new Date() });
      } catch (e) {
        console.error('Failed to mark user online:', e.message);
      }
    } catch (error) {
      ws.send(JSON.stringify({ type: 'auth_error', message: 'Invalid token' }));
    }
    return;
  }

  // Allow heartbeat without auth
  if (type === 'ping') {
    ws.send(JSON.stringify({ type: 'pong' }));
    return;
  }

  if (!ws.userId) {
    ws.send(JSON.stringify({ type: 'error', message: 'Not authenticated' }));
    return;
  }

  switch (type) {
    case 'join_game':
      await handleJoinGame(ws, payload.gameId);
      break;
    case 'make_move':
      await handleMove(ws, payload.gameId, payload.position);
      break;
    case 'request_restart':
      await handleRestartRequest(ws, payload.gameId);
      break;
    case 'respond_restart':
      await handleRestartResponse(ws, payload.gameId, payload.accept);
      break;
    default:
      ws.send(JSON.stringify({ type: 'error', message: 'Unknown message type' }));
  }
};

const handleJoinGame = async (ws, gameId) => {
  try {
    const game = await Game.findById(gameId);
    if (!game) {
      ws.send(JSON.stringify({ type: 'error', message: 'Game not found' }));
      return;
    }

    // Check if user is part of the game
    if (game.player1.id.toString() !== ws.userId && game.player2.id.toString() !== ws.userId) {
      ws.send(JSON.stringify({ type: 'error', message: 'Not part of this game' }));
      return;
    }

    // Handle reconnection
    if (game.status === 'paused' && game.disconnectedPlayer?.toString() === ws.userId) {
      game.status = 'active';
      game.disconnectedPlayer = undefined;
      game.disconnectedAt = undefined;
      await game.save();
      
      broadcastToGame(gameId, {
        type: 'player_reconnected',
        userId: ws.userId
      });
    }

    // Track connected players for this game
    if (!gamePlayersConnected.has(gameId)) {
      gamePlayersConnected.set(gameId, new Set());
    }
    gamePlayersConnected.get(gameId).add(ws.userId);

    // Start timer only when BOTH players are connected and game is active
    const connectedPlayers = gamePlayersConnected.get(gameId);
    const player1Connected = connectedPlayers.has(game.player1.id.toString());
    const player2Connected = connectedPlayers.has(game.player2.id.toString());
    
    if (game.status === 'active' && player1Connected && player2Connected && !gameTimers.has(gameId)) {
      console.log(`⏰ Starting timer for game ${gameId} - both players connected`);
      startGameTimer(gameId);
    }

    ws.send(JSON.stringify({
      type: 'game_state',
      game: prepareGameForFrontend(game)
    }));
  } catch (error) {
    console.error('Join game error:', error);
    ws.send(JSON.stringify({ type: 'error', message: 'Failed to join game' }));
  }
};

const handleMove = async (ws, gameId, position) => {
  try {
    const game = await Game.findById(gameId);
    
    if (!game || game.status !== 'active') {
      ws.send(JSON.stringify({ type: 'error', message: 'Game not active' }));
      return;
    }

    // Check if it's the player's turn
    if (game.currentTurn.toString() !== ws.userId) {
      ws.send(JSON.stringify({ type: 'error', message: 'Not your turn' }));
      return;
    }

    // Validate move
    if (!isValidMove(game.board, position)) {
      ws.send(JSON.stringify({ type: 'error', message: 'Invalid move' }));
      return;
    }

    // Determine player symbol
    const isPlayer1 = game.player1.id.toString() === ws.userId;
    const symbol = isPlayer1 ? game.player1.symbol : game.player2.symbol;

    // Calculate time taken for the move
    const now = new Date();
    let timeSpent = 0;
    
    if (game.currentPlayerStartTime) {
      timeSpent = Math.floor((now - new Date(game.currentPlayerStartTime)) / 1000);
      // Ensure non-negative and reasonable
      if (timeSpent < 0) timeSpent = 0;
    }
    
    // Update player's remaining time
    if (isPlayer1) {
      game.player1.timeRemaining = Math.max(0, game.player1.timeRemaining - timeSpent);
    } else {
      game.player2.timeRemaining = Math.max(0, game.player2.timeRemaining - timeSpent);
    }

    // Make move
    game.board[position] = symbol;
    game.moves.push({
      player: ws.userId,
      position,
      timestamp: now
    });

    // Check for winner
    const winResult = checkWinner(game.board);
    if (winResult) {
      game.status = 'completed';
      game.winner = ws.userId;
      game.result = 'win';
      game.completedAt = new Date();
      stopGameTimer(gameId);
      
      await game.save();
      
      broadcastToGame(gameId, {
        type: 'game_over',
        result: 'win',
        winner: ws.userId,
        winPattern: winResult.pattern,
        game: prepareGameForFrontend(game)
      });
      return;
    }

    // Check for draw
    if (isBoardFull(game.board)) {
      game.status = 'completed';
      game.result = 'draw';
      game.completedAt = new Date();
      stopGameTimer(gameId);
      
      await game.save();
      
      broadcastToGame(gameId, {
        type: 'game_over',
        result: 'draw',
        game: prepareGameForFrontend(game)
      });
      return;
    }

    // Switch turn
    game.currentTurn = isPlayer1 ? game.player2.id : game.player1.id;
    
    // Set start time for the next player
    game.currentPlayerStartTime = new Date();
    
    await game.save();

    // Broadcast move to both players
    broadcastToGame(gameId, {
      type: 'move_made',
      position,
      symbol,
      playerId: ws.userId,
      currentTurn: game.currentTurn.toString(),
      game: prepareGameForFrontend(game)
    });
  } catch (error) {
    console.error('Make move error:', error);
    ws.send(JSON.stringify({ type: 'error', message: 'Failed to make move' }));
  }
};

const handleRestartRequest = async (ws, gameId) => {
  try {
    const game = await Game.findById(gameId);
    
    if (!game || game.status !== 'completed') {
      ws.send(JSON.stringify({ type: 'error', message: 'Can only restart completed games' }));
      return;
    }

    game.restartRequest = {
      requestedBy: ws.userId,
      requestedAt: new Date(),
      expiresAt: new Date(Date.now() + 30000) // 30 seconds
    };
    await game.save();

    // Notify other player
    const otherPlayerId = game.player1.id.toString() === ws.userId 
      ? game.player2.id.toString() 
      : game.player1.id.toString();
    
    const requestingUser = await User.findById(ws.userId).select('username');
    
    // Send to other player (works even if they're on home screen)
    sendToUser(otherPlayerId, {
      type: 'restart_requested',
      requestedBy: requestingUser?.username || 'Player',
      gameId: gameId,
      expiresAt: game.restartRequest.expiresAt
    });

    // Set timeout to auto-reject
    setTimeout(async () => {
      const updatedGame = await Game.findById(gameId);
      if (updatedGame.restartRequest && updatedGame.status === 'completed') {
        updatedGame.restartRequest = undefined;
        await updatedGame.save();
        
        broadcastToGame(gameId, {
          type: 'restart_expired'
        });
      }
    }, 30000);

  } catch (error) {
    console.error('Restart request error:', error);
    ws.send(JSON.stringify({ type: 'error', message: 'Failed to request restart' }));
  }
};

const handleRestartResponse = async (ws, gameId, accept) => {
  try {
    console.log(`🔄 Restart response received: gameId=${gameId}, accept=${accept}, userId=${ws.userId}`);
    
    const game = await Game.findById(gameId);
    
    if (!game) {
      console.error('❌ Game not found:', gameId);
      ws.send(JSON.stringify({ type: 'error', message: 'Game not found' }));
      return;
    }
    
    if (!game.restartRequest) {
      console.error('❌ No restart request found for game:', gameId);
      ws.send(JSON.stringify({ type: 'error', message: 'No restart request found' }));
      return;
    }

    if (accept) {
      console.log('✅ Accepting restart request...');
      // Get original time limit from the game (saved when game was created)
      // Fallback to 600 (10 minutes) if not set
      const timeLimit = game.originalTimeLimit || 600;
      
      // Reset game completely using direct MongoDB update to ensure board is saved
      const emptyBoard = ['', '', '', '', '', '', '', '', ''];
      
      await Game.updateOne(
        { _id: gameId },
        {
          $set: {
            board: emptyBoard,
            currentTurn: game.player1.id,
            status: 'active',
            winner: null,
            result: null,
            moves: [],
            'player1.timeRemaining': timeLimit,
            'player2.timeRemaining': timeLimit,
            restartRequest: null,
            completedAt: null,
            disconnectedPlayer: null,
            disconnectedAt: null,
            currentPlayerStartTime: new Date() // Initialize start time for new game
          }
        }
      );
      
      console.log('✅ Game updated directly in MongoDB with empty board');
      
      // Reload game from database to ensure we have the latest state
      const updatedGame = await Game.findById(gameId);
      
      // Double-check board is empty
      if (!Array.isArray(updatedGame.board) || updatedGame.board.length !== 9 || !updatedGame.board.every(cell => cell === '')) {
        console.error('❌ Board is still not empty after update! Forcing again...');
        await Game.updateOne(
          { _id: gameId },
          { $set: { board: emptyBoard } }
        );
        // Reload again
        const reloadedGame = await Game.findById(gameId);
        updatedGame.board = reloadedGame.board;
      }
      
      console.log('🔄 Game after reset (before prepare):', {
        board: updatedGame.board,
        boardLength: updatedGame.board?.length,
        boardIsArray: Array.isArray(updatedGame.board),
        boardAllEmpty: updatedGame.board?.every(cell => cell === ''),
        status: updatedGame.status,
        movesLength: updatedGame.moves?.length,
        player1Time: updatedGame.player1.timeRemaining,
        player2Time: updatedGame.player2.timeRemaining
      });
      
      // Stop old timer if running
      stopGameTimer(gameId);
      
      // Start timer only if both players are connected
      const connectedPlayers = gamePlayersConnected.get(gameId) || new Set();
      const player1Connected = connectedPlayers.has(updatedGame.player1.id.toString());
      const player2Connected = connectedPlayers.has(updatedGame.player2.id.toString());
      
      if (player1Connected && player2Connected) {
        console.log(`⏰ Starting timer for restarted game ${gameId} - both players connected`);
        startGameTimer(gameId);
      }
      
      // Broadcast the restarted game state to all players
      // Send as game_state to ensure frontend treats it as a fresh game
      const gameData = prepareGameForFrontend(updatedGame);
      
      // Double-check board is empty
      const boardIsEmpty = gameData.board.every(cell => cell === '');
      console.log('🔄 Broadcasting restarted game:', {
        gameId,
        board: gameData.board,
        boardLength: gameData.board.length,
        boardIsEmpty: boardIsEmpty,
        boardType: Array.isArray(gameData.board) ? 'array' : typeof gameData.board,
        status: gameData.status,
        player1Time: gameData.player1.timeRemaining,
        player2Time: gameData.player2.timeRemaining,
        movesLength: gameData.moves.length
      });
      
      if (!boardIsEmpty) {
        console.error('❌ ERROR: Board is not empty after restart! Forcing empty board...');
        gameData.board = ['', '', '', '', '', '', '', '', ''];
      }
      
      // Send to both players directly via their WebSocket connections
      const player1Ws = clients.get(updatedGame.player1.id.toString());
      const player2Ws = clients.get(updatedGame.player2.id.toString());
      
      const message = JSON.stringify({
        type: 'game_restarted',
        game: gameData
      });
      
      const stateMessage = JSON.stringify({
        type: 'game_state',
        game: gameData
      });
      
      if (player1Ws) {
        player1Ws.send(message);
        player1Ws.send(stateMessage);
        console.log('✅ Sent restart to player1');
      }
      
      if (player2Ws) {
        player2Ws.send(message);
        player2Ws.send(stateMessage);
        console.log('✅ Sent restart to player2');
      }
      
      // Also broadcast via the normal method as backup
      broadcastToGame(gameId, {
        type: 'game_restarted',
        game: gameData
      });
      
      broadcastToGame(gameId, {
        type: 'game_state',
        game: gameData
      });
    } else {
      game.restartRequest = undefined;
      await game.save();
      
      broadcastToGame(gameId, {
        type: 'restart_declined'
      });
    }
  } catch (error) {
    console.error('Restart response error:', error);
    ws.send(JSON.stringify({ type: 'error', message: 'Failed to respond to restart' }));
  }
};

const handleDisconnection = async (userId) => {
  console.log(`🔌 User ${userId} disconnected`);
  try {
    await User.findByIdAndUpdate(userId, { isOnline: false });
  } catch (e) {
    console.error('Failed to mark user offline:', e.message);
  }
  
  // Find active games for this user
  const games = await Game.find({
    $or: [{ 'player1.id': userId }, { 'player2.id': userId }],
    status: 'active'
  });

  for (const game of games) {
    game.status = 'paused';
    game.disconnectedPlayer = userId;
    game.disconnectedAt = new Date();
    await game.save();

    stopGameTimer(game._id);

    // Notify other player
    const otherPlayerId = game.player1.id.toString() === userId 
      ? game.player2.id.toString() 
      : game.player1.id.toString();
    
    const otherPlayerWs = clients.get(otherPlayerId);
    if (otherPlayerWs) {
      otherPlayerWs.send(JSON.stringify({
        type: 'player_disconnected',
        userId,
        pausedUntil: new Date(Date.now() + 120000) // 2 minutes
      }));
    }

    // Set timeout for auto-forfeit
    setTimeout(async () => {
      const updatedGame = await Game.findById(game._id);
      if (updatedGame.status === 'paused' && updatedGame.disconnectedPlayer?.toString() === userId) {
        updatedGame.status = 'completed';
        updatedGame.winner = otherPlayerId;
        updatedGame.result = 'disconnect';
        updatedGame.completedAt = new Date();
        await updatedGame.save();

        const ws = clients.get(otherPlayerId);
        if (ws) {
          ws.send(JSON.stringify({
            type: 'game_over',
            result: 'disconnect',
            winner: otherPlayerId,
            game: updatedGame
          }));
        }
      }
    }, 120000); // 2 minutes
  }
};

const startGameTimer = (gameId) => {
  // Stop any existing timer for this game
  stopGameTimer(gameId);
  
  const interval = setInterval(async () => {
    try {
      const game = await Game.findById(gameId);
      if (!game || game.status !== 'active') {
        stopGameTimer(gameId);
        return;
      }

      // Calculate current time remaining based on start time
      // We do NOT update the DB every second, we just check for timeout
      // and broadcast the calculated time to keep clients in sync
      
      const now = new Date();
      let timeSpent = 0;
      
      if (game.currentPlayerStartTime) {
        timeSpent = Math.floor((now - new Date(game.currentPlayerStartTime)) / 1000);
      }
      
      let player1Time = game.player1.timeRemaining;
      let player2Time = game.player2.timeRemaining;
      
      // Only decrement the current player's time
      if (game.currentTurn.toString() === game.player1.id.toString()) {
        player1Time = Math.max(0, game.player1.timeRemaining - timeSpent);
      } else {
        player2Time = Math.max(0, game.player2.timeRemaining - timeSpent);
      }
      
      // Check for timeouts
      if (player1Time <= 0) {
        // Player 1 timeout
        game.status = 'completed';
        game.winner = game.player2.id;
        game.result = 'timeout';
        game.completedAt = new Date();
        // Update the final times
        game.player1.timeRemaining = 0;
        game.player2.timeRemaining = player2Time;
        
        await game.save();
        
        stopGameTimer(gameId);
        broadcastToGame(gameId, {
          type: 'game_over',
          result: 'timeout',
          winner: game.player2.id.toString(),
          game: prepareGameForFrontend(game)
        });
        return;
      }
      
      if (player2Time <= 0) {
        // Player 2 timeout
        game.status = 'completed';
        game.winner = game.player1.id;
        game.result = 'timeout';
        game.completedAt = new Date();
        // Update the final times
        game.player1.timeRemaining = player1Time;
        game.player2.timeRemaining = 0;
        
        await game.save();
        
        stopGameTimer(gameId);
        broadcastToGame(gameId, {
          type: 'game_over',
          result: 'timeout',
          winner: game.player1.id.toString(),
          game: prepareGameForFrontend(game)
        });
        return;
      }

      // We don't save every second anymore to reduce DB writes
      // But we do broadcast the calculated times so clients can sync if they drift
      // broadcastToGame(gameId, {
      //   type: 'time_update',
      //   player1Time: player1Time,
      //   player2Time: player2Time
      // });
      
      // Actually, let's broadcast every 5 seconds or so to ensure sync, 
      // but for now let's just rely on the client's timer and the server's timeout check.
      // If we broadcast every second, it might be too much traffic.
      // But the user requested "synchronous, no delay".
      // Broadcast time update to both players so they see synchronized timers
      // We send the BASE time (stored in DB), not the calculated time.
      // The client will subtract (now - currentPlayerStartTime) from this base time.
      broadcastToGame(gameId, {
        type: 'time_update',
        player1Time: game.player1.timeRemaining,
        player2Time: game.player2.timeRemaining
      });

    } catch (error) {
      console.error('Timer error:', error);
      stopGameTimer(gameId);
    }
  }, 1000);

  gameTimers.set(gameId, interval);
  console.log(`⏰ Timer started for game ${gameId} - monitoring timeouts`);
};

const stopGameTimer = (gameId) => {
  const interval = gameTimers.get(gameId);
  if (interval) {
    clearInterval(interval);
    gameTimers.delete(gameId);
  }
};

const broadcastToGame = (gameId, message) => {
  Game.findById(gameId).then(game => {
    if (!game) return;

    const player1Ws = clients.get(game.player1.id.toString());
    const player2Ws = clients.get(game.player2.id.toString());

    const messageStr = JSON.stringify(message);
    if (player1Ws) player1Ws.send(messageStr);
    if (player2Ws) player2Ws.send(messageStr);
  });
};

const sendToUser = (userId, message) => {
  const ws = clients.get(userId.toString());
  if (ws) {
    ws.send(JSON.stringify(message));
    console.log('📤 Sent message to user:', userId.toString(), 'type:', message.type);
  } else {
    console.log('⚠️ User not connected:', userId.toString());
  }
};

module.exports = { initWebSocket, sendToUser };
