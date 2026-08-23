import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../app/theme_provider.dart';
import '../../services/ai_service.dart';
import 'package:shimmer/shimmer.dart';

class DonorHomeScreen extends StatefulWidget {
  const DonorHomeScreen({super.key});

  @override
  State<DonorHomeScreen> createState() => _DonorHomeScreenState();
}

class _DonorHomeScreenState extends State<DonorHomeScreen> {
  Map<String, dynamic>? _userData;
  List<Map<String, dynamic>> _activeRequests = [];
  bool _isLoading = true;
  RealtimeChannel? _channel;
  bool _newRequestArrived = false;
  Map<String, dynamic>? _activeAcceptedRequest;
  String? _availabilityReport;
  bool _reportLoading = false;

  // ── FIX 1: real error state instead of silent empty screen ──
  String? _loadError;

  // ── FIX 2: prevents double-tap glitches on availability toggle ──
  bool _isTogglingAvailability = false;

  // ── FIX 4: prevents double navigation on rapid card taps ──
  bool _isNavigating = false;

  @override
  void initState() {
    super.initState();
    _loadData();
    _subscribeRealtime();
  }

  Future<void> _loadData() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    setState(() => _loadError = null);
    try {
      final user = await Supabase.instance.client
          .from('users')
          .select()
          .eq('id', userId)
          .single();

      final requests = await Supabase.instance.client.rpc(
        'get_compatible_requests',
        params: {
          'p_donor_group': user['blood_group'],
          'p_city': user['city'],
        },
      );

      if (!mounted) return;
      setState(() {
        _userData = user;
        _activeRequests = List<Map<String, dynamic>>.from(requests as List);
        _isLoading = false;
      });

      // ── Fetch accepted request for THIS donor only ──
      final accepted = await Supabase.instance.client
          .from('requests')
          .select()
          .eq('donor_id', userId)
          .eq('status', 'accepted')
          .maybeSingle();

      if (!mounted) return;
      setState(() {
        _activeAcceptedRequest = accepted;
      });

      if (user['city'] != null) {
        _loadAvailabilityReport(user['city'] as String);
      }
    } catch (e) {
      // ── FIX 1: show real error instead of silently landing on empty state ──
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError = 'Unable to load your dashboard. Pull down to retry.';
        });
      }
    }
  }

  Widget _buildDonorSkeleton(Color bg, bool isDark) {
    final base = isDark ? const Color(0xFF1A1A1A) : const Color(0xFFE0E0E0);
    final highlight =
        isDark ? const Color(0xFF2A2A2A) : const Color(0xFFF5F5F5);
    final cardBg = isDark ? const Color(0xFF161616) : Colors.white;

    return Shimmer.fromColors(
      baseColor: base,
      highlightColor: highlight,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          children: [
            const SizedBox(height: 22),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                    width: 120,
                    height: 38,
                    decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(10))),
                Row(
                  children: List.generate(
                      3,
                      (_) => Container(
                            margin: const EdgeInsets.only(left: 8),
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: BorderRadius.circular(10)),
                          )),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
                width: double.infinity,
                height: 110,
                decoration: BoxDecoration(
                    color: cardBg, borderRadius: BorderRadius.circular(16))),
            const SizedBox(height: 12),
            Container(
                width: double.infinity,
                height: 84,
                decoration: BoxDecoration(
                    color: cardBg, borderRadius: BorderRadius.circular(16))),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                    child: Container(
                        height: 72,
                        decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(14)))),
                const SizedBox(width: 12),
                Expanded(
                    child: Container(
                        height: 72,
                        decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(14)))),
              ],
            ),
            const SizedBox(height: 28),
            ...List.generate(
                3,
                (_) => Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      height: 76,
                      decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(14)),
                    )),
          ],
        ),
      ),
    );
  }

  Future<void> _loadAvailabilityReport(String city) async {
    if (!mounted) return;
    setState(() => _reportLoading = true);
    try {
      final report = await AIService.getBloodAvailabilityReport(city: city);
      if (!mounted) return;
      setState(() {
        _availabilityReport = report;
        _reportLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _reportLoading = false);
    }
  }

  void _subscribeRealtime() {
    _channel = Supabase.instance.client
        .channel('donor_requests_${DateTime.now().millisecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'requests',
          callback: (payload) {
            final newRecord = payload.newRecord;
            final donorCity = _userData?['city'] as String?;
            if (newRecord['city'] == donorCity &&
                newRecord['status'] == 'pending') {
              if (mounted) setState(() => _newRequestArrived = true);
              _loadData();
            }
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'requests',
          callback: (payload) => _loadData(),
        )
        .subscribe();
  }

  // ── FIX 2: guarded against double-tap, shows loading, reverts + shows error on failure ──
  Future<void> _toggleAvailability() async {
    if (_isTogglingAvailability) return;
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    final current = _userData?['is_available'] ?? true;

    setState(() {
      _isTogglingAvailability = true;
      _userData!['is_available'] = !current;
    });

    try {
      await Supabase.instance.client
          .from('users')
          .update({'is_available': !current}).eq('id', userId);
    } catch (_) {
      if (mounted) {
        setState(() => _userData!['is_available'] = current);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to update availability. Try again.'),
            backgroundColor: Color(0xFFC0392B),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isTogglingAvailability = false);
    }
  }

  void _openSettings(bool isDark) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _DonorSettingsSheet(isDark: isDark),
    );
  }

  @override
  void dispose() {
    _channel?.unsubscribe();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const brand = Color(0xFFB03020);
    const green = Color(0xFF2A7A4B);
    const aiBlue = Color(0xFF5B8DEF);

    final bg = isDark ? const Color(0xFF0A0A0A) : const Color(0xFFF5F5F5);
    final cardBg = isDark ? const Color(0xFF161616) : Colors.white;
    final cardBorder =
        isDark ? const Color(0xFF2A2A2A) : const Color(0xFFEEEEEE);
    final textPrimary =
        isDark ? const Color(0xFFF0F0F0) : const Color(0xFF111111);
    final textSecondary =
        isDark ? const Color(0xFF686868) : const Color(0xFF8A8A8A);
    final iconColor =
        isDark ? const Color(0xFF787878) : const Color(0xFF9A9A9A);
    final aiBg = isDark ? const Color(0xFF0D0F1A) : const Color(0xFFF0F4FF);
    final aiBorder = isDark ? const Color(0xFF1A2040) : const Color(0xFFBBCCFF);

    if (_isLoading) {
      return Scaffold(
        backgroundColor: bg,
        body: _buildDonorSkeleton(bg, isDark),
      );
    }

    final fullName = ((_userData?['full_name'] as String?) ?? '').trim();
    final firstName =
        fullName.isNotEmpty ? fullName.split(RegExp(r'\s+')).first : 'Donor';
    final bloodGroup = ((_userData?['blood_group'] as String?) ?? '').trim();
    final displayBloodGroup = bloodGroup.isNotEmpty ? bloodGroup : '--';
    final isAvailable = (_userData?['is_available'] as bool?) ?? true;
    final avatarUrl = (_userData?['avatar_url'] as String?) ?? '';

    final headerBg = isDark ? const Color(0xFF0D1008) : const Color(0xFFF3FDF5);
    final headerBorder = green.withOpacity(isDark ? 0.18 : 0.15);

    return Scaffold(
      backgroundColor: bg,
      body: Stack(
        children: [
          Positioned(
            top: -120,
            right: -120,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: brand.withOpacity(0.04),
              ),
            ),
          ),
          SafeArea(
            child: RefreshIndicator(
              color: brand,
              backgroundColor: cardBg,
              onRefresh: _loadData,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 22),

                    // ── FIX 1: real error banner ──
                    if (_loadError != null) ...[
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1A0D0D)
                              : const Color(0xFFFDF0F0),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: brand.withOpacity(0.4), width: 0.5),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline,
                                color: brand, size: 16),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(_loadError!,
                                  style: const TextStyle(
                                      color: brand, fontSize: 13)),
                            ),
                          ],
                        ),
                      ),
                    ],

                    if (_newRequestArrived)
                      GestureDetector(
                        onTap: () => setState(() => _newRequestArrived = false),
                        child: Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 12),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF1A0D0D)
                                : const Color(0xFFFDF0F0),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: brand, width: 0.8),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.notifications_active,
                                  color: brand, size: 18),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: Text(
                                  'New blood request in your area — scroll down to see it',
                                  style: TextStyle(
                                      fontSize: 13,
                                      color: brand,
                                      fontWeight: FontWeight.w600),
                                ),
                              ),
                              const Icon(Icons.close, color: brand, size: 14),
                            ],
                          ),
                        ),
                      ),

                    // ── Top Bar ──
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: brand,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.water_drop,
                                  color: Colors.white, size: 18),
                            ),
                            const SizedBox(width: 10),
                            Text('SCARLET',
                                style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    color: textPrimary,
                                    letterSpacing: 0.4)),
                          ],
                        ),
                        Row(
                          children: [
                            _TopBarBtn(
                                icon: Icons.settings_outlined,
                                isDark: isDark,
                                onTap: () => _openSettings(isDark)),
                            const SizedBox(width: 8),
                            _TopBarBtn(
                                icon: Icons.notifications_outlined,
                                isDark: isDark,
                                onTap: () =>
                                    context.go('/donor-notifications')),
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: () => context.go('/donor-profile'),
                              child: Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: cardBg,
                                  borderRadius: BorderRadius.circular(10),
                                  border:
                                      Border.all(color: cardBorder, width: 0.5),
                                ),
                                child: avatarUrl.isNotEmpty
                                    ? ClipRRect(
                                        borderRadius: BorderRadius.circular(9),
                                        child: Image.network(avatarUrl,
                                            width: 38,
                                            height: 38,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, __, ___) => Icon(
                                                Icons.person_outline,
                                                color: iconColor,
                                                size: 18)),
                                      )
                                    : Icon(Icons.person_outline,
                                        color: iconColor, size: 18),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 20),
                      decoration: BoxDecoration(
                        color: headerBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: headerBorder, width: 0.5),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Your presence saves lives.',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: textPrimary,
                              letterSpacing: -0.5,
                              height: 1.15,
                            ),
                          ),
                          const SizedBox(height: 8),
                          RichText(
                            text: TextSpan(
                              style: TextStyle(
                                  fontSize: 13,
                                  color: textSecondary,
                                  height: 1.6),
                              children: [
                                const TextSpan(
                                    text: 'Thank you for showing up, '),
                                TextSpan(
                                  text: firstName,
                                  style: TextStyle(
                                      color: green,
                                      fontWeight: FontWeight.w700),
                                ),
                                const TextSpan(
                                    text:
                                        '. Someone out there is counting on a donor like you — right now.'),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // ── Active Donation Banner ──
                    if (_activeAcceptedRequest != null) ...[
                      GestureDetector(
                        onTap: () => context.go(
                            '/accept-request/${_activeAcceptedRequest!['id']}'),
                        child: Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 16),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF0F1A14)
                                : const Color(0xFFF0FAF5),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: green, width: 1),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: green.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                      color: green.withOpacity(0.4),
                                      width: 0.5),
                                ),
                                child: const Icon(Icons.volunteer_activism,
                                    color: green, size: 20),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Active Donation In Progress',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: green,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${_activeAcceptedRequest!['blood_group']} • ${_activeAcceptedRequest!['hospital']} • ${_activeAcceptedRequest!['city']}',
                                      style: TextStyle(
                                          fontSize: 12, color: textSecondary),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.arrow_forward_ios,
                                  color: green, size: 14),
                            ],
                          ),
                        ),
                      ),
                    ],

                    // ── Availability toggle (FIX 2: guarded onTap) ──
                    GestureDetector(
                      onTap:
                          _isTogglingAvailability ? null : _toggleAvailability,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        width: double.infinity,
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: isAvailable
                              ? (isDark
                                  ? const Color(0xFF0F1A14)
                                  : const Color(0xFFF0FAF5))
                              : cardBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isAvailable ? green : cardBorder,
                            width: 0.5,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: isAvailable
                                    ? green.withOpacity(0.15)
                                    : (isDark
                                        ? const Color(0xFF1A1A1A)
                                        : const Color(0xFFF0F0F0)),
                                borderRadius: BorderRadius.circular(13),
                                border: Border.all(
                                  color: isAvailable ? green : cardBorder,
                                  width: 0.5,
                                ),
                              ),
                              child: _isTogglingAvailability
                                  ? Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: CircularProgressIndicator(
                                        color: isAvailable ? green : iconColor,
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Icon(
                                      isAvailable
                                          ? Icons.volunteer_activism
                                          : Icons.do_not_disturb,
                                      color: isAvailable ? green : iconColor,
                                      size: 22,
                                    ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isAvailable
                                        ? 'Available to Donate'
                                        : 'Not Available',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color:
                                          isAvailable ? green : textSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    isAvailable
                                        ? 'Tap to mark as unavailable'
                                        : 'Tap to mark as available',
                                    style: TextStyle(
                                        fontSize: 12, color: textSecondary),
                                  ),
                                ],
                              ),
                            ),
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              width: 44,
                              height: 26,
                              decoration: BoxDecoration(
                                color: isAvailable
                                    ? green
                                    : (isDark
                                        ? const Color(0xFF2A2A2A)
                                        : const Color(0xFFDDDDDD)),
                                borderRadius: BorderRadius.circular(13),
                              ),
                              child: AnimatedAlign(
                                duration: const Duration(milliseconds: 200),
                                alignment: isAvailable
                                    ? Alignment.centerRight
                                    : Alignment.centerLeft,
                                child: Container(
                                  width: 20,
                                  height: 20,
                                  margin:
                                      const EdgeInsets.symmetric(horizontal: 3),
                                  decoration: const BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // ── Blood group + History row ──
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: cardBorder, width: 0.5),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(0xFF1A0D0D)
                                        : const Color(0xFFFBECEC),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                        color: brand.withOpacity(0.4),
                                        width: 0.5),
                                  ),
                                  child: Center(
                                    child: Text(displayBloodGroup,
                                        style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            color: brand)),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Blood Group',
                                        style: TextStyle(
                                            fontSize: 11,
                                            color: textSecondary)),
                                    Text(displayBloodGroup,
                                        style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                            color: textPrimary)),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: GestureDetector(
                            onTap: () => context.go('/donor-history'),
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: BorderRadius.circular(14),
                                border:
                                    Border.all(color: cardBorder, width: 0.5),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.history,
                                      color: iconColor, size: 20),
                                  const SizedBox(width: 10),
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('History',
                                          style: TextStyle(
                                              fontSize: 11,
                                              color: textSecondary)),
                                      Text('My donations',
                                          style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: textPrimary)),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // ── AI Blood Availability Report ──
                    if (_reportLoading)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(18),
                        margin: const EdgeInsets.only(bottom: 20),
                        decoration: BoxDecoration(
                          color: aiBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: aiBorder, width: 0.5),
                        ),
                        child: Row(
                          children: [
                            const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  color: aiBlue, strokeWidth: 2),
                            ),
                            const SizedBox(width: 12),
                            Text('Generating city blood report...',
                                style: TextStyle(
                                    fontSize: 13, color: textSecondary)),
                          ],
                        ),
                      )
                    else if (_availabilityReport != null)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(18),
                        margin: const EdgeInsets.only(bottom: 20),
                        decoration: BoxDecoration(
                          color: aiBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: aiBorder, width: 0.5),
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
                                    color: aiBlue.withOpacity(0.15),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(Icons.bar_chart_outlined,
                                      color: aiBlue, size: 15),
                                ),
                                const SizedBox(width: 10),
                                Text('City Blood Report',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? aiBlue
                                          : const Color(0xFF3A6AD4),
                                    )),
                                const Spacer(),
                                GestureDetector(
                                  onTap: () {
                                    final city =
                                        (_userData?['city'] as String?) ?? '';
                                    if (city.isNotEmpty) {
                                      _loadAvailabilityReport(city);
                                    }
                                  },
                                  child: Icon(Icons.refresh,
                                      color: isDark
                                          ? aiBlue
                                          : const Color(0xFF3A6AD4),
                                      size: 16),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(_availabilityReport!,
                                style: TextStyle(
                                    fontSize: 13,
                                    color: textPrimary,
                                    height: 1.6)),
                          ],
                        ),
                      ),

                    // ── Requests Near You ──
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Requests Near You',
                            style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: textPrimary)),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: brand.withOpacity(0.09),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                                color: brand.withOpacity(0.2), width: 0.5),
                          ),
                          child: Text('${_activeRequests.length} active',
                              style: const TextStyle(
                                  fontSize: 11,
                                  color: brand,
                                  fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    if (_activeRequests.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            vertical: 44, horizontal: 24),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: cardBorder, width: 0.5),
                        ),
                        child: Column(
                          children: [
                            Icon(Icons.favorite_border,
                                color: isDark
                                    ? const Color(0xFF2E2E2E)
                                    : const Color(0xFFCCCCCC),
                                size: 40),
                            const SizedBox(height: 14),
                            Text('No active requests\nin your area',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    color: textSecondary,
                                    fontSize: 14,
                                    height: 1.5)),
                          ],
                        ),
                      )
                    else
                      ..._activeRequests.map((request) {
                        final urgency =
                            (request['urgency'] as String?) ?? 'medium';
                        final isUrgent =
                            urgency == 'high' || urgency == 'critical';

                        return GestureDetector(
                          // ── FIX 4: guarded against rapid double-tap navigation ──
                          onTap: () {
                            if (_isNavigating) return;
                            _isNavigating = true;
                            context.go('/accept-request/${request['id']}');
                          },
                          child: Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isUrgent
                                    ? brand.withOpacity(0.3)
                                    : cardBorder,
                                width: 0.5,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(0xFF1A0D0D)
                                        : const Color(0xFFFBECEC),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                        color: brand.withOpacity(0.4),
                                        width: 0.5),
                                  ),
                                  child: Center(
                                    child: Text(
                                      (request['blood_group'] as String?) ??
                                          '--',
                                      style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: brand),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        (request['hospital'] as String?) ??
                                            'Unknown Hospital',
                                        style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: textPrimary),
                                        overflow: TextOverflow.ellipsis,
                                        maxLines: 1,
                                      ),
                                      const SizedBox(height: 3),
                                      Text((request['city'] as String?) ?? '',
                                          style: TextStyle(
                                              fontSize: 12,
                                              color: textSecondary)),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    if (isUrgent)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: brand.withOpacity(0.1),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          border: Border.all(
                                              color: brand.withOpacity(0.2),
                                              width: 0.5),
                                        ),
                                        child: const Text('URGENT',
                                            style: TextStyle(
                                                fontSize: 9,
                                                fontWeight: FontWeight.w700,
                                                color: brand)),
                                      ),
                                    const SizedBox(height: 6),
                                    Icon(Icons.arrow_forward_ios,
                                        color: iconColor, size: 13),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    const SizedBox(height: 48),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TopBarBtn extends StatelessWidget {
  final IconData icon;
  final bool isDark;
  final VoidCallback onTap;
  const _TopBarBtn(
      {required this.icon, required this.isDark, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF161616) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isDark ? const Color(0xFF242424) : const Color(0xFFEEEEEE),
            width: 0.5,
          ),
        ),
        child: Icon(icon,
            color: isDark ? const Color(0xFF787878) : const Color(0xFF9A9A9A),
            size: 18),
      ),
    );
  }
}

