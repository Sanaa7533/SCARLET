class UserModel {
  final String id;
  final String fullName;
  final String phone;
  final String bloodGroup;
  final String city;
  final String role;
  final bool isAvailable;
  final String? avatarUrl;
  final String themePreference;
  final DateTime createdAt;
  final DateTime? updatedAt;

  const UserModel({
    required this.id,
    required this.fullName,
    required this.phone,
    required this.bloodGroup,
    required this.city,
    required this.role,
    required this.isAvailable,
    this.avatarUrl,
    required this.themePreference,
    required this.createdAt,
    this.updatedAt,
  });

  bool get isDonor => role == 'donor';
  bool get isPatient => role == 'patient';

  factory UserModel.fromMap(Map<String, dynamic> map) {
    return UserModel(
      id: map['id'] as String,
      fullName: map['full_name'] as String,
      phone: map['phone'] as String? ?? '',
      bloodGroup: map['blood_group'] as String,
      city: map['city'] as String? ?? '',
      role: map['role'] as String,
      isAvailable: map['is_available'] as bool? ?? true,
      avatarUrl: map['avatar_url'] as String?,
      themePreference: map['theme_preference'] as String? ?? 'dark',
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: map['updated_at'] != null
          ? DateTime.parse(map['updated_at'] as String)
          : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'full_name': fullName,
      'phone': phone,
      'blood_group': bloodGroup,
      'city': city,
      'role': role,
      'is_available': isAvailable,
      'avatar_url': avatarUrl,
      'theme_preference': themePreference,
    };
  }

  UserModel copyWith({
    String? fullName,
    String? phone,
    String? bloodGroup,
    String? city,
    bool? isAvailable,
    String? avatarUrl,
    String? themePreference,
  }) {
    return UserModel(
      id: id,
      fullName: fullName ?? this.fullName,
      phone: phone ?? this.phone,
      bloodGroup: bloodGroup ?? this.bloodGroup,
      city: city ?? this.city,
      role: role,
      isAvailable: isAvailable ?? this.isAvailable,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      themePreference: themePreference ?? this.themePreference,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }
}
