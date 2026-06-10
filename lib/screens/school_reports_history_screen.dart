import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../services/api_service.dart';

class SchoolReportsHistoryScreen extends StatefulWidget {
  final String childName;
  final List<dynamic> reports;
  final int initialTabIndex;

  const SchoolReportsHistoryScreen({
    super.key,
    required this.childName,
    required this.reports,
    this.initialTabIndex = 0,
  });

  @override
  State<SchoolReportsHistoryScreen> createState() =>
      _SchoolReportsHistoryScreenState();
}

class _SchoolReportsHistoryScreenState
    extends State<SchoolReportsHistoryScreen> {
  final Map<String, bool> _downloadingMap = {};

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

  @override
  Widget build(BuildContext context) {
    final behaviorReports = widget.reports.where((r) {
      final t = (r['reportType']?.toString() ?? '').toLowerCase();
      return t.contains('سلوك') || t.contains('behavior');
    }).toList();

    final attendanceReports = widget.reports.where((r) {
      final t = (r['reportType']?.toString() ?? '').toLowerCase();
      return t.contains('حضور') ||
          t.contains('attendance') ||
          t.contains('غياب');
    }).toList();

    final gradesReports = widget.reports.where((r) {
      final t = (r['reportType']?.toString() ?? '').toLowerCase();
      return t.contains('درجات') ||
          t.contains('نتيجة') ||
          t.contains('شهادة') ||
          t.contains('grade') ||
          t.contains('mark');
    }).toList();

    return DefaultTabController(
      length: 3,
      initialIndex: widget.initialTabIndex,
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F5F7),
        body: Directionality(
          textDirection: TextDirection.rtl,
          child: Column(
            children: [
              _buildHeader(context),
              Expanded(
                child: TabBarView(
                  children: [
                    _buildReportsList(behaviorReports),
                    _buildReportsList(attendanceReports),
                    _buildReportsList(gradesReports),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildReportsList(List<dynamic> reportsList) {
    if (reportsList.isEmpty) {
      return Center(
        child: Text(
          'لا توجد تقارير في هذا القسم',
          style: TextStyle(fontSize: 16.sp, color: const Color(0xFF6B7280)),
        ),
      );
    }

    return ListView.builder(
      padding: EdgeInsets.all(16.r),
      itemCount: reportsList.length,
      itemBuilder: (context, index) {
        final report = reportsList[index];
        final documentId = report['documentId']?.toString();
        final isDownloading = _downloadingMap[documentId ?? ''] == true;
        final reportType = report['reportType'] ?? 'تقرير مدرسي';
        final uploadedAtStr = _formatDate(report['uploadedAt']);

        return Card(
          elevation: 0,
          margin: EdgeInsets.only(bottom: 12.h),
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16.r),
            side: const BorderSide(color: Color(0xFFE5E7EB)),
          ),
          child: Padding(
            padding: EdgeInsets.all(16.r),
            child: Row(
              children: [
                Container(
                  padding: EdgeInsets.all(10.r),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: Icon(
                    Icons.description_outlined,
                    size: 24.r,
                    color: const Color(0xFF166534),
                  ),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        reportType,
                        style: TextStyle(
                          fontSize: 14.sp,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF1A1A2E),
                        ),
                      ),
                      if (uploadedAtStr.isNotEmpty)
                        Text(
                          'تاريخ الرفع: $uploadedAtStr',
                          style: TextStyle(
                            fontSize: 12.sp,
                            color: const Color(0xFF6B7280),
                          ),
                        ),
                    ],
                  ),
                ),
                SizedBox(width: 8.w),
                ElevatedButton(
                  onPressed: isDownloading
                      ? null
                      : () => _downloadReport(documentId),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF166534),
                    foregroundColor: Colors.white,
                    minimumSize: Size(44.r, 44.r),
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12.r),
                    ),
                    elevation: 0,
                  ),
                  child: isDownloading
                      ? SizedBox(
                          width: 18.r,
                          height: 18.r,
                          child: const CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : Icon(Icons.file_download_outlined, size: 20.r),
                ),
              ],
            ),
          ),
        );
      },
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.only(
                top: 16.h,
                left: 20.r,
                right: 20.r,
                bottom: 8.h,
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
                    'سجل التقارير',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20.sp,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'التقارير السابقة لـ ${widget.childName}',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8),
                      fontSize: 12.sp,
                    ),
                  ),
                ],
              ),
            ),
            TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              indicatorColor: Colors.white,
              indicatorWeight: 3,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white.withValues(alpha: 0.6),
              labelStyle: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.bold,
                fontSize: 14.sp,
              ),
              unselectedLabelStyle: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.normal,
                fontSize: 14.sp,
              ),
              padding: EdgeInsets.symmetric(horizontal: 16.w),
              tabs: const [
                Tab(text: 'سلوك'),
                Tab(text: 'حضور'),
                Tab(text: 'درجات'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
