import '../models/history_model.dart';
import '../app/constants.dart';
import 'supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class HistoryService {
  static final _client = SupabaseService.client;

  static Future<List<HistoryModel>> getHistory({int page = 0}) async {
    final id = SupabaseService.currentUserId;
    if (id == null) return [];

    final data = await _client
        .from('history')
        .select()
        .or('donor_id.eq.$id,patient_id.eq.$id')
        .order('donated_at', ascending: false)
        .range(
          page * AppConstants.pageSize,
          (page + 1) * AppConstants.pageSize - 1,
        );

    return (data as List)
        .map((e) => HistoryModel.fromMap(
              e as Map<String, dynamic>,
              currentUserId: id,
            ))
        .toList();
  }

  static Future<int> getDonationCount() async {
    final id = SupabaseService.currentUserId;
    if (id == null) return 0;

    final response = await _client
        .from('history')
        .select('id')
        .eq('donor_id', id)
        .eq('action', 'donated')
        .count(CountOption.exact);

    return response.count;
  }
}
