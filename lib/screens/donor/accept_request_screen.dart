import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../services/request_service.dart';
import '../../services/ai_service.dart';
import 'package:url_launcher/url_launcher.dart';

class AcceptRequestScreen extends StatefulWidget {
  final String requestId;
  const AcceptRequestScreen({super.key, required this.requestId});

  @override
  State<AcceptRequestScreen> createState() => _AcceptRequestScreenState();
}

class _AcceptRequestScreenState extends State<AcceptRequestScreen> {
  Map<String, dynamic>? _request;
  Map<String, dynamic>? _patientData;
  bool _isLoading = true;
  bool _isAccepting = false;
  String? _resultMessage;
  bool _isSuccess = false;
  String? _loadError; // 'not_found' | 'unavailable' | 'error'

  // AI state
  String? _donorBriefing;
  bool _isLoadingBriefing = false;
  String? _careMessage;
  String? _donorBloodGroup;

  @override
  void initState() {
    super.initState();
    _loadRequest();
  }

  String _getMatchLabel(int score) {
    if (score >= 90) return 'Perfect Match';
    if (score >= 75) return 'Strong Match';
    if (score >= 60) return 'Good Match';
    return 'Eligible';
  }

  static const Map<String, Set<String>> _compatibleRecipients = {
    'O-': {'O-', 'O+', 'A-', 'A+', 'B-', 'B+', 'AB-', 'AB+'},
    'O+': {'O+', 'A+', 'B+', 'AB+'},
    'A-': {'A-', 'A+', 'AB-', 'AB+'},
    'A+': {'A+', 'AB+'},
    'B-': {'B-', 'B+', 'AB-', 'AB+'},
    'B+': {'B+', 'AB+'},
    'AB-': {'AB-', 'AB+'},
    'AB+': {'AB+'},
  };

  int _calculateMatchScore() {
    if (_request == null) return 0;

    int score = 0;

    final requestBloodGroup = (_request!['blood_group'] as String?) ?? '';
    final urgency = (_request!['urgency'] as String?) ?? 'medium';

    final donorBloodGroup = _donorBloodGroup ?? '';

    final compatible =
        _compatibleRecipients[donorBloodGroup]?.contains(requestBloodGroup) ??
            false;

    if (compatible) {
      score += donorBloodGroup == requestBloodGroup ? 50 : 35;
    }

    score += 30;

    if (urgency == 'critical') {
      score += 20;
    } else if (urgency == 'high') {
      score += 15;
    } else if (urgency == 'medium') {
      score += 10;
    } else {
      score += 5;
    }

    return score.clamp(0, 100);
  }

  Color _getMatchColor(int score) {
    if (score >= 90) return const Color(0xFF2A7A4B);
    if (score >= 75) return const Color(0xFF2980B9);
    if (score >= 60) return const Color(0xFFF39C12);
    return const Color(0xFFC0392B);
  }

