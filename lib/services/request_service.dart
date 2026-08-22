import '../models/request_model.dart';
import '../app/constants.dart';
import 'supabase_service.dart';

class RequestService {
  static final _client = SupabaseService.client;

  // ── Donor: browse pending requests ───────────────────────────────────────
  // Uses composite index (blood_group, city, status) — fast at any scale
 static Future<List<RequestModel>> getActiveRequests({
  String? bloodGroup,
  String? city,
  int page = 0,
}) async {
  if (bloodGroup != null) {
    final data = await _client.rpc('get_compatible_requests', params: {
      'p_donor_group': bloodGroup,
      'p_city': city,
    });
    final list = (data as List)
        .map((e) => RequestModel.fromMap(e as Map<String, dynamic>))
        .toList();
    final start = page * AppConstants.pageSize;
    if (start >= list.length) return [];
    final end = (start + AppConstants.pageSize).clamp(0, list.length);
    return list.sublist(start, end);
  }

  var query = _client.from('requests').select().eq('status', 'pending');
  if (city != null) query = query.eq('city', city);
  final data = await query.order('created_at', ascending: false).range(
        page * AppConstants.pageSize,
        (page + 1) * AppConstants.pageSize - 1,
      );
  return (data as List)
      .map((e) => RequestModel.fromMap(e as Map<String, dynamic>))
      .toList();
}

  // ── Patient: get their own active requests ────────────────────────────────
  static Future<List<RequestModel>> getMyRequests({int page = 0}) async {
    final id = SupabaseService.currentUserId;
    if (id == null) return [];

    final data = await _client
        .from('requests')
        .select()
        .eq('patient_id', id)
        .inFilter('status', ['pending', 'accepted'])
        .order('created_at', ascending: false)
        .range(
          page * AppConstants.pageSize,
          (page + 1) * AppConstants.pageSize - 1,
        );

    return (data as List)
        .map((e) => RequestModel.fromMap(e as Map<String, dynamic>))
        .toList();
  }

  // ── Patient: get a single request by id ──────────────────────────────────
  static Future<RequestModel?> getRequestById(String requestId) async {
    final data = await _client
        .from('requests')
        .select()
        .eq('id', requestId)
        .maybeSingle();

    if (data == null) return null;
    return RequestModel.fromMap(data);
  }

  // ── Patient: create new request ───────────────────────────────────────────
  static Future<RequestModel> createRequest({
    required String bloodGroup,
    required int unitsNeeded,
    required String hospital,
    required String city,
    required String urgency,
    String? notes,
  }) async {
    final id = SupabaseService.currentUserId;
    if (id == null) throw Exception('Not authenticated');

    final data = await _client
        .from('requests')
        .insert({
          'patient_id': id,
          'blood_group': bloodGroup,
          'units_needed': unitsNeeded,
          'hospital': hospital,
          'city': city,
          'urgency': urgency,
          'status': 'pending',
          if (notes != null && notes.isNotEmpty) 'notes': notes,
        })
        .select()
        .single();

    return RequestModel.fromMap(data);
  }

  // ── Donor: accept a request — ATOMIC transaction via Postgres function ────
  // This single RPC call:
  //   1. Locks the row (prevents two donors accepting simultaneously)
  //   2. Validates request is still pending
  //   3. Validates donor is available
  //   4. Validates donor has no other active donation
  //   5. Updates request status
  //   6. Marks donor unavailable
  //   7. Inserts patient notification
  //   8. Inserts history record
  // If ANY step fails → entire transaction rolls back automatically
  static Future<void> acceptRequest(String requestId) async {
    final donorId = SupabaseService.currentUserId;
    if (donorId == null) throw Exception('Not authenticated');

    final result = await _client.rpc('accept_donation_request', params: {
      'p_request_id': requestId,
      'p_donor_id': donorId,
    });

    final response = result as Map<String, dynamic>;
    final success = response['success'] as bool? ?? false;

    if (!success) {
      final error = response['error'] as String? ?? 'Something went wrong';
      throw Exception(error);
    }
  }

  static Future<void> cancelRequest(String requestId) async {
    final patientId = SupabaseService.currentUserId;
    if (patientId == null) throw Exception('Not authenticated');

    final result = await _client.rpc('cancel_donation_request', params: {
      'p_request_id': requestId,
      'p_patient_id': patientId,
    });

    final response = result as Map<String, dynamic>;
    final success = response['success'] as bool? ?? false;

    if (!success) {
      final error = response['error'] as String? ?? 'Something went wrong';
      throw Exception(error);
    }
  }

// ── Patient/Donor: mark request completed ─────────────────────────────────
  static Future<void> completeRequest({
    required String requestId,
    required String donorId,
  }) async {
    final result = await _client.rpc(
      'complete_donation_request',
      params: {
        'p_request_id': requestId,
        'p_donor_id': donorId,
      },
    );

    final response = result as Map<String, dynamic>;
    final success = response['success'] as bool? ?? false;

    if (!success) {
      final error = response['error'] as String? ?? 'Something went wrong';
      throw Exception(error);
    }
  }
}
