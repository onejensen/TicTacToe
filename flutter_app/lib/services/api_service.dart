import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user.dart';
import '../models/game_invite.dart';

class ApiService {
  // Change this to your backend URL
  static const String baseUrl = 'http://localhost:3000/api';

  String? _token;

  Future<void> _loadToken() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString('auth_token');
  }

  Future<void> _saveToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('auth_token', token);
    _token = token;
  }

  Future<void> clearToken() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('auth_token');
    _token = null;
  }

  Map<String, String> _getHeaders() {
    final headers = {'Content-Type': 'application/json'};
    if (_token != null) {
      headers['Authorization'] = 'Bearer $_token';
    }
    return headers;
  }

  // Auth endpoints
  Future<Map<String, dynamic>> register(
      String username, String email, String password) async {
    try {
      print('🔵 Attempting registration to: $baseUrl/auth/register');
      final response = await http.post(
        Uri.parse('$baseUrl/auth/register'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'username': username,
          'email': email,
          'password': password,
        }),
      ).timeout(const Duration(seconds: 10));

      print('🔵 Response status: ${response.statusCode}');
      print('🔵 Response body: ${response.body}');

      final data = jsonDecode(response.body);
      if (response.statusCode == 201) {
        await _saveToken(data['token']);
        return {'success': true, 'user': User.fromJson(data['user'])};
      } else {
        return {'success': false, 'error': data['error']};
      }
    } catch (e) {
      print('❌ Registration error: $e');
      return {
        'success': false,
        'error': 'Cannot connect to server. Please check:\n'
            '1. Backend is running (npm start)\n'
            '2. URL is correct for your device\n'
            '3. Same network (for physical device)\n\n'
            'Error: $e'
      };
    }
  }

  Future<Map<String, dynamic>> login(String emailOrUsername, String password) async {
    final response = await http.post(
      Uri.parse('$baseUrl/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'emailOrUsername': emailOrUsername,
        'password': password,
      }),
    );

    final data = jsonDecode(response.body);
    if (response.statusCode == 200) {
      await _saveToken(data['token']);
      return {'success': true, 'user': User.fromJson(data['user'])};
    } else {
      return {
        'success': false,
        'error': data['message'] ?? data['error'],
        'requiresEmailVerification': data['requiresEmailVerification'],
        'email': data['email']
      };
    }
  }

  Future<Map<String, dynamic>> requestPasswordReset(String email) async {
    final response = await http.post(
      Uri.parse('$baseUrl/auth/forgot-password'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email}),
    );

    final data = jsonDecode(response.body);
    return {
      'success': response.statusCode == 200,
      'message': data['message'] ?? data['error']
    };
  }

  Future<Map<String, dynamic>> resendVerificationEmail(String email) async {
    final response = await http.post(
      Uri.parse('$baseUrl/auth/resend-verification'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email}),
    );

    final data = jsonDecode(response.body);
    return {
      'success': response.statusCode == 200,
      'message': data['message'] ?? data['error']
    };
  }

  // User endpoints
  Future<List<User>> searchUsers(String query) async {
    try {
      await _loadToken();
      print('🔍 Searching for: $query');
      
      final response = await http.get(
        Uri.parse('$baseUrl/users/search?query=$query'),
        headers: _getHeaders(),
      ).timeout(const Duration(seconds: 10));

      print('🔍 Search response status: ${response.statusCode}');
      print('🔍 Search response body: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final users = (data['users'] as List).map((u) => User.fromJson(u)).toList();
        print('🔍 Parsed ${users.length} users');
        return users;
      }
      print('❌ Search failed with status: ${response.statusCode}');
      return [];
    } catch (e) {
      print('❌ Search error: $e');
      return [];
    }
  }

  Future<User?> getProfile() async {
    await _loadToken();
    final response = await http.get(
      Uri.parse('$baseUrl/users/profile'),
      headers: _getHeaders(),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return User.fromJson(data['user']);
    }
    return null;
  }

  // Game endpoints
  Future<Map<String, dynamic>> sendGameInvite(String toUserId, int timeLimit) async {
    await _loadToken();
    final response = await http.post(
      Uri.parse('$baseUrl/games/invite'),
      headers: _getHeaders(),
      body: jsonEncode({
        'toUserId': toUserId,
        'timeLimit': timeLimit,
      }),
    );

    final data = jsonDecode(response.body);
    return {
      'success': response.statusCode == 201,
      'message': data['message'] ?? data['error']
    };
  }

  Future<List<GameInvite>> getPendingInvites() async {
    try {
      await _loadToken();
      print('📨 Fetching pending invites...');
      
      final response = await http.get(
        Uri.parse('$baseUrl/games/invites'),
        headers: _getHeaders(),
      ).timeout(const Duration(seconds: 10));

      print('📨 Invites response status: ${response.statusCode}');
      print('📨 Invites response body: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final invites = (data['invites'] as List)
            .map((i) => GameInvite.fromJson(i))
            .toList();
        print('📨 Parsed ${invites.length} invites');
        return invites;
      }
      print('❌ Get invites failed with status: ${response.statusCode}');
      return [];
    } catch (e) {
      print('❌ Get invites error: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>> respondToInvite(String inviteId, bool accept) async {
    try {
      await _loadToken();
      print('📨 Responding to invite: $inviteId, accept: $accept');
      
      final response = await http.post(
        Uri.parse('$baseUrl/games/invite/respond'),
        headers: _getHeaders(),
        body: jsonEncode({
          'inviteId': inviteId,
          'accept': accept,
        }),
      ).timeout(const Duration(seconds: 10));

      print('📨 Response status: ${response.statusCode}');
      print('📨 Response body: ${response.body}');

      final data = jsonDecode(response.body);
      return {
        'success': response.statusCode == 200,
        'gameId': data['gameId'],
        'message': data['message'] ?? data['error']
      };
    } catch (e) {
      print('❌ Respond to invite error: $e');
      return {
        'success': false,
        'message': 'Failed to respond to invite: $e'
      };
    }
  }

  String? get token => _token;
}
