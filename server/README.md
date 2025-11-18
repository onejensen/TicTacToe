# Tic-Tac-Toe Backend Server

Node.js backend with Express, MongoDB, and WebSocket for real-time multiplayer Tic-Tac-Toe.

## Quick Start

1. Install dependencies:
```bash
npm install
```

2. Create `.env` file:
```bash
cp .env.example .env
```

3. Configure `.env` with your settings

4. Start MongoDB

5. Run the server:
```bash
npm start
# or with auto-reload:
npm run dev
```

## API Testing

You can test the API using curl or Postman:

### Register
```bash
curl -X POST http://localhost:3000/api/auth/register \
  -H "Content-Type: application/json" \
  -d '{
    "username": "testuser",
    "email": "test@example.com",
    "password": "Test123!@#"
  }'
```

### Login
```bash
curl -X POST http://localhost:3000/api/auth/login \
  -H "Content-Type: application/json" \
  -d '{
    "emailOrUsername": "testuser",
    "password": "Test123!@#"
  }'
```

### Search Users (requires auth token)
```bash
curl -X GET "http://localhost:3000/api/users/search?query=test" \
  -H "Authorization: Bearer YOUR_JWT_TOKEN"
```

## Database Schema

### User
- username (String, unique)
- email (String, unique)
- password (String, hashed)
- isEmailVerified (Boolean)
- verificationToken (String)
- resetPasswordToken (String)
- resetPasswordExpires (Date)

### Game
- player1 (Object: id, username, symbol, timeRemaining)
- player2 (Object: id, username, symbol, timeRemaining)
- board (Array of 9 strings)
- currentTurn (ObjectId)
- status (String: pending, active, paused, completed)
- winner (ObjectId)
- result (String: win, draw, timeout, disconnect)
- moves (Array of move objects)
- restartRequest (Object)
- disconnectedPlayer (ObjectId)
- disconnectedAt (Date)

### GameInvite
- from (ObjectId, ref User)
- to (ObjectId, ref User)
- timeLimit (Number: 300, 600, or 900 seconds)
- status (String: pending, accepted, declined, expired)
- createdAt (Date, auto-expires after 5 minutes)

## Security Features

- JWT authentication
- Password hashing with bcrypt (12 rounds)
- Input validation
- Protected routes with auth middleware
- CORS enabled
- Secure WebSocket authentication

## WebSocket Architecture

The WebSocket server runs on the same port as the HTTP server. Clients must authenticate before sending game-related messages.

### Connection Flow
1. Client connects to WebSocket
2. Client sends `auth` message with JWT token
3. Server validates token and stores connection
4. Client can now send game messages

### Game Timer System
- Timers run server-side for accuracy
- Only active player's timer decrements
- Updates sent to both players every second
- Automatic game end on timeout

### Disconnect Handling
- Server detects disconnect via WebSocket close event
- Game pauses for 2 minutes
- If player reconnects, game resumes
- If not, opponent wins by forfeit
