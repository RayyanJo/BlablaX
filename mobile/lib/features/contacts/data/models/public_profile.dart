// Public profile of another BlablaX user, from
// `GET /users/:id/public` — the endpoint used by QR scanning and by
// adding a contact by ID.
//
// The response carries only `{id, displayName, bio, avatarUrl}`: no
// email and no phone number are ever returned for another user, and
// this model does not even have fields for them.
class PublicProfile {
  const PublicProfile({
    required this.id,
    required this.displayName,
    this.bio,
    this.avatarUrl,
  });

  factory PublicProfile.fromJson(Map<String, dynamic> json) {
    return PublicProfile(
      id: json['id'] as String? ?? '',
      displayName: (json['displayName'] as String?) ?? '',
      bio: json['bio'] as String?,
      avatarUrl: json['avatarUrl'] as String?,
    );
  }

  final String id;
  final String displayName;
  final String? bio;
  final String? avatarUrl;
}
