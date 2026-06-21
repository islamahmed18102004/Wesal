import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:file_picker/file_picker.dart';
import 'home_screen.dart';
import 'visits_screen.dart';
import 'school_reports_screen.dart';
import 'notifications_screen.dart';
import 'login_screen.dart';
import '../services/auth_service.dart';
import '../services/api_service.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _profileData;
  String? _nationalId;
  String? _tokenUserName;
  String? _caseNumber;
  String? _familyId;

  // ─── Complaint types enum ───────────────────────────────────────────────────
  static const Map<String, String> _complaintTypes = {
    'AlimonyIssue': 'تأخير او امتناع عن سداد النفقة',
    'VisitDelay': 'تعطيل أو تخلف عن موعد الرؤية',
    'harassment': 'التعرض لمضايقة او سوء سلوك',
  };

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  // ─── Data fetching ──────────────────────────────────────────────────────────

  Future<void> _fetchData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      _nationalId = await AuthService.getNationalId();
      _tokenUserName = await AuthService.getUserName();
      final res = await ApiService.getFamilyData();

      debugPrint('FAMILY_API_SUCCESS: ${res['success']}');
      debugPrint('FAMILY_API_DATA_TYPE: ${res['data']?.runtimeType}');
      debugPrint('FAMILY_API_DATA: ${res['data']}');

      if (res['success'] == true) {
        final data = res['data'];

        // ✅ استخراج الـ family object بشكل صح بغض النظر عن شكل الـ response
        Map<String, dynamic>? familyObj;

        if (data is List && data.isNotEmpty) {
          familyObj = data.first as Map<String, dynamic>?;
        } else if (data is Map<String, dynamic>) {
          if (data.containsKey('items') &&
              data['items'] is List &&
              (data['items'] as List).isNotEmpty) {
            familyObj = (data['items'] as List).first as Map<String, dynamic>?;
          } else {
            familyObj = data;
          }
        }

        _profileData = familyObj;

        debugPrint('PROFILE_DATA_KEYS: ${_profileData?.keys.toList()}');
        debugPrint('PROFILE_DATA: $_profileData');

        // ✅ استخراج familyId بشكل صح
        _familyId =
            _profileData?['familyId']?.toString() ??
            _profileData?['FamilyId']?.toString() ??
            _profileData?['family_id']?.toString();

        // ✅ نستخدم 'id' بس لو الـ object هو فعلاً family object
        if (_familyId == null) {
          final hasFamilyKeys =
              _profileData?.containsKey('parents') == true ||
              _profileData?.containsKey('father') == true ||
              _profileData?.containsKey('mother') == true ||
              _profileData?.containsKey('children') == true ||
              _profileData?.containsKey('courtCases') == true;

          if (hasFamilyKeys) {
            _familyId = _profileData?['id']?.toString();
          }
        }

        debugPrint('FAMILY_ID_RESOLVED: $_familyId');

        if (_familyId == null) {
          debugPrint(
            'WARNING: _familyId is null! Profile keys: ${_profileData?.keys.toList()}',
          );
        }

        // جلب رقم القضية
        if (_familyId != null) {
          final casesRes = await ApiService.listCourtCasesByFamily(_familyId!);
          if (casesRes['success'] == true) {
            final items = casesRes['data']?['items'] as List?;
            if (items != null && items.isNotEmpty) {
              final firstCase = items.first as Map<String, dynamic>;
              _caseNumber = firstCase['caseNumber']?.toString();
            }
          }
        }

        _isLoading = false;
      } else {
        _errorMessage = res['message'] ?? 'حدث خطأ في جلب البيانات';
        _isLoading = false;
      }
    } catch (e) {
      _errorMessage = 'خطأ في جلب البيانات: $e';
      _isLoading = false;
    }

    if (mounted) setState(() {});
  }

  // ─── Helpers ────────────────────────────────────────────────────────────────

  Map<String, dynamic>? _findCurrentParent() {
    final parentsList = _profileData?['parents'] as List?;
    final nidTrimmed = _nationalId?.trim();

    if (parentsList != null) {
      for (var p in parentsList) {
        if (p is Map<String, dynamic> &&
            p['nationalId']?.toString().trim() == nidTrimmed) {
          return p;
        }
      }
    }

    final father = _profileData?['father'] as Map<String, dynamic>?;
    if (father != null &&
        father['nationalId']?.toString().trim() == nidTrimmed) {
      return father;
    }

    final mother = _profileData?['mother'] as Map<String, dynamic>?;
    if (mother != null &&
        mother['nationalId']?.toString().trim() == nidTrimmed) {
      return mother;
    }

    return (parentsList != null && parentsList.isNotEmpty)
        ? parentsList.first as Map<String, dynamic>?
        : (father ?? mother);
  }

  bool _checkFamilyId(BuildContext context) {
    if (_familyId == null || _familyId!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'لم يتم العثور على بيانات الأسرة، يرجى المحاولة لاحقاً',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return false;
    }
    return true;
  }

  // ─── Build ───────────────────────────────────────────────────────────────────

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
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: 600.w),
                    child: Padding(
                      padding: EdgeInsets.all(16.0.r),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildProfileCard(),
                          SizedBox(height: 16.h),
                          _buildInfoCard(context),
                          SizedBox(height: 16.h),
                          _buildActions(context),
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
        currentIndex: 0,
        onTap: (index) {
          if (index == 1) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (context) => const NotificationsScreen(),
              ),
            );
          } else if (index == 2) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (context) => const SchoolReportsScreen(),
              ),
            );
          } else if (index == 3) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const VisitsScreen()),
            );
          } else if (index == 4) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const HomeScreen()),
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

  // ─── Header ──────────────────────────────────────────────────────────────────

  Widget _buildHeader(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF1E3A8A), Color(0xFF1E40AF)],
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(30),
          bottomRight: Radius.circular(30),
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
                mainAxisSize: MainAxisSize.min,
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
                              color: Colors.white,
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
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      'الحساب الشخصي',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20.sp,
                        fontWeight: FontWeight.bold,
                      ),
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

  // ─── Profile Card ─────────────────────────────────────────────────────────────

  Widget _buildProfileCard() {
    final parent = _findCurrentParent();
    final name = _tokenUserName ?? parent?['fullName'] ?? parent?['name'] ?? '';
    final role = parent?['role'] ?? 'ولي أمر';
    final caseNum = _caseNumber ?? '';

    return Container(
      padding: EdgeInsets.all(24.r),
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
      child: Column(
        children: [
          Container(
            width: 80.r,
            height: 80.r,
            decoration: const BoxDecoration(
              color: Color(0xFFE8EAF6),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: SizedBox(
                width: 40.r,
                height: 40.r,
                child: SvgPicture.asset(
                  'assets/icons/line-md--account-small.svg',
                  colorFilter: const ColorFilter.mode(
                    Color(0xFF1E3A8A),
                    BlendMode.srcIn,
                  ),
                ),
              ),
            ),
          ),
          SizedBox(height: 16.h),
          Text(
            name,
            style: TextStyle(
              fontSize: 18.sp,
              fontWeight: FontWeight.normal,
              color: const Color(0xFF1A1A2E),
            ),
          ),
          SizedBox(height: 8.h),
          Text(
            role,
            style: TextStyle(fontSize: 14.sp, color: const Color(0xFF6B7280)),
          ),
          SizedBox(height: 16.h),
          Text(
            'رقم القضية: $caseNum',
            style: TextStyle(fontSize: 14.sp, color: const Color(0xFF6B7280)),
          ),
        ],
      ),
    );
  }

  // ─── Info Card ───────────────────────────────────────────────────────────────

  Widget _buildInfoCard(BuildContext context) {
    final parent = _findCurrentParent();
    final nid =
        parent?['nationalId']?.toString() ??
        parent?['national_id']?.toString() ??
        parent?['idNumber']?.toString() ??
        '';
    final phone =
        parent?['phone']?.toString() ??
        parent?['phoneNumber']?.toString() ??
        parent?['mobileNumber']?.toString() ??
        parent?['mobile']?.toString() ??
        '';
    final email = parent?['email']?.toString() ?? '';
    final address = parent?['address']?.toString() ?? '';

    return Container(
      padding: EdgeInsets.all(16.r),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'المعلومات الشخصية',
            style: TextStyle(
              fontSize: 16.sp,
              fontWeight: FontWeight.normal,
              color: const Color(0xFF1A1A2E),
            ),
          ),
          SizedBox(height: 24.h),
          _buildInfoItem(
            'الرقم القومي',
            nid,
            'assets/icons/line-md--account-small.svg',
          ),
          Divider(height: 32.h),
          _buildInfoItem('رقم الجوال', phone, 'assets/icons/prime--phone.svg'),
          Divider(height: 32.h),
          _buildInfoItem(
            'البريد الإلكتروني',
            email,
            'assets/icons/lucide--mail.svg',
          ),
          Divider(height: 32.h),
          _buildInfoItem('العنوان', address, 'assets/icons/mi--location.svg'),
        ],
      ),
    );
  }

  Widget _buildInfoItem(String title, String value, String iconPath) {
    return Row(
      children: [
        SizedBox(
          width: 20.r,
          height: 20.r,
          child: SvgPicture.asset(
            iconPath,
            colorFilter: const ColorFilter.mode(
              Color(0xFF6B7280),
              BlendMode.srcIn,
            ),
          ),
        ),
        SizedBox(width: 12.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 12.sp,
                  color: const Color(0xFF6B7280),
                ),
              ),
              SizedBox(height: 4.h),
              Text(
                value.isEmpty ? '—' : value,
                style: TextStyle(
                  fontSize: 14.sp,
                  fontWeight: FontWeight.normal,
                  color: const Color(0xFF1A1A2E),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ─── Actions ──────────────────────────────────────────────────────────────────

  Widget _buildActions(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: () => _showComplaintDialog(context),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFF97316),
              side: const BorderSide(color: Color(0xFFF97316)),
              padding: EdgeInsets.symmetric(vertical: 8.h),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12.r),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.messenger_outline,
                  size: 18.r,
                  color: const Color(0xFFF97316),
                ),
                SizedBox(width: 8.w),
                Text('تقديم شكوى', style: TextStyle(fontSize: 14.sp)),
              ],
            ),
          ),
        ),
        SizedBox(height: 16.h),
        Container(
          padding: EdgeInsets.all(12.r),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(12.r),
            border: Border.all(color: Colors.black.withValues(alpha: 0.1)),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 24.r,
                height: 24.r,
                child: SvgPicture.asset(
                  'assets/icons/lucide--shield.svg',
                  colorFilter: const ColorFilter.mode(
                    Color(0xFF1E3A8A),
                    BlendMode.srcIn,
                  ),
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'نظام آمن ومشفر',
                      style: TextStyle(
                        fontSize: 14.sp,
                        fontWeight: FontWeight.normal,
                        color: const Color(0xFF1A1A2E),
                      ),
                    ),
                    Text(
                      'جميع بياناتك محمية وفقاً لمعايير الأمن السيبراني المصرية',
                      style: TextStyle(
                        fontSize: 11.sp,
                        color: const Color(0xFF6B7280),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: 16.h),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: () async {
              await AuthService.logout();
              if (context.mounted) {
                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (context) => const LoginScreen()),
                  (route) => false,
                );
              }
            },
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFDC2626),
              side: const BorderSide(color: Color(0xFFDC2626)),
              padding: EdgeInsets.symmetric(vertical: 8.h),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12.r),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.logout, size: 18.r),
                SizedBox(width: 8.w),
                Text('تسجيل الخروج', style: TextStyle(fontSize: 14.sp)),
              ],
            ),
          ),
        ),
        SizedBox(height: 16.h),
        Text(
          'نظام وصال - الإصدار 1.0.0',
          style: TextStyle(fontSize: 12.sp, color: const Color(0xFF9CA3AF)),
        ),
        SizedBox(height: 8.h),
      ],
    );
  }

  // ─── Complaint Dialog ─────────────────────────────────────────────────────────

  void _showComplaintDialog(BuildContext context) {
    if (!_checkFamilyId(context)) return;

    showDialog(
      context: context,
      builder: (context) {
        final TextEditingController complaintController =
            TextEditingController();
        String? selectedType;
        bool isLoading = false;
        String? pickedFileName;
        String? pickedFilePath;

        return StatefulBuilder(
          builder: (context, setState) {
            final bool canSubmit =
                complaintController.text.trim().isNotEmpty &&
                selectedType != null &&
                !isLoading;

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
                      // Header
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 16.w,
                          vertical: 16.h,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF54900),
                          borderRadius: BorderRadius.only(
                            topLeft: Radius.circular(16.r),
                            topRight: Radius.circular(16.r),
                          ),
                        ),
                        child: Row(
                          children: [
                            Text(
                              'تقديم شكوى',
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
                            // ✅ Dropdown بدل TextField للـ type
                            Text(
                              'نوع الشكوى',
                              style: TextStyle(
                                fontSize: 14.sp,
                                color: const Color(0xFF6B7280),
                              ),
                            ),
                            SizedBox(height: 12.h),
                            Container(
                              padding: EdgeInsets.symmetric(horizontal: 16.w),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12.r),
                                border: Border.all(
                                  color: selectedType != null
                                      ? const Color(0xFF1E3A8A)
                                      : const Color(0xFFE5E7EB),
                                ),
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: selectedType,
                                  isExpanded: true,
                                  hint: Text(
                                    'اختر نوع الشكوى',
                                    style: TextStyle(
                                      fontSize: 14.sp,
                                      color: const Color(0xFF6B7280),
                                    ),
                                  ),
                                  items: _complaintTypes.entries.map((entry) {
                                    return DropdownMenuItem<String>(
                                      value: entry.key,
                                      child: Text(
                                        entry.value,
                                        style: TextStyle(fontSize: 14.sp),
                                      ),
                                    );
                                  }).toList(),
                                  onChanged: (val) =>
                                      setState(() => selectedType = val),
                                ),
                              ),
                            ),

                            SizedBox(height: 20.h),

                            Text(
                              'تفاصيل الشكوى',
                              style: TextStyle(
                                fontSize: 14.sp,
                                color: const Color(0xFF6B7280),
                              ),
                            ),
                            SizedBox(height: 12.h),
                            Container(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12.r),
                                border: Border.all(
                                  color: const Color(0xFFE5E7EB),
                                ),
                              ),
                              child: TextField(
                                controller: complaintController,
                                maxLines: 5,
                                style: TextStyle(fontSize: 14.sp),
                                decoration: InputDecoration(
                                  hintText: 'يرجى كتابة تفاصيل الشكوى بوضوح...',
                                  hintStyle: TextStyle(
                                    fontSize: 14.sp,
                                    color: const Color(0xFF6B7280),
                                  ),
                                  contentPadding: EdgeInsets.all(16.r),
                                  border: InputBorder.none,
                                ),
                                onChanged: (_) => setState(() {}),
                              ),
                            ),

                            SizedBox(height: 20.h),

                            Text(
                              'إرفاق ملف (اختياري)',
                              style: TextStyle(
                                fontSize: 14.sp,
                                color: const Color(0xFF6B7280),
                              ),
                            ),
                            SizedBox(height: 12.h),

                            GestureDetector(
                              onTap: () async {
                                final result = await FilePicker.platform
                                    .pickFiles(
                                      type: FileType.custom,
                                      allowedExtensions: [
                                        'pdf',
                                        'doc',
                                        'docx',
                                        'jpg',
                                        'jpeg',
                                        'png',
                                      ],
                                    );
                                if (result != null &&
                                    result.files.single.path != null) {
                                  setState(() {
                                    pickedFileName = result.files.single.name;
                                    pickedFilePath = result.files.single.path;
                                  });
                                }
                              },
                              child: Container(
                                padding: EdgeInsets.symmetric(
                                  vertical: 14.h,
                                  horizontal: 16.w,
                                ),
                                decoration: BoxDecoration(
                                  color: pickedFileName != null
                                      ? const Color(0xFFF0FDF4)
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(12.r),
                                  border: Border.all(
                                    color: pickedFileName != null
                                        ? const Color(0xFF00A63E)
                                        : const Color(0xFFE5E7EB),
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      pickedFileName != null
                                          ? Icons.check_circle_outline
                                          : Icons.file_upload_outlined,
                                      color: pickedFileName != null
                                          ? const Color(0xFF00A63E)
                                          : const Color(0xFF6B7280),
                                      size: 20.r,
                                    ),
                                    SizedBox(width: 8.w),
                                    Flexible(
                                      child: Text(
                                        pickedFileName ?? 'اختر ملف للرفع',
                                        style: TextStyle(
                                          fontSize: 13.sp,
                                          color: pickedFileName != null
                                              ? const Color(0xFF00A63E)
                                              : const Color(0xFF6B7280),
                                          fontWeight: pickedFileName != null
                                              ? FontWeight.w600
                                              : FontWeight.normal,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (pickedFileName != null) ...[
                                      SizedBox(width: 8.w),
                                      GestureDetector(
                                        onTap: () => setState(() {
                                          pickedFileName = null;
                                          pickedFilePath = null;
                                        }),
                                        child: Icon(
                                          Icons.close,
                                          size: 16.r,
                                          color: const Color(0xFF6B7280),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            SizedBox(height: 6.h),
                            Text(
                              'الملفات المدعومة: PDF, DOC, DOCX, JPG, PNG (حتى 5 ميجابايت)',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 10.sp,
                                color: const Color(0xFF6B7280),
                              ),
                            ),

                            SizedBox(height: 16.h),

                            Container(
                              padding: EdgeInsets.all(12.r),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF5F5F5),
                                borderRadius: BorderRadius.circular(8.r),
                              ),
                              child: Text(
                                'سيتم مراجعة شكواك من قبل إدارة المحكمة والرد عليك خلال 72 ساعة',
                                style: TextStyle(
                                  fontSize: 12.sp,
                                  color: const Color(0xFF6B7280),
                                ),
                              ),
                            ),

                            SizedBox(height: 24.h),

                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton(
                                    onPressed: canSubmit
                                        ? () async {
                                            setState(() => isLoading = true);

                                            final result =
                                                await ApiService.createComplaint(
                                                  familyId: _familyId!,
                                                  type: selectedType!,
                                                  description:
                                                      complaintController.text
                                                          .trim(),
                                                  filePath: pickedFilePath,
                                                );

                                            setState(() => isLoading = false);

                                            if (result['success'] == true) {
                                              if (context.mounted) {
                                                Navigator.pop(context);
                                                ScaffoldMessenger.of(
                                                  context,
                                                ).showSnackBar(
                                                  const SnackBar(
                                                    content: Text(
                                                      'تم إرسال الشكوى بنجاح',
                                                    ),
                                                    backgroundColor:
                                                        Colors.green,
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
                                                          'فشل في إرسال الشكوى',
                                                    ),
                                                    backgroundColor: Colors.red,
                                                  ),
                                                );
                                              }
                                            }
                                          }
                                        : null,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFF54900),
                                      foregroundColor: Colors.white,
                                      padding: EdgeInsets.symmetric(
                                        vertical: 8.h,
                                      ),
                                      minimumSize: Size(double.infinity, 35.h),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                          10.r,
                                        ),
                                      ),
                                      elevation: 0,
                                      disabledBackgroundColor: const Color(
                                        0xFFF54900,
                                      ).withValues(alpha: 0.3),
                                    ),
                                    child: isLoading
                                        ? SizedBox(
                                            width: 18.r,
                                            height: 18.r,
                                            child:
                                                const CircularProgressIndicator(
                                                  color: Colors.white,
                                                  strokeWidth: 2,
                                                ),
                                          )
                                        : Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Icon(
                                                Icons.send_sharp,
                                                size: 18.r,
                                                color: Colors.white,
                                              ),
                                              SizedBox(width: 8.w),
                                              Flexible(
                                                child: Text(
                                                  'إرسال الشكوى',
                                                  style: TextStyle(
                                                    fontSize: 14.sp,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                  overflow:
                                                      TextOverflow.ellipsis,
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
                                        vertical: 8.h,
                                      ),
                                      minimumSize: Size(double.infinity, 35.h),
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
                                        Icon(Icons.close, size: 18.r),
                                        SizedBox(width: 8.w),
                                        Text(
                                          'إلغاء',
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
