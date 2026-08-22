import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseService {
  static final _client = Supabase.instance.client;

  static SupabaseClient get client => _client;

  static String? get currentUserId => _client.auth.currentUser?.id;

  static bool get isLoggedIn => _client.auth.currentSession != null;
}