  Future<void> _loadRequest() async {
    try {
      final currentUserId = Supabase.instance.client.auth.currentUser?.id;

      // Load donor blood group first
      try {
        if (currentUserId != null) {
          final donor = await Supabase.instance.client
              .from('users')
              .select('blood_group')
              .eq('id', currentUserId)
              .single();
          if (mounted) {
            setState(() => _donorBloodGroup = donor['blood_group'] as String?);
          }
        }
      } catch (_) {}

      final request = await Supabase.instance.client
          .from('requests')
          .select()
          .eq('id', widget.requestId)
          .maybeSingle();

      if (!mounted) return;

      if (request == null) {
        setState(() {
          _isLoading = false;
          _loadError = 'not_found';
        });
        return;
      }

      final status = (request['status'] as String?) ?? '';
      final requestDonorId = request['donor_id']?.toString() ?? '';
      final safeCurrentUserId = currentUserId?.toString() ?? '';
      final isMyAccepted = status == 'accepted' &&
          requestDonorId.isNotEmpty &&
          safeCurrentUserId.isNotEmpty &&
          requestDonorId == safeCurrentUserId;

      if (status != 'pending' && !isMyAccepted) {
        setState(() {
          _isLoading = false;
          _loadError = 'unavailable';
          _request = request;
        });
        return;
      }

      Map<String, dynamic>? patient;
      try {
        patient = await Supabase.instance.client
            .from('users')
            .select('full_name, phone, city, avatar_url, blood_group')
            .eq('id', request['patient_id'])
            .maybeSingle();
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _request = request;
        _patientData = patient;
        _isLoading = false;
      });

      _loadDonorBriefing(request, patient);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError = 'error';
        });
      }
    }
  }

  Future<void> _loadDonorBriefing(
      Map<String, dynamic> request, Map<String, dynamic>? patient) async {
    setState(() => _isLoadingBriefing = true);
    try {
      final briefing = await AIService.getDonorBriefing(
        bloodGroup: (request['blood_group'] as String?) ?? '--',
        hospital: (request['hospital'] as String?) ?? 'Unknown',
        city: (request['city'] as String?) ?? 'Unknown',
        urgency: (request['urgency'] as String?) ?? 'medium',
        patientName: (patient?['full_name'] as String?) ?? 'the patient',
      );
      if (mounted) setState(() => _donorBriefing = briefing);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isLoadingBriefing = false);
    }
  }

  Future<void> _acceptRequest() async {
    if (_isAccepting) return;
    setState(() {
      _isAccepting = true;
      _resultMessage = null;
    });

    final donorId = Supabase.instance.client.auth.currentUser?.id;
    if (donorId == null) {
      setState(() => _isAccepting = false);
      return;
    }
    _loadCareMessage(donorId);

    try {
      await RequestService.acceptRequest(widget.requestId);

      // Reload request so isMyAccepted becomes true
      try {
        final updated = await Supabase.instance.client
            .from('requests')
            .select()
            .eq('id', widget.requestId)
            .maybeSingle();
        if (updated != null && mounted) {
          setState(() => _request = updated);
        }
      } catch (_) {}

      // Reload patient data with phone
      try {
        final updatedPatient = await Supabase.instance.client
            .from('users')
            .select('full_name, phone, city, avatar_url, blood_group')
            .eq('id', _request!['patient_id'])
            .maybeSingle();
        if (updatedPatient != null && mounted) {
          setState(() => _patientData = updatedPatient);
        }
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _isAccepting = false;
        _isSuccess = true;
        _resultMessage =
            'You are confirmed as the donor. Contact the patient now.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isAccepting = false;
        _isSuccess = false;
        _resultMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _loadCareMessage(String donorId) async {
    try {
      final donor = await Supabase.instance.client
          .from('users')
          .select('full_name, blood_group')
          .eq('id', donorId)
          .maybeSingle();
      if (donor == null || !mounted) return;
      final care = await AIService.getPostAcceptCareMessage(
        donorName: (donor['full_name'] as String?)?.split(' ').first ?? 'Donor',
        bloodGroup: (donor['blood_group'] as String?) ?? '--',
      );
      if (mounted) setState(() => _careMessage = care);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const brand = Color(0xFFC0392B);
    const green = Color(0xFF2A7A4B);
    const aiColor = Color(0xFF7D3C98);

    final bg = isDark ? const Color(0xFF0A0A0A) : const Color(0xFFF5F5F5);
    final cardBg = isDark ? const Color(0xFF161616) : Colors.white;
    final cardBorder =
        isDark ? const Color(0xFF2A2A2A) : const Color(0xFFEEEEEE);
    final textPrimary = isDark ? Colors.white : const Color(0xFF111111);
    final textSecondary =
        isDark ? const Color(0xFF888888) : const Color(0xFF777777);
    final iconMuted =
        isDark ? const Color(0xFF555555) : const Color(0xFFAAAAAA);

    if (_isLoading) {
      return Scaffold(
        backgroundColor: bg,
        body: const Center(child: CircularProgressIndicator(color: brand)),
      );
    }

    // ── Error / Not Found ──────────────────────────────────────────────────
    if (_loadError != null) {
      final isNotFound = _loadError == 'not_found';
      final isUnavailable = _loadError == 'unavailable';
      final title = isNotFound
          ? 'Request Not Found'
          : isUnavailable
              ? 'Request No Longer Available'
              : 'Something Went Wrong';
      final subtitle = isNotFound
          ? 'This blood request does not exist or may have been removed.'
          : isUnavailable
              ? 'This request has already been fulfilled or cancelled by the patient.'
              : 'We couldn\'t load this request. Please try again.';
      final iconData = isNotFound
          ? Icons.search_off_rounded
          : isUnavailable
              ? Icons.check_circle_outline
              : Icons.error_outline;
      final iconColor = isUnavailable ? green : brand;

      return Scaffold(
        backgroundColor: bg,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              children: [
                const SizedBox(height: 24),
                Row(
                  children: [
                    GestureDetector(
                      onTap: () => context.go('/donor-home'),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: cardBorder, width: 0.5)),
                        child: Icon(Icons.arrow_back,
                            color: textSecondary, size: 18),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Text('Blood Request',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: textPrimary,
                            letterSpacing: -0.5)),
                  ],
                ),
                const Spacer(),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 28, vertical: 40),
                  decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: cardBorder, width: 0.5)),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: iconColor.withOpacity(0.1),
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: iconColor.withOpacity(0.25), width: 0.5),
                        ),
                        child: Icon(iconData, color: iconColor, size: 34),
                      ),
                      const SizedBox(height: 20),
                      Text(title,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                              letterSpacing: -0.3)),
                      const SizedBox(height: 10),
                      Text(subtitle,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 14,
                              color: textSecondary,
                              height: 1.55)),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => context.go('/donor-home'),
                    icon: const Icon(Icons.arrow_back,
                        size: 18, color: Colors.white),
                    label: const Text('Back to Home',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: brand,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
                const Spacer(),
              ],
            ),
          ),
        ),
      );
    }

    // ── Main Request View ──────────────────────────────────────────────────
    final urgency = (_request!['urgency'] as String?) ?? 'medium';
    final isUrgent = urgency == 'high' || urgency == 'critical';
    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
    final status = (_request!['status'] as String?) ?? '';
    final requestDonorId = _request!['donor_id']?.toString() ?? '';
    final safeCurrentUserId = currentUserId?.toString() ?? '';
    final isMyAccepted = status == 'accepted' &&
        requestDonorId.isNotEmpty &&
        safeCurrentUserId.isNotEmpty &&
        requestDonorId == safeCurrentUserId;

    return Scaffold(
      backgroundColor: bg,
      body: Stack(
        children: [
          Positioned(
            top: -80,
            right: -80,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isMyAccepted
                      ? green.withOpacity(0.06)
                      : brand.withOpacity(0.06)),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 24),

                  // ── Top bar ──
                  Row(
                    children: [
                      GestureDetector(
                        onTap: () => context.go('/donor-home'),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(10),
                              border:
                                  Border.all(color: cardBorder, width: 0.5)),
                          child: Icon(Icons.arrow_back,
                              color: textSecondary, size: 18),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Text(
                          isMyAccepted ? 'My Active Donation' : 'Blood Request',
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                              letterSpacing: -0.5)),
                      const Spacer(),
                      if (isUrgent && !isMyAccepted)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: brand.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: brand, width: 0.5),
                          ),
                          child: const Text('URGENT',
                              style: TextStyle(
                                  color: brand,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1)),
                        ),
                      if (isMyAccepted)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: green.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: green, width: 0.5),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.circle, color: green, size: 7),
                              SizedBox(width: 5),
                              Text('ACTIVE',
                                  style: TextStyle(
                                      color: green,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1)),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 32),

                  // ── MY ACCEPTED DONATION VIEW ──
                  if (isMyAccepted) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF0F1A14)
                            : const Color(0xFFF0FAF5),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: green, width: 1),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.check_circle, color: green, size: 20),
                              SizedBox(width: 10),
                              Text('You accepted this donation',
                                  style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: green)),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                              'Go to the hospital and complete the donation. Contact the patient below.',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: textSecondary,
                                  height: 1.5)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ── Patient Contact Card ──
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: cardBorder, width: 0.5),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Patient Contact Details',
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: textSecondary)),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF1A1A1A)
                                      : const Color(0xFFF0F0F0),
                                  shape: BoxShape.circle,
                                  border:
                                      Border.all(color: cardBorder, width: 0.5),
                                ),
                                child: Icon(Icons.person_outline,
                                    color: iconMuted, size: 26),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        (_patientData?['full_name']
                                                as String?) ??
                                            'Unknown Patient',
                                        style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                            color: textPrimary)),
                                    const SizedBox(height: 4),
                                    Text(
                                        (_patientData?['city'] as String?) ??
                                            '',
                                        style: TextStyle(
                                            fontSize: 13,
                                            color: textSecondary)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          _buildDetailRow(
                              Icons.local_hospital_outlined,
                              'Hospital',
                              (_request!['hospital'] as String?) ?? 'Unknown',
                              textPrimary,
                              textSecondary,
                              isDark,
                              iconMuted),
                          const SizedBox(height: 10),
                          _buildDetailRow(
                              Icons.location_on_outlined,
                              'City',
                              (_request!['city'] as String?) ?? 'Unknown',
                              textPrimary,
                              textSecondary,
                              isDark,
                              iconMuted),
                          const SizedBox(height: 10),
                          _buildDetailRow(
                              Icons.water_drop,
                              'Blood Group',
                              (_request!['blood_group'] as String?) ?? '--',
                              textPrimary,
                              textSecondary,
                              isDark,
                              iconMuted,
                              valueColor: brand),
                          const SizedBox(height: 20),

                          // ── Phone / Call Button ──
                          Builder(builder: (_) {
                            final phone =
                                (_patientData?['phone'] as String?) ?? '';
                            if (phone.isNotEmpty) {
                              return Column(
                                children: [
                                  // Phone number display
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 12),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? const Color(0xFF0F1A14)
                                          : const Color(0xFFF0FAF5),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                          color: green.withOpacity(0.4),
                                          width: 0.5),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(Icons.phone_outlined,
                                            color: green, size: 16),
                                        const SizedBox(width: 10),
                                        Text('Patient Phone: ',
                                            style: TextStyle(
                                                fontSize: 13,
                                                color: textSecondary)),
                                        Text(phone,
                                            style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w700,
                                                color: textPrimary)),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  // Call button
                                  SizedBox(
                                    width: double.infinity,
                                    child: ElevatedButton.icon(
                                      onPressed: () async {
                                        final uri = Uri.parse('tel:$phone');
                                        if (await canLaunchUrl(uri)) {
                                          await launchUrl(uri);
                                        }
                                      },
                                      icon: const Icon(Icons.phone,
                                          size: 18, color: Colors.white),
                                      label: Text('Call Patient: $phone',
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w600,
                                              fontSize: 15)),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: green,
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 14),
                                        elevation: 0,
                                        shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(12)),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            }
                            return Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF1A1A1A)
                                    : const Color(0xFFF0F0F0),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                'Patient has not added a phone number yet. They will contact you directly.',
                                style: TextStyle(
                                    fontSize: 13, color: textSecondary),
                                textAlign: TextAlign.center,
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // AI care message
                    if (_careMessage != null)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1A0D2E)
                              : const Color(0xFFF5EEF8),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: aiColor.withOpacity(0.3), width: 0.5),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.favorite_outline,
                                color: aiColor, size: 15),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(_careMessage!,
                                  style: TextStyle(
                                      color: aiColor,
                                      fontSize: 13,
                                      height: 1.6)),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 16),

                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () => context.go('/donor-home'),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: cardBorder),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        child: Text('Back to Home',
                            style: TextStyle(color: textSecondary)),
                      ),
                    ),
                    const SizedBox(height: 40),
                  ]

                  // ── PENDING REQUEST VIEW ──
                  else ...[
                    // AI Donor Briefing
                    if (_isLoadingBriefing)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1A0D2E)
                              : const Color(0xFFF5EEF8),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: aiColor.withOpacity(0.3), width: 0.5),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                    color: aiColor, strokeWidth: 2)),
                            const SizedBox(width: 10),
                            Text('AI is analyzing this request...',
                                style: TextStyle(color: aiColor, fontSize: 12)),
                          ],
                        ),
                      )
                    else if (_donorBriefing != null)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1A0D2E)
                              : const Color(0xFFF5EEF8),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: aiColor.withOpacity(0.3), width: 0.5),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.auto_awesome, color: aiColor, size: 15),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(_donorBriefing!,
                                  style: TextStyle(
                                      color: aiColor,
                                      fontSize: 13,
                                      height: 1.6)),
                            ),
                          ],
                        ),
                      ),

                    // Request Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color:
                                isUrgent ? brand.withOpacity(0.4) : cardBorder,
                            width: 0.5),
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 80,
                            height: 80,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF1A0D0D)
                                  : const Color(0xFFFBECEC),
                              shape: BoxShape.circle,
                              border: Border.all(color: brand, width: 0.5),
                            ),
                            child: Center(
                              child: Text(
                                  (_request!['blood_group'] as String?) ?? '--',
                                  style: const TextStyle(
                                      fontSize: 26,
                                      fontWeight: FontWeight.w800,
                                      color: brand)),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                              '${(_request!['blood_group'] as String?) ?? '--'} blood needed',
                              style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  color: textPrimary)),
                          const SizedBox(height: 16),
                          Builder(builder: (_) {
                            final score = _calculateMatchScore();
                            final label = _getMatchLabel(score);
                            final color = _getMatchColor(score);
                            return Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 12),
                              decoration: BoxDecoration(
                                color: color.withOpacity(isDark ? 0.1 : 0.08),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: color.withOpacity(0.3), width: 0.5),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: color.withOpacity(0.15),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Center(
                                      child: Text('$score%',
                                          style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w800,
                                              color: color)),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('AI Match Score',
                                          style: TextStyle(
                                              fontSize: 11,
                                              color: textSecondary)),
                                      Text(label,
                                          style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                              color: color)),
                                    ],
                                  ),
                                  const Spacer(),
                                  Icon(Icons.auto_awesome,
                                      color: color, size: 18),
                                ],
                              ),
                            );
                          }),
                          const SizedBox(height: 12),
                          Builder(builder: (_) {
                            final donorGroup = _donorBloodGroup ?? '';
                            final canHelpCount =
                                _compatibleRecipients[donorGroup]?.length ?? 0;
                            String label;
                            if (donorGroup == 'O-') {
                              label =
                                  'Your O- makes you a universal donor — you can help everyone';
                            } else if (donorGroup == 'AB+') {
                              label =
                                  'AB+ donors are rare and valuable — thank you for stepping up';
                            } else if (canHelpCount > 1) {
                              label =
                                  'Your $donorGroup blood can help $canHelpCount different blood groups';
                            } else {
                              label =
                                  'Your $donorGroup blood is a match for this request';
                            }
                            return Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: green.withOpacity(isDark ? 0.08 : 0.06),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                    color: green.withOpacity(0.25), width: 0.5),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.favorite,
                                      color: green, size: 14),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(label,
                                        style: const TextStyle(
                                            fontSize: 11.5,
                                            color: green,
                                            fontWeight: FontWeight.w600)),
                                  ),
                                ],
                              ),
                            );
                          }),
                          const SizedBox(height: 20),
                          _buildDetailRow(
                              Icons.local_hospital_outlined,
                              'Hospital',
                              (_request!['hospital'] as String?) ?? 'Unknown',
                              textPrimary,
                              textSecondary,
                              isDark,
                              iconMuted),
                          const SizedBox(height: 12),
                          _buildDetailRow(
                              Icons.location_on_outlined,
                              'City',
                              (_request!['city'] as String?) ?? 'Unknown',
                              textPrimary,
                              textSecondary,
                              isDark,
                              iconMuted),
                          const SizedBox(height: 12),
                          _buildDetailRow(
                              Icons.emergency,
                              'Urgency',
                              urgency.toUpperCase(),
                              textPrimary,
                              textSecondary,
                              isDark,
                              iconMuted,
                              valueColor: isUrgent ? brand : green),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Patient Info (name only — no phone before acceptance)
                    if (_patientData != null)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: cardBorder, width: 0.5)),
                        child: Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF1A1A1A)
                                    : const Color(0xFFF0F0F0),
                                shape: BoxShape.circle,
                                border:
                                    Border.all(color: cardBorder, width: 0.5),
                              ),
                              child: Icon(Icons.person_outline,
                                  color: iconMuted, size: 24),
                            ),
                            const SizedBox(width: 14),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Patient',
                                    style: TextStyle(
                                        fontSize: 12, color: textSecondary)),
                                Text(
                                    (_patientData!['full_name'] as String?) ??
                                        'Unknown',
                                    style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: textPrimary)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 20),
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 16),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF1A1508)
                            : const Color(0xFFFFF8E1),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: const Color(0xFFD4A017).withOpacity(0.4),
                            width: 0.5),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.badge_outlined,
                              color: Color(0xFFD4A017), size: 18),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'Bring your original CNIC and arrive at least 15 minutes early. The hospital staff will need it to verify your donation.',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFFD4A017),
                                  height: 1.5,
                                  fontWeight: FontWeight.w500),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Result Message
                    if (_resultMessage != null)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: _isSuccess
                              ? (isDark
                                  ? const Color(0xFF0F1A14)
                                  : const Color(0xFFF0FAF5))
                              : (isDark
                                  ? const Color(0xFF1A0D0D)
                                  : const Color(0xFFFDF0F0)),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                              color: _isSuccess ? green : brand, width: 0.5),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              _isSuccess
                                  ? Icons.check_circle_outline
                                  : Icons.info_outline,
                              color: _isSuccess ? green : brand,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(_resultMessage!,
                                  style: TextStyle(
                                      fontSize: 13,
                                      color: _isSuccess ? green : brand,
                                      height: 1.5)),
                            ),
                          ],
                        ),
                      ),

                    if (_isSuccess && _careMessage != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1A0D2E)
                              : const Color(0xFFF5EEF8),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: aiColor.withOpacity(0.3), width: 0.5),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.favorite_outline,
                                color: aiColor, size: 15),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(_careMessage!,
                                  style: TextStyle(
                                      color: aiColor,
                                      fontSize: 13,
                                      height: 1.6)),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 20),

                    if (_resultMessage == null)
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _isAccepting ? null : _acceptRequest,
                          icon: _isAccepting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                      color: Colors.white, strokeWidth: 2))
                              : const Icon(Icons.volunteer_activism,
                                  color: Colors.white, size: 20),
                          label: Text(
                              _isAccepting
                                  ? 'Confirming...'
                                  : 'Accept & Donate',
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w700)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: brand,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),

                    if (_resultMessage != null)
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () => context.go('/donor-home'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _isSuccess
                                ? green
                                : (isDark
                                    ? const Color(0xFF1A1A1A)
                                    : const Color(0xFFF0F0F0)),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                  color: _isSuccess ? green : cardBorder,
                                  width: 0.8),
                            ),
                          ),
                          child: Text('Back to Home',
                              style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color:
                                      _isSuccess ? Colors.white : textPrimary)),
                        ),
                      ),

                    const SizedBox(height: 40),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String label, String value,
      Color textPrimary, Color textSecondary, bool isDark, Color iconMuted,
      {Color? valueColor}) {
    final iconBg = isDark ? const Color(0xFF1A1A1A) : const Color(0xFFF0F0F0);
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
              color: iconBg, borderRadius: BorderRadius.circular(8)),
          child: Icon(icon, color: iconMuted, size: 16),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(fontSize: 11, color: textSecondary)),
              const SizedBox(height: 2),
              Text(value,
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: valueColor ?? textPrimary)),
            ],
          ),
        ),
      ],
    );
  }
}
