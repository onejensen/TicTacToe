const Game = require('../models/Game');
const GameInvitation = require('../models/GameInvitation');
const User = require('../models/User');
const jwt = require('jsonwebtoken');

// Store connected users and their socket IDs
const connectedUsers = new Map();

// Authenticate socket connection
const authenticateSocket = async (socket, token) => {
  try {
    console.log('🔐 Authenticating socket:', socket.id, 'with token:', token ? 'present' : 'missing');
    
    if (!token) {
      console.log('❌ No token provided for socket:', socket.id);
      throw new Error('No token provided');
    }
    
    const decoded = jwt.verify(token, process.env.JWT_SECRET);
    console.log('✅ Token decoded successfully:', decoded);
    
    // Add debug logging for the User model and database connection
    console.log('🔍 User model:', User ? 'Available' : 'Not available');
    console.log('🔍 Looking for user with ID:', decoded.id);
    
    const user = await User.findById(decoded.id);
    console.log('👤 User lookup result:', user ? `Found: ${user.username}` : 'Not found');
    
    if (!user) {
      console.log('❌ User not found for ID:', decoded.id);
      // Let's try a different approach to find the user
      console.log('🔍 Trying alternative user lookup...');
      const userByQuery = await User.findOne({ _id: decoded.id });
      console.log('👤 Alternative lookup result:', userByQuery ? `Found: ${userByQuery.username}` : 'Still not found');
      
      if (!userByQuery) {
        throw new Error('User not found');
      }
      return userByQuery;
    }
    
    console.log('✅ Authentication successful for user:', user.username);
    return user;
  } catch (error) {
    console.log('❌ Authentication error:', error.message);
    throw new Error('Authentication failed');
  }
};

// Handle socket connection
const handleConnection = async (io, socket) => {
  console.log('New socket connection:', socket.id);
  
  try {
    // Authenticate user - try auth object first, then query string
    let token = socket.handshake.auth.token;
    if (!token) {
      // Try query string for raw WebSocket connections
      token = socket.handshake.query.token;
    }
    console.log('🔐 About to authenticate socket:', socket.id, 'token from:', token ? 'found' : 'missing');
    const user = await authenticateSocket(socket, token);
    console.log('✅ Authentication completed for socket:', socket.id);
    
    // Store user connection
    console.log('💾 Storing user connection...');
    socket.userId = user._id.toString();
    socket.username = user.username;
    connectedUsers.set(user._id.toString(), {
      socketId: socket.id,
      user: user,
      socket: socket
    });
    console.log('✅ User connection stored');
    
    // Update user online status
    console.log('🔄 Updating user online status...');
    try {
      await User.findByIdAndUpdate(user._id, {
        isOnline: true,
        socketId: socket.id
      });
      console.log('✅ User online status updated');
    } catch (updateError) {
      console.error('❌ Error updating user status:', updateError);
      // Don't throw, just log the error and continue
    }
    
    // Join user to their personal room
    console.log('🏠 Joining user to personal room...');
    socket.join(`user_${user._id}`);
    console.log('✅ User joined personal room');
    
    // Notify about successful connection
    console.log('📡 Emitting connected event...');
    socket.emit('connected', {
      message: 'Connected successfully',
      user: {
        id: user._id,
        username: user.username,
        email: user.email
      }
    });
    console.log('✅ Connected event emitted');
    
    console.log(`User ${user.username} connected with socket ${socket.id}`);
    console.log('🔧 About to register event handlers for socket:', socket.id);
    
    // Handle test event for debugging
    socket.on('test_event', (data) => {
      console.log('TEST EVENT RECEIVED:', data);
      socket.emit('test_response', { message: 'Test event received successfully' });
    });
    console.log('✅ test_event handler registered');

    // Handle game move
    socket.on('make_move', async (data) => {
      console.log('MAKE_MOVE EVENT HANDLER TRIGGERED');
      await handleGameMove(io, socket, data);
    });
    console.log('✅ make_move handler registered');
    
    // Handle game invitation
    socket.on('send_invitation', async (data) => {
      await handleSendInvitation(io, socket, data);
    });
    console.log('✅ send_invitation handler registered');
    
    // Handle invitation response
    socket.on('respond_invitation', async (data) => {
      console.log('=== RESPOND INVITATION EVENT RECEIVED ===');
      console.log('Socket ID:', socket.id);
      console.log('User ID:', socket.userId);
      console.log('Data:', JSON.stringify(data, null, 2));
      console.log('==========================================');
      await handleRespondInvitation(io, socket, data);
    });
    console.log('✅ respond_invitation handler registered');
    
    console.log('🎉 All event handlers registered successfully for socket:', socket.id);
    
    // Handle game restart request
    socket.on('request_restart', async (data) => {
      await handleRestartRequest(io, socket, data);
    });
    
    // Handle restart response
    socket.on('respond_restart', async (data) => {
      await handleRestartResponse(io, socket, data);
    });
    
    // Handle join game room
    socket.on('join_game', async (data) => {
      await handleJoinGame(io, socket, data);
    });
    
    // Handle leave game room
    socket.on('leave_game', async (data) => {
      await handleLeaveGame(io, socket, data);
    });
    
    // Handle disconnection
    socket.on('disconnect', async (reason) => {
      console.log(`Socket ${socket.id} disconnecting. Reason: ${reason}`);
      await handleDisconnection(io, socket);
    });
    
  } catch (error) {
    console.error('❌ Socket connection error:', error);
    console.error('❌ Error stack:', error.stack);
    console.error('❌ Error occurred for socket:', socket.id);
    socket.emit('auth_error', { message: 'Authentication failed' });
    socket.disconnect();
  }
};

