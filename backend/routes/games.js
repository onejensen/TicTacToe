const express = require('express');
const Game = require('../models/Game');
const GameInvitation = require('../models/GameInvitation');
const User = require('../models/User');
const { auth } = require('../middleware/auth');
const router = express.Router();

// Get user's active games
router.get('/active', auth, async (req, res) => {
  try {
    const userId = req.user._id;
    
    const games = await Game.find({
      'players.id': userId,
      status: { $in: ['GameStatus.waiting', 'GameStatus.inProgress', 'GameStatus.paused'] }
    })
    .populate('players.id', 'username email isOnline')
    .populate('currentPlayerId', 'username')
    .sort({ updatedAt: -1 });
    
    res.json({ games });
  } catch (error) {
    console.error('Get active games error:', error);
    res.status(500).json({ message: 'Server error' });
  }
});

// Get game by ID
router.get('/:gameId', auth, async (req, res) => {
  try {
    const { gameId } = req.params;
    const userId = req.user._id;
    
    const game = await Game.findById(gameId)
      .populate('players.id', 'username email isOnline')
      .populate('currentPlayerId', 'username')
      .populate('winnerId', 'username');
    
    if (!game) {
      return res.status(404).json({ message: 'Game not found' });
    }
    
    // Check if user is part of this game
    if (!game.isPlayerInGame(userId)) {
      return res.status(403).json({ message: 'Access denied' });
    }
    
    res.json({ game });
  } catch (error) {
    console.error('Get game error:', error);
    res.status(500).json({ message: 'Server error' });
  }
});

// Get game history
router.get('/history', auth, async (req, res) => {
  try {
    const userId = req.user._id;
    const page = parseInt(req.query.page) || 1;
    const limit = parseInt(req.query.limit) || 20;
    const skip = (page - 1) * limit;
    
    const games = await Game.find({
      'players.id': userId,
      status: 'GameStatus.finished'
    })
    .populate('players.id', 'username email')
    .populate('winnerId', 'username')
    .sort({ finishedAt: -1 })
    .skip(skip)
    .limit(limit);
    
    const total = await Game.countDocuments({
      'players.id': userId,
      status: 'GameStatus.finished'
    });
    
    res.json({
      games,
      pagination: {
        page,
        limit,
        total,
        pages: Math.ceil(total / limit)
      }
    });
  } catch (error) {
    console.error('Get game history error:', error);
    res.status(500).json({ message: 'Server error' });
  }
});

// Send game invitation
router.post('/invitations', auth, async (req, res) => {
  try {
    const { toUserId, gameDuration } = req.body;
    const fromUserId = req.user._id;
    
    if (!toUserId || !gameDuration) {
      return res.status(400).json({ message: 'Recipient and game duration are required' });
    }
    
    if (![300, 600, 900].includes(gameDuration)) {
      return res.status(400).json({ message: 'Invalid game duration' });
    }
    
    if (fromUserId.toString() === toUserId) {
      return res.status(400).json({ message: 'Cannot invite yourself' });
    }
    
    // Check if recipient exists and is verified
    const toUser = await User.findById(toUserId);
    if (!toUser || !toUser.isEmailVerified) {
      return res.status(404).json({ message: 'User not found' });
    }
    
    // Check for existing pending invitation between these users
    const existingInvitation = await GameInvitation.findOne({
      $or: [
        { fromUserId, toUserId, status: 'InvitationStatus.pending' },
        { fromUserId: toUserId, toUserId: fromUserId, status: 'InvitationStatus.pending' }
      ]
    });
    
    if (existingInvitation) {
      return res.status(400).json({ message: 'There is already a pending invitation between you and this user' });
    }
    
    // Create invitation
    const invitation = new GameInvitation({
      fromUserId,
      fromUsername: req.user.username,
      toUserId,
      toUsername: toUser.username,
      gameDuration
    });
    
    await invitation.save();
    
    res.status(201).json({
      message: 'Invitation sent successfully',
      invitation
    });
  } catch (error) {
    console.error('Send invitation error:', error);
    res.status(500).json({ message: 'Server error' });
  }
});

// Get user's invitations
router.get('/invitations', auth, async (req, res) => {
  try {
    const userId = req.user._id;
    
    const invitations = await GameInvitation.find({
      $or: [
        { toUserId: userId },
        { fromUserId: userId }
      ]
    })
    .sort({ createdAt: -1 })
    .limit(50);
    
    res.json({ invitations });
  } catch (error) {
    console.error('Get invitations error:', error);
    res.status(500).json({ message: 'Server error' });
  }
});

// Respond to invitation
router.patch('/invitations/:invitationId', auth, async (req, res) => {
  try {
    const { invitationId } = req.params;
    const { accept } = req.body;
    const userId = req.user._id;
    
    if (typeof accept !== 'boolean') {
      return res.status(400).json({ message: 'Accept field is required and must be boolean' });
    }
    
    const invitation = await GameInvitation.findById(invitationId);
    if (!invitation) {
      return res.status(404).json({ message: 'Invitation not found' });
    }
    
    // Check if user is the recipient
    if (invitation.toUserId.toString() !== userId.toString()) {
      return res.status(403).json({ message: 'Access denied' });
    }
    
    if (!invitation.canRespond()) {
      return res.status(400).json({ message: 'Cannot respond to this invitation' });
    }
    
    let game = null;
    
    if (accept) {
      // Accept invitation and create game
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
        currentPlayerId: invitation.fromUserId, // X goes first
        gameDuration: invitation.gameDuration,
        status: 'GameStatus.waiting'
      });
      
      await game.save();
      invitation.gameId = game._id;
    } else {
      // Decline invitation
      invitation.decline();
    }
    
    await invitation.save();
    
    res.json({
      message: accept ? 'Invitation accepted' : 'Invitation declined',
      invitation,
      game
    });
  } catch (error) {
    console.error('Respond to invitation error:', error);
    res.status(500).json({ message: 'Server error' });
  }
});

module.exports = router;