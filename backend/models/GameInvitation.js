const mongoose = require('mongoose');

const gameInvitationSchema = new mongoose.Schema({
  fromUserId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'User',
    required: true
  },
  fromUsername: {
    type: String,
    required: true
  },
  toUserId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'User',
    required: true
  },
  toUsername: {
    type: String,
    required: true
  },
  status: {
    type: String,
    enum: ['InvitationStatus.pending', 'InvitationStatus.accepted', 'InvitationStatus.declined', 'InvitationStatus.expired'],
    default: 'InvitationStatus.pending'
  },
  gameDuration: {
    type: Number,
    required: true,
    enum: [300, 600, 900] // 5, 10, 15 minutes in seconds
  },
  respondedAt: Date,
  expiresAt: {
    type: Date,
    default: function() {
      return new Date(Date.now() + 5 * 60 * 1000); // 5 minutes from now
    }
  },
  gameId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'Game'
  }
}, {
  timestamps: true
});

// Index for efficient queries
gameInvitationSchema.index({ toUserId: 1, status: 1 });
gameInvitationSchema.index({ fromUserId: 1 });
gameInvitationSchema.index({ expiresAt: 1 });

// Automatically expire invitations
gameInvitationSchema.index({ expiresAt: 1 }, { expireAfterSeconds: 0 });

// Methods
gameInvitationSchema.methods.isExpired = function() {
  return this.expiresAt < new Date();
};

gameInvitationSchema.methods.canRespond = function() {
  return this.status === 'InvitationStatus.pending' && !this.isExpired();
};

gameInvitationSchema.methods.accept = function() {
  if (!this.canRespond()) {
    throw new Error('Cannot accept this invitation');
  }
  
  this.status = 'InvitationStatus.accepted';
  this.respondedAt = new Date();
};

gameInvitationSchema.methods.decline = function() {
  if (!this.canRespond()) {
    throw new Error('Cannot decline this invitation');
  }
  
  this.status = 'InvitationStatus.declined';
  this.respondedAt = new Date();
};

// Pre-save middleware to check expiration
gameInvitationSchema.pre('save', function(next) {
  if (this.status === 'InvitationStatus.pending' && this.isExpired()) {
    this.status = 'InvitationStatus.expired';
  }
  next();
});

module.exports = mongoose.model('GameInvitation', gameInvitationSchema);