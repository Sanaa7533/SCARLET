import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../services/history_service.dart';
import '../../models/history_model.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<HistoryModel> _history = [];
  bool _isLoading = true;
  int _page = 0;
  bool _hasMore = true;
  bool _isLoadingMore = false;
  String? _userRole;

  @override
  void initState() {
    super.initState();
    _loadRoleThenHistory();
  }

  Future<void> _loadRoleThenHistory() async {
    // FIX 4: load user role so back button goes to the correct home
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId != null) {
        final user = await Supabase.instance.client
            .from('users')
            .select('role')
            .eq('id', userId)
            .single();
        if (mounted) setState(() => _userRole = user['role'] as String?);
      }
    } catch (_) {}
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() {
      _isLoading = true;
      _page = 0;
    });
    try {
      final data = await HistoryService.getHistory(page: 0);
      if (!mounted) return;
      setState(() {
        _history = data;
        _page = 1;
        _hasMore = data.length == 20;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadMore() async {
    if (!_hasMore || _isLoadingMore) return;
    setState(() => _isLoadingMore = true);
    try {
      final more = await HistoryService.getHistory(page: _page);
      if (!mounted) return;
      setState(() {
        _history.addAll(more);
        _page++;
        _hasMore = more.length == 20;
        _isLoadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  // FIX 4: role-aware back navigation — donor never lands on patient-home
  void _goBack() {
    if (context.canPop()) {
      context.pop();
    } else if (_userRole == 'donor') {
      context.go('/donor-home');
    } else {
      context.go('/patient-home');
    }
  }

  String _timeAgo(DateTime date) {
    final diff = DateTime.now().difference(date);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${date.day}/${date.month}/${date.year}';
  }

  IconData _actionIcon(String action, String? role) {
    if (role == 'donor') return Icons.volunteer_activism;
    if (action == 'donated') return Icons.water_drop;
    if (action == 'cancelled') return Icons.cancel_outlined;
    return Icons.history;
  }

  Color _actionColor(String action, String? role) {
    if (role == 'donor') return const Color(0xFF2A7A4B);
    if (action == 'cancelled') return const Color(0xFF555555);
    return const Color(0xFFC0392B);
  }

  String _actionLabel(String action, String? role) {
    if (role == 'donor') return 'Donated Blood';
    if (action == 'completed') return 'Request Fulfilled';
    if (action == 'cancelled') return 'Request Cancelled';
    return 'Blood Donated';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const brand = Color(0xFFC0392B);
    final bg = isDark ? const Color(0xFF0A0A0A) : const Color(0xFFF5F5F5);
    final cardBg = isDark ? const Color(0xFF161616) : Colors.white;
    final cardBorder =
        isDark ? const Color(0xFF2A2A2A) : const Color(0xFFEEEEEE);
    final textPrimary =
        isDark ? const Color(0xFFF0F0F0) : const Color(0xFF111111);
    final textSecondary =
        isDark ? const Color(0xFF686868) : const Color(0xFF8A8A8A);

    return Scaffold(
      backgroundColor: bg,
      body: Stack(
        children: [
          Positioned(
            top: -100,
            right: -100,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: brand.withOpacity(0.05),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: _goBack,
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
                      Text('History',
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                              letterSpacing: -0.5)),
                      const Spacer(),
                      Text('${_history.length} records',
                          style: TextStyle(fontSize: 13, color: textSecondary)),
                    ],
                  ),
                ),
                Expanded(
                  child: _isLoading
                      ? const Center(
                          child: CircularProgressIndicator(color: brand))
                      : _history.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    width: 72,
                                    height: 72,
                                    decoration: BoxDecoration(
                                      color: cardBg,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                          color: cardBorder, width: 0.5),
                                    ),
                                    child: Icon(Icons.history,
                                        color: isDark
                                            ? const Color(0xFF333333)
                                            : const Color(0xFFCCCCCC),
                                        size: 32),
                                  ),
                                  const SizedBox(height: 16),
                                  Text('No history yet',
                                      style: TextStyle(
                                          color: textSecondary, fontSize: 15)),
                                ],
                              ),
                            )
                          : RefreshIndicator(
                              color: brand,
                              backgroundColor: cardBg,
                              onRefresh: _loadHistory,
                              child: ListView.builder(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 24),
                                itemCount: _history.length + (_hasMore ? 1 : 0),
                                itemBuilder: (context, index) {
                                  if (index == _history.length) {
                                    return GestureDetector(
                                      onTap: _loadMore,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 14),
                                        margin:
                                            const EdgeInsets.only(bottom: 24),
                                        decoration: BoxDecoration(
                                          color: cardBg,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                              color: cardBorder, width: 0.5),
                                        ),
                                        child: Center(
                                          child: _isLoadingMore
                                              ? const SizedBox(
                                                  width: 18,
                                                  height: 18,
                                                  child:
                                                      CircularProgressIndicator(
                                                          color: brand,
                                                          strokeWidth: 2))
                                              : const Text('Load more',
                                                  style: TextStyle(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: brand)),
                                        ),
                                      ),
                                    );
                                  }

                                  final item = _history[index];
                                  final color = _actionColor(
                                      item.action, item.viewerRole);

                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: cardBg,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                          color: cardBorder, width: 0.5),
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          width: 44,
                                          height: 44,
                                          decoration: BoxDecoration(
                                            color: color.withOpacity(0.1),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            border: Border.all(
                                                color: color.withOpacity(0.3),
                                                width: 0.5),
                                          ),
                                          child: Icon(
                                              _actionIcon(
                                                  item.action, item.viewerRole),
                                              color: color,
                                              size: 20),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                _actionLabel(item.action,
                                                    item.viewerRole),
                                                style: TextStyle(
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.w600,
                                                    color: textPrimary),
                                              ),
                                              if (item.bloodGroup != null) ...[
                                                const SizedBox(height: 4),
                                                Text(
                                                  '${item.bloodGroup} • ${item.hospitalName ?? 'Unknown'}',
                                                  style: TextStyle(
                                                      fontSize: 13,
                                                      color: textSecondary),
                                                ),
                                              ],
                                              if (item.city != null) ...[
                                                const SizedBox(height: 2),
                                                Text(item.city!,
                                                    style: TextStyle(
                                                        fontSize: 12,
                                                        color: isDark
                                                            ? const Color(
                                                                0xFF444444)
                                                            : const Color(
                                                                0xFFAAAAAA))),
                                              ],
                                              const SizedBox(height: 6),
                                              Text(_timeAgo(item.donatedAt),
                                                  style: TextStyle(
                                                      fontSize: 11,
                                                      color: isDark
                                                          ? const Color(
                                                              0xFF444444)
                                                          : const Color(
                                                              0xFFAAAAAA))),
                                            ],
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: color.withOpacity(0.1),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            item.action.toUpperCase(),
                                            style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                                color: color),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
