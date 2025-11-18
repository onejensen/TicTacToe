class GameInvite {
  final String id;
  final String fromUserId;
  final String fromUsername;
  final String fromEmail;
  final int timeLimit;
  final String status;
  final DateTime createdAt;

  GameInvite({
    required this.id,
    required this.fromUserId,
    required this.fromUsername,
    required this.fromEmail,
    required this.timeLimit,
    required this.status,
    required this.createdAt,
  });

  factory GameInvite.fromJson(Map<String, dynamic> json) {
    return GameInvite(
      id: json['_id'],
      fromUserId: json['from']['_id'] ?? json['from'],
      fromUsername: json['from']['username'] ?? '',
      fromEmail: json['from']['email'] ?? '',
      timeLimit: json['timeLimit'],
      status: json['status'],
      createdAt: DateTime.parse(json['createdAt']),
    );
  }

  String get timeLimitDisplay {
    final minutes = timeLimit ~/ 60;
    return '$minutes min';
  }
}
