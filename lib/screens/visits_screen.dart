import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'home_screen.dart';
import 'school_reports_screen.dart';
import 'notifications_screen.dart';
import 'account_screen.dart';

import '../services/api_service.dart';
import '../services/auth_service.dart';

class VisitsScreen extends StatefulWidget {
  final String userRole;
  const VisitsScreen({super.key, this.userRole = 'father'});

  @override
  State<VisitsScreen> createState() => _VisitsScreenState();
}

class _VisitsScreenState extends State<VisitsScreen> {
  bool _isLoading = true;
  List<dynamic> _upcomingVisits = [];
  List<dynamic> _pastVisits = [];
  List<dynamic> _allVisits = [];
  List<dynamic> _pendingRequests = [];
  Map<String, dynamic>? _familyData;
  String? _errorMessage;
  String? _currentRole;

  // ✅ تخزين الـ familyId منفصلاً للاستخدام في createComplaint
  String? _familyId;

  bool get _isCustodian => _currentRole == 'custodian';

  DateTime _currentMonth = DateTime.now();

  String _getArabicMonth(int month) {
    const months = [
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر',
    ];
    return months[month - 1];
  }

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
      // Step 1: Family data
      final familyRes = await ApiService.getFamilyData();
      if (familyRes['success']) {
        final raw = familyRes['data'];
        if (raw is List && raw.isNotEmpty) {
          _familyData = raw.first as Map<String, dynamic>;
        } else if (raw is Map<String, dynamic>) {
          _familyData = raw;
        }
      }

      // ✅ استخراج الـ familyId وتخزينه
      _familyId =
          _familyData?['familyId']?.toString() ??
          _familyData?['id']?.toString();

      final String? familyId = _familyId;

      // Step 2: Visitations
      final visitsResponse = await ApiService.listVisitSessions(
        familyId: familyId,
        pageSize: 1000,
      );
      List<dynamic> allVisits = [];
      if (visitsResponse['success']) {
        final rawItems = visitsResponse['data']?['items'];
        if (rawItems is List) {
          allVisits = rawItems;
        }
      }

      // Step 2b: Fetch location names
      final Map<String, String> locationCache = {};
      for (final visit in allVisits) {
        final locationId =
            visit['locationId']?.toString() ??
            visit['location']?['id']?.toString() ??
            visit['visitCenterId']?.toString() ??
            visit['visitCenter']?['id']?.toString();
        if (locationId != null && !locationCache.containsKey(locationId)) {
          try {
            final locRes = await ApiService.getVisitCenter(locationId);
            if (locRes['success'] && locRes['data'] is Map) {
              final locName =
                  (locRes['data'] as Map)['name']?.toString() ?? 'لم يحدد';
              locationCache[locationId] = locName;
            } else {
              locationCache[locationId] = 'لم يحدد';
            }
          } catch (_) {
            locationCache[locationId] = 'لم يحدد';
          }
        }
      }

      // Step 3: Custodian Detection via API
      bool isCustodian = false;
      try {
        final myNid = (await AuthService.getNationalId())?.trim();
        String? myParentId;

        if (myNid != null && _familyData != null) {
          final father = _familyData!['father'] as Map<String, dynamic>?;
          final mother = _familyData!['mother'] as Map<String, dynamic>?;
          if (father?['nationalId']?.toString().trim() == myNid) {
            myParentId = father?['id']?.toString();
          } else if (mother?['nationalId']?.toString().trim() == myNid) {
            myParentId = mother?['id']?.toString();
          }
        }

        if (familyId != null) {
          final courtCasesRes = await ApiService.listCourtCasesByFamily(
            familyId,
            pageSize: 10,
          );
          if (courtCasesRes['success']) {
            final items = courtCasesRes['data']?['items'];
            if (items is List && items.isNotEmpty) {
              for (var c in items) {
                final courtCaseId = c['id']?.toString();
                if (courtCaseId == null) continue;

                if (myParentId != null && !isCustodian) {
                  final custodyRes = await ApiService.getCustodyByCourtCase(
                    courtCaseId,
                  );
                  if (custodyRes['success'] && custodyRes['data'] is Map) {
                    final custodialParentId =
                        custodyRes['data']['custodialParentId']?.toString();
                    if (custodialParentId == myParentId) {
                      isCustodian = true;
                    }
                  }
                }
              }
            }
          }
        }
      } catch (e) {
        debugPrint('Custodian detect error: $e');
        try {
          final storedRole = (await AuthService.getUserRole()).toLowerCase();
          isCustodian = storedRole == 'mother';
        } catch (_) {}
      }

