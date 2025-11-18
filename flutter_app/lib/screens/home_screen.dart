import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/user.dart';
import '../models/game_invite.dart';
import '../services/api_service.dart';
import '../utils/snackbar_utils.dart';
import '../services/websocket_service.dart';
import 'search_users_screen.dart';
import 'game_screen.dart';
import 'login_screen.dart';

class HomeScreen extends StatefulWidget {
  final User user;

  const HomeScreen({super.key, required this.user});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<GameInvite> _invites = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _connectWebSocket();
    _loadInvites();
    // Auto-refresh invites every 5 seconds
    Future.delayed(const Duration(seconds: 5), _autoRefresh);
  }

  void _autoRefresh() {
    if (mounted && !_isLoading) {
      _loadInvites();
      Future.delayed(const Duration(seconds: 5), _autoRefresh);
    }
  }

  @override
  void dispose() {
    // Stop auto-refresh when leaving screen
    super.dispose();
  }

  @override
  void didUpdateWidget(HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Reload invites when widget updates
    _loadInvites();
  }

  void _connectWebSocket() {
    final wsService = context.read<WebSocketService>();
    final apiService = context.read<ApiService>();
    
    if (!wsService.isConnected && apiService.token != null) {
      wsService.connect(apiService.token!);
    }

    // Listen for new invites, accepted invites, and restart requests
    wsService.messageStream.listen((message) {
      if (message['type'] == 'invitation') {
        // Only reload if this invite is for the current user
        final invitation = message['invitation'];
        if (invitation != null && invitation['toUserId'] == widget.user.id) {
          print('📨 Received invitation for current user, reloading invites...');
          _loadInvites();
        }
      } else if (message['type'] == 'invite_accepted') {
        _showInviteAcceptedDialog(
          message['acceptedBy'] ?? 'Player',
          message['gameId'] ?? '',
        );
      } else if (message['type'] == 'restart_requested') {
        _showRestartRequestDialog(
          message['requestedBy'] ?? 'Player',
          message['gameId'] ?? '',
        );
      }
    });
  }

  Future<void> _loadInvites() async {
    final apiService = context.read<ApiService>();
    final invites = await apiService.getPendingInvites();
    setState(() {
      _invites = invites;
      _isLoading = false;
    });
  }

  Future<void> _respondToInvite(GameInvite invite, bool accept) async {
    final apiService = context.read<ApiService>();
    final result = await apiService.respondToInvite(invite.id, accept);

    print('📨 Invite response: $result');

    if (result['success']) {
      if (accept && result['gameId'] != null) {
        print('✅ Navigating to game: ${result['gameId']}');
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => GameScreen(
              gameId: result['gameId'],
              currentUserId: widget.user.id,
            ),
          ),
        );
        // Reload invites when returning from game
        _loadInvites();
      } else {
        print('⚠️ No gameId in response or declined');
        _loadInvites();
      }
    } else {
      print('❌ Invite response failed: ${result['message']}');
      SnackbarUtils.show(
        context,
        result['message'],
        backgroundColor: Theme.of(context).colorScheme.error,
        icon: Icons.error_outline,
      );
    }
  }

  void _showInviteAcceptedDialog(String acceptedBy, String gameId) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('🎉 Invite Accepted!'),
        content: Text('$acceptedBy accepted your game invite!'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Later'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => GameScreen(
                    gameId: gameId,
                    currentUserId: widget.user.id,
                  ),
                ),
              );
            },
            child: const Text('Join Game'),
          ),
        ],
      ),
    );
  }

  void _showRestartRequestDialog(String requestedBy, String gameId) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('🔄 Restart Request'),
        content: Text('$requestedBy wants to restart the game!'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Ignore'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              // Accept the restart request first
              final wsService = context.read<WebSocketService>();
              wsService.respondToRestart(gameId, true);
              
              // Wait a bit for the restart to process, then navigate to game
              await Future.delayed(const Duration(milliseconds: 500));
              
              if (!mounted) return;
              
              // Navigate to game screen (same as accepting an invitation)
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => GameScreen(
                    gameId: gameId,
                    currentUserId: widget.user.id,
                  ),
                ),
              );
              // Reload invites when returning from game
              _loadInvites();
            },
            child: const Text('Join & Accept'),
          ),
        ],
      ),
    );
  }

  Future<void> _logout() async {
    final apiService = context.read<ApiService>();
    final wsService = context.read<WebSocketService>();
    
    wsService.disconnect();
    await apiService.clearToken();
    
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tic-Tac-Toe'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _logout,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadInvites,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    color: Colors.blue.shade50,
                    child: Row(
                      children: [
                        CircleAvatar(
                          child: Text(widget.user.username[0].toUpperCase()),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.user.username,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                widget.user.email,
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: Colors.grey,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!widget.user.isEmailVerified)
                          const Chip(
                            label: Text('Unverified'),
                            backgroundColor: Colors.orange,
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: _invites.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.inbox,
                                    size: 64, color: Colors.grey.shade400),
                                const SizedBox(height: 16),
                                Text(
                                  'No pending invites',
                                  style: TextStyle(
                                    fontSize: 18,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ListView.builder(
                            itemCount: _invites.length,
                            itemBuilder: (context, index) {
                              final invite = _invites[index];
                              return Card(
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 8,
                                ),
                                child: ListTile(
                                  leading: CircleAvatar(
                                    child: Text(invite.fromUsername[0]
                                        .toUpperCase()),
                                  ),
                                  title: Text(invite.fromUsername),
                                  subtitle: Text(
                                    'Invited you to play (${invite.timeLimitDisplay})',
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.check,
                                            color: Colors.green),
                                        onPressed: () =>
                                            _respondToInvite(invite, true),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.close,
                                            color: Colors.red),
                                        onPressed: () =>
                                            _respondToInvite(invite, false),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const SearchUsersScreen()),
          );
          // Reload invites when returning from search
          _loadInvites();
        },
        icon: const Icon(Icons.search),
        label: const Text('Find Opponent'),
      ),
    );
  }
}
