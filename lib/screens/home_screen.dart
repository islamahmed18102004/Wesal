import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'visits_screen.dart';
import 'school_reports_screen.dart';
import 'notifications_screen.dart';
import 'account_screen.dart';
import 'case_details_screen.dart';
import 'alimony_screen.dart';

import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../models/alimony_models.dart';

class HomeScreen extends StatefulWidget {
  final String userRole;
  const HomeScreen({super.key, this.userRole = 'father'});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _familyData;
  Map<String, dynamic>? _parentServerData; // بيانات ولي الأمر من السيرفر
  Alimony? _alimonyDetails;
  List<PaymentDue> _paymentsDue = [];
  List<dynamic> _visitations = [];
  List<dynamic> _notifications = [];
  int _unreadCount = 0;
  String? _nationalId;
  String? _tokenUserName;
  String? _currentRole;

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
      _nationalId = await AuthService.getNationalId();
      _tokenUserName = await AuthService.getUserName();
      final familyRes = await ApiService.getFamilyData();
      final countRes = await ApiService.getUnreadNotificationsCount();

      if (familyRes['success']) {
        final data = familyRes['data'];
        Map<String, dynamic>? rawFamilyMap;
        if (data is List && data.isNotEmpty) {
          rawFamilyMap = data.first as Map<String, dynamic>;
        } else if (data is Map<String, dynamic>) {
          if (data.containsKey('items') &&
              data['items'] is List &&
              (data['items'] as List).isNotEmpty) {
            rawFamilyMap =
                (data['items'] as List).first as Map<String, dynamic>;
          } else {
            rawFamilyMap = data;
          }
        }
        // ✅ نسخة mutable كاملة من familyData حتى نقدر نعدّل عليها
        if (rawFamilyMap != null) {
          _familyData = Map<String, dynamic>.from(rawFamilyMap);
        }

        debugPrint('DEBUG: familyData structure: ${_familyData?.keys}');

        final rawChildren = _familyData?['children'];
        if (rawChildren is List && rawChildren.isNotEmpty) {
          debugPrint('DEBUG: children count: ${rawChildren.length}');
          // قائمة mutable جديدة للأطفال
          final mutableChildren = <Map<String, dynamic>>[];

          for (int i = 0; i < rawChildren.length; i++) {
            final child = rawChildren[i];
            if (child is Map<String, dynamic>) {
              // نسخة mutable من الطفل
              final mutableChild = Map<String, dynamic>.from(child);
              debugPrint(
                'DEBUG: child[$i] keys: ${mutableChild.keys.toList()}',
              );
              debugPrint('DEBUG: child[$i] full data: $mutableChild');
              final schoolId = mutableChild['schoolId']?.toString();
              debugPrint('DEBUG: child[$i] schoolId = $schoolId');
              if (schoolId != null && schoolId.isNotEmpty) {
                mutableChild['schoolName'] = 'مسجل في نظام المدارس';
                try {
                  final schoolRes = await ApiService.getSchoolById(schoolId);
                  debugPrint('DEBUG: school API response: $schoolRes');
                  if (schoolRes['success'] && schoolRes['data'] != null) {
                    final schoolData =
                        schoolRes['data'] as Map<String, dynamic>;
                    debugPrint(
                      'DEBUG: schoolData keys: ${schoolData.keys.toList()}',
                    );
                    debugPrint('DEBUG: schoolData full: $schoolData');
                    final schoolName =
                        schoolData['name']?.toString() ??
                        schoolData['schoolName']?.toString() ??
                        schoolData['arabicName']?.toString() ??
                        schoolData['title']?.toString() ??
                        schoolData['username']?.toString();
                    if (schoolName != null && schoolName.isNotEmpty) {
                      mutableChild['schoolName'] = schoolName;
                      debugPrint(
                        'DEBUG: school name set for child $i: $schoolName',
                      );
                    } else {
                      debugPrint(
                        'DEBUG: all school name fields are null, data: $schoolData',
                      );
                    }
                  } else {
                    debugPrint(
                      'DEBUG: school fetch failed or data is null: $schoolRes',
                    );
                  }
                } catch (e) {
                  debugPrint('Failed to fetch school for child $i: $e');
                }
              } else {
                mutableChild['schoolName'] = 'غير مسجل في نظام المدارس';
                debugPrint(
                  'DEBUG: child[$i] has no schoolId, skipping school fetch',
                );
              }
              mutableChildren.add(mutableChild);
            }
          }
          // ✅ استبدال قائمة الأطفال بالقائمة المحدثة
          _familyData!['children'] = mutableChildren;
          debugPrint(
            'DEBUG: updated children list with ${mutableChildren.length} items',
          );
          for (var c in mutableChildren) {
            debugPrint('DEBUG: final child schoolName = ${c['schoolName']}');
          }
        } else {
          debugPrint(
            'DEBUG: children key is missing, null, or not a list. type: ${rawChildren?.runtimeType}',
          );
        }

        List? courtCases = _familyData?['courtCases'] as List?;
        String? familyId =
            _familyData?['familyId']?.toString() ??
            _familyData?['id']?.toString();

        if ((courtCases == null || courtCases.isEmpty) && familyId != null) {
          final casesRes = await ApiService.listCourtCasesByFamily(familyId);
          if (casesRes['success']) {
            courtCases = casesRes['data']['items'] as List?;
            if (_familyData != null) {
              _familyData!['courtCases'] = courtCases;
            }
          }
        }

        String? courtCaseId;
        if (courtCases != null && courtCases.isNotEmpty) {
          final firstCase = courtCases.first as Map<String, dynamic>;
          courtCaseId =
              (firstCase['id'] ??
                      firstCase['caseId'] ??
                      firstCase['courtCaseId'])
                  ?.toString();
        }

        String? alimonyScheduleId;

        if (courtCaseId != null) {
          final scheduleRes = await ApiService.getAlimonyScheduleByCourtCase(
            courtCaseId,
          );
          if (scheduleRes['success']) {
            final aData = scheduleRes['data'];
            if (aData != null) {
              if (aData is Map<String, dynamic>) {
                _alimonyDetails = Alimony.fromJson(aData);
                alimonyScheduleId = aData['id']?.toString();
              } else if (aData is List && aData.isNotEmpty) {
                final first = aData.first as Map<String, dynamic>;
                _alimonyDetails = Alimony.fromJson(first);
                alimonyScheduleId = first['id']?.toString();
              }
            }
          }
        }

        if (alimonyScheduleId != null) {
          final duesRes = await ApiService.listAlimonyDues(alimonyScheduleId);
          if (duesRes['success']) {
            final pData = duesRes['data'];
            if (pData != null) {
              if (pData is Map<String, dynamic>) {
                _paymentsDue = PagedResponse.fromJson(
                  pData,
                  (i) => PaymentDue.fromJson(i),
                ).items;
              } else if (pData is List) {
                _paymentsDue = pData
                    .map((i) => PaymentDue.fromJson(i as Map<String, dynamic>))
                    .toList();
              }
            }
          }
        }

        final visitRes = await ApiService.listVisitSessions(
          familyId: familyId,
          pageSize: 100,
        );
        debugPrint(
          '[HomeVisits] success=${visitRes["success"]} data=${visitRes["data"]}',
        );
        if (visitRes['success']) {
          final vData = visitRes['data'];
          List<dynamic> rawVisits = [];
          if (vData is Map &&
              vData.containsKey('items') &&
              vData['items'] is List) {
            rawVisits = vData['items'];
          } else if (vData is List) {
            rawVisits = vData;
          }

          debugPrint('[HomeVisits] rawVisits count=${rawVisits.length}');
          for (var v in rawVisits.take(3)) {
            debugPrint(
              '[HomeVisits] visit: status=${v["status"]} startAt=${v["startAt"]} familyId=${v["familyId"]}',
            );
          }

          List<dynamic> filtered = rawVisits.where((v) {
            if (v == null || v['startAt'] == null) return false;
            return true;
          }).toList();

          // Sort by date ascending (nearest first) for upcoming
          filtered.sort((a, b) {
            final dateA =
                DateTime.tryParse(a['startAt']?.toString() ?? '') ??
                DateTime(9999);
            final dateB =
                DateTime.tryParse(b['startAt']?.toString() ?? '') ??
                DateTime(9999);
            return dateA.compareTo(dateB);
          });

          // Try to pick the nearest upcoming visit first
          final today = DateTime(
            DateTime.now().year,
            DateTime.now().month,
            DateTime.now().day,
          );
          final upcoming = filtered.where((v) {
            final status = v['status'];
            if (status != 'Scheduled' &&
                status != 'Arrived' &&
                status != 'InProgress') {
              return false;
            }
            final startAt = DateTime.tryParse(v['startAt'].toString());
            return startAt != null &&
                startAt.isAfter(today.subtract(const Duration(seconds: 1)));
          }).toList();

          if (upcoming.isNotEmpty) {
            _visitations = upcoming;
          } else {
            // If no upcoming, fall back to most recent past visit
            // Sort descending so the latest past visit is first
            filtered.sort((a, b) {
              final dateA =
                  DateTime.tryParse(a['startAt']?.toString() ?? '') ??
                  DateTime(2000);
              final dateB =
                  DateTime.tryParse(b['startAt']?.toString() ?? '') ??
                  DateTime(2000);
              return dateB.compareTo(dateA);
            });
            _visitations = filtered;
          }

          debugPrint('[HomeVisits] _visitations count=${_visitations.length}');
        }
      }

