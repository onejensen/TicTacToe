import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import '../models/user.dart';
import '../services/api_service.dart';
import '../services/hybrid_service.dart';
import '../utils/snackbar_utils.dart';
import 'game_screen.dart';

class SearchUsersScreen extends StatefulWidget {
  const SearchUsersScreen({super.key});

  @override
  State<SearchUsersScreen> createState() => _SearchUsersScreenState();
}

class _SearchUsersScreenState extends State<SearchUsersScreen> {
  final _searchController = TextEditingController();
  List<User> _users = [];
  bool _isSearching = false;
  int _selectedTimeLimit = 600; // 10 minutes default
  final Map<String, StreamSubscription<bool?>> _statusSubscriptions = {};
  final Map<String, bool?> _userOnlineStatus = {};

  @override
  void dispose() {
    _searchController.dispose();
    // Cancel all status subscriptions
    for (var subscription in _statusSubscriptions.values) {
      subscription.cancel();
    }
    _statusSubscriptions.clear();
    super.dispose();
  }

  Future<void> _searchUsers(String query) async {
    if (query.length < 2) {
      setState(() {
        _users = [];
        // Cancel old subscriptions
        for (var subscription in _statusSubscriptions.values) {
          subscription.cancel();
        }
        _statusSubscriptions.clear();
        _userOnlineStatus.clear();
      });
      return;
    }

    setState(() => _isSearching = true);

    final hybridService = context.read<HybridService>();
    final users = await hybridService.searchUsers(query);

    // Cancel old subscriptions
    for (var subscription in _statusSubscriptions.values) {
      subscription.cancel();
    }
    _statusSubscriptions.clear();
    _userOnlineStatus.clear();

    // Set up real-time status listeners for each user
    if (HybridService.useFirebase) {
      for (var user in users) {
        final statusStream = hybridService.watchUserOnlineStatus(user.id);
        if (statusStream != null) {
          final subscription = statusStream.listen((isOnline) {
            if (mounted) {
              setState(() {
                _userOnlineStatus[user.id] = isOnline;
              });
            }
          });
          _statusSubscriptions[user.id] = subscription;
          // Set initial status
          _userOnlineStatus[user.id] = user.isOnline;
        }
      }
    }

    setState(() {
      _users = users;
      _isSearching = false;
    });
  }

  Future<void> _sendInvite(User user) async {
    final hybridService = context.read<HybridService>();
    final result = await hybridService.sendGameInvite(user.id, _selectedTimeLimit);

    if (!mounted) return;

    SnackbarUtils.show(
      context,
      result['message'],
      backgroundColor:
          result['success'] ? Colors.green : Theme.of(context).colorScheme.error,
      icon: result['success'] ? Icons.check_circle : Icons.error_outline,
    );

    if (result['success']) {
      Navigator.pop(context);
      
      // Si se aceptó automáticamente y se creó un juego, navegar al juego
      if (result['autoAccepted'] == true && result['gameId'] != null) {
        // Obtener el usuario actual para pasar currentUserId
        final currentUser = await hybridService.getProfile();
        if (currentUser != null && mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (_) => GameScreen(
                gameId: result['gameId'],
                currentUserId: currentUser.id,
              ),
            ),
          );
        }
      }
    }
  }

  void _showInviteDialog(User user) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Invite ${user.username}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Select time limit:'),
            const SizedBox(height: 16),
            RadioListTile<int>(
              title: const Text('5 minutes'),
              value: 300,
              groupValue: _selectedTimeLimit,
              onChanged: (value) {
                setState(() => _selectedTimeLimit = value!);
                Navigator.pop(context);
                _showInviteDialog(user);
              },
            ),
            RadioListTile<int>(
              title: const Text('10 minutes'),
              value: 600,
              groupValue: _selectedTimeLimit,
              onChanged: (value) {
                setState(() => _selectedTimeLimit = value!);
                Navigator.pop(context);
                _showInviteDialog(user);
              },
            ),
            RadioListTile<int>(
              title: const Text('15 minutes'),
              value: 900,
              groupValue: _selectedTimeLimit,
              onChanged: (value) {
                setState(() => _selectedTimeLimit = value!);
                Navigator.pop(context);
                _showInviteDialog(user);
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _sendInvite(user);
            },
            child: const Text('Send Invite'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Find Opponent'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search by username or email',
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _users = []);
                        },
                      )
                    : null,
              ),
              onChanged: _searchUsers,
            ),
          ),
          Expanded(
            child: _isSearching
                ? const Center(child: CircularProgressIndicator())
                : _users.isEmpty
                    ? Center(
                        child: Text(
                          _searchController.text.isEmpty
                              ? 'Start typing to search'
                              : 'No users found',
                          style: const TextStyle(color: Colors.grey),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _users.length,
                        itemBuilder: (context, index) {
                          final user = _users[index];
                          // Get real-time online status or fallback to user's initial status
                          final isOnline = _userOnlineStatus[user.id] ?? user.isOnline ?? false;
                          
                          return ListTile(
                            leading: Stack(
                              children: [
                                CircleAvatar(
                                  child: Text(user.username[0].toUpperCase()),
                                ),
                                Positioned(
                                  right: 0,
                                  bottom: 0,
                                  child: Container(
                                    width: 12,
                                    height: 12,
                                    decoration: BoxDecoration(
                                      color: isOnline ? Colors.green : Colors.grey,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 2,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            title: Row(
                              children: [
                                Text(user.username),
                                const SizedBox(width: 8),
                                if (isOnline)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.green.shade100,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Text(
                                      'Online',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: Colors.green,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  )
                                else
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.grey.shade200,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Text(
                                      'Offline',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: Colors.grey,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            subtitle: Text(user.email),
                            trailing: ElevatedButton(
                              onPressed: () => _showInviteDialog(user),
                              child: const Text('Invite'),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
