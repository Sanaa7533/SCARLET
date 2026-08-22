class HistoryModel {
  final String id;
  final String? requestId;
  final String? donorId;
  final String? patientId;
  final String? bloodGroup;
  final int? unitsDonated;
  final String? hospitalName;
  final String? city;
  final String action;
  final DateTime donatedAt;
  final DateTime createdAt;

  // Populated from the calling screen — not from DB directly
  final String? viewerRole; // 'donor' or 'patient'

  const HistoryModel({
    required this.id,
    this.requestId,
    this.donorId,
    this.patientId,
    this.bloodGroup,
    this.unitsDonated,
    this.hospitalName,
    this.city,
    required this.action,
    required this.donatedAt,
    required this.createdAt,
    this.viewerRole,
  });

  bool get isDonorView => viewerRole == 'donor';

  factory HistoryModel.fromMap(Map<String, dynamic> map,
      {String? currentUserId}) {
    final donorId = map['donor_id'] as String?;
    final patientId = map['patient_id'] as String?;

    // Determine viewer role from current user ID
    String? viewerRole;
    if (currentUserId != null) {
      if (donorId == currentUserId) {
        viewerRole = 'donor';
      } else if (patientId == currentUserId) {
        viewerRole = 'patient';
      }
    }

    return HistoryModel(
      id: map['id'] as String,
      requestId: map['request_id'] as String?,
      donorId: donorId,
      patientId: patientId,
      bloodGroup: map['blood_group'] as String?,
      unitsDonated: map['units_donated'] as int?,
      hospitalName: map['hospital_name'] as String?,
      city: map['city'] as String?,
      action: map['action'] as String? ?? 'donated',
      donatedAt: DateTime.parse(
          map['donated_at'] as String? ?? map['created_at'] as String),
      createdAt: DateTime.parse(map['created_at'] as String),
      viewerRole: viewerRole,
    );
  }
}
