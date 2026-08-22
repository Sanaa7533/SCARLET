import '../models/user_model.dart';
import 'supabase_service.dart';

class AuthService {
  static final _client = SupabaseService.client;

  // Fetch current user profile from users table
  static Future<UserModel?> getCurrentUser() async {
    final id = SupabaseService.currentUserId;
    if (id == null) return null;

    final data = await _client.from('users').select().eq('id', id).single();

    return UserModel.fromMap(data);
  }

  // Update profile fields
  static Future<void> updateProfile({
    String? fullName,
    String? phone,
    String? city,
    bool? isAvailable,
    String? avatarUrl,
  }) async {
    final id = SupabaseService.currentUserId;
    if (id == null) return;

    final updates = <String, dynamic>{};
    if (fullName != null) updates['full_name'] = fullName;
    if (phone != null) updates['phone'] = phone;
    if (city != null) updates['city'] = city;
    if (isAvailable != null) updates['is_available'] = isAvailable;
    if (avatarUrl != null) updates['avatar_url'] = avatarUrl;

    if (updates.isEmpty) return;

    await _client.from('users').update(updates).eq('id', id);
  }

  // Sign out
  static Future<void> signOut() async {
    await _client.auth.signOut();
  }
}