      // Step 4: Map visits and set state
      setState(() {
        _currentRole = isCustodian ? 'custodian' : 'non_custodian';

        _allVisits = allVisits.map((v) {
          final startAt = v['startAt'] != null
              ? DateTime.tryParse(v['startAt'].toString())
              : null;
          return {
            ...v as Map<String, dynamic>,
            'date': startAt != null
                ? "${startAt.year}-${startAt.month.toString().padLeft(2, '0')}-${startAt.day.toString().padLeft(2, '0')}"
                : v['date'] ?? '',
          };
        }).toList();

        final today = DateTime(
          DateTime.now().year,
          DateTime.now().month,
          DateTime.now().day,
        );
        _upcomingVisits = allVisits
            .where((v) {
              final status = v['status'];
              if (status != 'Scheduled' &&
                  status != 'Arrived' &&
                  status != 'InProgress') {
                return false;
              }
              final startAt = v['startAt'] != null
                  ? DateTime.tryParse(v['startAt'].toString())
                  : null;
              if (startAt == null) return false;

              // Only include visits from today onwards
              return !startAt.isBefore(today);
            })
            .map((v) {
              final startAt = v['startAt'] != null
                  ? DateTime.tryParse(v['startAt'].toString())
                  : null;
              final endAt = v['endAt'] != null
                  ? DateTime.tryParse(v['endAt'].toString())
                  : null;
              return {
                ...v as Map<String, dynamic>,
                'date': startAt != null
                    ? "${startAt.year}-${startAt.month.toString().padLeft(2, '0')}-${startAt.day.toString().padLeft(2, '0')}"
                    : '',
                'startTime': startAt != null ? _formatDateTime(startAt) : '',
                'endTime': endAt != null ? _formatDateTime(endAt) : '',
                'locationName': () {
                  final locId =
                      v['locationId']?.toString() ??
                      v['location']?['id']?.toString() ??
                      v['visitCenterId']?.toString() ??
                      v['visitCenter']?['id']?.toString();
                  if (locId != null && locationCache.containsKey(locId)) {
                    return locationCache[locId]!;
                  }
                  return v['location']?['name']?.toString() ??
                      v['visitCenter']?['name']?.toString() ??
                      v['locationName']?.toString() ??
                      'لم يحدد';
                }(),
                'companionName': v['companion']?['name'] ?? v['companionName'],
                'companionNationalId':
                    v['companion']?['nationalId'] ??
                    v['companionNationalId'] ??
                    v['companionId'],
              };
            })
            .toList();

        _pastVisits = allVisits
            .where((v) {
              final status = v['status'];
              return status == 'Completed' ||
                  status == 'Cancelled' ||
                  status == 'Missed';
            })
            .map((v) {
              final startAt = v['startAt'] != null
                  ? DateTime.tryParse(v['startAt'].toString())
                  : null;
              final endAt = v['endAt'] != null
                  ? DateTime.tryParse(v['endAt'].toString())
                  : null;
              final attendance = v['attendance'] as Map<String, dynamic>?;
              final actualArrival =
                  attendance?['nonCustodialCheckedInAt'] ??
                  attendance?['companionCheckedInAt'] ??
                  v['checkedInAt'] ??
                  v['nonCustodialCheckedInAt'] ??
                  v['actualStartTime'];
              final actualDeparture =
                  attendance?['nonCustodialCheckedOutAt'] ??
                  attendance?['companionCheckedOutAt'] ??
                  v['checkedOutAt'] ??
                  v['nonCustodialCheckedOutAt'] ??
                  v['actualEndTime'];

              return {
                ...v as Map<String, dynamic>,
                'date': startAt != null
                    ? "${startAt.year}-${startAt.month.toString().padLeft(2, '0')}-${startAt.day.toString().padLeft(2, '0')}"
                    : '',
                'startTime': startAt != null ? _formatDateTime(startAt) : '',
                'endTime': endAt != null ? _formatDateTime(endAt) : '',
                'actualArrivalTime': actualArrival != null
                    ? _formatDateTime(
                        DateTime.tryParse(actualArrival.toString()),
                      )
                    : null,
                'actualDepartureTime': actualDeparture != null
                    ? _formatDateTime(
                        DateTime.tryParse(actualDeparture.toString()),
                      )
                    : null,
                'locationName': () {
                  final locId =
                      v['locationId']?.toString() ??
                      v['location']?['id']?.toString() ??
                      v['visitCenterId']?.toString() ??
                      v['visitCenter']?['id']?.toString();
                  if (locId != null && locationCache.containsKey(locId)) {
                    return locationCache[locId]!;
                  }
                  return v['location']?['name']?.toString() ??
                      v['visitCenter']?['name']?.toString() ??
                      v['locationName']?.toString() ??
                      'لم يحدد';
                }(),
              };
            })
            .toList();

        // Sort upcoming visits: closest date first
        _upcomingVisits.sort((a, b) {
          final dateA =
              DateTime.tryParse(a['startAt']?.toString() ?? '') ??
              DateTime(9999);
          final dateB =
              DateTime.tryParse(b['startAt']?.toString() ?? '') ??
              DateTime(9999);
          return dateA.compareTo(dateB);
        });

        // Sort past visits: most recent past visit first
        _pastVisits.sort((a, b) {
          final dateA =
              DateTime.tryParse(a['startAt']?.toString() ?? '') ??
              DateTime(2000);
          final dateB =
              DateTime.tryParse(b['startAt']?.toString() ?? '') ??
              DateTime(2000);
          return dateB.compareTo(dateA);
        });

        // Limit past visits to only the last 3
        _pastVisits = _pastVisits.take(3).toList();

        // Limit upcoming visits to only the nearest 3
        _upcomingVisits = _upcomingVisits.take(3).toList();

        _isLoading = false;
      });