// Handle game move
const handleGameMove = async (io, socket, data) => {
  try {
    console.log('=== MAKE MOVE EVENT RECEIVED ===');
    console.log('Socket ID:', socket.id);
    console.log('User ID:', socket.userId);
    console.log('Username:', socket.username);
    console.log('Data:', JSON.stringify(data, null, 2));
    console.log('=====================================');
    
    const { gameId, row, col } = data;
    const userId = socket.userId;
    
    console.log(`User ${socket.username} (${userId}) attempting move at [${row},${col}] in game ${gameId}`);
    
    const game = await Game.findById(gameId);
    if (!game) {
      console.log('Game not found for ID:', gameId);
      socket.emit('move_error', { message: 'Game not found' });
      return;
    }
    
    console.log(`Game status: ${game.status}`);
    console.log(`Current player ID: ${game.currentPlayerId}`);
    console.log(`User ID: ${userId}`);
    console.log(`Current player ID matches user: ${game.currentPlayerId && game.currentPlayerId.toString() === userId.toString()}`);
    
    // Check if game is in progress
    if (game.status !== 'GameStatus.inProgress') {
      console.log(`Move rejected - game status is ${game.status}, not in progress`);
      socket.emit('move_error', { message: 'Game is not in progress' });
      return;
    }
    
    const result = game.makeMove(userId, row, col);
    
    if (!result.success) {
      console.log(`Move rejected: ${result.message}`);
      socket.emit('move_error', { message: result.message });
      return;
    }
    
    await game.save();
    console.log('Move successful, game saved');
    
    // Broadcast updated game state to all players in the game
    io.to(`game_${gameId}`).emit('game_updated', {
      game: game.toJSON()
    });
    
    console.log('Game update broadcasted to room:', `game_${gameId}`);
    
  } catch (error) {
    console.error('Game move error:', error);
    socket.emit('move_error', { message: 'Failed to process move' });
  }
};

