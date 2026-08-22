class RequestModel {
  final String id;
  final String patientId;
  final String? donorId;
  final String bloodGroup;
  final int unitsNeeded;
  final String hospital;
  final String city;
  final String urgency;
  final String status;
  final String? notes;
  final DateTime createdAt;
  final DateTime? updatedAt;

  const RequestModel({
    required this.id,
    required this.patientId,
    this.donorId,
    required this.bloodGroup,
    required this.unitsNeeded,
    required this.hospital,
    required this.city,
    required this.urgency,
    required this.status,
    this.notes,
    required this.createdAt,
    this.updatedAt,
  });

  bool get isPending => status == 'pending';
  bool get isAccepted => status == 'accepted';
  bool get isCompleted => status == 'completed';
  bool get isCancelled => status == 'cancelled';

  bool get isUrgent => urgency == 'high' || urgency == 'critical';

  factory RequestModel.fromMap(Map<String, dynamic> map) {
    return RequestModel(
      id: map['id'] as String,
      patientId: map['patient_id'] as String,
      donorId: map['donor_id'] as String?,
      bloodGroup: map['blood_group'] as String,
      unitsNeeded: map['units_needed'] as int? ?? 1,
      hospital: map['hospital'] as String? ?? '',
      city: map['city'] as String? ?? '',
      urgency: map['urgency'] as String? ?? 'medium',
      status: map['status'] as String? ?? 'pending',
      notes: map['notes'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: map['updated_at'] != null
          ? DateTime.parse(map['updated_at'] as String)
          : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'patient_id': patientId,
      'blood_group': bloodGroup,
      'units_needed': unitsNeeded,
      'hospital': hospital,
      'city': city,
      'urgency': urgency,
      'status': status,
      if (notes != null) 'notes': notes,
    };
  }
}
