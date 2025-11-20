import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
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

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _searchUsers(String query) async {
    if (query.length < 2) {
      setState(() => _users = []);
      return;
    }

    setState(() => _isSearching = true);

    final hybridService = context.read<HybridService>();
    final users = await hybridService.searchUsers(query);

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
                          return ListTile(
                            leading: CircleAvatar(
                              child: Text(user.username[0].toUpperCase()),
                            ),
                            title: Text(user.username),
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
