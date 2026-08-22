import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../services/notification_service.dart';
import '../../models/notification_model.dart';

class DonorNotificationsScreen extends StatefulWidget {
  const DonorNotificationsScreen({super.key});

  @override
  State<DonorNotificationsScreen> createState() =>
      _DonorNotificationsScreenState();
}

class _DonorNotificationsScreenState extends State<DonorNotificationsScreen> {
  List<NotificationModel> _notifications = [];
  bool _isLoading = true;
  int _page = 0;
  bool _hasMore = true;
  bool _isLoadingMore = false;

  @override
  void initState() {
    super.initState();
    _loadNotifications();
  }

  Future<void> _loadNotifications() async {
    setState(() {
      _isLoading = true;
      _page = 0;
    });
    try {
      final data = await NotificationService.getNotifications(page: 0);
      if (!mounted) return;
      setState(() {
        _notifications = data;
        _page = 1;
        _hasMore = data.length == 20;
        _isLoading = false;
      });
      await NotificationService.markAllRead();
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadMore() async {
    if (!_hasMore || _isLoadingMore) return;
    setState(() => _isLoadingMore = true);
    try {
      final more = await NotificationService.getNotifications(page: _page);
      if (!mounted) return;
      setState(() {
        _notifications.addAll(more);
        _page++;
        _hasMore = more.length == 20;
        _isLoadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoadingMore = false);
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

  IconData _typeIcon(String type) {
    switch (type) {
      case 'request_accepted':
        return Icons.check_circle_outline;
      case 'request_completed':
        return Icons.volunteer_activism;
      case 'request_cancelled':
        return Icons.cancel_outlined;
      default:
        return Icons.notifications_outlined;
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
                        onTap: () => context.go('/donor-home'),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: cardBorder, width: 0.5),
                          ),
                          child: Icon(Icons.arrow_back,
                              color: isDark
                                  ? const Color(0xFF888888)
                                  : const Color(0xFF777777),
                              size: 18),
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
                          onTap: () async {
                            await NotificationService.markAllRead();
                            setState(() {
                              _notifications = _notifications
                                  .map((n) => NotificationModel(
                                        id: n.id,
                                        userId: n.userId,
                                        title: n.title,
                                        message: n.message,
                                        type: n.type,
                                        isRead: true,
                                        relatedRequest: n.relatedRequest,
                                        createdAt: n.createdAt,
                                      ))
                                  .toList();
                            });
                          },
                          child: Text('Mark all read',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: brand,
                                  fontWeight: FontWeight.w600)),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: _isLoading
                      ? const Center(
                          child: CircularProgressIndicator(color: brand))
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
                                      border: Border.all(
                                          color: cardBorder, width: 0.5),
                                    ),
                                    child: Icon(Icons.notifications_none,
                                        color: isDark
                                            ? const Color(0xFF333333)
                                            : const Color(0xFFCCCCCC),
                                        size: 32),
                                  ),
                                  const SizedBox(height: 16),
                                  Text('No notifications yet',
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
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 24),
                                itemCount:
                                    _notifications.length + (_hasMore ? 1 : 0),
                                itemBuilder: (context, index) {
                                  if (index == _notifications.length) {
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

                                  final n = _notifications[index];
                                  final iconColor = n.type == 'request_accepted'
                                      ? const Color(0xFF2A7A4B)
                                      : n.type == 'request_cancelled'
                                          ? brand
                                          : const Color(0xFF5B8DEF);

                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: n.isRead
                                          ? cardBg
                                          : (isDark
                                              ? const Color(0xFF1A0D0D)
                                              : const Color(0xFFFDF5F5)),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: n.isRead
                                            ? cardBorder
                                            : brand.withOpacity(0.3),
                                        width: 0.5,
                                      ),
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          width: 40,
                                          height: 40,
                                          decoration: BoxDecoration(
                                            color: iconColor.withOpacity(0.1),
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color:
                                                  iconColor.withOpacity(0.25),
                                              width: 0.5,
                                            ),
                                          ),
                                          child: Icon(_typeIcon(n.type),
                                              color: iconColor, size: 18),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(n.title,
                                                  style: TextStyle(
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.w600,
                                                    color: n.isRead
                                                        ? textSecondary
                                                        : textPrimary,
                                                  )),
                                              const SizedBox(height: 4),
                                              Text(n.message,
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    color: textSecondary,
                                                    height: 1.4,
                                                  )),
                                              const SizedBox(height: 6),
                                              Text(_timeAgo(n.createdAt),
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    color: isDark
                                                        ? const Color(
                                                            0xFF444444)
                                                        : const Color(
                                                            0xFFAAAAAA),
                                                  )),
                                            ],
                                          ),
                                        ),
                                        if (!n.isRead)
                                          Container(
                                            width: 8,
                                            height: 8,
                                            decoration: const BoxDecoration(
                                              color: brand,
                                              shape: BoxShape.circle,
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
