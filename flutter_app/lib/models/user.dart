class User {
  final String id;
  final String username;
  final String email;
  final bool isEmailVerified;

  User({
    required this.id,
    required this.username,
    required this.email,
    required this.isEmailVerified,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['_id'] ?? json['id'], // MongoDB uses _id
      username: json['username'],
      email: json['email'],
      isEmailVerified: json['isEmailVerified'] ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'username': username,
      'email': email,
      'isEmailVerified': isEmailVerified,
    };
  }
}
