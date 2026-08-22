import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/request_service.dart';
import '../../services/ai_service.dart';

class LiveRequestScreen extends StatefulWidget {
  final String requestId;
  const LiveRequestScreen({super.key, required this.requestId});

  @override
  State<LiveRequestScreen> createState() => _LiveRequestScreenState();
}

class _LiveRequestScreenState extends State<LiveRequestScreen>
    with TickerProviderStateMixin {
  Map<String, dynamic>? _request;
  Map<String, dynamic>? _acceptedDonor;
  bool _isLoading = true;
  bool _isCompleting = false;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnim;
  RealtimeChannel? _channel;

  String? _supportMessage;
  String? _crisisMessage;
  bool _aiLoading = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.6, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _loadRequest();
    _subscribeRealtime();
  }

  void _subscribeRealtime() {
    _channel = Supabase.instance.client
        .channel('request_${widget.requestId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'requests',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: widget.requestId,
          ),
          callback: (payload) => _loadRequest(),
        )
        .subscribe();
  }

  Future<void> _loadRequest() async {
    try {
      final request = await Supabase.instance.client
          .from('requests')
          .select()
          .eq('id', widget.requestId)
          .maybeSingle();

      if (request == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      Map<String, dynamic>? donor;
      if (request['status'] == 'accepted' && request['donor_id'] != null) {
        try {
          donor = await Supabase.instance.client
              .from('users')
              .select()
              .eq('id', request['donor_id'])
              .maybeSingle(); // maybeSingle won't throw if not found
        } catch (_) {}
      }

      if (!mounted) return;
      setState(() {
        _request = request;
        _acceptedDonor = donor;
        _isLoading = false;
      });

      if (request['status'] == 'pending' &&
          _supportMessage == null &&
          _crisisMessage == null) {
        _loadAIMessages(request);
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadAIMessages(Map<String, dynamic> request) async {
    if (!mounted) return;
    setState(() => _aiLoading = true);
    try {
      final bloodGroup = request['blood_group'] as String? ?? '';
      final city = request['city'] as String? ?? '';
      final hospital = request['hospital'] as String? ?? '';
      final urgency = request['urgency'] as String? ?? 'medium';

      final results = await Future.wait([
        AIService.getPatientSupportMessage(
          bloodGroup: bloodGroup,
          city: city,
          hospital: hospital,
        ),
        AIService.getCrisisIntelligence(
          bloodGroup: bloodGroup,
          city: city,
          urgency: urgency,
          hospital: hospital,
        ),
      ]);

      if (!mounted) return;
      setState(() {
        _supportMessage = results[0];
        _crisisMessage = results[1];
        _aiLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _aiLoading = false);
    }
  }

  Future<void> _callDonor(String phone) async {
    final uri = Uri.parse('tel:$phone');
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Cannot launch call to $phone'),
            backgroundColor: const Color(0xFFC0392B),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Donor phone: $phone'),
          backgroundColor: const Color(0xFF2A7A4B),
        ),
      );
    }
  }

  Future<void> _cancelRequest(bool isDark) async {
    final cardBg = isDark ? const Color(0xFF161616) : Colors.white;
    final cardBorder =
        isDark ? const Color(0xFF2A2A2A) : const Color(0xFFE0E0E0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF111111);
    final textSecondary =
        isDark ? const Color(0xFF888888) : const Color(0xFF777777);

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: cardBorder, width: 0.5),
        ),
        title: Text('Cancel Request?',
            style: TextStyle(color: textPrimary, fontWeight: FontWeight.w700)),
        content: Text(
            'This will cancel your active blood request. Are you sure?',
            style: TextStyle(color: textSecondary, fontSize: 14)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('No', style: TextStyle(color: textSecondary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Yes, Cancel',
                style: TextStyle(color: Color(0xFFC0392B))),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await RequestService.cancelRequest(widget.requestId);
      if (!mounted) return;
      context.go('/patient-home');
    } catch (_) {}
  }

  Future<void> _completeRequest(bool isDark) async {
    final cardBg = isDark ? const Color(0xFF161616) : Colors.white;
    final textPrimary = isDark ? Colors.white : const Color(0xFF111111);
    final textSecondary =
        isDark ? const Color(0xFF888888) : const Color(0xFF777777);
    const green = Color(0xFF2A7A4B);

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Mark as Completed?',
            style: TextStyle(color: textPrimary, fontWeight: FontWeight.w700)),
        content: Text(
            'Confirm that the blood donation has been completed successfully.',
            style: TextStyle(color: textSecondary, fontSize: 14)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Not yet', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Yes, Completed', style: TextStyle(color: green)),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    setState(() => _isCompleting = true);

      try {
        await RequestService.completeRequest(
          requestId: widget.requestId,
          donorId: _request!['donor_id'],
        );
      if (!mounted) return;
      context.go('/patient-home');
    } catch (e) {
      if (!mounted) return;
      setState(() => _isCompleting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to complete. Try again.'),
          backgroundColor: Color(0xFFC0392B),
        ),
      );
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _channel?.unsubscribe();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const brand = Color(0xFFC0392B);
    const green = Color(0xFF2A7A4B);

    final bg = isDark ? const Color(0xFF0A0A0A) : const Color(0xFFF5F5F5);
    final cardBg = isDark ? const Color(0xFF161616) : Colors.white;
    final cardBorder =
        isDark ? const Color(0xFF2A2A2A) : const Color(0xFFE0E0E0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF111111);
    final textSecondary =
        isDark ? const Color(0xFF888888) : const Color(0xFF777777);
    final textMuted =
        isDark ? const Color(0xFF666666) : const Color(0xFF999999);
    final iconBg = isDark ? const Color(0xFF1A1A1A) : const Color(0xFFF0F0F0);
    final iconColor =
        isDark ? const Color(0xFF555555) : const Color(0xFFAAAAAA);
    final infoBg = isDark ? const Color(0xFF0D0D0D) : const Color(0xFFF7F7F7);
    final infoBorder =
        isDark ? const Color(0xFF1E1E1E) : const Color(0xFFE5E5E5);

    if (_isLoading) {
      return Scaffold(
        backgroundColor: bg,
        body: const Center(child: CircularProgressIndicator(color: brand)),
      );
    }

    if (_request == null) {
      return Scaffold(
        backgroundColor: bg,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('Request not found', style: TextStyle(color: textPrimary)),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => context.go('/patient-home'),
                child: const Text('Go Back'),
              ),
            ],
          ),
        ),
      );
    }

    final status = _request!['status'];
    final isAccepted = status == 'accepted';
    final isClosed = status == 'cancelled' || status == 'completed';
    final isActive = status == 'pending';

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
                color: isAccepted
                    ? green.withOpacity(0.08)
                    : brand.withOpacity(0.06),
              ),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      GestureDetector(
                        onTap: () => context.go('/patient-home'),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: cardBorder, width: 0.5),
                          ),
                          child: Icon(Icons.arrow_back,
                              color: textSecondary, size: 18),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Text('Live Request',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: textPrimary,
                            letterSpacing: -0.5,
                          )),
                      const Spacer(),
                      if (isActive)
                        AnimatedBuilder(
                          animation: _pulseAnim,
                          builder: (context, child) => Opacity(
                            opacity: _pulseAnim.value,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: brand.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: brand, width: 0.5),
                              ),
                              child: const Row(
                                children: [
                                  Icon(Icons.circle, color: brand, size: 7),
                                  SizedBox(width: 5),
                                  Text('LIVE',
                                      style: TextStyle(
                                        color: brand,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 1,
                                      )),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 32),

                  // ── AI Panel (pending only) ──
                  if (isActive) ...[
                    if (_aiLoading)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF0D0F1A)
                              : const Color(0xFFF0F4FF),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                              color: isDark
                                  ? const Color(0xFF1A2040)
                                  : const Color(0xFFBBCCFF),
                              width: 0.5),
                        ),
                        child: Row(
                          children: [
                            const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  color: Color(0xFF5B8DEF), strokeWidth: 2),
                            ),
                            const SizedBox(width: 12),
                            Text('AI analyzing live data...',
                                style:
                                    TextStyle(fontSize: 13, color: textMuted)),
                          ],
                        ),
                      )
                    else if (_supportMessage != null) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF0D0F1A)
                              : const Color(0xFFF0F4FF),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                              color: isDark
                                  ? const Color(0xFF1A2040)
                                  : const Color(0xFFBBCCFF),
                              width: 0.5),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF5B8DEF)
                                        .withOpacity(0.15),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(Icons.favorite_outline,
                                      color: Color(0xFF5B8DEF), size: 15),
                                ),
                                const SizedBox(width: 10),
                                Text('AI Support Message',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? const Color(0xFF5B8DEF)
                                          : const Color(0xFF3A6AD4),
                                    )),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(_supportMessage!,
                                style: TextStyle(
                                    fontSize: 13,
                                    color: textPrimary,
                                    height: 1.6)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_crisisMessage != null)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF0F1A0D)
                                : const Color(0xFFF0FDF4),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                                color: isDark
                                    ? const Color(0xFF1A3A20)
                                    : const Color(0xFFB2DFCC),
                                width: 0.5),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 28,
                                    height: 28,
                                    decoration: BoxDecoration(
                                      color: green.withOpacity(0.15),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Icon(Icons.analytics_outlined,
                                        color: green, size: 15),
                                  ),
                                  const SizedBox(width: 10),
                                  Text('Live Intelligence',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: isDark
                                            ? const Color(0xFF4A9A6A)
                                            : green,
                                      )),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(_crisisMessage!,
                                  style: TextStyle(
                                      fontSize: 13,
                                      color: textPrimary,
                                      height: 1.6)),
                            ],
                          ),
                        ),
                    ],
                    const SizedBox(height: 20),
                  ],

                  // ── Status card ──
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isAccepted
                            ? green
                            : isClosed
                                ? cardBorder
                                : brand,
                        width: 0.5,
                      ),
                    ),
                    child: Column(
                      children: [
                        Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            color: isAccepted
                                ? green.withOpacity(isDark ? 0.12 : 0.08)
                                : isClosed
                                    ? iconBg
                                    : brand.withOpacity(isDark ? 0.12 : 0.08),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isAccepted
                                  ? green
                                  : isClosed
                                      ? cardBorder
                                      : brand,
                              width: 0.5,
                            ),
                          ),
                          child: Icon(
                            isAccepted
                                ? Icons.check_circle_outline
                                : isClosed
                                    ? Icons.cancel_outlined
                                    : Icons.search,
                            color: isAccepted
                                ? green
                                : isClosed
                                    ? iconColor
                                    : brand,
                            size: 34,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          isAccepted
                              ? 'Donor Found! 🎉'
                              : isClosed
                                  ? 'Request Closed'
                                  : 'Searching for donors...',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: isAccepted
                                ? green
                                : isClosed
                                    ? iconColor
                                    : textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          isAccepted
                              ? 'A donor has accepted your request. Contact them below.'
                              : isClosed
                                  ? 'This request has been closed.'
                                  : 'Notifying all matching donors in your city. This updates live.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 13, color: textMuted, height: 1.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ── Request details ──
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
                        Text('Request Details',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: textSecondary,
                            )),
                        const SizedBox(height: 16),
                        _buildDetailRow(
                            Icons.water_drop,
                            'Blood Group',
                            _request!['blood_group'],
                            iconBg,
                            iconColor,
                            textSecondary,
                            textPrimary),
                        const SizedBox(height: 12),
                        _buildDetailRow(
                            Icons.local_hospital_outlined,
                            'Hospital',
                            _request!['hospital'],
                            iconBg,
                            iconColor,
                            textSecondary,
                            textPrimary),
                        const SizedBox(height: 12),
                        _buildDetailRow(
                            Icons.location_on_outlined,
                            'City',
                            _request!['city'],
                            iconBg,
                            iconColor,
                            textSecondary,
                            textPrimary),
                        const SizedBox(height: 12),
                        _buildDetailRow(
                          Icons.emergency,
                          'Urgency',
                          _request!['urgency'].toString().toUpperCase(),
                          iconBg,
                          iconColor,
                          textSecondary,
                          textPrimary,
                          valueColor: _request!['urgency'] == 'high' ||
                                  _request!['urgency'] == 'critical'
                              ? brand
                              : green,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ── Donor card (accepted) ──
                  if (isAccepted && _acceptedDonor != null) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF0F1A14)
                            : const Color(0xFFF0FAF5),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF1A3A28)
                              : const Color(0xFFB2DFCC),
                          width: 0.5,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Your Donor',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF4A9A6A),
                              )),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  color: green.withOpacity(0.2),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: green, width: 0.5),
                                ),
                                child: const Icon(Icons.person_outline,
                                    color: green, size: 26),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        (_acceptedDonor!['full_name']
                                                as String?) ??
                                            'Donor',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          color: textPrimary,
                                        )),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: green.withOpacity(0.2),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                              (_acceptedDonor!['blood_group']
                                                      as String?) ??
                                                  '--',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: green,
                                              )),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                            (_acceptedDonor!['city']
                                                    as String?) ??
                                                '',
                                            style: TextStyle(
                                                fontSize: 13,
                                                color: textMuted)),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          // ── WORKING CALL BUTTON ──
                          Builder(builder: (_) {
                            final phone =
                                (_acceptedDonor!['phone'] as String?) ?? '';
                            if (phone.isNotEmpty) {
                              return SizedBox(
                                width: double.infinity,
                                child: ElevatedButton.icon(
                                  onPressed: () => _callDonor(phone),
                                  icon: const Icon(Icons.phone_outlined,
                                      size: 18, color: Colors.white),
                                  label: Text('Call $phone',
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w600)),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: green,
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 13),
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(10)),
                                  ),
                                ),
                              );
                            }
                            return Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF1A1A1A)
                                    : const Color(0xFFF0F0F0),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                'Donor has not added a phone number yet. They will contact you directly.',
                                style: TextStyle(
                                    fontSize: 12, color: textSecondary),
                                textAlign: TextAlign.center,
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ── Mark Complete ──
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _isCompleting
                            ? null
                            : () => _completeRequest(isDark),
                        icon: _isCompleting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    color: Colors.white, strokeWidth: 2))
                            : const Icon(Icons.check_circle,
                                color: Colors.white, size: 18),
                        label: Text(
                            _isCompleting
                                ? 'Completing...'
                                : 'Mark Donation Complete',
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w600)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: green,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () => context.go('/patient-home'),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: cardBorder, width: 0.5),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        child: Text('Back to Home',
                            style:
                                TextStyle(color: textSecondary, fontSize: 15)),
                      ),
                    ),
                  ],

                  // ── Cancel (pending) ──
                  if (isActive) ...[
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () => _cancelRequest(isDark),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: cardBorder, width: 0.5),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        child: Text('Cancel Request',
                            style:
                                TextStyle(color: textSecondary, fontSize: 15)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: infoBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: infoBorder, width: 0.5),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.bolt, color: iconColor, size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'If multiple donors accept simultaneously, only the first one is confirmed. This is handled by database-level concurrency control.',
                              style: TextStyle(
                                  fontSize: 11, color: textMuted, height: 1.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // ── Closed ──
                  if (isClosed)
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => context.go('/patient-home'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: brand,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Back to Home',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600)),
                      ),
                    ),

                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(
    IconData icon,
    String label,
    String value,
    Color iconBg,
    Color iconColor,
    Color labelColor,
    Color defaultValueColor, {
    Color? valueColor,
  }) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: iconBg,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: iconColor, size: 16),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(fontSize: 11, color: labelColor)),
              const SizedBox(height: 2),
              Text(value,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: valueColor ?? defaultValueColor,
                  )),
            ],
          ),
        ),
      ],
    );
  }
}
