class User {
  final String id;
  final String username;
  final String email;
  final bool isEmailVerified;
  final bool? isOnline; // null if status not available

  User({
    required this.id,
    required this.username,
    required this.email,
    required this.isEmailVerified,
    this.isOnline,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['_id'] ?? json['id'], // MongoDB uses _id
      username: json['username'],
      email: json['email'],
      isEmailVerified: json['isEmailVerified'] ?? false,
      isOnline: json['isOnline'] as bool?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'username': username,
      'email': email,
      'isEmailVerified': isEmailVerified,
      if (isOnline != null) 'isOnline': isOnline,
    };
  }
}