// Handle send invitation
const handleSendInvitation = async (io, socket, data) => {
  try {
    const { to, toUserId, gameDuration } = data;
    const fromUserId = socket.userId;
    
    console.log(`Sending invitation from ${fromUserId} to ${to || toUserId} with duration ${gameDuration}`);
    console.log('Full invitation data:', data);
    
    let targetUserId = toUserId;
    
    // If 'to' is provided (username), find the user ID
    if (to && !toUserId) {
      const targetUser = await User.findOne({ username: to });
      if (!targetUser) {
        console.log(`User with username '${to}' not found`);
        socket.emit('error', { message: 'User not found' });
        return;
      }
      targetUserId = targetUser._id.toString();
      console.log(`Found user ID ${targetUserId} for username '${to}'`);
    }
    
    if (!targetUserId || !gameDuration) {
      socket.emit('error', { message: 'Invalid invitation data' });
      return;
    }
    
    // Check if recipient is online
    const recipientConnection = connectedUsers.get(targetUserId);
    console.log(`Recipient connection found:`, recipientConnection ? 'Yes' : 'No');
    if (!recipientConnection) {
      socket.emit('error', { message: 'User is not online' });
      return;
    }
    
    // Create invitation (this would typically be done via HTTP API)
    const invitation = new GameInvitation({
      fromUserId,
      fromUsername: socket.username,
      toUserId: targetUserId,
      toUsername: recipientConnection.user.username,
      gameDuration
    });
    
    await invitation.save();
    console.log(`Invitation saved with ID: ${invitation._id}`);
    
    // Send invitation to recipient
    console.log(`Sending invitation to room: user_${targetUserId}`);
    io.to(`user_${targetUserId}`).emit('invitation_received', {
      invitation: invitation.toJSON()
    });
    
    // Confirm to sender
    socket.emit('invitation_sent', {
      message: 'Invitation sent successfully',
      invitation: invitation.toJSON()
    });
    
  } catch (error) {
    console.error('Send invitation error:', error);
    socket.emit('error', { message: 'Failed to send invitation' });
  }
};

// Handle respond to invitation
const handleRespondInvitation = async (io, socket, data) => {
  try {
    const { invitationId, response } = data; // Changed from 'accept' to 'response'
    const userId = socket.userId;
    
    console.log(`User ${userId} responding to invitation ${invitationId} with response: ${response}`);
    
    const invitation = await GameInvitation.findById(invitationId);
    if (!invitation || invitation.toUserId.toString() !== userId) {
      console.log(`Invalid invitation: ${invitationId} for user ${userId}`);
      socket.emit('error', { message: 'Invalid invitation' });
      return;
    }
    
    if (!invitation.canRespond()) {
      console.log(`Cannot respond to invitation ${invitationId} - status: ${invitation.status}`);
      socket.emit('error', { message: 'Cannot respond to this invitation' });
      return;
    }
    
    let game = null;
    
    if (response === 'accept') { // Changed condition
      console.log(`Accepting invitation ${invitationId}`);
      invitation.accept();
      
      // Create new game
      game = new Game({
        players: [
          {
            id: invitation.fromUserId,
            username: invitation.fromUsername,
            symbol: 'PlayerSymbol.X',
            timeRemaining: invitation.gameDuration,
            isConnected: true
          },
          {
            id: invitation.toUserId,
            username: invitation.toUsername,
            symbol: 'PlayerSymbol.O',
            timeRemaining: invitation.gameDuration,
            isConnected: true
          }
        ],
        currentPlayerId: invitation.fromUserId,
        gameDuration: invitation.gameDuration,
        status: 'GameStatus.inProgress'
      });
      
      await game.save();
      console.log(`Game created with ID: ${game._id}`);
      invitation.gameId = game._id;
      
      // Add both players to game room
      const senderConnection = connectedUsers.get(invitation.fromUserId.toString());
      if (senderConnection) {
        senderConnection.socket.join(`game_${game._id}`);
        console.log(`Added sender to game room: game_${game._id}`);
        // Mark sender as connected in game model
        const senderPlayer = game.players.find(p => p.id.toString() === invitation.fromUserId.toString());
        if (senderPlayer) {
          senderPlayer.isConnected = true;
        }
      } else {
        // If sender is not connected, mark them as offline
        const senderPlayer = game.players.find(p => p.id.toString() === invitation.fromUserId.toString());
        if (senderPlayer) {
          senderPlayer.isConnected = false;
        }
      }
      socket.join(`game_${game._id}`);
      console.log(`Added responder to game room: game_${game._id}`);
      
      // Mark responder as connected
      const responderPlayer = game.players.find(p => p.id.toString() === invitation.toUserId.toString());
      if (responderPlayer) {
        responderPlayer.isConnected = true;
      }
      
      // Save updated connection status
      await game.save();
      
      // Notify both players about game creation
      console.log(`Emitting game_created to both players`);
      io.to(`game_${game._id}`).emit('game_created', {
        gameId: game._id,
        game: game.toJSON()
      });
    } else {
      console.log(`Declining invitation ${invitationId}`);
      invitation.decline();
    }
    
    await invitation.save();
    console.log(`Invitation ${invitationId} saved with status: ${invitation.status}`);
    
    // Notify sender about response
    console.log(`Notifying sender about invitation response`);
    if (response === 'accept' && game) {
      io.to(`user_${invitation.fromUserId}`).emit('invitation_responded', {
        type: 'invitation_responded',
        invitation: invitation.toJSON(),
        accepted: true,
        game: game.toJSON(),
        gameId: game._id.toString()
      });
      // Also emit game_created to ensure player 1 gets notified
      io.to(`user_${invitation.fromUserId}`).emit('game_created', {
        type: 'game_created',
        gameId: game._id.toString(),
        game: game.toJSON()
      });
    } else {
      io.to(`user_${invitation.fromUserId}`).emit('invitation_responded', {
        type: 'invitation_responded',
        invitation: invitation.toJSON(),
        accepted: false,
        game: null
      });
    }
    
  } catch (error) {
    console.error('Respond invitation error:', error);
    socket.emit('error', { message: 'Failed to respond to invitation' });
  }
};

