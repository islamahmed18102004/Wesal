import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../models/alimony_models.dart';
import '../services/api_service.dart';

class CaseDetailsScreen extends StatefulWidget {
  const CaseDetailsScreen({super.key});

  @override
  State<CaseDetailsScreen> createState() => _CaseDetailsScreenState();
}

class _CaseDetailsScreenState extends State<CaseDetailsScreen> {
  bool _isLoading = true;

  // Server data
  Map<String, dynamic>? _familyData;
  Map<String, dynamic>? _courtCase;
  Alimony? _alimony;

  Map<String, dynamic>? _visitationSchedule;
  Map<String, dynamic>? _visitationLocation;
  Map<String, dynamic>? _courtData;
  Map<String, dynamic>? _custodyData;

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    try {
      // Step 1: Family
      final familyRes = await ApiService.getFamilyData();
      if (!familyRes['success']) return;

      final rawData = familyRes['data'];
      if (rawData is List && rawData.isNotEmpty) {
        _familyData = rawData.first as Map<String, dynamic>;
      } else if (rawData is Map<String, dynamic>) {
        _familyData = rawData;
      } else {
        return;
      }

      final rawChildren = _familyData?['children'];
      if (rawChildren is List && rawChildren.isNotEmpty) {
        for (int i = 0; i < rawChildren.length; i++) {
          var child = rawChildren[i];
          if (child is Map<String, dynamic>) {
            final schoolId = child['schoolId']?.toString();
            if (schoolId != null && schoolId.isNotEmpty) {
              child['schoolName'] = 'مسجل في نظام المدارس';
              try {
                final schoolRes = await ApiService.getSchoolById(schoolId);
                if (schoolRes['success'] && schoolRes['data'] != null) {
                  final schoolData = schoolRes['data'];
                  final fetchedName =
                      schoolData['name']?.toString() ??
                      schoolData['username']?.toString();
                  if (fetchedName != null && fetchedName.isNotEmpty) {
                    child['schoolName'] = fetchedName;
                  }
                }
              } catch (_) {}
            } else {
              child['schoolName'] = 'غير مسجل في نظام المدارس';
            }
          }
        }
      }

      final familyId =
          _familyData!['familyId']?.toString() ??
          _familyData!['id']?.toString();
      if (familyId == null) return;

      // Step 2: Court Cases
      final casesRes = await ApiService.listCourtCasesByFamily(familyId);
      if (casesRes['success']) {
        final items = casesRes['data']?['items'] as List?;
        if (items != null && items.isNotEmpty) {
          _courtCase = items.first as Map<String, dynamic>;
          debugPrint('DEBUG courtCase keys: ${_courtCase?.keys.toList()}');
          debugPrint('DEBUG courtCase full data: $_courtCase');
        }
      }

      final courtCaseId = _courtCase?['id']?.toString();
      if (courtCaseId != null) {
        // Step 3: Alimony Schedule (new endpoint)
        final alimonyRes = await ApiService.getAlimonyScheduleByCourtCase(
          courtCaseId,
        );
        if (alimonyRes['success'] && alimonyRes['data'] != null) {
          final raw = alimonyRes['data'];
          if (raw is Map<String, dynamic>) {
            _alimony = Alimony.fromJson(raw);
          } else if (raw is List && raw.isNotEmpty) {
            _alimony = Alimony.fromJson(raw.first as Map<String, dynamic>);
          }
        }

        // Step 4: Visitation Schedule
        final scheduleRes = await ApiService.getVisitScheduleByCourtCase(
          courtCaseId,
        );
        if (scheduleRes['success']) {
          final sRaw = scheduleRes['data'];
          if (sRaw is List && sRaw.isNotEmpty) {
            _visitationSchedule = sRaw.first as Map<String, dynamic>;
          } else if (sRaw is Map<String, dynamic>) {
            _visitationSchedule = sRaw;
          }

          // Step 5: Fetch location name using locationId from schedule
          final locationId =
              _visitationSchedule!['locationId']?.toString() ??
              _visitationSchedule!['visitCenterId']?.toString();
          if (locationId != null) {
            final locationRes = await ApiService.getVisitCenter(locationId);
            if (locationRes['success'] &&
                locationRes['data'] is Map<String, dynamic>) {
              _visitationLocation = locationRes['data'] as Map<String, dynamic>;
            }
          }
        }
      }

      // Step 6: Fetch Custody details
      if (courtCaseId != null) {
        final custodyRes = await ApiService.getCustodyByCourtCase(courtCaseId);
        if (custodyRes['success'] && custodyRes['data'] != null) {
          _custodyData = custodyRes['data'] as Map<String, dynamic>;
        }
      }

      // Step 7: Fetch Court details
      final courtId = _courtCase?['courtId']?.toString();
      if (courtId != null) {
        final courtRes = await ApiService.getCourtById(courtId);
        if (courtRes['success'] && courtRes['data'] != null) {
          _courtData = courtRes['data'] as Map<String, dynamic>;
        }
      }
    } catch (e) {
      debugPrint('CaseDetailsScreen _fetchData error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // Format ISO date to readable Arabic date
  String _formatDate(String? isoDate) {
    if (isoDate == null || isoDate.isEmpty) return 'غير محدد';
    try {
      final dt = DateTime.parse(isoDate);
      return '${dt.day}/${dt.month}/${dt.year}';
    } catch (_) {
      return isoDate;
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

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: Column(
          children: [
            _buildHeader(context),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(16.r),
                child: Column(
                  children: [
                    _buildCaseStatusSection(),
                    SizedBox(height: 16.h),
                    _buildCustodySection(),
                    SizedBox(height: 16.h),
                    _buildChildrenSection(),
                    SizedBox(height: 16.h),
                    _buildVisitsSection(),
                    SizedBox(height: 16.h),
                    _buildAlimonySection(),
                    SizedBox(height: 16.h),
                    _buildCourtLocationSection(),
                    SizedBox(height: 30.h),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final caseNumber = _courtCase?['caseNumber']?.toString() ?? '';
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFF1E3A8A),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(32.r),
          bottomRight: Radius.circular(32.r),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 12.r,
            offset: Offset(0, 4.h),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.centerRight,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 600.w),
            child: Padding(
              padding: EdgeInsets.only(
                top: 20.h,
                left: 24.r,
                right: 24.r,
                bottom: 28.h,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.start,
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
                    ],
                  ),
                  SizedBox(height: 8.h),
                  Text(
                    'تفاصيل القضية',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20.sp,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 4.h),
                  Text(
                    caseNumber,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.7),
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

  Widget _buildSectionCard({
    required String title,
    required String iconPath,
    required List<Widget> children,
    Widget? trailingHeader,
  }) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
      child: Padding(
        padding: EdgeInsets.all(16.r),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      SvgPicture.asset(
                        iconPath,
                        width: 20.r,
                        height: 20.r,
                        colorFilter: const ColorFilter.mode(
                          Color(0xFF1E3A8A),
                          BlendMode.srcIn,
                        ),
                      ),
                      SizedBox(width: 8.w),
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 14.sp,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF1A1A2E),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                if (trailingHeader != null) ...[
                  SizedBox(width: 8.w),
                  trailingHeader,
                ],
              ],
            ),
            SizedBox(height: 16.h),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(
    String label,
    String value, {
    Color? valueColor,
    bool isBoldValue = false,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: 12.h),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: TextStyle(color: const Color(0xFF6B7280), fontSize: 12.sp),
            ),
          ),
          SizedBox(width: 8.w),
          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: valueColor ?? Colors.black,
                fontSize: 12.sp,
                fontWeight: isBoldValue ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCaseStatusSection() {
    final caseNumber = _courtCase?['caseNumber']?.toString() ?? 'غير محدد';
    final rawStatus = _courtCase?['status']?.toString() ?? '';
    final statusMapping = {
      'Open': 'نشطة',
      'Closed': 'مغلقة',
      'Pending': 'قيد الانتظار',
    };
    final status = statusMapping[rawStatus] ?? rawStatus;
    // تاريخ التسجيل = filedAt
    final filedAt = _formatDate(_courtCase?['filedAt']?.toString());
    // نوع القضية من السيرفر
    dynamic ct = _courtCase?['caseType'] ?? _courtCase?['type'];
    String rawCaseType = 'غير محدد';
    if (ct is Map) {
      rawCaseType =
          ct['name']?.toString() ?? ct['title']?.toString() ?? 'غير محدد';
    } else if (ct != null) {
      rawCaseType = ct.toString();
    } else {
      rawCaseType =
          _courtCase?['caseCategory']?.toString() ??
          _courtCase?['category']?.toString() ??
          'حضانة وزيارة';
    }

    final typeMapping = {
      'Alimony': 'نفقة',
      'Custody': 'حضانة',
      'Visitation': 'رؤية',
      'Divorce': 'طلاق',
      '0': 'حضانة',
      '1': 'رؤية',
      '2': 'نفقة',
    };
    final caseType = typeMapping[rawCaseType] ?? rawCaseType;

    final courtName = _courtData?['name']?.toString() ?? 'غير محدد';

    return _buildSectionCard(
      title: 'حالة القضية',
      iconPath: 'assets/icons/charm--scales.svg',
      trailingHeader: status.isNotEmpty
          ? Container(
              padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 4.h),
              decoration: BoxDecoration(
                color: const Color(0xFF166534),
                borderRadius: BorderRadius.circular(20.r),
              ),
              child: Text(
                status,
                style: TextStyle(color: Colors.white, fontSize: 10.sp),
              ),
            )
          : null,
      children: [
        _buildDetailRow('رقم القضية ', caseNumber),
        const Divider(height: 1),
        SizedBox(height: 12.h),
        // تاريخ التسجيل = filedAt من السيرفر
        _buildDetailRow('تاريخ التسجيل', filedAt),
        const Divider(height: 1),
        SizedBox(height: 12.h),
        _buildDetailRow('نوع القضية', caseType),
        const Divider(height: 1),
        SizedBox(height: 12.h),
        _buildDetailRow('المحكمة', courtName),
      ],
    );
  }

  Widget _buildCustodySection() {
    // صاحب الحضانة = recipient = mother
    final motherName =
        (_familyData?['mother'] as Map<String, dynamic>?)?['fullName']
            ?.toString() ??
        'غير محدد';
    final childrenCount = (_familyData?['children'] as List?)?.length ?? 0;
    // تاريخ القرار من الحضانة
    final decisionDate = _formatDate(
      _custodyData?['startDate']?.toString() ?? _alimony?.startDate,
    );

    return _buildSectionCard(
      title: 'قرار الحضانة',
      iconPath: 'assets/icons/lucide--users.svg',
      children: [
        Container(
          padding: EdgeInsets.all(12.r),
          decoration: BoxDecoration(
            color: const Color(0xFFF9FAFB),
            borderRadius: BorderRadius.circular(8.r),
          ),
          child: Column(
            children: [
              // صاحب الحضانة = recipient (mother)
              _buildDetailRow('صاحب الحضانة', motherName),
              _buildDetailRow('عدد الأطفال', '$childrenCount أطفال'),
              // تاريخ القرار = alimony.startDate
              _buildDetailRow('تاريخ القرار', decisionDate),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildChildrenSection() {
    final children = _familyData?['children'] as List?;
    return _buildSectionCard(
      title: 'معلومات الأطفال',
      iconPath: 'assets/icons/lucide--users.svg',
      children: children != null && children.isNotEmpty
          ? children.map((child) {
              final name = child['fullName'] ?? child['name'] ?? 'غير محدد';
              final age = child['age'] != null
                  ? '${child['age']} سنوات'
                  : 'غير محدد';
              final school =
                  child['schoolName'] ?? child['school'] ?? 'غير مسجل';
              return Column(
                children: [
                  _buildChildItem(name, age, school),
                  SizedBox(height: 8.h),
                ],
              );
            }).toList()
          : [const Text('لا يوجد بيانات أطفال')],
    );
  }

  Widget _buildChildItem(String name, String info, String school) {
    return Container(
      padding: EdgeInsets.all(12.r),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(8.r),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: TextStyle(fontSize: 13.sp)),
                Text(
                  'المدرسة: $school',
                  style: TextStyle(
                    fontSize: 11.sp,
                    color: const Color(0xFF6B7280),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: 8.w),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 3.h),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: const Color(0xFFE5E7EB)),
              borderRadius: BorderRadius.circular(20.r),
            ),
            child: Text(
              info,
              style: TextStyle(
                fontSize: 10.sp,
                color: const Color(0xFF1A1A2E),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVisitsSection() {
    String visitFrequency = 'غير محدد';
    String visitTime = 'غير محدد';
    String visitStartDate = 'غير محدد';

    if (_visitationSchedule != null) {
      final freq = _visitationSchedule!['frequency']?.toString();
      String freqMapping(String? val) {
        if (val == null) return 'غير محدد';
        final s = val.toLowerCase().trim();
        if (s == 'daily') return 'يومياً';
        if (s == 'weekly' || s == '1') return 'أسبوعياً';
        if (s == 'biweekly') return 'كل أسبوعين';
        if (s == 'monthly' || s == '0') return 'شهرياً';
        if (s == 'yearly' || s == '2') return 'سنوياً';
        return val;
      }

      visitFrequency = freqMapping(freq);

      final sDate = _visitationSchedule!['startDate']?.toString();
      visitStartDate = _formatDate(sDate);

      final startTime = _visitationSchedule!['startTime']?.toString() ?? '';
      final endTime = _visitationSchedule!['endTime']?.toString() ?? '';
      if (startTime.isNotEmpty && endTime.isNotEmpty) {
        String formatTime(String t) {
          final parts = t.split(':');
          if (parts.length >= 2) return '${parts[0]}:${parts[1]}';
          return t;
        }

        visitTime = 'من ${formatTime(startTime)} إلى ${formatTime(endTime)}';
      }
    } else {
      visitFrequency =
          _courtCase?['visitationFrequency']?.toString() ??
          'لم يتم التحديد بعد';
      visitTime =
          _courtCase?['visitationTime']?.toString() ?? 'لم يتم التحديد بعد';
      visitStartDate = 'لم يتم التحديد بعد';
    }

    return _buildSectionCard(
      title: 'جدول الزيارات',
      iconPath: 'assets/icons/uil--calender.svg',
      children: [
        Container(
          padding: EdgeInsets.all(12.r),
          decoration: BoxDecoration(
            color: const Color(0xFFF9FAFB),
            borderRadius: BorderRadius.circular(8.r),
          ),
          child: Column(
            children: [
              _buildDetailRow('معدل التكرار', visitFrequency),
              _buildDetailRow('تاريخ البدء', visitStartDate),
              _buildDetailRow('التوقيت', visitTime),
              _buildDetailRow(
                'مكان الزيارة',
                _visitationLocation?['name']?.toString() ?? 'لم يحدد',
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAlimonySection() {
    final amount = _alimony?.amount != null
        ? '${_alimony!.amount.toStringAsFixed(0)} ج.م'
        : 'غير محدد';
    final startDate = _formatDate(_alimony?.startDate);
    final frequency = _alimony?.frequency ?? 'غير محددة';

    return _buildSectionCard(
      title: 'معلومات النفقة',
      iconPath: 'assets/icons/lucide--file-text.svg',
      children: [
        _buildDetailRow(
          'المبلغ المقرر',
          amount,
          valueColor: const Color(0XFF166534),
        ),
        const Divider(height: 1),
        SizedBox(height: 12.h),
        _buildDetailRow('تاريخ التطبيق', startDate),
        const Divider(height: 1),
        SizedBox(height: 12.h),
        _buildDetailRow('دورية الدفع', frequency),
      ],
    );
  }

  Widget _buildCourtLocationSection() {
    final courtName =
        _courtData?['name']?.toString() ??
        _courtCase?['courtName']?.toString() ??
        (_courtCase?['court'] as Map?)?['name']?.toString() ??
        'غير محدد';
    final courtAddress =
        _courtData?['address']?.toString() ??
        _courtCase?['courtAddress']?.toString() ??
        (_courtCase?['court'] as Map?)?['address']?.toString() ??
        'غير محدد';
    final courtPhone =
        _courtData?['phoneNumber']?.toString() ??
        _courtData?['phone']?.toString() ??
        _courtCase?['courtPhone']?.toString() ??
        'غير متوفر';

    return _buildSectionCard(
      title: 'بيانات محكمة الأسرة ',
      iconPath: 'assets/icons/mi--location.svg',
      children: [
        Container(
          width: double.infinity,
          padding: EdgeInsets.all(12.r),
          decoration: BoxDecoration(
            color: const Color(0xFFF9FAFB),
            borderRadius: BorderRadius.circular(8.r),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                courtName,
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.sp),
              ),
              SizedBox(height: 4.h),
              Text(
                courtAddress,
                style: TextStyle(
                  fontSize: 11.sp,
                  color: const Color(0xFF6B7280),
                ),
              ),
              SizedBox(height: 4.h),
              Text(
                'رقم الهاتف: $courtPhone',
                style: TextStyle(
                  fontSize: 11.sp,
                  color: const Color(0xFF6B7280),
                ),
              ),
              SizedBox(height: 4.h),
              Text(
                'ساعات العمل: السبت - الخميس (8:00 ص - 2:00 م)',
                style: TextStyle(
                  fontSize: 11.sp,
                  color: const Color(0xFF6B7280),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
