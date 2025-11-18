const GameInvite = require('../models/GameInvite');
const Game = require('../models/Game');
const User = require('../models/User');
const { sendToUser } = require('../websocket/gameSocket');

// Send game invite
exports.sendInvite = async (req, res) => {
  try {
    const { toUserId, timeLimit } = req.body;

    if (![300, 600, 900].includes(timeLimit)) {
      return res.status(400).json({ error: 'Invalid time limit. Must be 5, 10, or 15 minutes' });
    }

    if (toUserId === req.userId.toString()) {
      return res.status(400).json({ error: 'Cannot invite yourself' });
    }

    const toUser = await User.findById(toUserId);
    if (!toUser) {
      return res.status(404).json({ error: 'User not found' });
    }

    // Check for existing pending invite
    const existingInvite = await GameInvite.findOne({
      from: req.userId,
      to: toUserId,
      status: 'pending'
    });

    if (existingInvite) {
      return res.status(400).json({ error: 'Invite already sent to this user' });
    }

    const invite = new GameInvite({
      from: req.userId,
      to: toUserId,
      timeLimit
    });

    await invite.save();
    await invite.populate('from', 'username email');

    // Notify only the recipient via WebSocket with client-shaped payload
    const clientInvite = {
      id: invite._id.toString(),
      fromUserId: invite.from._id.toString(),
      fromUsername: invite.from.username,
      toUserId: toUserId,
      toUsername: toUser.username,
      status: 'InvitationStatus.pending',
      gameDuration: timeLimit,
      createdAt: invite.createdAt,
    };
    // Only send to the recipient, not the sender
    sendToUser(toUserId, { type: 'invitation', invitation: clientInvite });

    res.status(201).json({ 
      message: 'Invite sent successfully',
      invite 
    });
  } catch (error) {
    console.error('Send invite error:', error);
    res.status(500).json({ error: 'Failed to send invite' });
  }
};

// Get pending invites - only incoming invites (where user is the recipient)
exports.getPendingInvites = async (req, res) => {
  try {
    console.log('📨 Getting invites for user:', req.userId);
    
    // Only get invites where the current user is the recipient (to)
    const invites = await GameInvite.find({
      to: req.userId,
      status: 'pending'
    })
    .populate('from', 'username email')
    .populate('to', 'username email')
    .sort('-createdAt');

    console.log('📨 Found', invites.length, 'pending incoming invites');
    res.json({ invites });
  } catch (error) {
    console.error('Get invites error:', error);
    res.status(500).json({ error: 'Failed to get invites' });
  }
};

// Respond to invite
exports.respondToInvite = async (req, res) => {
  try {
    const { inviteId, accept } = req.body;
    
    console.log('🎮 Responding to invite:', inviteId, 'accept:', accept, 'user:', req.userId);

    const invite = await GameInvite.findOne({
      _id: inviteId,
      to: req.userId,
      status: 'pending'
    }).populate('from', 'username');

    if (!invite) {
      console.log('❌ Invite not found');
      return res.status(404).json({ error: 'Invite not found or already responded' });
    }

    if (accept) {
      invite.status = 'accepted';
      
      // Create new game with clean board
      const game = new Game({
        player1: {
          id: invite.from._id,
          username: invite.from.username,
          symbol: 'X',
          timeRemaining: invite.timeLimit
        },
        player2: {
          id: invite.to,
          username: req.user.username,
          symbol: 'O',
          timeRemaining: invite.timeLimit
        },
        board: ['', '', '', '', '', '', '', '', ''], // Clean board
        currentTurn: invite.from._id, // X goes first
        status: 'active',
        moves: [], // Empty moves array
        originalTimeLimit: invite.timeLimit // Save original time limit for restarts
      });

      await game.save();
      await invite.save();
      
      console.log('✅ Game created:', game._id.toString());

      // Notify the sender via WebSocket that invite was accepted
      sendToUser(invite.from._id, {
        type: 'invite_accepted',
        gameId: game._id.toString(),
        acceptedBy: req.user.username,
        acceptedById: req.userId.toString()
      });
      
      res.json({ 
        message: 'Invite accepted',
        gameId: game._id.toString()
      });
    } else {
      invite.status = 'declined';
      await invite.save();
      
      console.log('❌ Invite declined');
      res.json({ message: 'Invite declined' });
    }
  } catch (error) {
    console.error('Respond to invite error:', error);
    res.status(500).json({ error: 'Failed to respond to invite' });
  }
};

// Get game details
exports.getGame = async (req, res) => {
  try {
    const { gameId } = req.params;

    const game = await Game.findById(gameId);
    if (!game) {
      return res.status(404).json({ error: 'Game not found' });
    }

    // Check if user is part of the game
    if (game.player1.id.toString() !== req.userId.toString() && 
        game.player2.id.toString() !== req.userId.toString()) {
      return res.status(403).json({ error: 'Access denied' });
    }

    res.json({ game });
  } catch (error) {
    console.error('Get game error:', error);
    res.status(500).json({ error: 'Failed to get game' });
  }
};

// Get move history
exports.getMoveHistory = async (req, res) => {
  try {
    const { gameId } = req.params;

    const game = await Game.findById(gameId)
      .select('moves')
      .populate('moves.player', 'username');

    if (!game) {
      return res.status(404).json({ error: 'Game not found' });
    }

    res.json({ moves: game.moves });
  } catch (error) {
    console.error('Get move history error:', error);
    res.status(500).json({ error: 'Failed to get move history' });
  }
};