// Handle restart request
const handleRestartRequest = async (io, socket, data) => {
  try {
    const { gameId } = data;
    const userId = socket.userId;
    
    const game = await Game.findById(gameId);
    if (!game || !game.isPlayerInGame(userId)) {
      socket.emit('error', { message: 'Invalid game' });
      return;
    }
    
    // Set restart request
    game.restartRequest = {
      requestedBy: userId,
      requestedAt: new Date(),
      status: 'pending'
    };
    
    await game.save();
    
    // Notify opponent
    const opponent = game.getOpponent(userId);
    io.to(`user_${opponent.id}`).emit('restart_requested', {
      gameId,
      requestedBy: socket.username,
      expiresAt: new Date(Date.now() + 30000) // 30 seconds
    });
    
    // Set timeout for auto-decline
    setTimeout(async () => {
      const updatedGame = await Game.findById(gameId);
      if (updatedGame && updatedGame.restartRequest && updatedGame.restartRequest.status === 'pending') {
        updatedGame.restartRequest.status = 'declined';
        await updatedGame.save();
        
        io.to(`game_${gameId}`).emit('restart_declined', {
          message: 'Restart request timed out'
        });
      }
    }, 30000);
    
  } catch (error) {
    console.error('Restart request error:', error);
    socket.emit('error', { message: 'Failed to request restart' });
  }
};

// Handle restart response
const handleRestartResponse = async (io, socket, data) => {
  try {
    const { gameId, accept } = data;
    const userId = socket.userId;
    
    const game = await Game.findById(gameId);
    if (!game || !game.restartRequest || game.restartRequest.status !== 'pending') {
      socket.emit('error', { message: 'Invalid restart request' });
      return;
    }
    
    if (accept) {
      // Reset game state
      game.board = Array(3).fill().map(() => Array(3).fill(''));
      game.moves = [];
      game.status = 'GameStatus.inProgress';
      game.result = null;
      game.winnerId = null;
      game.currentPlayerId = game.players[0].id; // X goes first
      
      // Reset timers
      game.players.forEach(player => {
        player.timeRemaining = game.gameDuration;
      });
      
      game.restartRequest.status = 'accepted';
      await game.save();
      
      io.to(`game_${gameId}`).emit('game_restarted', {
        game: game.toJSON()
      });
    } else {
      game.restartRequest.status = 'declined';
      await game.save();
      
      io.to(`game_${gameId}`).emit('restart_declined', {
        message: 'Restart request was declined'
      });
    }
    
  } catch (error) {
    console.error('Restart response error:', error);
    socket.emit('error', { message: 'Failed to respond to restart' });
  }
};

