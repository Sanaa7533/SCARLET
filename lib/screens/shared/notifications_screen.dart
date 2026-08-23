import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<Map<String, dynamic>> _notifications = [];
  bool _isLoading = true;
  String? _userRole;
  bool _isClearing = false;

  @override
  void initState() {
    super.initState();
    _loadNotifications();
  }

  Future<void> _loadNotifications() async {
    setState(() => _isLoading = true);
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) return;

      // Load role for back navigation
      final user = await Supabase.instance.client
          .from('users')
          .select('role')
          .eq('id', userId)
          .single();
      _userRole = user['role'] as String?;

      final data = await Supabase.instance.client
          .from('notifications')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(50);

      if (!mounted) return;
      setState(() {
        _notifications = List<Map<String, dynamic>>.from(data);
        _isLoading = false;
      });

      // Mark all as read silently
      await Supabase.instance.client
          .from('notifications')
          .update({'is_read': true})
          .eq('user_id', userId)
          .eq('is_read', false);
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _dismissOne(String id) async {
    setState(() {
      _notifications.removeWhere((n) => n['id'].toString() == id);
    });
    try {
      await Supabase.instance.client
          .from('notifications')
          .delete()
          .eq('id', id);
    } catch (_) {}
  }

  Future<void> _dismissAll() async {
    if (_isClearing) return;
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    setState(() => _isClearing = true);
    final backup = List<Map<String, dynamic>>.from(_notifications);
    setState(() => _notifications.clear());
    try {
      await Supabase.instance.client
          .from('notifications')
          .delete()
          .eq('user_id', userId);
    } catch (_) {
      if (mounted) {
        setState(() => _notifications = backup);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to clear notifications. Try again.'),
            backgroundColor: Color(0xFFC0392B),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isClearing = false);
    }
  }

  void _goBack() {
    if (context.canPop()) {
      context.pop();
    } else if (_userRole == 'donor') {
      context.go('/donor-home');
    } else {
      context.go('/patient-home');
    }
  }

  String _timeAgo(String? createdAt) {
    if (createdAt == null) return '';
    try {
      final date = DateTime.parse(createdAt).toLocal();
      final diff = DateTime.now().difference(date);
      if (diff.inMinutes < 1) return 'Just now';
      if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
      if (diff.inHours < 24) return '${diff.inHours}h ago';
      if (diff.inDays < 7) return '${diff.inDays}d ago';
      return '${date.day}/${date.month}/${date.year}';
    } catch (_) {
      return '';
    }
  }

  IconData _typeIcon(String? type) {
    switch (type) {
      case 'request_accepted':
        return Icons.volunteer_activism;
      case 'donation_complete':
        return Icons.check_circle_outline;
      case 'new_request':
        return Icons.water_drop_outlined;
      default:
        return Icons.notifications_outlined;
    }
  }

  Color _typeColor(String? type) {
    switch (type) {
      case 'request_accepted':
        return const Color(0xFF2A7A4B);
      case 'donation_complete':
        return const Color(0xFF2980B9);
      case 'new_request':
        return const Color(0xFFC0392B);
      default:
        return const Color(0xFF888888);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const brand = Color(0xFFC0392B);
    final bg = isDark ? const Color(0xFF0A0A0A) : const Color(0xFFF5F5F5);
    final cardBg = isDark ? const Color(0xFF161616) : Colors.white;
    final cardBorder =
        isDark ? const Color(0xFF2A2A2A) : const Color(0xFFEEEEEE);
    final textPrimary = isDark ? Colors.white : const Color(0xFF111111);
    final textSecondary =
        isDark ? const Color(0xFF888888) : const Color(0xFF777777);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            // ── Header ──
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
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
                  Text('Notifications',
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                          letterSpacing: -0.5)),
                  const Spacer(),
                  if (_notifications.isNotEmpty)
                    GestureDetector(
                      onTap: _isClearing
                          ? null
                          : () async {
                              final confirm = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  backgroundColor: cardBg,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16)),
                                  title: Text('Clear All?',
                                      style: TextStyle(
                                          color: textPrimary,
                                          fontWeight: FontWeight.w700)),
                                  content: Text(
                                      'This will delete all your notifications.',
                                      style: TextStyle(
                                          color: textSecondary, fontSize: 14)),
                                  actions: [
                                    TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, false),
                                        child: Text('Cancel',
                                            style: TextStyle(
                                                color: textSecondary))),
                                    TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, true),
                                        child: const Text('Clear All',
                                            style: TextStyle(color: brand))),
                                  ],
                                ),
                              );
                              if (confirm == true) _dismissAll();
                            },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: brand.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color: brand.withOpacity(0.2), width: 0.5),
                        ),
                        child: const Text('Clear all',
                            style: TextStyle(
                                fontSize: 12,
                                color: brand,
                                fontWeight: FontWeight.w600)),
                      ),
                    ),
                ],
              ),
            ),

            // ── Body ──
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator(color: brand))
                  : _notifications.isEmpty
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
                                  border:
                                      Border.all(color: cardBorder, width: 0.5),
                                ),
                                child: Icon(Icons.notifications_none,
                                    color: isDark
                                        ? const Color(0xFF333333)
                                        : const Color(0xFFCCCCCC),
                                    size: 32),
                              ),
                              const SizedBox(height: 16),
                              Text('No notifications',
                                  style: TextStyle(
                                      color: textSecondary, fontSize: 15)),
                            ],
                          ),
                        )
                      : RefreshIndicator(
                          color: brand,
                          backgroundColor: cardBg,
                          onRefresh: _loadNotifications,
                          child: ListView.builder(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            itemCount: _notifications.length,
                            itemBuilder: (context, index) {
                              final n = _notifications[index];
                              final type = n['type'] as String?;
                              final isRead = n['is_read'] as bool? ?? false;
                              final color = _typeColor(type);

                              return Dismissible(
                                key: Key(n['id'].toString()),
                                direction: DismissDirection.endToStart,
                                onDismissed: (_) =>
                                    _dismissOne(n['id'].toString()),
                                background: Container(
                                  alignment: Alignment.centerRight,
                                  padding: const EdgeInsets.only(right: 20),
                                  margin: const EdgeInsets.only(bottom: 10),
                                  decoration: BoxDecoration(
                                    color: brand.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: const Icon(Icons.delete_outline,
                                      color: brand, size: 22),
                                ),
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: isRead
                                        ? cardBg
                                        : (isDark
                                            ? color.withOpacity(0.05)
                                            : color.withOpacity(0.03)),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: isRead
                                          ? cardBorder
                                          : color.withOpacity(0.3),
                                      width: 0.5,
                                    ),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        width: 42,
                                        height: 42,
                                        decoration: BoxDecoration(
                                          color: color.withOpacity(0.12),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: Icon(_typeIcon(type),
                                            color: color, size: 20),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    (n['title'] as String?) ??
                                                        'Notification',
                                                    style: TextStyle(
                                                      fontSize: 14,
                                                      fontWeight: isRead
                                                          ? FontWeight.w500
                                                          : FontWeight.w700,
                                                      color: textPrimary,
                                                    ),
                                                  ),
                                                ),
                                                if (!isRead)
                                                  Container(
                                                    width: 7,
                                                    height: 7,
                                                    decoration: BoxDecoration(
                                                      color: color,
                                                      shape: BoxShape.circle,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              (n['message'] as String?) ?? '',
                                              style: TextStyle(
                                                  fontSize: 13,
                                                  color: textSecondary,
                                                  height: 1.4),
                                            ),
                                            const SizedBox(height: 6),
                                            Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              children: [
                                                Text(
                                                  _timeAgo(n['created_at']
                                                      as String?),
                                                  style: TextStyle(
                                                      fontSize: 11,
                                                      color: isDark
                                                          ? const Color(
                                                              0xFF444444)
                                                          : const Color(
                                                              0xFFAAAAAA)),
                                                ),
                                                GestureDetector(
                                                  onTap: () => _dismissOne(
                                                      n['id'].toString()),
                                                  child: Text('Dismiss',
                                                      style: TextStyle(
                                                          fontSize: 11,
                                                          color: textSecondary,
                                                          fontWeight:
                                                              FontWeight.w500)),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