      if (countRes['success']) {
        _unreadCount = countRes['count'] ?? 0;
      }

      final notificationsRes = await ApiService.listNotifications(pageSize: 15);
      if (notificationsRes['success']) {
        final nData = notificationsRes['data'];
        List<dynamic> rawNotifs = [];
        if (nData is Map) {
          final notifPaged = nData['notifications'];
          if (notifPaged is Map && notifPaged['items'] is List) {
            rawNotifs = List<dynamic>.from(notifPaged['items']);
          } else if (notifPaged is List) {
            rawNotifs = List<dynamic>.from(notifPaged);
          } else if (nData.containsKey('items') && nData['items'] is List) {
            rawNotifs = List<dynamic>.from(nData['items']);
          }
        } else if (nData is List) {
          rawNotifs = List<dynamic>.from(nData);
        }

        // Sort from newest to oldest
        rawNotifs.sort((a, b) {
          final dateA =
              DateTime.tryParse(a['sentAt']?.toString() ?? '') ??
              DateTime(2000);
          final dateB =
              DateTime.tryParse(b['sentAt']?.toString() ?? '') ??
              DateTime(2000);
          return dateB.compareTo(dateA); // Descending order
        });

        // Take only the top 3 latest
        _notifications = rawNotifs.take(3).toList();
      }

