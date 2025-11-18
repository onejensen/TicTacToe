const express = require('express');
const router = express.Router();
const gameController = require('../controllers/gameController');
const authMiddleware = require('../middleware/auth');

router.post('/invite', authMiddleware, gameController.sendInvite);
router.get('/invites', authMiddleware, gameController.getPendingInvites);
router.post('/invite/respond', authMiddleware, gameController.respondToInvite);
router.get('/:gameId', authMiddleware, gameController.getGame);
router.get('/:gameId/moves', authMiddleware, gameController.getMoveHistory);

module.exports = router;
