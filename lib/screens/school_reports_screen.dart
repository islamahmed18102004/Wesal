import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'home_screen.dart';
import 'visits_screen.dart';
import 'notifications_screen.dart';
import 'account_screen.dart';
import '../services/api_service.dart';
import 'school_reports_history_screen.dart';

class SchoolReportsScreen extends StatefulWidget {
  const SchoolReportsScreen({super.key});

  @override
  State<SchoolReportsScreen> createState() => _SchoolReportsScreenState();
}

class _SchoolReportsScreenState extends State<SchoolReportsScreen> {
  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _familyData;
  final Map<String, List<dynamic>> _childReports = {};

  // تتبع حالة التحميل لكل طفل
  final Map<String, bool> _downloadingMap = {};

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await ApiService.getFamilyData();
      if (res['success']) {
        final data = res['data'];
        if (data is List && data.isNotEmpty) {
          _familyData = data.first;
        } else if (data is Map<String, dynamic>) {
          if (data.containsKey('items') &&
              data['items'] is List &&
              (data['items'] as List).isNotEmpty) {
            _familyData = (data['items'] as List).first;
          } else {
            _familyData = data;
          }
        }

        // جيب التقارير لكل طفل
        // SchoolReportResponse: {id, childId, schoolId, documentId, reportType, uploadedAt}
        if (_familyData != null && _familyData!['children'] is List) {
          final children = _familyData!['children'] as List;
          for (var child in children) {
            final childId = child['id']?.toString();
            if (childId != null) {
              final reportRes = await ApiService.listSchoolReportsByChild(
                childId,
              );
              if (reportRes['success']) {
                final rData = reportRes['data'];
                if (rData is Map && rData.containsKey('items')) {
                  _childReports[childId] = (rData['items'] as List?) ?? [];
                } else if (rData is List) {
                  _childReports[childId] = rData;
                } else {
                  _childReports[childId] = [];
                }
              }
            }
          }
        }
      } else {
        _errorMessage = res['message'];
      }
    } catch (e) {
      _errorMessage = 'خطأ في جلب البيانات: $e';
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// تحميل ملف PDF وحفظه على التليفون ثم فتحه
  Future<void> _downloadReport(String? documentId) async {
    if (documentId == null) {
      _showSnackBar('لا يوجد ملف PDF متاح', isError: true);
      return;
    }

    setState(() => _downloadingMap[documentId] = true);

    try {
      final result = await ApiService.downloadDocumentBytes(documentId);

      if (!mounted) return;

      if (!result['success']) {
        _showSnackBar(result['message'] ?? 'فشل تحميل التقرير', isError: true);
        return;
      }

      final bytes = result['bytes'] as List<int>;
      String fileName = result['fileName'] ?? 'school_report.pdf';

      if (!fileName.toLowerCase().endsWith('.pdf')) {
        fileName = '$fileName.pdf';
      }

      // اختر مجلد التنزيلات
      final Directory dir;
      if (Platform.isAndroid) {
        dir = Directory('/storage/emulated/0/Download');
        if (!await dir.exists()) {
          await dir.create(recursive: true);
        }
      } else {
        dir = await getApplicationDocumentsDirectory();
      }

      final filePath = '${dir.path}/$fileName';
      final file = File(filePath);
      await file.writeAsBytes(bytes);

      final openResult = await OpenFilex.open(filePath);

      if (!mounted) return;

      if (openResult.type == ResultType.done) {
        _showSnackBar('تم تحميل التقرير بنجاح ✓');
      } else if (openResult.type == ResultType.noAppToOpen) {
        _showSnackBar(
          'تم حفظ الملف في: مجلد التنزيلات\nيمكنك فتحه من مدير الملفات',
        );
      } else {
        _showSnackBar('تم حفظ التقرير في مجلد التنزيلات');
      }
    } catch (e) {
      if (mounted) _showSnackBar('خطأ أثناء التحميل: $e', isError: true);
    } finally {
      if (mounted) setState(() => _downloadingMap[documentId] = false);
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          textDirection: TextDirection.rtl,
          style: const TextStyle(fontFamily: 'Cairo'),
        ),
        backgroundColor: isError
            ? const Color(0xFFD4183D)
            : const Color(0xFF166534),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: EdgeInsets.all(16.r),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  String _formatDate(String? isoDate) {
    if (isoDate == null) return '';
    try {
      final d = DateTime.parse(isoDate);
      return '${d.day}/${d.month}/${d.year}';
    } catch (_) {
      return '';
    }
  }

  String _calcAge(String? birthDate) {
    if (birthDate == null) return '';
    try {
      final birth = DateTime.parse(birthDate);
      final age = DateTime.now().difference(birth).inDays ~/ 365;
      return age > 0 ? 'العمر: $age سنة' : '';
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F7),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: Column(
          children: [
            _buildHeader(context),
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFF1E3A8A),
                      ),
                    )
                  : _errorMessage != null
                  ? Center(
                      child: Padding(
                        padding: EdgeInsets.all(24.r),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.error_outline,
                              color: Colors.red,
                              size: 48.r,
                            ),
                            SizedBox(height: 12.h),
                            Text(
                              _errorMessage!,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.red,
                                fontSize: 14.sp,
                              ),
                            ),
                            SizedBox(height: 16.h),
                            ElevatedButton(
                              onPressed: _fetchData,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF1E3A8A),
                              ),
                              child: const Text(
                                'إعادة المحاولة',
                                style: TextStyle(color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: 600.w),
                          child: Padding(
                            padding: EdgeInsets.all(16.0.r),
                            child: Column(
                              children: [
                                if (_familyData?['children'] != null &&
                                    (_familyData!['children'] as List)
                                        .isNotEmpty)
                                  ...(_familyData!['children'] as List).map((
                                    child,
                                  ) {
                                    final childId = child['id']?.toString();
                                    final reports =
                                        _childReports[childId] ?? [];

                                    // بيانات من schema
                                    final childAge = _calcAge(
                                      child['birthDate'],
                                    );

                                    return Padding(
                                      padding: EdgeInsets.only(bottom: 16.h),
                                      child: _buildReportCard(
                                        childKey: childId ?? '',
                                        name: child['fullName'] ?? 'غير محدد',
                                        subtitle: childAge,
                                        reports: reports,
                                      ),
                                    );
                                  })
                                else
                                  Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(32.r),
                                      child: Column(
                                        children: [
                                          Icon(
                                            Icons.child_care,
                                            size: 64.r,
                                            color: const Color(0xFF9CA3AF),
                                          ),
                                          SizedBox(height: 12.h),
                                          Text(
                                            'لا توجد بيانات أطفال',
                                            style: TextStyle(
                                              fontSize: 16.sp,
                                              color: const Color(0xFF6B7280),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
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
        currentIndex: 2,
        onTap: (index) {
          if (index == 1) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const NotificationsScreen(),
              ),
            );
          }
          if (index == 3) {
            Navigator.pushReplacement(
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
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFF1E3A8A),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(32.r),
          bottomRight: Radius.circular(32.r),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.centerRight,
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
                  InkWell(
                    onTap: () => Navigator.pop(context),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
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
                  SizedBox(height: 8.h),
                  Text(
                    'التقارير المدرسية',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20.sp,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'تقارير أداء الأطفال المرسلة من المدرسة',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8),
                      fontSize: 12.sp,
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

  Widget _buildReportCard({
    required String childKey,
    required String name,
    required String subtitle,
    required List<dynamic> reports,
  }) {
    final hasReport = reports.isNotEmpty;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24.r),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10.r,
            offset: Offset(0, 4.h),
          ),
        ],
      ),
      padding: EdgeInsets.all(20.r),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // معلومات الطفل
          Row(
            children: [
              Container(
                width: 48.r,
                height: 48.r,
                decoration: const BoxDecoration(
                  color: Color(0xFFF3F4F6),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: SvgPicture.asset(
                    'assets/icons/lucide--graduation-cap.svg',
                    width: 24.r,
                    height: 24.r,
                    colorFilter: const ColorFilter.mode(
                      Color(0xFF1E3A8A),
                      BlendMode.srcIn,
                    ),
                  ),
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        fontSize: 16.sp,
                        fontWeight: FontWeight.bold,
                        color: Colors.black,
                      ),
                    ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12.sp,
                          color: const Color(0xFF6B7280),
                        ),
                      ),
                  ],
                ),
              ),
              // badge حالة التقرير
              Container(
                padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
                decoration: BoxDecoration(
                  color: hasReport
                      ? const Color(0xFF00A63E)
                      : const Color(0xFF9CA3AF),
                  borderRadius: BorderRadius.circular(8.r),
                ),
                child: Text(
                  hasReport ? 'متاح' : 'لا يوجد',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10.sp,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 16.h),

          _buildCategoryBox(
            title: 'تقارير السلوك',
            icon: Icons.psychology_outlined,
            color: const Color(0xFFD97706),
            categoryReports: reports.where((r) {
              final t = (r['reportType']?.toString() ?? '').toLowerCase();
              return t.contains('سلوك') || t.contains('behavior');
            }).toList(),
            childName: name,
            allReports: reports,
            tabIndex: 0,
          ),
          _buildCategoryBox(
            title: 'تقارير الحضور',
            icon: Icons.event_available_outlined,
            color: const Color(0xFF059669),
            categoryReports: reports.where((r) {
              final t = (r['reportType']?.toString() ?? '').toLowerCase();
              return t.contains('حضور') ||
                  t.contains('attendance') ||
                  t.contains('غياب');
            }).toList(),
            childName: name,
            allReports: reports,
            tabIndex: 1,
          ),
          _buildCategoryBox(
            title: 'تقارير الدرجات',
            icon: Icons.military_tech_outlined,
            color: const Color(0xFF2563EB),
            categoryReports: reports.where((r) {
              final t = (r['reportType']?.toString() ?? '').toLowerCase();
              return t.contains('درجات') ||
                  t.contains('نتيجة') ||
                  t.contains('شهادة') ||
                  t.contains('grade') ||
                  t.contains('mark');
            }).toList(),
            childName: name,
            allReports: reports,
            tabIndex: 2,
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryBox({
    required String title,
    required IconData icon,
    required Color color,
    required List<dynamic> categoryReports,
    required String childName,
    required List<dynamic> allReports,
    required int tabIndex,
  }) {
    final hasCategoryReport = categoryReports.isNotEmpty;
    return Container(
      margin: EdgeInsets.only(bottom: 12.h),
      padding: EdgeInsets.all(12.r),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20.r, color: color),
              SizedBox(width: 8.w),
              Text(
                title,
                style: TextStyle(
                  fontSize: 14.sp,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF1A1A2E),
                ),
              ),
              const Spacer(),
              if (hasCategoryReport)
                InkWell(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => SchoolReportsHistoryScreen(
                          childName: childName,
                          reports: allReports,
                          initialTabIndex: tabIndex,
                        ),
                      ),
                    );
                  },
                  child: Row(
                    children: [
                      Text(
                        'السجل',
                        style: TextStyle(
                          color: const Color(0xFF1E3A8A),
                          fontSize: 12.sp,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Icon(
                        Icons.chevron_right,
                        size: 16.r,
                        color: const Color(0xFF1E3A8A),
                        textDirection: TextDirection.ltr,
                      ),
                    ],
                  ),
                ),
            ],
          ),
          SizedBox(height: 12.h),
          if (hasCategoryReport) ...[
            Builder(
              builder: (context) {
                final report = categoryReports.first;
                final documentId = report['documentId']?.toString();
                final isDownloading = _downloadingMap[documentId ?? ''] == true;
                final uploadedAtStr = _formatDate(report['uploadedAt']);
                final reportType = report['reportType'] ?? 'تقرير مدرسي';
                return Row(
                  children: [
                    Expanded(
                      child: Text(
                        '$reportType${uploadedAtStr.isNotEmpty ? ' • $uploadedAtStr' : ''}',
                        style: TextStyle(
                          fontSize: 12.sp,
                          color: const Color(0xFF6B7280),
                        ),
                      ),
                    ),
                    SizedBox(width: 8.w),
                    SizedBox(
                      width: 36.r,
                      height: 36.r,
                      child: ElevatedButton(
                        onPressed: isDownloading
                            ? null
                            : () => _downloadReport(documentId),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: color,
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8.r),
                          ),
                          elevation: 0,
                        ),
                        child: isDownloading
                            ? SizedBox(
                                width: 14.r,
                                height: 14.r,
                                child: const CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(Icons.file_download_outlined, size: 18.r),
                      ),
                    ),
                  ],
                );
              },
            ),
          ] else
            Row(
              children: [
                Icon(
                  Icons.hourglass_empty_rounded,
                  size: 16.r,
                  color: const Color(0xFF9CA3AF),
                ),
                SizedBox(width: 8.w),
                Text(
                  'لا توجد تقارير حالياً',
                  style: TextStyle(
                    fontSize: 12.sp,
                    color: const Color(0xFF9CA3AF),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
