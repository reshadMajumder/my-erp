class Client {
  const Client({
    required this.id,
    required this.name,
    this.company,
    this.email,
    this.phone,
    this.contactChannel,
    this.notes,
    this.authUserId,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String? company;
  final String? email;
  final String? phone;
  final String? contactChannel;
  final String? notes;
  final String? authUserId;
  final DateTime createdAt;
  final DateTime updatedAt;

  String get displayName =>
      company != null && company!.trim().isNotEmpty ? '$name ($company)' : name;

  Client copyWith({
    String? id,
    String? name,
    String? company,
    String? email,
    String? phone,
    String? contactChannel,
    String? notes,
    String? authUserId,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Client(
      id: id ?? this.id,
      name: name ?? this.name,
      company: company ?? this.company,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      contactChannel: contactChannel ?? this.contactChannel,
      notes: notes ?? this.notes,
      authUserId: authUserId ?? this.authUserId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class ClientWithStats {
  const ClientWithStats({
    required this.client,
    required this.projectCount,
    required this.activeProjectCount,
    required this.totalBilled,
    required this.totalCollected,
  });

  final Client client;
  final int projectCount;
  final int activeProjectCount;
  final double totalBilled;
  final double totalCollected;

  double get remainingBalance =>
      (totalBilled - totalCollected).clamp(0.0, double.infinity);
}