      // Automatic Role Detection + Fetch Parent from Server
      String detectedRole = widget.userRole.toLowerCase();
      try {
        final storedRole = (await AuthService.getUserRole()).toLowerCase();
        if (storedRole == 'mother') {
          detectedRole = 'mother';
        } else if (storedRole == 'father') {
          detectedRole = 'father';
        }

        final myNid = (await AuthService.getNationalId())?.trim();
        if (myNid != null && _familyData != null) {
          // FamilyResponse returns father/mother directly (not a parents list)
          final father = _familyData!['father'] as Map<String, dynamic>?;
          final mother = _familyData!['mother'] as Map<String, dynamic>?;

          // Also check parents list if it exists (fallback)
          final parentsList = _familyData!['parents'] as List?;

          Map<String, dynamic>? me;
          String? meRole;

          if (father != null &&
              father['nationalId']?.toString().trim() == myNid) {
            me = father;
            meRole = 'father';
          } else if (mother != null &&
              mother['nationalId']?.toString().trim() == myNid) {
            me = mother;
            meRole = 'mother';
          } else if (parentsList != null) {
            // fallback: check parents list
            for (final p in parentsList) {
              if (p is Map<String, dynamic> &&
                  p['nationalId']?.toString().trim() == myNid) {
                me = p;
                final g = p['gender']?.toString().toLowerCase() ?? '';
                meRole = (g == 'female') ? 'mother' : 'father';
                break;
              }
            }
          }

          if (meRole != null) detectedRole = meRole;

          // Fetch parent details from server for fullName + gender
          final parentId = me?['id']?.toString() ?? me?['parentId']?.toString();
          if (parentId != null && parentId.isNotEmpty) {
            try {
              final parentRes = await ApiService.getParent(parentId);
              if (parentRes['success'] && parentRes['data'] != null) {
                final pData = parentRes['data'] as Map<String, dynamic>;
                _parentServerData = pData;
                // Refine role from server gender
                final serverGender =
                    pData['gender']?.toString().toLowerCase() ?? '';
                if (serverGender == 'female') {
                  detectedRole = 'mother';
                } else if (serverGender == 'male') {
                  detectedRole = 'father';
                }
              }
            } catch (e) {
              debugPrint('Error fetching parent details: $e');
            }
          }
        }
      } catch (e) {
        debugPrint('Error detecting role: $e');
      }

