import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'home_screen.dart';
import 'visits_screen.dart';
import 'school_reports_screen.dart';
import 'account_screen.dart';

import '../services/api_service.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  bool _isLoading = true;
  List<dynamic> _notifications = [];
  int _unreadCount = 0;

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final listRes = await ApiService.listNotifications();

      debugPrint('NOTIF_LIST_SUCCESS: \${listRes["success"]}');
      debugPrint('NOTIF_LIST_DATA: \${listRes["data"]}');

      List<dynamic> parsedNotifications = [];
      int unreadCount = 0;

      if (listRes['success'] == true) {
        final rawData = listRes['data'];

        if (rawData is Map) {
          // ✅ الـ schema الحقيقي:
          // { "unreadCount": int, "notifications": { "items": [...] } }
          final unreadVal = rawData['unreadCount'];
          unreadCount = (unreadVal is int)
              ? unreadVal
              : int.tryParse(unreadVal?.toString() ?? '0') ?? 0;

          final notifPaged = rawData['notifications'];
          if (notifPaged is Map) {
            final items = notifPaged['items'];
            if (items is List) {
              parsedNotifications = items;
            }
          } else if (notifPaged is List) {
            parsedNotifications = notifPaged;
          }
        } else if (rawData is List) {
          parsedNotifications = rawData;
        }
      }

      debugPrint('NOTIF_PARSED_COUNT: \${parsedNotifications.length}');
      debugPrint('NOTIF_UNREAD_COUNT: \$unreadCount');

      setState(() {
        _unreadCount = 0; // Optimistically clear the unread count
        _notifications = parsedNotifications;
        _isLoading = false;
      });

      // Mark unread notifications as read in the background
      if (unreadCount > 0) {
        for (var notif in parsedNotifications) {
          final status = (notif['status'] ?? '').toString().toLowerCase();
          final isUnread = status == 'unread' || notif['readAt'] == null;
          if (isUnread && notif['id'] != null) {
            ApiService.markNotificationAsRead(
              notif['id'].toString(),
            ).catchError((_) => {});
          }
        }
      }
    } catch (e) {
      debugPrint('_fetchData error: $e');
      setState(() {
        _isLoading = false;
      });
    }
  }

  String _getRelativeTime(String? timestamp) {
    if (timestamp == null) return '';
    try {
      final dateTime = DateTime.parse(timestamp);
      final now = DateTime.now();
      final difference = now.difference(dateTime);

      if (difference.inSeconds < 60) {
        return 'الآن';
      } else if (difference.inMinutes < 60) {
        return 'منذ ${difference.inMinutes} دقيقة';
      } else if (difference.inHours < 24) {
        // Correct usage of duals in Arabic
        if (difference.inHours == 1) return 'منذ ساعة';
        if (difference.inHours == 2) return 'منذ ساعتين';
        return 'منذ ${difference.inHours} ساعة';
      } else if (difference.inDays == 1) {
        return 'منذ يوم';
      } else if (difference.inDays == 2) {
        return 'منذ يومين';
      } else if (difference.inDays < 7) {
        return 'منذ ${difference.inDays} أيام';
      } else if (difference.inDays < 14) {
        return 'منذ أسبوع';
      } else if (difference.inDays < 30) {
        return 'منذ أسبوعين';
      } else {
        return 'منذ فترة';
      }
    } catch (e) {
      return timestamp;
    }
  }

  Future<void> _markAsRead(String id) async {
    try {
      final res = await ApiService.markNotificationAsRead(id);
      if (res['success']) {
        _fetchData();
      }
    } catch (e) {
      // Handle error quietly
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFF1E3A8A)),
        ),
      );
    }

    // Removed error screen check to allow loading empty state on failure
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: Column(
          children: [
            _buildHeader(context),
            Expanded(
              child: SingleChildScrollView(
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: 600.w),
                    child: Padding(
                      padding: EdgeInsets.all(16.0.r),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_notifications.isEmpty)
                            Padding(
                              padding: EdgeInsets.symmetric(vertical: 40.h),
                              child: const Center(
                                child: Text(
                                  'لا يوجد',
                                  style: TextStyle(
                                    color: Color(0xFF6B7280),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            )
                          else
                            ..._notifications.map((notif) {
                              // ✅ الحقول الحقيقية من الـ API:
                              // id, content, type, status, sentAt, readAt
                              final content = (notif['content'] ?? '')
                                  .toString();
                              final contentLower = content.toLowerCase();
                              final type = (notif['type'] ?? '')
                                  .toString()
                                  .toLowerCase();
                              final status = (notif['status'] ?? '')
                                  .toString()
                                  .toLowerCase();
                              final isUnread =
                                  status == 'unread' || notif['readAt'] == null;

                              // Map notification type to title, icon and color
                              String title = 'تنبيه النظام';
                              String iconPath = 'assets/icons/lucide--bell.svg';
                              Color iconColor = const Color(0xFF1E3A8A);

                              if (type.contains('visit') ||
                                  type.contains('visitation') ||
                                  type.contains('custody') ||
                                  contentLower.contains('زيارة') ||
                                  contentLower.contains('زياره') ||
                                  contentLower.contains('استضافة') ||
                                  contentLower.contains('رؤية') ||
                                  contentLower.contains('visit') ||
                                  contentLower.contains('visitation')) {
                                title = 'تنبيه الزيارة';
                                iconPath = 'assets/icons/uil--calender.svg';
                                iconColor = const Color(0xFF166534);
                              } else if (type.contains('alimony') ||
                                  type.contains('payment') ||
                                  contentLower.contains('نفقة')) {
                                title = 'تنبيه النفقة';
                                iconPath =
                                    'assets/icons/lucide--dollar-sign.svg';
                                if (contentLower.contains('تأكيد') ||
                                    contentLower.contains('استلام')) {
                                  iconColor = const Color(0xFF166534);
                                } else {
                                  iconColor = const Color(0xFFF59E0B);
                                }
                              } else if (type.contains('violation') ||
                                  type.contains('alert') ||
                                  type.contains('warning') ||
                                  type.contains('complaint') ||
                                  type.contains('cancellation') ||
                                  contentLower.contains('مخالفة') ||
                                  contentLower.contains('إلغاء') ||
                                  contentLower.contains('تحذير')) {
                                title = 'تنبيه هام';
                                iconPath = 'assets/icons/pajamas--warning.svg';
                                iconColor = const Color(0xFFFB2C36);
                              } else if (type.contains('court') ||
                                  type.contains('case') ||
                                  contentLower.contains('قضية')) {
                                title = 'تنبيه النظام';
                                iconPath = 'assets/icons/lucide--file-text.svg';
                                iconColor = const Color(0xFF1E3A8A);
                              }

                              return Padding(
                                padding: EdgeInsets.only(bottom: 12.h),
                                child: InkWell(
                                  onTap: () =>
                                      _markAsRead(notif['id'].toString()),
                                  child: _buildNotificationCard(
                                    title: title,
                                    description: content,
                                    time: _getRelativeTime(notif['sentAt']),
                                    iconPath: iconPath,
                                    iconColor: iconColor,
                                    iconBgColor: iconColor.withValues(
                                      alpha: 0.1,
                                    ),
                                    isUnread: isUnread,
                                  ),
                                ),
                              );
                            }),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        selectedItemColor: const Color(0xFF1E3A8A),
        unselectedItemColor: const Color(0xFF6B7280),
        showUnselectedLabels: true,
        currentIndex: 1,
        onTap: (index) {
          if (index == 2) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const SchoolReportsScreen(),
              ),
            );
          }
          if (index == 3) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const VisitsScreen()),
            );
          }
          if (index == 4) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const HomeScreen()),
            );
          }
          if (index == 0) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const AccountScreen()),
            );
          }
        },
        items: [
          BottomNavigationBarItem(
            icon: SvgPicture.asset(
              'assets/icons/line-md--account-small.svg',
              colorFilter: const ColorFilter.mode(
                Color(0xFF6B7280),
                BlendMode.srcIn,
              ),
            ),
            activeIcon: SvgPicture.asset(
              'assets/icons/line-md--account-small.svg',
              colorFilter: const ColorFilter.mode(
                Color(0xFF1E3A8A),
                BlendMode.srcIn,
              ),
            ),
            label: 'الحساب',
          ),
          BottomNavigationBarItem(
            icon: SvgPicture.asset(
              'assets/icons/lucide--bell.svg',
              colorFilter: const ColorFilter.mode(
                Color(0xFF6B7280),
                BlendMode.srcIn,
              ),
            ),
            activeIcon: SvgPicture.asset(
              'assets/icons/lucide--bell.svg',
              colorFilter: const ColorFilter.mode(
                Color(0xFF1E3A8A),
                BlendMode.srcIn,
              ),
            ),
            label: 'الإشعارات',
          ),
          BottomNavigationBarItem(
            icon: SvgPicture.asset(
              'assets/icons/lucide--file-text.svg',
              colorFilter: const ColorFilter.mode(
                Color(0xFF6B7280),
                BlendMode.srcIn,
              ),
            ),
            activeIcon: SvgPicture.asset(
              'assets/icons/lucide--file-text.svg',
              colorFilter: const ColorFilter.mode(
                Color(0xFF1E3A8A),
                BlendMode.srcIn,
              ),
            ),
            label: 'التقارير',
          ),
          BottomNavigationBarItem(
            icon: SvgPicture.asset(
              'assets/icons/uil--calender.svg',
              colorFilter: const ColorFilter.mode(
                Color(0xFF6B7280),
                BlendMode.srcIn,
              ),
            ),
            activeIcon: SvgPicture.asset(
              'assets/icons/uil--calender.svg',
              colorFilter: const ColorFilter.mode(
                Color(0xFF1E3A8A),
                BlendMode.srcIn,
              ),
            ),
            label: 'الزيارات',
          ),
          BottomNavigationBarItem(
            icon: SvgPicture.asset(
              'assets/icons/lucide--home.svg',
              colorFilter: const ColorFilter.mode(
                Color(0xFF6B7280),
                BlendMode.srcIn,
              ),
            ),
            activeIcon: SvgPicture.asset(
              'assets/icons/lucide--home.svg',
              colorFilter: const ColorFilter.mode(
                Color(0xFF1E3A8A),
                BlendMode.srcIn,
              ),
            ),
            label: 'الرئيسية',
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF1E3A8A), Color(0xFF1E40AF)],
        ),
      ),
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 600.w),
            child: Padding(
              padding: EdgeInsets.only(
                top: 16.h,
                bottom: 24.h,
                left: 20.r,
                right: 20.r,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      InkWell(
                        onTap: () => Navigator.pop(context),
                        child: Row(
                          children: [
                            Icon(
                              Icons.chevron_right,
                              color: Colors.white.withValues(alpha: 0.8),
                              size: 28.r,
                              textDirection: TextDirection.ltr,
                            ),
                            SizedBox(width: 4.w),
                            Text(
                              'رجوع',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.8),
                                fontSize: 12.sp,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_unreadCount > 0)
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 12.w,
                            vertical: 4.h,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFB2C36),
                            borderRadius: BorderRadius.circular(12.r),
                          ),
                          child: Text(
                            '$_unreadCount جديد',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11.sp,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                  SizedBox(height: 8.h),
                  Text(
                    'الإشعارات',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20.sp,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNotificationCard({
    required String title,
    required String description,
    required String time,
    required String iconPath,
    required Color iconColor,
    required Color iconBgColor,
    required bool isUnread,
  }) {
    return Container(
      padding: EdgeInsets.all(16.r),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: const Color(0xFFE5E7EB), width: 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 56.r,
            height: 56.r,
            decoration: BoxDecoration(
              color: iconBgColor,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: SvgPicture.asset(
                iconPath,
                width: 28.r,
                height: 28.r,
                colorFilter: ColorFilter.mode(iconColor, BlendMode.srcIn),
              ),
            ),
          ),
          SizedBox(width: 16.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF1A1A2E),
                  ),
                ),
                SizedBox(height: 8.h),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 12.sp,
                    color: const Color(0xFF6B7280),
                    height: 1.5,
                  ),
                ),
                SizedBox(height: 8.h),
                Text(
                  time,
                  style: TextStyle(
                    fontSize: 11.sp,
                    color: const Color(0xFF6B7280),
                  ),
                ),
              ],
            ),
          ),
          if (isUnread) ...[
            SizedBox(width: 12.w),
            Container(
              width: 10.r,
              height: 10.r,
              margin: EdgeInsets.only(top: 8.h),
              decoration: const BoxDecoration(
                color: Color(0xFF1E3A8A),
                shape: BoxShape.circle,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