      // Step 5: جلب طلبات المكوث المعلقة
      try {
        final pendingRes = await ApiService.listHostingRequests(
          familyId: _familyId,
          status: 'Pending',
          pageSize: 20,
        );
        debugPrint(
          '[PendingRequests] success=${pendingRes["success"]} data=${pendingRes["data"]}',
        );
        if (pendingRes['success']) {
          // Response structure: { items: [...] }
          final rawItems =
              pendingRes['data']?['requests']?['items'] ??
              pendingRes['data']?['items'];
          if (rawItems is List) {
            setState(() {
              _pendingRequests = rawItems;
            });
          }
        }
      } catch (e) {
        debugPrint('listHostingRequests error: $e');
      }
    } catch (e) {
      debugPrint('CRITICAL: Error in _fetchData: $e');
      setState(() {
        _errorMessage = 'خطأ غير متوقع: $e';
        _isLoading = false;
      });
    }
  }

  String _formatDateTime(DateTime? dateTime) {
    if (dateTime == null) return '';
    int hour = dateTime.hour;
    final minute = dateTime.minute.toString().padLeft(2, '0');
    final period = hour >= 12 ? 'م' : 'ص';

    if (hour > 12) hour -= 12;
    if (hour == 0) hour = 12;

    return '${hour.toString().padLeft(2, '0')}:$minute $period';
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

    if (_errorMessage != null) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(_errorMessage!, style: const TextStyle(color: Colors.red)),
              ElevatedButton(
                onPressed: _fetchData,
                child: const Text('إعادة المحاولة'),
              ),
            ],
          ),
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
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: 600.w),
                    child: Padding(
                      padding: EdgeInsets.all(16.0.r),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_isCustodian) ...[
                            _buildAddCompanionCard(context),
                            SizedBox(height: 16.h),
                          ] else ...[
                            _buildRequestStayCard(context),
                            SizedBox(height: 16.h),
                          ],

                          _buildCalendarView(),

                          if (_pendingRequests.isNotEmpty || _isCustodian) ...[
                            SizedBox(height: 24.h),
                            _buildPendingRequestsSection(context),
                          ],

                          SizedBox(height: 24.h),
                          SizedBox(height: 24.h),
                          _buildSectionTitle('تفاصيل موعد الزيارة'),
                          SizedBox(height: 16.h),
                          if (_upcomingVisits.isEmpty && _pastVisits.isEmpty)
                            const Center(child: Text('لا توجد زيارات مسجلة'))
                          else
                            _buildVisitDetailsBox(
                              _upcomingVisits.isNotEmpty
                                  ? _upcomingVisits.first
                                  : _pastVisits.first,
                            ),
                          SizedBox(height: 24.h),
                          _buildSectionTitle('الزيارات السابقة'),
                          SizedBox(height: 16.h),
                          if (_pastVisits.isEmpty)
                            const Center(child: Text('لا توجد زيارات سابقة'))
                          else
                            ..._pastVisits.map(
                              (visit) => Padding(
                                padding: EdgeInsets.only(bottom: 16.h),
                                child: _buildPastVisitCard(
                                  date: visit['date'] ?? '',
                                  status: visit['status'] == 'Completed'
                                      ? 'تمت'
                                      : visit['status'] == 'Missed'
                                      ? 'فائتة'
                                      : 'ملغاة',
                                  scheduledTime:
                                      '${visit['startTime']} - ${visit['endTime']}',
                                  arrivalTime:
                                      visit['actualArrivalTime'] ?? 'لم يسجل',
                                  departureTime:
                                      visit['actualDepartureTime'] ?? 'لم يسجل',
                                  statusColor: visit['status'] == 'Completed'
                                      ? const Color(0xFF00C950)
                                      : visit['status'] == 'Missed'
                                      ? Colors.orange
                                      : Colors.red,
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
        currentIndex: 3,
        onTap: (index) {
          if (index == 1) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const NotificationsScreen(),
              ),
            );
          }
          if (index == 2) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const SchoolReportsScreen(),
              ),
            );
          }
          if (index == 4) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (context) =>
                    HomeScreen(userRole: _currentRole ?? widget.userRole),
              ),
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
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'جدول الزيارات',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20.sp,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRequestStayCard(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(16.r),
      decoration: BoxDecoration(
        color: const Color(0xFF166534).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: const Color(0xFF166534)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(8.r),
                decoration: const BoxDecoration(
                  color: Color(0xFF166534),
                  shape: BoxShape.circle,
                ),
                child: SvgPicture.asset(
                  'assets/icons/lucide--home.svg',
                  colorFilter: const ColorFilter.mode(
                    Colors.white,
                    BlendMode.srcIn,
                  ),
                  width: 20.r,
                  height: 20.r,
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'طلب مكوث الأبناء',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14.sp,
                        color: Color(0xFF1A1A2E),
                      ),
                    ),
                    SizedBox(height: 4.h),
                    Text(
                      'يمكنك طلب مكوث الأبناء معك لفترة محددة',
                      style: TextStyle(
                        color: Color(0xFF6B7280),
                        fontSize: 11.sp,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: 16.h),
          ElevatedButton(
            onPressed: () => _showStayRequestDialog(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF166534),
              foregroundColor: Colors.white,
              minimumSize: Size(double.infinity, 34.h),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8.r),
              ),
              elevation: 0,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SvgPicture.asset(
                  'assets/icons/lucide--users.svg',
                  colorFilter: const ColorFilter.mode(
                    Colors.white,
                    BlendMode.srcIn,
                  ),
                  width: 18.r,
                  height: 18.r,
                ),
                SizedBox(width: 8.w),
                Text(
                  'تقديم طلب مكوث',
                  style: TextStyle(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showStayRequestDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) {
        final TextEditingController reasonController = TextEditingController();
        final TextEditingController startDateController =
            TextEditingController();
        final TextEditingController endDateController = TextEditingController();
        String startDateIso = '';
        String endDateIso = '';

        return StatefulBuilder(
          builder: (context, setState) {
            return Dialog(
              backgroundColor: Colors.white,
              insetPadding: EdgeInsets.symmetric(
                horizontal: 20.w,
                vertical: 24.h,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24.r),
              ),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: SingleChildScrollView(
                  child: Padding(
                    padding: EdgeInsets.all(24.r),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            'طلب مكوث الأبناء',
                            style: TextStyle(
                              fontSize: 18.sp,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF1A1A2E),
                            ),
                          ),
                        ),
                        SizedBox(height: 24.h),
                        Text(
                          'تاريخ البداية',
                          textAlign: TextAlign.start,
                          style: TextStyle(
                            fontSize: 14.sp,
                            color: const Color(0xFF1A1A2E),
                          ),
                        ),
                        SizedBox(height: 8.h),
                        TextField(
                          controller: startDateController,
                          readOnly: true,
                          onTap: () async {
                            final date = await showDatePicker(
                              context: context,
                              initialDate: DateTime.now(),
                              firstDate: DateTime.now(),
                              lastDate: DateTime(2100),
                            );
                            if (date != null) {
                              startDateIso =
                                  '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
                              startDateController.text =
                                  '${date.day}/${date.month}/${date.year}';
                            }
                          },
                          textAlign: TextAlign.start,
                          decoration: InputDecoration(
                            hintText: 'مثال: 18/2/2026',
                            hintStyle: TextStyle(
                              color: const Color(
                                0xFF1A1A2E,
                              ).withValues(alpha: 0.3),
                              fontSize: 14.sp,
                            ),
                            filled: true,
                            fillColor: const Color(0xFFF7F7F9),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12.r),
                              borderSide: BorderSide(
                                color: const Color(
                                  0xFF807E89,
                                ).withValues(alpha: 0.3),
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12.r),
                              borderSide: BorderSide(
                                color: const Color(
                                  0xFF807E89,
                                ).withValues(alpha: 0.3),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12.r),
                              borderSide: const BorderSide(
                                color: Color(0xFF166534),
                              ),
                            ),
                          ),
                          style: TextStyle(fontSize: 14.sp),
                        ),
                        SizedBox(height: 16.h),
                        Text(
                          'تاريخ النهاية',
                          textAlign: TextAlign.start,
                          style: TextStyle(
                            fontSize: 14.sp,
                            color: const Color(0xFF1A1A2E),
                          ),
                        ),
                        SizedBox(height: 8.h),
                        TextField(
                          controller: endDateController,
                          readOnly: true,
                          onTap: () async {
                            final date = await showDatePicker(
                              context: context,
                              initialDate: DateTime.now(),
                              firstDate: DateTime.now(),
                              lastDate: DateTime(2100),
                            );
                            if (date != null) {
                              endDateIso =
                                  '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
                              endDateController.text =
                                  '${date.day}/${date.month}/${date.year}';
                            }
                          },
                          textAlign: TextAlign.start,
                          decoration: InputDecoration(
                            hintText: 'مثال: 25/3/2026',
                            hintStyle: TextStyle(
                              color: const Color(
                                0xFF1A1A2E,
                              ).withValues(alpha: 0.3),
                              fontSize: 14.sp,
                            ),
                            filled: true,
                            fillColor: const Color(0xFFF7F7F9),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12.r),
                              borderSide: BorderSide(
                                color: const Color(
                                  0xFF807E89,
                                ).withValues(alpha: 0.3),
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12.r),
                              borderSide: BorderSide(
                                color: const Color(
                                  0xFF807E89,
                                ).withValues(alpha: 0.3),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12.r),
                              borderSide: const BorderSide(
                                color: Color(0xFF166534),
                              ),
                            ),
                          ),
                          style: TextStyle(fontSize: 14.sp),
                        ),
                        SizedBox(height: 16.h),
                        Text(
                          'سبب الطلب',
                          textAlign: TextAlign.start,
                          style: TextStyle(
                            fontSize: 14.sp,
                            color: const Color(0xFF1A1A2E),
                          ),
                        ),
                        SizedBox(height: 8.h),
                        TextField(
                          controller: reasonController,
                          maxLines: 4,
                          textAlign: TextAlign.start,
                          decoration: InputDecoration(
                            hintText: 'اذكر سبب طلب المكوث...',
                            hintStyle: TextStyle(
                              color: const Color(
                                0xFF807E89,
                              ).withValues(alpha: 0.5),
                              fontSize: 13.sp,
                            ),
                            filled: true,
                            fillColor: const Color(0xFFF7F7F9),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12.r),
                              borderSide: BorderSide(
                                color: const Color(
                                  0xFF807E89,
                                ).withValues(alpha: 0.3),
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12.r),
                              borderSide: BorderSide(
                                color: const Color(
                                  0xFF807E89,
                                ).withValues(alpha: 0.3),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12.r),
                              borderSide: const BorderSide(
                                color: Color(0xFF166534),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(height: 24.h),
                        Container(
                          padding: EdgeInsets.all(12.r),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEFCE8),
                            borderRadius: BorderRadius.circular(12.r),
                            border: Border.all(color: const Color(0xFFFFF085)),
                          ),
                          child: RichText(
                            textAlign: TextAlign.start,
                            text: TextSpan(
                              style: TextStyle(
                                color: const Color(0xFF945B15),
                                fontSize: 13.sp,
                                fontFamily: 'Cairo',
                                height: 1.5,
                              ),
                              children: const [
                                TextSpan(
                                  text: 'ملاحظة: ',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                                TextSpan(
                                  text:
                                      'سيتم مراجعة طلبك من قبل المحكمة وقد يستغرق الأمر من 3-5 أيام عمل للحصول على الموافقة. سيتم إبلاغك بالقرار عبر الإشعارات.',
                                ),
                              ],
                            ),
                          ),
                        ),
                        SizedBox(height: 32.h),
                        Row(
                          children: [
                            Expanded(
                              flex: 1,
                              child: ElevatedButton(
                                onPressed: () async {
                                  if (startDateIso.isEmpty ||
                                      endDateIso.isEmpty) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('يرجى اختيار التاريخ'),
                                      ),
                                    );
                                    return;
                                  }

                                  try {
                                    final start = DateTime.parse(startDateIso);
                                    final end = DateTime.parse(endDateIso);
                                    if (end.isBefore(start)) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'تاريخ النهاية يجب أن يكون بعد تاريخ البداية',
                                          ),
                                        ),
                                      );
                                      return;
                                    }
                                  } catch (_) {}
                                  final res =
                                      await ApiService.createHostingRequest({
                                        'familyId':
                                            _familyId, // Add familyId explicitly
                                        'startDate': startDateIso,
                                        'endDate': endDateIso,
                                        'reason': reasonController.text,
                                      });
                                  if (res['success']) {
                                    Navigator.pop(context);
                                    _fetchData();
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('تم تقديم الطلب بنجاح'),
                                      ),
                                    );
                                  } else {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          res['message'] ?? 'فشل تقديم الطلب',
                                        ),
                                      ),
                                    );
                                  }
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF166534),
                                  foregroundColor: Colors.white,
                                  padding: EdgeInsets.symmetric(vertical: 8.h),
                                  minimumSize: Size(double.infinity, 40.h),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12.r),
                                  ),
                                  elevation: 0,
                                ),
                                child: Text(
                                  'تقديم الطلب',
                                  style: TextStyle(
                                    fontSize: 16.sp,
                                    fontWeight: FontWeight.normal,
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(width: 12.w),
                            Expanded(
                              flex: 1,
                              child: OutlinedButton(
                                onPressed: () => Navigator.pop(context),
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: const Color(0xFFF7F7F9),
                                  foregroundColor: const Color(0xFF1A1A2E),
                                  side: BorderSide(
                                    color: const Color(
                                      0xFF807E89,
                                    ).withValues(alpha: 0.3),
                                  ),
                                  padding: EdgeInsets.symmetric(vertical: 8.h),
                                  minimumSize: Size(double.infinity, 40.h),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12.r),
                                  ),
                                ),
                                child: Text(
                                  'إلغاء',
                                  style: TextStyle(
                                    fontSize: 16.sp,
                                    fontWeight: FontWeight.normal,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildCalendarView() {
    final allKnownVisits = _allVisits;

    final firstDayOfMonth = DateTime(
      _currentMonth.year,
      _currentMonth.month,
      1,
    );
    final daysInMonth = DateUtils.getDaysInMonth(
      _currentMonth.year,
      _currentMonth.month,
    );
    final emptyCells = firstDayOfMonth.weekday == 7
        ? 0
        : firstDayOfMonth.weekday;
    final totalCells = emptyCells + daysInMonth;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 24.h),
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
      child: Column(
        children: [
          // Header (Month Navigator)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left, color: Color(0xFF1E3A8A)),
                onPressed: () {
                  setState(() {
                    _currentMonth = DateTime(
                      _currentMonth.year,
                      _currentMonth.month - 1,
                      1,
                    );
                  });
                },
              ),
              Text(
                '${_getArabicMonth(_currentMonth.month)} ${_currentMonth.year}',
                style: TextStyle(
                  color: const Color(0xFF1E3A8A),
                  fontSize: 16.sp,
                  fontWeight: FontWeight.bold,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right, color: Color(0xFF1E3A8A)),
                onPressed: () {
                  setState(() {
                    _currentMonth = DateTime(
                      _currentMonth.year,
                      _currentMonth.month + 1,
                      1,
                    );
                  });
                },
              ),
            ],
          ),
          SizedBox(height: 16.h),

          // Days of week
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children:
                const [
                      'أحد',
                      'إثنين',
                      'ثلاثاء',
                      'أربعاء',
                      'خميس',
                      'جمعة',
                      'سبت',
                    ]
                    .map(
                      (day) => Expanded(
                        child: Center(
                          child: Text(
                            day,
                            style: TextStyle(
                              color: Color(0xFF9CA3AF),
                              fontSize: 12.sp,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    )
                    .toList(),
          ),
          SizedBox(height: 16.h),

          // Grid of dates
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              childAspectRatio: 0.8,
            ),
            itemCount: totalCells,
            itemBuilder: (context, index) {
              if (index < emptyCells) {
                return const SizedBox();
              }
              final day = index - emptyCells + 1;
              final currentDay = DateTime(
                _currentMonth.year,
                _currentMonth.month,
                day,
              );

              bool isVisitDay = allKnownVisits.any((v) {
                if (v['date'] == null || v['date'].toString().isEmpty)
                  return false;
                try {
                  final vd = DateTime.parse(v['date'].toString());
                  return vd.year == currentDay.year &&
                      vd.month == currentDay.month &&
                      vd.day == currentDay.day;
                } catch (_) {
                  return false;
                }
              });

              bool isToday =
                  currentDay.year == DateTime.now().year &&
                  currentDay.month == DateTime.now().month &&
                  currentDay.day == DateTime.now().day;

              return Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 36.r,
                    height: 36.r,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isVisitDay
                          ? const Color(0xFFEFF6FF)
                          : Colors.transparent,
                      border: isToday && !isVisitDay
                          ? Border.all(color: const Color(0xFF1E3A8A))
                          : null,
                    ),
                    child: Center(
                      child: Text(
                        day.toString(),
                        style: TextStyle(
                          fontSize: 14.sp,
                          fontWeight: isVisitDay
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: isVisitDay
                              ? const Color(0xFF1E3A8A)
                              : const Color(0xFF6B7280),
                        ),
                      ),
                    ),
                  ),
                  if (isVisitDay)
                    Container(
                      margin: EdgeInsets.only(top: 4.h),
                      width: 4.r,
                      height: 4.r,
                      decoration: const BoxDecoration(
                        color: Color(0xFF1E3A8A),
                        shape: BoxShape.circle,
                      ),
                    )
                  else
                    SizedBox(height: 8.h),
                ],
              );
            },
          ),
          SizedBox(height: 16.h),

          // Legend
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'اليوم',
                style: TextStyle(
                  fontSize: 12.sp,
                  color: const Color(0xFF6B7280),
                ),
              ),
              SizedBox(width: 8.w),
              Container(
                width: 16.r,
                height: 16.r,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF1E3A8A)),
                ),
              ),
              SizedBox(width: 24.w),
              Text(
                'يوم زيارة',
                style: TextStyle(
                  fontSize: 12.sp,
                  color: const Color(0xFF6B7280),
                ),
              ),
              SizedBox(width: 8.w),
              Container(
                width: 16.r,
                height: 16.r,
                decoration: const BoxDecoration(
                  color: Color(0xFF1E3A8A),
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 16.sp,
        fontWeight: FontWeight.bold,
        color: const Color(0xFF1A1A2E),
      ),
    );
  }

  Widget _buildVisitDetailsBox(Map<String, dynamic> visit) {
    final time =
        '${visit['startTime'] ?? 'غير محدد'} - ${visit['endTime'] ?? 'غير محدد'}';
    final location = visit['locationName']?.toString() ?? 'غير محدد';

    return Container(
      padding: EdgeInsets.all(16.r),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: const Color(0xFFE5E7EB)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.access_time_rounded,
                      color: Color(0xFF1E3A8A),
                      size: 18,
                    ),
                    SizedBox(width: 8.w),
                    Text(
                      'موعد الزيارة',
                      style: TextStyle(
                        fontSize: 12.sp,
                        color: const Color(0xFF6B7280),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 4.h),
                Padding(
                  padding: EdgeInsets.only(right: 26.w),
                  child: Text(
                    time,
                    style: TextStyle(
                      fontSize: 14.sp,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF1A1A2E),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 1.w,
            height: 40.h,
            color: const Color(0xFFE5E7EB),
            margin: EdgeInsets.symmetric(horizontal: 16.w),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.location_on_rounded,
                      color: Color(0xFF1E3A8A),
                      size: 18,
                    ),
                    SizedBox(width: 8.w),
                    Text(
                      'مكان الزيارة',
                      style: TextStyle(
                        fontSize: 12.sp,
                        color: const Color(0xFF6B7280),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 4.h),
                Padding(
                  padding: EdgeInsets.only(right: 26.w),
                  child: Text(
                    location,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.sp,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF1A1A2E),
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

  Widget _buildUpcomingVisitCard({
    required BuildContext context,
    required String visitationId,
    required String date,
    required String status,
    required String time,
    required String location,
    String? companionName,
    String? reminderText,
  }) {
    bool isArrived = status == 'وصل' || status == 'Arrived';
    bool isScheduled = status == 'Scheduled' || status == 'مجدولة';
    final cardColor = isArrived
        ? const Color(0xFFE8F5E9)
        : const Color(0xFFEFF6FF);
    final iconColor = isArrived
        ? const Color(0xFF2E7D32)
        : const Color(0xFF1D4ED8);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16.r),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.all(16.r),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  padding: EdgeInsets.all(10.r),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F5E9),
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: SvgPicture.asset(
                    'assets/icons/uil--calender.svg',
                    colorFilter: const ColorFilter.mode(
                      Color(0xFF2E7D32),
                      BlendMode.srcIn,
                    ),
                    width: 20.r,
                  ),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        date,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14.sp,
                          color: const Color(0xFF1A1A2E),
                        ),
                      ),
                      SizedBox(height: 4.h),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 10.w,
                            vertical: 2.h,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2E7D32),
                            borderRadius: BorderRadius.circular(8.r),
                          ),
                          child: Text(
                            isScheduled ? 'مجدولة' : status,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10.sp,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 16.h),
            Container(
              padding: EdgeInsets.all(12.r),
              decoration: BoxDecoration(
                color: const Color(0xFFF9FAFB),
                borderRadius: BorderRadius.circular(12.r),
              ),
              child: Column(
                children: [
                  _buildInfoRow(Icons.access_time_rounded, time),
                  SizedBox(height: 8.h),
                  _buildInfoRow(Icons.location_on_rounded, location),
                  if (companionName != null && companionName.isNotEmpty) ...[
                    SizedBox(height: 8.h),
                    _buildInfoRow(
                      Icons.person_outline,
                      'المرافق: $companionName',
                    ),
                  ],
                ],
              ),
            ),
            SizedBox(height: 16.h),
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(vertical: 10.h),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(8.r),
              ),
              child: Center(
                child: Text(
                  'تنبيه: يرجى الحضور قبل الموعد بـ 15 دقيقة',
                  style: TextStyle(
                    color: iconColor,
                    fontSize: 12.sp,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 18.r, color: const Color(0xFF6B7280)),
        SizedBox(width: 8.w),
        Expanded(
          child: Text(
            text,
            style: TextStyle(color: const Color(0xFF1A1A2E), fontSize: 13.sp),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildPastVisitCard({
    required String date,
    required String status,
    required String scheduledTime,
    required String arrivalTime,
    required String departureTime,
    required Color statusColor,
  }) {
    bool isCompleted = status == 'Completed' || status == 'تمت';

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(
          color: Colors.black.withValues(alpha: 0.05),
          width: 1,
        ),
      ),
      padding: EdgeInsets.all(16.r),
      margin: EdgeInsets.only(bottom: 16.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      date,
                      style: TextStyle(
                        fontSize: 14.sp,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF1A1A2E),
                      ),
                    ),
                    SizedBox(height: 4.h),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 10.w,
                          vertical: 2.h,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor,
                          borderRadius: BorderRadius.circular(8.r),
                        ),
                        child: Text(
                          isCompleted ? 'تمت' : status,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10.sp,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: 8.w),
              Container(
                padding: EdgeInsets.all(8.r),
                decoration: BoxDecoration(
                  color: const Color(0xFFF9FAFB),
                  borderRadius: BorderRadius.circular(10.r),
                ),
                child: SvgPicture.asset(
                  'assets/icons/uil--calender.svg',
                  colorFilter: const ColorFilter.mode(
                    Color(0xFF6B7280),
                    BlendMode.srcIn,
                  ),
                  width: 18.r,
                ),
              ),
            ],
          ),
          SizedBox(height: 16.h),
          Container(
            padding: EdgeInsets.all(12.r),
            decoration: BoxDecoration(
              color: const Color(0xFFF9FAFB),
              borderRadius: BorderRadius.circular(12.r),
            ),
            child: Column(
              children: [
                _buildTimeRow(
                  'الموعد المحدد:',
                  scheduledTime,
                  const Color(0xFF6B7280),
                ),
                SizedBox(height: 10.h),
                _buildTimeRow(
                  'وقت الحضور:',
                  arrivalTime,
                  const Color(0xFF00A63E),
                ),
                SizedBox(height: 10.h),
                _buildTimeRow(
                  'وقت الانصراف:',
                  departureTime,
                  const Color(0xFF00A63E),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeRow(String label, String time, Color valueColor) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            label,
            style: TextStyle(color: const Color(0xFF6B7280), fontSize: 12.sp),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        SizedBox(width: 8.w),
        Flexible(
          child: Text(
            time,
            style: TextStyle(color: valueColor, fontSize: 12.sp),
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
          ),
        ),
      ],
    );
  }

  Widget _buildPendingRequestsSection(BuildContext context) {
    final pendingOnes = _pendingRequests
        .where(
          (r) =>
              r['status'] == 'Pending' ||
              r['status'] == 0 ||
              r['status'] == '0',
        )
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildSectionTitle(
              _isCustodian
                  ? 'طلبات الطرف الآخر المعلقة'
                  : 'طلبات المكوث المعلقة الخاصة بك',
            ),
            if (pendingOnes.isNotEmpty)
              Container(
                width: 20.r,
                height: 20.r,
                decoration: const BoxDecoration(
                  color: Color(0xFFFF6900),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    pendingOnes.length.toString(),
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12.sp,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
        ),
        SizedBox(height: 16.h),
        if (pendingOnes.isEmpty)
          const Center(child: Text('لا توجد طلبات معلقة'))
        else
          ...pendingOnes.map((request) {
            // Determine requester name from API: fatherName / motherName
            final requesterName = _isCustodian
                ? (request['fatherName'] ??
                      request['motherName'] ??
                      'الطرف الآخر')
                : (request['fatherName'] ?? request['motherName'] ?? 'أنت');

            // Debug: print the full request object to verify id field
            debugPrint(
              '[PendingCard] request keys=${request.keys.toList()} id=${request["id"]} hostingRequestId=${request["hostingRequestId"]}',
            );

            return Padding(
              padding: EdgeInsets.only(bottom: 16.h),
              child: _buildPendingRequestCard(
                context: context,
                requestId: (request['id'] ?? request['hostingRequestId'] ?? '')
                    .toString(),
                requesterName: requesterName,
                startDate: request['startDate'] ?? request['date'] ?? '',
                endDate: request['endDate'] ?? '',
                reason: request['reason'] ?? request['reasonNote'] ?? '',
                requestedAt:
                    request['requestedAt'] ?? request['createdAt'] ?? '',
              ),
            );
          }),
      ],
    );
  }

  Widget _buildPendingRequestCard({
    required BuildContext context,
    required String requestId,
    required String requesterName,
    required String startDate,
    required String endDate,
    required String reason,
    required String requestedAt,
  }) {
    // Format the requestedAt date nicely
    String formattedDate = requestedAt;
    try {
      if (requestedAt.isNotEmpty) {
        final dt = DateTime.tryParse(requestedAt);
        if (dt != null) {
          formattedDate =
              '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
        }
      }
    } catch (_) {}

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFF9F2),
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(
          color: const Color(0xFFFF6900).withValues(alpha: 0.15),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Header ──
          Padding(
            padding: EdgeInsets.all(16.r),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: EdgeInsets.all(12.r),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF6900),
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: SvgPicture.asset(
                    'assets/icons/lucide--home.svg',
                    colorFilter: const ColorFilter.mode(
                      Colors.white,
                      BlendMode.srcIn,
                    ),
                    width: 20.r,
                    height: 20.r,
                  ),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'طلب مكوث الأبناء',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15.sp,
                          color: const Color(0xFF1A1A2E),
                        ),
                      ),
                      SizedBox(height: 2.h),
                      Text(
                        'تاريخ الطلب: $formattedDate',
                        style: TextStyle(
                          color: const Color(0xFF6B7280),
                          fontSize: 11.sp,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 10.w,
                    vertical: 4.h,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF6900),
                    borderRadius: BorderRadius.circular(8.r),
                  ),
                  child: Text(
                    'معلق',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10.sp,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Details ──
          Container(
            margin: EdgeInsets.symmetric(horizontal: 16.w),
            padding: EdgeInsets.all(16.r),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16.r),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildInfoRowWithLabel('من:', startDate),
                SizedBox(height: 8.h),
                _buildInfoRowWithLabel('إلى:', endDate),
                if (reason.isNotEmpty) ...[
                  SizedBox(height: 12.h),
                  Divider(
                    color: const Color(0xFF6B7280).withValues(alpha: 0.2),
                  ),
                  SizedBox(height: 8.h),
                  RichText(
                    text: TextSpan(
                      style: TextStyle(
                        fontSize: 13.sp,
                        color: const Color(0xFF1A1A2E),
                        fontFamily: 'Cairo',
                      ),
                      children: [
                        const TextSpan(
                          text: 'السبب: ',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        TextSpan(text: reason),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          // ── Action buttons (custodian only) ──
          if (_isCustodian)
            Padding(
              padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 16.h),
              child: Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () async {
                        final res = await ApiService.respondToHostingRequest(
                          requestId,
                          {'isAccepted': true},
                        );
                        if (res['success']) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('تمت الموافقة على الطلب'),
                                backgroundColor: Color(0xFF00A63E),
                              ),
                            );
                          }
                          _fetchData();
                        } else {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  res['message'] ?? 'فشلت الموافقة',
                                ),
                                backgroundColor: Colors.red,
                              ),
                            );
                          }
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF00A63E),
                        foregroundColor: Colors.white,
                        minimumSize: Size(double.infinity, 42.h),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10.r),
                        ),
                        elevation: 0,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.check_circle_outline_rounded, size: 18.r),
                          SizedBox(width: 6.w),
                          Text(
                            'موافقة',
                            style: TextStyle(
                              fontSize: 14.sp,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(width: 12.w),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () =>
                          _showRejectDialog(context, requestId, 'طلب مكوث'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFE7000B),
                        side: BorderSide(
                          color: const Color(0xFFE7000B).withValues(alpha: 0.3),
                        ),
                        backgroundColor: const Color(0xFFF9FAFB),
                        minimumSize: Size(double.infinity, 42.h),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10.r),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.close_rounded, size: 18.r),
                          SizedBox(width: 6.w),
                          Text(
                            'رفض',
                            style: TextStyle(
                              fontSize: 14.sp,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (!_isCustodian) SizedBox(height: 16.h),
        ],
      ),
    );
  }

  Widget _buildAddCompanionCard(BuildContext context) {
    final nextVisitId = _upcomingVisits.isNotEmpty
        ? (_upcomingVisits.first['id'] ?? '').toString()
        : null;

    final companionNationalId = _upcomingVisits.isNotEmpty
        ? (_upcomingVisits.first['companionNationalId'] ?? '').toString()
        : '';

    if (companionNationalId.isNotEmpty) {
      return Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24.r),
          border: Border.all(
            color: const Color(0xFFBFDBFE), // Light blue border
            width: 1.5,
          ),
        ),
        padding: EdgeInsets.all(24.r),
        child: Column(
          children: [
            Container(
              padding: EdgeInsets.all(12.r),
              decoration: const BoxDecoration(
                color: Color(0xFFDCFCE7), // Light green circle
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.check_circle_outline,
                color: const Color(0xFF16A34A),
                size: 32.r,
              ),
            ),
            SizedBox(height: 16.h),
            Text(
              'تم تسجيل مرافق بديل',
              style: TextStyle(
                fontSize: 18.sp,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF1A1A2E),
              ),
            ),
            SizedBox(height: 20.h),
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(vertical: 16.h),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9), // Very light blue/grey
                borderRadius: BorderRadius.circular(12.r),
              ),
              child: Column(
                children: [
                  Text(
                    'الرقم القومي للمرافق',
                    style: TextStyle(
                      fontSize: 12.sp,
                      color: const Color(0xFF64748B),
                    ),
                  ),
                  SizedBox(height: 4.h),
                  Text(
                    companionNationalId,
                    style: TextStyle(
                      fontSize: 14.sp,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF1E3A8A),
                      letterSpacing: 1.5,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 16.h),
            InkWell(
              onTap: () {
                if (nextVisitId != null) {
                  _showAddCompanionDialog(
                    context,
                    nextVisitId,
                    currentCompanionId: companionNationalId,
                  );
                }
              },
              borderRadius: BorderRadius.circular(12.r),
              child: Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(vertical: 12.h),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12.r),
                ),
                alignment: Alignment.center,
                child: Text(
                  'تغيير المرافق',
                  style: TextStyle(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF1A1A2E),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Ink(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(
          color: const Color(0xFF1E3A8A).withValues(alpha: 0.8),
        ),
      ),
      child: InkWell(
        onTap: () {
          if (nextVisitId != null) {
            _showAddCompanionDialog(context, nextVisitId);
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('لا توجد زيارات قادمة لإضافة مرافق'),
              ),
            );
          }
        },
        borderRadius: BorderRadius.circular(16.r),
        child: Padding(
          padding: EdgeInsets.all(16.r),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    padding: EdgeInsets.all(8.r),
                    decoration: const BoxDecoration(
                      color: Color(0xFF1E3A8A),
                      shape: BoxShape.circle,
                    ),
                    child: SvgPicture.asset(
                      'assets/icons/lucide--users.svg',
                      colorFilter: const ColorFilter.mode(
                        Colors.white,
                        BlendMode.srcIn,
                      ),
                      width: 20.r,
                    ),
                  ),
                  SizedBox(width: 12.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'إضافة مرافق للزيارة',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14.sp,
                            color: Colors.black,
                          ),
                        ),
                        SizedBox(height: 4.h),
                        Text(
                          'أضف مرافق معتمد للحضور مع الأطفال أثناء الزيارة',
                          style: TextStyle(
                            color: const Color(0xFF6B7280),
                            fontSize: 11.sp,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: 16.h),
              ElevatedButton(
                onPressed: () {
                  if (nextVisitId != null) {
                    _showAddCompanionDialog(context, nextVisitId);
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('لا توجد زيارات قادمة لإضافة مرافق'),
                      ),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1E3A8A),
                  foregroundColor: Colors.white,
                  minimumSize: Size(double.infinity, 38.h),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8.r),
                  ),
                  elevation: 0,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.photo_camera_outlined,
                      color: Colors.white,
                      size: 16.r,
                    ),
                    SizedBox(width: 8.w),
                    Text(
                      'إضافة مرافق بديل',
                      style: TextStyle(
                        fontSize: 14.sp,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoRowWithLabel(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: const Color(0xFF6B7280), fontSize: 13.sp),
        ),
        SizedBox(width: 8.w),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              color: Colors.black,
              fontSize: 13.sp,
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.end,
          ),
        ),
      ],
    );
  }

  void _showAddCompanionDialog(
    BuildContext context,
    String visitationId, {
    String? currentCompanionId,
  }) {
    showDialog(
      context: context,
      builder: (context) {
        final TextEditingController idController = TextEditingController(
          text: currentCompanionId,
        );
        bool isLoading = false;

        return StatefulBuilder(
          builder: (context, setState) {
            return Dialog(
              backgroundColor: Colors.white,
              insetPadding: EdgeInsets.symmetric(
                horizontal: 20.w,
                vertical: 24.h,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16.r),
              ),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: SingleChildScrollView(
                  child: Padding(
                    padding: EdgeInsets.all(24.r),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          currentCompanionId != null &&
                                  currentCompanionId.isNotEmpty
                              ? 'تغيير مرافق'
                              : 'إضافة مرافق',
                          style: TextStyle(
                            fontSize: 18.sp,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF1A1A2E),
                          ),
                        ),
                        SizedBox(height: 24.h),
                        _buildDialogTextField(
                          label: 'رقم الهوية',
                          controller: idController,
                          keyboardType: TextInputType.number,
                          maxLength: 14,
                          onChanged: (val) => setState(() {}),
                        ),
                        SizedBox(height: 20.h),
                        Container(
                          padding: EdgeInsets.all(12.r),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEFCE8),
                            borderRadius: BorderRadius.circular(12.r),
                            border: Border.all(color: const Color(0xFFFFF085)),
                          ),
                          child: RichText(
                            text: TextSpan(
                              style: TextStyle(
                                color: const Color(0xFF894B00),
                                fontSize: 12.sp,
                                fontFamily: 'Cairo',
                                height: 1.5,
                              ),
                              children: const [
                                TextSpan(
                                  text: 'ملاحظة: ',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                                TextSpan(
                                  text:
                                      'سيتم مراجعة طلبك من قبل المحكمة وقد يستغرق من 3-5 أيام عمل للحصول على الموافقة. سيتم إبلاغك بالقرار عبر الإشعارات.',
                                ),
                              ],
                            ),
                          ),
                        ),
                        SizedBox(height: 24.h),
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton(
                                onPressed:
                                    (idController.text.length == 14 &&
                                        !isLoading)
                                    ? () async {
                                        setState(() => isLoading = true);
                                        final result =
                                            await ApiService.setCompanionForVisitation(
                                              visitationId,
                                              idController.text,
                                            );
                                        setState(() => isLoading = false);
                                        if (result['success']) {
                                          if (context.mounted) {
                                            Navigator.pop(context);
                                            _fetchData();
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'تم إرسال طلب المرافق بنجاح',
                                                ),
                                                backgroundColor: Colors.green,
                                              ),
                                            );
                                          }
                                        } else {
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  result['message'] ??
                                                      'فشل إرسال الطلب',
                                                ),
                                                backgroundColor: Colors.red,
                                              ),
                                            );
                                          }
                                        }
                                      }
                                    : null,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF166534),
                                  foregroundColor: Colors.white,
                                  padding: EdgeInsets.symmetric(vertical: 8.h),
                                  minimumSize: Size(double.infinity, 38.h),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10.r),
                                  ),
                                  elevation: 0,
                                  disabledBackgroundColor: const Color(
                                    0xFF166534,
                                  ).withValues(alpha: 0.5),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    if (isLoading)
                                      SizedBox(
                                        width: 18.r,
                                        height: 18.r,
                                        child: const CircularProgressIndicator(
                                          color: Colors.white,
                                          strokeWidth: 2,
                                        ),
                                      )
                                    else ...[
                                      Icon(
                                        Icons.check_circle_outline,
                                        size: 18.r,
                                      ),
                                      SizedBox(width: 8.w),
                                      Text(
                                        'تقديم الطلب',
                                        style: TextStyle(
                                          fontSize: 14.sp,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            SizedBox(width: 12.w),
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => Navigator.pop(context),
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: const Color(0xFFF5F5F5),
                                  foregroundColor: const Color(0xFF1A1A2E),
                                  side: const BorderSide(
                                    color: Color(0xFFE5E7EB),
                                  ),
                                  padding: EdgeInsets.symmetric(vertical: 8.h),
                                  minimumSize: Size(double.infinity, 38.h),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10.r),
                                  ),
                                ),
                                child: Text(
                                  'إلغاء',
                                  style: TextStyle(
                                    fontSize: 14.sp,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildDialogTextField({
    required String label,
    TextEditingController? controller,
    TextInputType? keyboardType,
    int? maxLength,
    void Function(String)? onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 14.sp, color: const Color(0xFF1A1A2E)),
        ),
        SizedBox(height: 8.h),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFFF5F5F5),
            borderRadius: BorderRadius.circular(10.r),
            border: Border.all(color: const Color(0xFFE5E7EB)),
          ),
          child: TextField(
            controller: controller,
            decoration: InputDecoration(
              contentPadding: EdgeInsets.symmetric(
                horizontal: 16.w,
                vertical: 12.h,
              ),
              border: InputBorder.none,
            ),
            style: TextStyle(fontSize: 14.sp),
            keyboardType: keyboardType,
            maxLength: maxLength,
            onChanged: onChanged,
            buildCounter:
                (
                  context, {
                  required int currentLength,
                  required bool isFocused,
                  int? maxLength,
                }) => null,
          ),
        ),
      ],
    );
  }

  void _showRejectDialog(
    BuildContext context,
    String requestId,
    String requestType,
  ) {
    showDialog(
      context: context,
      builder: (context) {
        final TextEditingController reasonController = TextEditingController();
        int charCount = 0;

        debugPrint(
          '[_showRejectDialog] requestId="$requestId" requestType=$requestType',
        );

        String warningAction = requestType == 'طلب مكوث'
            ? 'طلب المكوث'
            : 'طلب الزيارة';
        String warningText =
            'تنبيه: رفض $warningAction يتطلب ذكر سبب واضح. سيتم إبلاغ الطرف الآخر بقرارك والسبب.';

        return StatefulBuilder(
          builder: (context, setState) {
            return Dialog(
              backgroundColor: Colors.white,
              insetPadding: EdgeInsets.symmetric(
                horizontal: 20.w,
                vertical: 24.h,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16.r),
              ),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 16.w,
                          vertical: 16.h,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE7000B),
                          borderRadius: BorderRadius.only(
                            topLeft: Radius.circular(16.r),
                            topRight: Radius.circular(16.r),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.close, color: Colors.white, size: 24.r),
                            Text(
                              'رفض الطلب',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 18.sp,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const Spacer(),
                            InkWell(
                              onTap: () => Navigator.pop(context),
                              child: Icon(
                                Icons.close,
                                color: Colors.white,
                                size: 24.r,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.all(20.r),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              padding: EdgeInsets.all(12.r),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEFCE8),
                                borderRadius: BorderRadius.circular(8.r),
                                border: Border.all(
                                  color: const Color(0xFFFFF085),
                                ),
                              ),
                              child: RichText(
                                text: TextSpan(
                                  style: TextStyle(
                                    fontSize: 13.sp,
                                    color: const Color(0xFF894B00),
                                    height: 1.5,
                                    fontFamily: 'Cairo',
                                  ),
                                  children: [
                                    const TextSpan(
                                      text: 'تنبيه: ',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    TextSpan(
                                      text: warningText.replaceFirst(
                                        'تنبيه: ',
                                        '',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            SizedBox(height: 20.h),
                            RichText(
                              text: TextSpan(
                                style: TextStyle(
                                  fontSize: 14.sp,
                                  color: const Color(0xFF1A1A2E),
                                  fontFamily: 'Cairo',
                                ),
                                children: const [
                                  TextSpan(text: 'سبب رفض الطلب '),
                                  TextSpan(
                                    text: '*',
                                    style: TextStyle(color: Color(0xFFE7000B)),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(height: 12.h),
                            Container(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12.r),
                                border: Border.all(
                                  color: const Color(0xFFE5E7EB),
                                  width: 1,
                                ),
                              ),
                              child: TextField(
                                controller: reasonController,
                                maxLines: 5,
                                maxLength: 500,
                                style: TextStyle(fontSize: 14.sp),
                                decoration: InputDecoration(
                                  hintText: 'يرجى كتابة سبب الرفض بالتفصيل...',
                                  hintStyle: TextStyle(
                                    fontSize: 14.sp,
                                    color: const Color(0xFF6B7280),
                                  ),
                                  contentPadding: EdgeInsets.all(16.r),
                                  border: InputBorder.none,
                                  counterText: '',
                                ),
                                onChanged: (value) =>
                                    setState(() => charCount = value.length),
                              ),
                            ),
                            SizedBox(height: 8.h),
                            Text(
                              '$charCount / 500 حرف',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 12.sp,
                                color: const Color(0xFF6B7280),
                              ),
                            ),
                            SizedBox(height: 24.h),
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton(
                                    onPressed: () async {
                                      if (reasonController.text
                                          .trim()
                                          .isEmpty) {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'يرجى كتابة سبب الرفض أولاً',
                                            ),
                                            backgroundColor: Colors.orange,
                                          ),
                                        );
                                        return;
                                      }
                                      final res =
                                          await ApiService.respondToHostingRequest(
                                            requestId,
                                            {
                                              'isAccepted': false,
                                              'reasonNote': reasonController
                                                  .text
                                                  .trim(),
                                            },
                                          );
                                      if (res['success']) {
                                        if (context.mounted) {
                                          Navigator.pop(context);
                                          _fetchData();
                                        }
                                      } else {
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                res['message'] ?? 'فشل الرفض',
                                              ),
                                              backgroundColor: Colors.red,
                                            ),
                                          );
                                        }
                                      }
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFD4183D),
                                      foregroundColor: Colors.white,
                                      padding: EdgeInsets.symmetric(
                                        vertical: 10.h,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                          10.r,
                                        ),
                                      ),
                                      elevation: 0,
                                      disabledBackgroundColor: const Color(
                                        0xFFD4183D,
                                      ).withValues(alpha: 0.5),
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.check_circle_outline,
                                          size: 20.r,
                                        ),
                                        SizedBox(width: 8.w),
                                        Text(
                                          'تأكيد الرفض',
                                          style: TextStyle(
                                            fontSize: 14.sp,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                SizedBox(width: 12.w),
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () => Navigator.pop(context),
                                    style: OutlinedButton.styleFrom(
                                      backgroundColor: const Color(0xFFF5F5F5),
                                      foregroundColor: const Color(0xFF1A1A2E),
                                      side: BorderSide(
                                        color: const Color(
                                          0xFF6B7280,
                                        ).withValues(alpha: 0.2),
                                      ),
                                      padding: EdgeInsets.symmetric(
                                        vertical: 10.h,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                          10.r,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.close, size: 20.r),
                                        SizedBox(width: 8.w),
                                        Text(
                                          'رجوع',
                                          style: TextStyle(
                                            fontSize: 14.sp,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
