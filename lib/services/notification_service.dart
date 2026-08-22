import '../models/notification_model.dart';
import '../app/constants.dart';
import 'supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class NotificationService {
  static final _client = SupabaseService.client;

  static Future<List<NotificationModel>> getNotifications(
      {int page = 0}) async {
    final id = SupabaseService.currentUserId;
    if (id == null) return [];

    final data = await _client
        .from('notifications')
        .select()
        .eq('user_id', id)
        .order('created_at', ascending: false)
        .range(
          page * AppConstants.pageSize,
          (page + 1) * AppConstants.pageSize - 1,
        );

    return (data as List)
        .map((e) => NotificationModel.fromMap(e as Map<String, dynamic>))
        .toList();
  }

  static Future<int> getUnreadCount() async {
    final id = SupabaseService.currentUserId;
    if (id == null) return 0;

    final response = await _client
        .from('notifications')
        .select('id')
        .eq('user_id', id)
        .eq('is_read', false)
        .count(CountOption.exact);

    return response.count;
  }

  static Future<void> markAllRead() async {
    final id = SupabaseService.currentUserId;
    if (id == null) return;
    await _client
        .from('notifications')
        .update({'is_read': true})
        .eq('user_id', id)
        .eq('is_read', false);
  }

  static Future<void> markOneRead(String notificationId) async {
    await _client
        .from('notifications')
        .update({'is_read': true}).eq('id', notificationId);
  }

  static Stream<List<Map<String, dynamic>>> unreadStream() {
    final id = SupabaseService.currentUserId;
    if (id == null) return const Stream.empty();
    return _client
        .from('notifications')
        .stream(primaryKey: ['id'])
        .eq('user_id', id)
        .order('created_at', ascending: false);
  }
}
