import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../app/theme_provider.dart';
import '../../services/request_service.dart';
import '../../models/request_model.dart';
import 'package:shimmer/shimmer.dart';

class PatientHomeScreen extends StatefulWidget {
  const PatientHomeScreen({super.key});

  @override
  State<PatientHomeScreen> createState() => _PatientHomeScreenState();
}

class _PatientHomeScreenState extends State<PatientHomeScreen> {
  Map<String, dynamic>? _userData;
  List<RequestModel> _requests = [];
  bool _isLoading = true;
  String? _loadError;
  int _page = 0;
  bool _hasMore = true;
  bool _isLoadingMore = false;

  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _loadData();
    _subscribeRealtime(); // ← ADDED
  }

  // ── ADDED: Real-time subscription so status updates instantly ──
  void _subscribeRealtime() {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    _channel = Supabase.instance.client
        .channel('patient_requests_$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'requests',
          callback: (payload) {
            if (mounted) _loadData();
          },
        )
        .subscribe();
  }

  // ── ADDED: Cancel subscription when screen is destroyed ──
  @override
  void dispose() {
    _channel?.unsubscribe();
    super.dispose();
  }

  Future<void> _loadData() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) {
      if (mounted) context.go('/login');
      return;
    }
    setState(() {
      _isLoading = true;
      _loadError = null;
      _page = 0;
    });
    try {
      final user = await Supabase.instance.client
          .from('users')
          .select('id, full_name, blood_group, city, role, avatar_url')
          .eq('id', userId)
          .single();
      final requests = await RequestService.getMyRequests(page: 0);
      if (!mounted) return;
      setState(() {
        _userData = user;
        _requests = requests;
        _page = 1;
        _hasMore = requests.length == 20;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = 'Unable to load data. Pull down to retry.';
      });
    }
  }

  Widget _buildSkeleton(Color bg, bool isDark) {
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
          crossAxisAlignment: CrossAxisAlignment.start,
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
                height: 100,
                decoration: BoxDecoration(
                    color: cardBg, borderRadius: BorderRadius.circular(16))),
            const SizedBox(height: 24),
            Container(
                width: double.infinity,
                height: 72,
                decoration: BoxDecoration(
                    color: cardBg, borderRadius: BorderRadius.circular(14))),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Container(
                      height: 70,
                      decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(14))),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Container(
                      height: 70,
                      decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(14))),
                ),
              ],
            ),
            const SizedBox(height: 36),
            ...List.generate(
                3,
                (_) => Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      height: 80,
                      decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(13)),
                    )),
          ],
        ),
      ),
    );
  }

  Future<void> _loadMore() async {
    if (!_hasMore || _isLoadingMore) return;
    setState(() => _isLoadingMore = true);
    try {
      final more = await RequestService.getMyRequests(page: _page);
      if (!mounted) return;
      setState(() {
        _requests.addAll(more);
        _page++;
        _hasMore = more.length == 20;
        _isLoadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  void _openSettings() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _SettingsSheet(
          isDark: Theme.of(context).brightness == Brightness.dark),
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'pending':
        return const Color(0xFFC0392B);
      case 'accepted':
        return const Color(0xFF27AE60);
      case 'completed':
        return const Color(0xFF2980B9);
      case 'cancelled':
        return const Color(0xFF555555);
      default:
        return const Color(0xFF555555);
    }
  }

  Color _urgencyColor(String urgency) {
    switch (urgency) {
      case 'critical':
      case 'high':
        return const Color(0xFFE74C3C);
      case 'medium':
        return const Color(0xFFF39C12);
      default:
        return const Color(0xFF5B8DEF);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF0A0A0A) : const Color(0xFFF5F5F5);
    final cardBg = isDark ? const Color(0xFF161616) : Colors.white;
    final cardBorder =
        isDark ? const Color(0xFF242424) : const Color(0xFFEEEEEE);
    final textPrimary =
        isDark ? const Color(0xFFF0F0F0) : const Color(0xFF111111);
    final textSecondary =
        isDark ? const Color(0xFF686868) : const Color(0xFF8A8A8A);
    final iconColor =
        isDark ? const Color(0xFF787878) : const Color(0xFF9A9A9A);
    const brand = Color(0xFFB03020);

    final headerBg = isDark ? const Color(0xFF110808) : const Color(0xFFFDF3F3);
    final headerBorder = brand.withOpacity(isDark ? 0.18 : 0.15);

    if (_isLoading) {
      return Scaffold(
        backgroundColor: bg,
        body: _buildSkeleton(bg, isDark),
      );
    }

    final fullName = ((_userData?['full_name'] as String?) ?? '').trim();
    final firstName =
        fullName.isNotEmpty ? fullName.split(RegExp(r'\s+')).first : 'there';
    final bloodGroup = ((_userData?['blood_group'] as String?) ?? '').trim();
    final displayBloodGroup = bloodGroup.isNotEmpty ? bloodGroup : '--';
    final avatarUrl = (_userData?['avatar_url'] as String?) ?? '';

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
                                onTap: _openSettings),
                            const SizedBox(width: 8),
                            _TopBarBtn(
                                icon: Icons.notifications_outlined,
                                isDark: isDark,
                                onTap: () => context.go('/notifications')),
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: () => context.go('/profile'),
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

                    const SizedBox(height: 9),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 20),
                      decoration: BoxDecoration(
                        color: headerBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: headerBorder, width: 0.5),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Every second matters.',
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
                                height: 1.6,
                              ),
                              children: [
                                const TextSpan(
                                    text: 'You are not alone in this, '),
                                TextSpan(
                                  text: firstName,
                                  style: const TextStyle(
                                    color: brand,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const TextSpan(
                                    text:
                                        '. SCARLET connects you to donors who are ready to help — right now.'),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    if (_loadError != null) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1A0D0D)
                              : const Color(0xFFFDF0F0),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                              color: brand.withOpacity(0.3), width: 0.5),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline, color: brand, size: 16),
                            const SizedBox(width: 10),
                            Expanded(
                                child: Text(_loadError!,
                                    style:
                                        TextStyle(color: brand, fontSize: 13))),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // ── Blood group card ──
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 14),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: cardBorder, width: 0.5),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF1C0E0E)
                                  : const Color(0xFFFBECEC),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                  color: brand.withOpacity(0.25), width: 0.5),
                            ),
                            child: Center(
                              child: Text(displayBloodGroup,
                                  style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: brand)),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Your Blood Type',
                                  style: TextStyle(
                                      fontSize: 11,
                                      color: textSecondary,
                                      letterSpacing: 0.2)),
                              const SizedBox(height: 3),
                              Text(displayBloodGroup,
                                  style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      color: textPrimary)),
                            ],
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: brand.withOpacity(0.08),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                  color: brand.withOpacity(0.15), width: 0.5),
                            ),
                            child: Text('Verified',
                                style: TextStyle(
                                    fontSize: 11,
                                    color: brand,
                                    fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // ── Action cards ──
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => context.go('/create-request'),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 15),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFFB03020),
                                    Color(0xFFC0392B)
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: [
                                  BoxShadow(
                                    color:
                                        brand.withOpacity(isDark ? 0.25 : 0.18),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.15),
                                      borderRadius: BorderRadius.circular(9),
                                    ),
                                    child: const Icon(Icons.water_drop,
                                        color: Colors.white, size: 17),
                                  ),
                                  const SizedBox(width: 10),
                                  const Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text('Request Blood',
                                            style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.white)),
                                        SizedBox(height: 2),
                                        Text('Find donors fast',
                                            style: TextStyle(
                                                fontSize: 11,
                                                color: Colors.white60)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: GestureDetector(
                            onTap: () => context.go('/history'),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 15),
                              decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: BorderRadius.circular(14),
                                border:
                                    Border.all(color: cardBorder, width: 0.5),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? const Color(0xFF1E1E1E)
                                          : const Color(0xFFF2F2F2),
                                      borderRadius: BorderRadius.circular(9),
                                    ),
                                    child: Icon(Icons.history,
                                        color: iconColor, size: 17),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text('My History',
                                            style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                color: textPrimary)),
                                        const SizedBox(height: 2),
                                        Text('Past requests',
                                            style: TextStyle(
                                                fontSize: 11,
                                                color: textSecondary)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 36),

                    // ── My Requests section ──
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('My Requests',
                            style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: textPrimary)),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF27AE60).withOpacity(0.09),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                                color: const Color(0xFF27AE60).withOpacity(0.2),
                                width: 0.5),
                          ),
                          child: Text('${_requests.length} total',
                              style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF27AE60),
                                  fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (_requests.isEmpty)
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
                            Icon(Icons.inbox_outlined,
                                color: isDark
                                    ? const Color(0xFF2E2E2E)
                                    : const Color(0xFFCCCCCC),
                                size: 40),
                            const SizedBox(height: 14),
                            Text('No requests yet',
                                style: TextStyle(
                                    color: textSecondary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600)),
                            const SizedBox(height: 5),
                            Text('Tap "Request Blood" to create one',
                                style: TextStyle(
                                    color: isDark
                                        ? const Color(0xFF404040)
                                        : const Color(0xFFBBBBBB),
                                    fontSize: 13)),
                          ],
                        ),
                      )
                    else ...[
                      ..._requests.map((req) => GestureDetector(
                            onTap: () => context.go('/live-request/${req.id}'),
                            child: Container(
                              width: double.infinity,
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(15),
                              decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: BorderRadius.circular(13),
                                border:
                                    Border.all(color: cardBorder, width: 0.5),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? const Color(0xFF1C0E0E)
                                          : const Color(0xFFFBECEC),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                          color: brand.withOpacity(0.2),
                                          width: 0.5),
                                    ),
                                    child: Center(
                                      child: Text(req.bloodGroup,
                                          style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color: brand)),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(req.hospital,
                                            style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                                color: textPrimary,
                                                height: 1.3),
                                            overflow: TextOverflow.ellipsis,
                                            maxLines: 1),
                                        const SizedBox(height: 3),
                                        Text(req.city,
                                            style: TextStyle(
                                                fontSize: 12,
                                                color: textSecondary)),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      _Badge(
                                          label: req.status.toUpperCase(),
                                          color: _statusColor(req.status)),
                                      const SizedBox(height: 5),
                                      _Badge(
                                          label: req.urgency.toUpperCase(),
                                          color: _urgencyColor(req.urgency)),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          )),
                      if (_hasMore)
                        GestureDetector(
                          onTap: _loadMore,
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            margin: const EdgeInsets.only(top: 4),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: cardBorder, width: 0.5),
                            ),
                            child: Center(
                              child: _isLoadingMore
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                          color: brand, strokeWidth: 2))
                                  : const Text('Load more',
                                      style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: brand)),
                            ),
                          ),
                        ),
                    ],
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

class _Badge extends StatelessWidget {
  final String label;
  final Color color;
  const _Badge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withOpacity(0.2), width: 0.5),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              color: color,
              letterSpacing: 0.3)),
    );
  }
}

class _SettingsSheet extends StatefulWidget {
  final bool isDark;
  const _SettingsSheet({required this.isDark});

  @override
  State<_SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<_SettingsSheet> {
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
                    size: 18,
                  ),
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
                          color: textPrimary)),
                ),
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