class _DonorSettingsSheet extends StatefulWidget {
  final bool isDark;
  const _DonorSettingsSheet({required this.isDark});

  @override
  State<_DonorSettingsSheet> createState() => _DonorSettingsSheetState();
}

class _DonorSettingsSheetState extends State<_DonorSettingsSheet> {
  late bool _isDark;

  @override
  void initState() {
    super.initState();
    _isDark = widget.isDark;
  }

  @override
  Widget build(BuildContext context) {
    const brand = Color(0xFFB03020);
    final cardBg = _isDark ? const Color(0xFF161616) : Colors.white;
    final textPrimary =
        _isDark ? const Color(0xFFF0F0F0) : const Color(0xFF111111);
    final textSecondary =
        _isDark ? const Color(0xFF686868) : const Color(0xFF777777);
    final borderColor =
        _isDark ? const Color(0xFF242424) : const Color(0xFFEEEEEE);
    final innerBg = _isDark ? const Color(0xFF111111) : const Color(0xFFF7F7F7);
    final iconBg = _isDark ? const Color(0xFF1A1A1A) : const Color(0xFFEEEEEE);

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        border: Border.all(color: borderColor, width: 0.5),
      ),
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color:
                    _isDark ? const Color(0xFF333333) : const Color(0xFFDDDDDD),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text('Settings',
              style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: textPrimary)),
          const SizedBox(height: 6),
          Text('App preferences',
              style: TextStyle(fontSize: 12, color: textSecondary)),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: innerBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: borderColor, width: 0.5),
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                      color: iconBg, borderRadius: BorderRadius.circular(10)),
                  child: Icon(
                      _isDark
                          ? Icons.dark_mode_outlined
                          : Icons.light_mode_outlined,
                      color: brand,
                      size: 18),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Dark Mode',
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: textPrimary)),
                      Text(_isDark ? 'Currently dark' : 'Currently light',
                          style: TextStyle(fontSize: 11, color: textSecondary)),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () {
                    setState(() => _isDark = !_isDark);
                    context.read<ThemeProvider>().toggle();
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    width: 48,
                    height: 26,
                    decoration: BoxDecoration(
                      color: _isDark ? brand : const Color(0xFFDDDDDD),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: AnimatedAlign(
                      duration: const Duration(milliseconds: 250),
                      alignment: _isDark
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        width: 20,
                        height: 20,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: const BoxDecoration(
                            color: Colors.white, shape: BoxShape.circle),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              color: innerBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: borderColor, width: 0.5),
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                      color: iconBg, borderRadius: BorderRadius.circular(10)),
                  child: const Icon(Icons.water_drop, color: brand, size: 16),
                ),
                const SizedBox(width: 14),
                Expanded(
                    child: Text('SCARLET',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: textPrimary))),
                Text('v1.0.0',
                    style: TextStyle(fontSize: 12, color: textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
