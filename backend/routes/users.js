const express = require('express');
const User = require('../models/User');
const { auth } = require('../middleware/auth');
const router = express.Router();

// Search users by username or email
router.get('/search', auth, async (req, res) => {
  try {
    const { q } = req.query;
    
    if (!q || q.trim().length < 2) {
      return res.status(400).json({ message: 'Search query must be at least 2 characters long' });
    }
    
    const searchQuery = q.trim();
    const currentUserId = req.user._id;
    
    // Search by username or email (case insensitive)
    const users = await User.find({
      _id: { $ne: currentUserId }, // Exclude current user
      $or: [
        { username: { $regex: searchQuery, $options: 'i' } },
        { email: { $regex: searchQuery, $options: 'i' } }
      ],
      isEmailVerified: true // Only show verified users
    })
    .select('username email isOnline gamesPlayed gamesWon gamesLost gamesDrawn createdAt')
    .limit(20)
    .sort({ username: 1 });
    
    res.json({
      users: users.map(user => ({
        id: user._id,
        username: user.username,
        email: user.email,
        isOnline: user.isOnline,
        stats: {
          gamesPlayed: user.gamesPlayed,
          gamesWon: user.gamesWon,
          gamesLost: user.gamesLost,
          gamesDrawn: user.gamesDrawn,
          winRate: user.gamesPlayed > 0 ? ((user.gamesWon / user.gamesPlayed) * 100).toFixed(1) : 0
        },
        memberSince: user.createdAt
      }))
    });
  } catch (error) {
    console.error('User search error:', error);
    res.status(500).json({ message: 'Server error during user search' });
  }
});

// Get user profile by ID
router.get('/:userId', auth, async (req, res) => {
  try {
    const { userId } = req.params;
    
    const user = await User.findById(userId)
      .select('username email isOnline gamesPlayed gamesWon gamesLost gamesDrawn createdAt lastLogin');
    
    if (!user) {
      return res.status(404).json({ message: 'User not found' });
    }
    
    if (!user.isEmailVerified) {
      return res.status(404).json({ message: 'User not found' });
    }
    
    res.json({
      user: {
        id: user._id,
        username: user.username,
        email: user.email,
        isOnline: user.isOnline,
        stats: {
          gamesPlayed: user.gamesPlayed,
          gamesWon: user.gamesWon,
          gamesLost: user.gamesLost,
          gamesDrawn: user.gamesDrawn,
          winRate: user.gamesPlayed > 0 ? ((user.gamesWon / user.gamesPlayed) * 100).toFixed(1) : 0
        },
        memberSince: user.createdAt,
        lastLogin: user.lastLogin
      }
    });
  } catch (error) {
    console.error('Get user profile error:', error);
    res.status(500).json({ message: 'Server error' });
  }
});

// Get online users
router.get('/online/list', auth, async (req, res) => {
  try {
    const currentUserId = req.user._id;
    
    const onlineUsers = await User.find({
      _id: { $ne: currentUserId },
      isOnline: true,
      isEmailVerified: true
    })
    .select('username email gamesPlayed gamesWon gamesLost gamesDrawn')
    .limit(50)
    .sort({ lastLogin: -1 });
    
    res.json({
      users: onlineUsers.map(user => ({
        id: user._id,
        username: user.username,
        email: user.email,
        stats: {
          gamesPlayed: user.gamesPlayed,
          gamesWon: user.gamesWon,
          gamesLost: user.gamesLost,
          gamesDrawn: user.gamesDrawn,
          winRate: user.gamesPlayed > 0 ? ((user.gamesWon / user.gamesPlayed) * 100).toFixed(1) : 0
        }
      }))
    });
  } catch (error) {
    console.error('Get online users error:', error);
    res.status(500).json({ message: 'Server error' });
  }
});

// Update user profile
router.patch('/profile', auth, async (req, res) => {
  try {
    const { username } = req.body;
    const userId = req.user._id;
    
    if (!username || username.trim().length < 3) {
      return res.status(400).json({ message: 'Username must be at least 3 characters long' });
    }
    
    // Check if username is already taken
    const existingUser = await User.findOne({
      username: username.trim(),
      _id: { $ne: userId }
    });
    
    if (existingUser) {
      return res.status(400).json({ message: 'Username already taken' });
    }
    
    // Update username
    const user = await User.findByIdAndUpdate(
      userId,
      { username: username.trim() },
      { new: true, runValidators: true }
    ).select('-password -emailVerificationToken -passwordResetToken');
    
    res.json({
      message: 'Profile updated successfully',
      user: {
        id: user._id,
        email: user.email,
        username: user.username,
        isEmailVerified: user.isEmailVerified,
        createdAt: user.createdAt
      }
    });
  } catch (error) {
    console.error('Update profile error:', error);
    if (error.name === 'ValidationError') {
      const messages = Object.values(error.errors).map(err => err.message);
      return res.status(400).json({ message: messages.join(', ') });
    }
    res.status(500).json({ message: 'Server error during profile update' });
  }
});

module.exports = router;