// Handle join game room
const handleJoinGame = async (io, socket, data) => {
  try {
    const { gameId } = data;
    const userId = socket.userId;
    
    console.log(`User ${userId} attempting to join game ${gameId}`);
    
    const game = await Game.findById(gameId);
    if (!game) {
      socket.emit('error', { message: 'Game not found' });
      return;
    }
    
    console.log(`Game found. Players: [${game.players.map(p => `{ id: '${p.id}', username: '${p.username}' }`).join(', ')}]`);
    
    // Check if user is a player in this game
    const player = game.players.find(p => p.id.toString() === userId.toString());
    if (!player) {
      socket.emit('error', { message: 'You are not a player in this game' });
      return;
    }
    
    // Join the game room
    socket.join(`game_${gameId}`);
    console.log(`User ${userId} joined game room game_${gameId}`);
    
    // Update player connection status
    player.isConnected = true;
    
    // Check if both players are now connected and game is waiting
    const allPlayersConnected = game.players.every(p => p.isConnected);
    if (allPlayersConnected && game.status === 'GameStatus.waiting') {
      game.status = 'GameStatus.inProgress';
      game.startedAt = new Date();
      console.log(`Game ${gameId} status updated to in progress - both players connected`);
    }
    
    await game.save();
    console.log(`Updated connection status for player ${userId}`);
    
    // Notify other players
    socket.to(`game_${gameId}`).emit('player_connected', {
      playerId: userId,
      username: socket.username
    });
    
    // Send current game state to all players in the room
    io.to(`game_${gameId}`).emit('game_state', {
      game: game.toJSON()
    });
    
    console.log(`Successfully sent game state to user ${userId}`);
    
  } catch (error) {
    console.error('Join game error:', error);
    socket.emit('error', { message: 'Failed to join game' });
  }
};

// Handle leave game room
const handleLeaveGame = async (io, socket, data) => {
  try {
    const { gameId } = data;
    const userId = socket.userId;
    
    socket.leave(`game_${gameId}`);
    
    // Update player connection status
    const game = await Game.findById(gameId);
    if (game) {
      const player = game.getPlayerByUserId(userId);
      if (player) {
        player.isConnected = false;
        await game.save();
        
        // Notify other players
        socket.to(`game_${gameId}`).emit('player_disconnected', {
          playerId: userId,
          username: socket.username
        });
      }
    }
    
  } catch (error) {
    console.error('Leave game error:', error);
  }
};

// Handle disconnection
const handleDisconnection = async (io, socket) => {
  try {
    const userId = socket.userId;
    
    if (userId) {
      // Update user offline status
      await User.findByIdAndUpdate(userId, {
        isOnline: false,
        socketId: null
      });
      
      // Remove from connected users
      connectedUsers.delete(userId);
      
      // Update all games where user is playing
      const games = await Game.find({
        'players.id': userId,
        status: { $in: ['GameStatus.inProgress', 'GameStatus.waiting'] }
      });
      
      for (const game of games) {
        const player = game.players.find(p => p.id.toString() === userId.toString());
        if (player) {
          player.isConnected = false;
          await game.save();
          
          // Notify other players
          socket.to(`game_${game._id}`).emit('player_disconnected', {
            playerId: userId,
            username: socket.username
          });
        }
      }
      
      console.log(`User ${socket.username} disconnected`);
    }
  } catch (error) {
    console.error('Disconnection error:', error);
  }
};

module.exports = {
  handleConnection,
  connectedUsers
};