      setState(() {
        _currentRole = detectedRole;
      });
    } catch (e) {
      debugPrint('Error in _fetchData: $e');
      _errorMessage = 'خطأ في جلب البيانات: $e';
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
    if (mounted) setState(() {});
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
            _buildHeader(),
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
                          _buildCaseCard(context),
                          SizedBox(height: 16.h),
                          _buildVisitCard(context),
                          SizedBox(height: 16.h),
                          _buildAlimonyCard(context),
                          SizedBox(height: 24.h),
                          _buildChildrenSection(context),
                          SizedBox(height: 24.h),
                          _buildNotificationsSection(),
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
        currentIndex:
            4, // Home is usually the first or last depending on RTL, assuming 'Right' is home icon
        onTap: (index) {
          if (index == 1) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const NotificationsScreen(),
              ),
            ).then((_) => _fetchData());
          }
          if (index == 0) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const AccountScreen()),
            ).then((_) => _fetchData());
          }
          if (index == 2) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const SchoolReportsScreen(),
              ),
            ).then((_) => _fetchData());
          }
          if (index == 3) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => VisitsScreen(userRole: widget.userRole),
              ),
            ).then((_) => _fetchData());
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

  Map<String, dynamic>? _findCurrentParent() {
    final parentsList = _familyData?['parents'] as List?;
    final nidTrimmed = _nationalId?.trim();

    if (parentsList != null) {
      for (var p in parentsList) {
        if (p is Map<String, dynamic> &&
            p['nationalId']?.toString().trim() == nidTrimmed) {
          return p;
        }
      }
    }

    final father = _familyData?['father'] as Map<String, dynamic>?;
    if (father != null &&
        father['nationalId']?.toString().trim() == nidTrimmed) {
      return father;
    }

    final mother = _familyData?['mother'] as Map<String, dynamic>?;
    if (mother != null &&
        mother['nationalId']?.toString().trim() == nidTrimmed) {
      return mother;
    }

    return (parentsList != null && parentsList.isNotEmpty)
        ? parentsList.first as Map<String, dynamic>?
        : (father ?? mother);
  }

  Widget _buildHeader() {
    final parent = _findCurrentParent();

    // الأولوية: بيانات السيرفر → بيانات الأسرة → اسم التوكن
    final serverName =
        _parentServerData?['fullName']?.toString() ??
        _parentServerData?['name']?.toString();
    final localName =
        parent?['fullName']?.toString() ?? parent?['name']?.toString();
    final name = serverName ?? localName ?? _tokenUserName ?? '';

    // تحديد الجنس: من السيرفر أولاً
    final serverGender =
        _parentServerData?['gender']?.toString().toLowerCase() ?? '';
    final localGender = parent?['gender']?.toString().toLowerCase() ?? '';
    final localRole = parent?['role']?.toString().toLowerCase() ?? '';
    final effectiveGender = serverGender.isNotEmpty
        ? serverGender
        : localGender;

    String roleText = 'ولي أمر';
    if (_currentRole == 'father' ||
        effectiveGender == 'male' ||
        localRole == 'father' ||
        localRole == 'أب') {
      roleText = 'ولي أمر - (الأب)';
    } else if (_currentRole == 'mother' ||
        effectiveGender == 'female' ||
        localRole == 'mother' ||
        localRole == 'أم') {
      roleText = 'ولي أمر - (الأم)';
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFF1E3A8A),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(30.r),
          bottomRight: Radius.circular(30.r),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 600.w),
            child: Padding(
              padding: EdgeInsets.only(
                top: 20.h,
                left: 20.r,
                right: 20.r,
                bottom: 30.h,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      'مرحباً',
                      style: TextStyle(color: Colors.white70, fontSize: 13.sp),
                    ),
                  ),
                  SizedBox(height: 4.h),
                  Text(
                    name,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18.sp,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    roleText,
                    style: TextStyle(color: Colors.white70, fontSize: 13.sp),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCaseCard(BuildContext context) {
    return InkWell(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const CaseDetailsScreen()),
        ).then((_) => _fetchData());
      },
      child: Card(
        elevation: 2,
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16.r),
        ),
        child: Padding(
          padding: EdgeInsets.all(16.0.r),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'رقم القضية',
                        style: TextStyle(
                          color: const Color(0xFF6B7280),
                          fontSize: 12.sp,
                        ),
                      ),
                      Text(
                        (() {
                          final cases = _familyData?['courtCases'] as List?;
                          if (cases == null || cases.isEmpty) return '';
                          return cases.first['caseNumber']?.toString() ?? '';
                        })(),
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16.sp,
                        ),
                      ),
                    ],
                  ),
                  Icon(
                    Icons.arrow_back_ios,
                    size: 16.r,
                    color: const Color(0xFF1E3A8A),
                    textDirection: TextDirection.ltr, // Force pointing left
                  ),
                ],
              ),
              SizedBox(height: 8.h),
              Align(
                alignment: Alignment.centerRight,
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 12.w,
                    vertical: 4.h,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF166534), // Custom green color
                    borderRadius: BorderRadius.circular(20.r),
                  ),
                  child: Text(
                    (() {
                      final cases = _familyData?['courtCases'] as List?;
                      if (cases == null || cases.isEmpty) return '';
                      final rawStatus = cases.first['status']?.toString() ?? '';
                      final statusMapping = {
                        'Open': 'نشطة',
                        'Closed': 'مغلقة',
                        'Pending': 'قيد الانتظار',
                      };
                      return statusMapping[rawStatus] ?? rawStatus;
                    })(),
                    style: TextStyle(color: Colors.white, fontSize: 11.sp),
                  ),
                ),
              ),
              SizedBox(height: 16.h),
              Container(
                padding: EdgeInsets.all(12.r),
                decoration: BoxDecoration(
                  color: const Color(0xFFF9FAFB),
                  borderRadius: BorderRadius.circular(12.r),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      flex: 1,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'قرار الحضانة:',
                            style: TextStyle(
                              color: const Color(0xFF6B7280),
                              fontSize: 11.sp,
                            ),
                          ),
                          SizedBox(height: 4.h),
                          Text(
                            'عدد الأطفال:',
                            style: TextStyle(
                              color: const Color(0xFF6B7280),
                              fontSize: 11.sp,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            () {
                              final parents = _familyData?['parents'] as List?;
                              final custodyParent = parents?.firstWhere(
                                (p) => p['custody'] == true,
                                orElse: () => null,
                              );
                              if (custodyParent != null) {
                                return custodyParent['name']?.toString() ??
                                    custodyParent['fullName']?.toString() ??
                                    '';
                              }
                              return (_familyData?['mother']
                                          as Map<String, dynamic>?)?['fullName']
                                      ?.toString() ??
                                  'غير محدد';
                            }(),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 11.sp,
                            ),
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                          SizedBox(height: 4.h),
                          Text(
                            '${(_familyData?['children'] as List?)?.length ?? 0} أطفال',
                            style: TextStyle(
                              color: Colors.black,
                              fontSize: 12.sp,
                            ),
                          ),
                        ],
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

  Widget _buildVisitCard(BuildContext context) {
    final visit = _visitations.isNotEmpty ? _visitations.first : null;

    String visitDay = 'لا توجد زيارات قادمة';
    String visitDate = '';
    String visitTime = '';

    if (visit != null) {
      try {
        final startAt = DateTime.parse(visit['startAt'].toString());
        const dayNames = [
          'الإثنين',
          'الثلاثاء',
          'الأربعاء',
          'الخميس',
          'الجمعة',
          'السبت',
          'الأحد',
        ];
        visitDay = dayNames[startAt.weekday - 1];
        visitDate =
            '${startAt.year}/${startAt.month.toString().padLeft(2, '0')}/${startAt.day.toString().padLeft(2, '0')}';
        final hour = startAt.hour;
        final minute = startAt.minute.toString().padLeft(2, '0');
        final period = hour == 0 || hour < 12 ? 'صباحاً' : 'مساءً';
        final displayHour = hour == 0
            ? 12
            : hour <= 12
            ? hour
            : hour - 12;
        visitTime = '$displayHour:$minute $period';
      } catch (_) {}
    }

    return Card(
      elevation: 2,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) =>
                  VisitsScreen(userRole: _currentRole ?? widget.userRole),
            ),
          ).then((_) => _fetchData());
        },
        borderRadius: BorderRadius.circular(16.r),
        child: Padding(
          padding: EdgeInsets.all(16.0.r),
          child: Row(
            children: [
              Container(
                padding: EdgeInsets.all(12.r),
                decoration: BoxDecoration(
                  color: Colors.green[50],
                  borderRadius: BorderRadius.circular(30.r),
                ),
                child: SvgPicture.asset(
                  'assets/icons/uil--calender.svg',
                  colorFilter: const ColorFilter.mode(
                    Color(0xFF166534),
                    BlendMode.srcIn,
                  ),
                ),
              ),
              SizedBox(width: 16.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'أقرب زيارة',
                      style: TextStyle(
                        color: const Color(0xFF6B7280),
                        fontSize: 12.sp,
                      ),
                    ),
                    SizedBox(height: 4.h),
                    Text(
                      visit != null ? '$visitDay  $visitTime' : visitDay,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16.sp,
                      ),
                    ),
                    if (visit != null) ...[
                      SizedBox(height: 2.h),
                      Text(
                        visitDate,
                        style: TextStyle(
                          color: const Color(0xFF6B7280),
                          fontSize: 12.sp,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(width: 16.w),
              Icon(
                Icons.arrow_back_ios,
                size: 16.r,
                color: const Color(0xFF6B7280),
                textDirection: TextDirection.ltr,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAlimonyCard(BuildContext context) {
    PaymentDue? targetPayment;
    if (_paymentsDue.isNotEmpty) {
      final today = DateTime(
        DateTime.now().year,
        DateTime.now().month,
        DateTime.now().day,
      );
      // نفس منطق صفحة النفقات: أقرب دفعة Pending من تاريخ اليوم فأكثر
      final pendingFromToday = _paymentsDue.where((p) {
        if (p.status?.toLowerCase() != 'pending') return false;
        final dueDate = DateTime.tryParse(p.dueDate);
        if (dueDate == null) return false;
        final dueDateOnly = DateTime(dueDate.year, dueDate.month, dueDate.day);
        return !dueDateOnly.isBefore(today);
      }).toList()..sort((a, b) => a.dueDate.compareTo(b.dueDate));
      if (pendingFromToday.isNotEmpty) {
        targetPayment = pendingFromToday.first;
      }
    }

    final amountText = targetPayment != null
        ? '${targetPayment.amount} ج.م مستحقة'
        : '${_alimonyDetails?.amount ?? 0} ج.م مستحقة';

    String dueDateText = 'لا يوجد دفعات قادمة';
    if (targetPayment != null) {
      try {
        final dueDate = DateTime.parse(targetPayment.dueDate);
        dueDateText =
            'تستحق في ${dueDate.year}-${dueDate.month.toString().padLeft(2, '0')}-${dueDate.day.toString().padLeft(2, '0')}';
      } catch (_) {
        dueDateText = 'تستحق في ${targetPayment.dueDate}';
      }
    }

    return InkWell(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) =>
                AlimonyScreen(userRole: _currentRole ?? widget.userRole),
          ),
        ).then((_) => _fetchData());
      },
      child: Card(
        elevation: 2,
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16.r),
          side: const BorderSide(color: Color(0xFFF0B100), width: 1),
        ),
        child: Padding(
          padding: EdgeInsets.all(16.0.r),
          child: Row(
            children: [
              Container(
                padding: EdgeInsets.all(12.r),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0B100).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(30.r),
                ),
                child: SvgPicture.asset(
                  'assets/icons/lucide--dollar-sign.svg',
                  colorFilter: const ColorFilter.mode(
                    Color(0xFFD08700), // Custom dark yellow
                    BlendMode.srcIn,
                  ),
                ),
              ),
              SizedBox(width: 16.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'تنبيه النفقة',
                      style: TextStyle(
                        color: const Color(0xFF6B7280),
                        fontSize: 11.sp,
                      ),
                    ),
                    Text(
                      amountText,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12.sp,
                      ),
                      textDirection: TextDirection.rtl,
                    ),
                    Text(
                      dueDateText,
                      style: TextStyle(
                        color: const Color(0xFFD08700),
                        fontSize: 11.sp,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: 16.w),
              Icon(
                Icons.arrow_back_ios,
                size: 16.r,
                color: const Color(0xFF6B7280),
                textDirection: TextDirection.ltr, // Force pointing left
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChildrenSection(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'معلومات الأطفال',
              style: TextStyle(
                fontSize: 15.sp,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF1A1A2E),
              ),
            ),
            InkWell(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const SchoolReportsScreen(),
                  ),
                ).then((_) => _fetchData());
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8.0),
                child: Row(
                  children: [
                    SvgPicture.asset(
                      'assets/icons/lucide--graduation-cap.svg',
                      width: 16.r,
                      height: 16.r,
                      colorFilter: const ColorFilter.mode(
                        Color(0xFF1E3A8A),
                        BlendMode.srcIn,
                      ),
                    ),
                    SizedBox(width: 4.w),
                    Text(
                      'التقارير المدرسية',
                      style: TextStyle(
                        color: const Color(0xFF1E3A8A),
                        fontWeight: FontWeight.bold,
                        fontSize: 12.sp,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          elevation: 2,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                if (_familyData?['children'] != null)
                  ...(_familyData!['children'] as List).map((child) {
                    final index = (_familyData!['children'] as List).indexOf(
                      child,
                    );
                    final name =
                        child['fullName'] ?? child['name'] ?? 'غير محدد';
                    final age = child['age'] != null
                        ? '${child['age']} سنوات'
                        : 'غير محدد';
                    final school = child['school'] ?? child['schoolName'];
                    return Column(
                      children: [
                        _buildChildItem(name, age, school?.toString()),
                        if (index <
                            (_familyData!['children'] as List).length - 1)
                          const Divider(),
                      ],
                    );
                  })
                else
                  const Center(child: Text('لا توجد بيانات أطفال')),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildChildItem(String name, String age, String? school) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(10.r),
            decoration: BoxDecoration(
              color: const Color(0xFFE8EAF6),
              borderRadius: BorderRadius.circular(30.r),
            ),
            child: SvgPicture.asset(
              'assets/icons/lucide--users.svg',
              colorFilter: const ColorFilter.mode(
                Color(0xFF1E3A8A),
                BlendMode.srcIn,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16.sp,
                  ),
                ),
                Row(
                  children: [
                    Text(
                      age,
                      style: TextStyle(
                        color: const Color(0xFF6B7280),
                        fontSize: 12.sp,
                      ),
                    ),
                    if (school != null &&
                        school.isNotEmpty &&
                        school != 'غير مسجل') ...[
                      SizedBox(width: 8.w),
                      const Text(
                        '•',
                        style: TextStyle(color: Color(0xFF6B7280)),
                      ),
                      SizedBox(width: 8.w),
                      Flexible(
                        child: Text(
                          school,
                          style: TextStyle(
                            color: const Color(0xFF6B7280),
                            fontSize: 11.sp,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'آخر الإشعارات',
                style: TextStyle(
                  fontSize: 15.sp,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF1A1A2E),
                ),
              ),
              if (_unreadCount > 0)
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 2.h),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDC2626),
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: Text(
                    '$_unreadCount جديد',
                    style: TextStyle(color: Colors.white, fontSize: 10.sp),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(height: 16.h),
        Card(
          elevation: 2,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16.r),
          ),
          child: Padding(
            padding: EdgeInsets.all(16.0.r),
            child: Column(
              children: _notifications.isEmpty
                  ? [
                      Center(
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: 20.h),
                          child: Text(
                            'لا توجد إشعارات حالياً',
                            style: TextStyle(
                              color: const Color(0xFF6B7280),
                              fontSize: 13.sp,
                            ),
                          ),
                        ),
                      ),
                    ]
                  : List.generate(_notifications.length, (index) {
                      final notif = _notifications[index];
                      return Column(
                        children: [
                          _buildNotificationItem(
                            notif['content']?.toString() ?? '',
                            _formatNotificationTime(
                              notif['sentAt']?.toString(),
                            ),
                            const Color(0xFF1E3A8A),
                          ),
                          if (index < _notifications.length - 1)
                            const Divider(),
                        ],
                      );
                    }).expand((e) => [e]).toList(),
            ),
          ),
        ),
        SizedBox(height: 30.h),
      ],
    );
  }

  String _formatNotificationTime(String? timestamp) {
    if (timestamp == null) return '';
    final date = DateTime.tryParse(timestamp);
    if (date == null) return '';

    final now = DateTime.now();
    final diff = now.difference(date);

    if (diff.inSeconds < 60) {
      return 'الآن';
    } else if (diff.inMinutes < 60) {
      return 'منذ ${diff.inMinutes} دقيقة';
    } else if (diff.inHours < 24) {
      return 'منذ ${diff.inHours} ساعة';
    } else if (diff.inDays < 7) {
      return 'منذ ${diff.inDays} يوم';
    } else {
      return '${date.day}/${date.month}/${date.year}';
    }
  }

  Widget _buildNotificationItem(String title, String time, Color dotColor) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: 4.0.h),
            child: Icon(Icons.circle, size: 10.r, color: dotColor),
          ),
          SizedBox(width: 16.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14.sp,
                  ),
                ),
                Text(
                  time,
                  style: TextStyle(
                    color: const Color(0xFF6B7280),
                    fontSize: 12.sp,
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
