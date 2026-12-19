/// The signed-in person's own profile, from /api/profile.
class UserProfile {
  final String? username;
  final String? firstName;
  final String? lastName;
  final String? phone;
  final bool phoneVerified;
  final String? email;
  final String? gender; // MALE | FEMALE
  final String? birthDate; // yyyy-MM-dd
  final int? avatarResourceId;
  final bool? _hasPassword;

  const UserProfile({
    this.username,
    this.firstName,
    this.lastName,
    this.phone,
    this.phoneVerified = false,
    this.email,
    this.gender,
    this.birthDate,
    this.avatarResourceId,
    bool? hasPassword,
  }) : _hasPassword = hasPassword;

  /// False for an account made by Telegram sign-in, which has no password to
  /// change. A server that does not say so is read from the username it makes.
  bool get hasPassword =>
      _hasPassword ?? !(username?.startsWith('tg-') ?? false);

  /// The verified number is the only way into an account without a password.
  bool get phoneLocked => !hasPassword && phoneVerified;

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    String? text(String key) {
      final v = json[key];
      return v is String && v.trim().isNotEmpty ? v.trim() : null;
    }

    return UserProfile(
      username: text('username'),
      firstName: text('firstName'),
      lastName: text('lastName'),
      phone: text('phone'),
      phoneVerified: json['phoneVerified'] == true,
      email: text('email'),
      gender: text('gender'),
      birthDate: text('birthDate'),
      avatarResourceId: (json['avatarResourceId'] as num?)?.toInt(),
      hasPassword: json['hasPassword'] as bool?,
    );
  }

  /// "First Last", or null when neither is set.
  String? get fullName {
    final name = [firstName, lastName].whereType<String>().join(' ');
    return name.isEmpty ? null : name;
  }

  /// The editable fields, as PUT /api/profile takes them.
  Map<String, String> toFields() => {
        'firstName': firstName ?? '',
        'lastName': lastName ?? '',
        'phone': phone ?? '',
        'email': email ?? '',
        'gender': gender ?? '',
        'birthDate': birthDate ?? '',
      };
}
