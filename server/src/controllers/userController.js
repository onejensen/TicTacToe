const User = require('../models/User');

// Search users by username or email
exports.searchUsers = async (req, res) => {
  try {
    const { query } = req.query;
    
    console.log('🔍 Search request:', { query, userId: req.userId });
    
    if (!query || query.length < 2) {
      return res.status(400).json({ error: 'Search query must be at least 2 characters' });
    }

    const users = await User.find({
      $and: [
        { _id: { $ne: req.userId } }, // Exclude current user
        {
          $or: [
            { username: { $regex: query, $options: 'i' } },
            { email: { $regex: query, $options: 'i' } }
          ]
        }
      ]
    })
    .select('username email isOnline isEmailVerified createdAt')
    .limit(20);

    console.log('🔍 Search results:', users.length, 'users found');
    res.json({ 
      users: users.map(u => ({
        id: u._id,
        username: u.username,
        email: u.email,
        isOnline: !!u.isOnline,
        isEmailVerified: !!u.isEmailVerified,
        createdAt: u.createdAt
      }))
    });
  } catch (error) {
    console.error('User search error:', error);
    res.status(500).json({ error: 'Search failed' });
  }
};

// Get user profile
exports.getProfile = async (req, res) => {
  try {
    const user = await User.findById(req.userId).select('-password');
    res.json({ user });
  } catch (error) {
    console.error('Get profile error:', error);
    res.status(500).json({ error: 'Failed to get profile' });
  }
};

// Get online users
exports.getOnlineUsers = async (req, res) => {
  try {
    const users = await User.find({
      _id: { $ne: req.userId },
      isOnline: true,
      isEmailVerified: true
    }).select('username email');

    res.json({
      users: users.map(u => ({
        id: u._id,
        username: u.username,
        email: u.email,
        isOnline: true
      }))
    });
  } catch (error) {
    console.error('Get online users error:', error);
    res.status(500).json({ error: 'Failed to get online users' });
  }
};
