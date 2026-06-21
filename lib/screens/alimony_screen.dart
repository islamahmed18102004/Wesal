import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'alimony_history_screen.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../models/alimony_models.dart';
import '../stripe_payment.dart/payment_manager.dart';

class AlimonyScreen extends StatefulWidget {
  final String userRole; // 'father' or 'mother'

  const AlimonyScreen({super.key, required this.userRole});

  @override
  State<AlimonyScreen> createState() => _AlimonyScreenState();
}

class _AlimonyScreenState extends State<AlimonyScreen>
    with WidgetsBindingObserver {
  bool _isLoading = true;
  Alimony? _alimonyDetails;
  List<PaymentDue> _paymentsDue = [];
  Map<String, dynamic>? _familyData;
  String? _currentRole;

  /// يتتبع هل الـ app راح للـ background (مثلاً لما بيفتح Stripe Checkout)
  bool _wentToBackground = false;

  bool get isFather => (_currentRole ?? widget.userRole) == 'father';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _fetchData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// بيتفعّل لما الـ lifecycle يتغير.
  /// بيعمل refresh لما المستخدم يرجع من متصفح Stripe Checkout.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _wentToBackground = true;
    } else if (state == AppLifecycleState.resumed && _wentToBackground) {
      _wentToBackground = false;
      _fetchData();
    }
  }

  Future<void> _fetchData() async {
    setState(() => _isLoading = true);

    try {
      // ── Step 1: Family ──────────────────────────────────────────────────
      final familyRes = await ApiService.getFamilyData();
      debugPrint(
        'STEP1 getFamilyData success=${familyRes['success']} data=${familyRes['data']}',
      );
      if (!familyRes['success']) {
        debugPrint('STEP1 FAIL: ${familyRes['message']}');
        return;
      }

      final rawData = familyRes['data'];
      if (rawData is List && rawData.isNotEmpty) {
        _familyData = rawData.first as Map<String, dynamic>;
      } else if (rawData is Map<String, dynamic>) {
        _familyData = rawData;
      } else {
        debugPrint('STEP1 FAIL: unexpected data type ${rawData.runtimeType}');
        return;
      }

      // FamilyResponse.familyId هو الاسم الصح حسب الـ Swagger
      final familyId =
          _familyData!['familyId']?.toString() ??
          _familyData!['id']?.toString();
      debugPrint('STEP1 familyId=$familyId');

      if (familyId == null || familyId.isEmpty) {
        debugPrint('STEP1 FAIL: no familyId found');
        return;
      }

      // ── Step 2: Court Cases ────────────────────────────────────────────
      String? courtCaseId;
      final casesRes = await ApiService.listCourtCasesByFamily(familyId);
      debugPrint('STEP2 listCourtCasesByFamily success=${casesRes['success']}');
      if (casesRes['success']) {
        final items = casesRes['data']?['items'] as List?;
        debugPrint('STEP2 items count=${items?.length}');
        if (items != null && items.isNotEmpty) {
          final first = items.first as Map<String, dynamic>;
          courtCaseId = first['id']?.toString();
          debugPrint('STEP2 courtCaseId=$courtCaseId');
        }
      }

      // ── Step 3: Alimony Schedule ───────────────────────────────────────
      // GET /api/court-cases/{courtCaseId}/alimony-schedule
      // AlimonyScheduleResponse: { id, amount, frequency, startDate, ... }
      String? alimonyScheduleId;
      if (courtCaseId != null) {
        final scheduleRes = await ApiService.getAlimonyScheduleByCourtCase(
          courtCaseId,
        );
        debugPrint(
          'STEP3 getAlimonySchedule success=${scheduleRes['success']} data=${scheduleRes['data']}',
        );
        if (scheduleRes['success'] && scheduleRes['data'] != null) {
          final raw = scheduleRes['data'];
          if (raw is Map<String, dynamic>) {
            _alimonyDetails = Alimony.fromJson(raw);
            alimonyScheduleId = raw['id']?.toString();
          } else if (raw is List && raw.isNotEmpty) {
            final first = raw.first as Map<String, dynamic>;
            _alimonyDetails = Alimony.fromJson(first);
            alimonyScheduleId = first['id']?.toString();
          }
          debugPrint(
            'STEP3 scheduleId=$alimonyScheduleId amount=${_alimonyDetails?.amount} freq=${_alimonyDetails?.frequency}',
          );
          if (mounted) setState(() {});
        } else {
          debugPrint('STEP3: no alimony schedule (404 or null) — valid state');
        }
      }

      // ── Step 4: Alimony Dues ───────────────────────────────────────────
      // GET /api/alimony-schedules/{alimonyScheduleId}/alimony-dues
      // AlimonyDueResponse: { id, alimonyScheduleId, amount, dueDate, status, paidAt, billingMonth }
      if (alimonyScheduleId != null && alimonyScheduleId.isNotEmpty) {
        final duesRes = await ApiService.listAlimonyDues(alimonyScheduleId);
        debugPrint('STEP4 listAlimonyDues success=${duesRes['success']}');
        if (duesRes['success']) {
          final pData = duesRes['data'];
          if (pData is Map<String, dynamic> && pData.containsKey('items')) {
            _paymentsDue = PagedResponse.fromJson(
              pData,
              (i) => PaymentDue.fromJson(i),
            ).items;
          } else if (pData is List) {
            _paymentsDue = pData
                .map((i) => PaymentDue.fromJson(i as Map<String, dynamic>))
                .toList();
          }
          debugPrint('STEP4 alimonyDues count=${_paymentsDue.length}');
        }
      }

      // ── Role Detection ─────────────────────────────────────────────────
      String detectedRole = widget.userRole.toLowerCase();
      try {
        final storedRole = (await AuthService.getUserRole()).toLowerCase();
        if (storedRole == 'mother' || storedRole == 'father') {
          detectedRole = storedRole;
        }
        final myNid = (await AuthService.getNationalId())?.trim();
        if (myNid != null && _familyData != null) {
          final father = _familyData!['father'] as Map<String, dynamic>?;
          final mother = _familyData!['mother'] as Map<String, dynamic>?;
          if (father?['nationalId']?.toString().trim() == myNid) {
            detectedRole = 'father';
          } else if (mother?['nationalId']?.toString().trim() == myNid) {
            detectedRole = 'mother';
          }
        }
      } catch (e) {
        debugPrint('Role detect error: $e');
      }

      setState(() => _currentRole = detectedRole);
    } catch (e, st) {
      debugPrint('FETCHDATA ERROR: $e\n$st');
    } finally {
      if (mounted) setState(() => _isLoading = false);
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
      backgroundColor: Colors.white,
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
                      padding: EdgeInsets.all(16.r),
                      child: Column(
                        children: [
                          _buildAlimonyDetailsCard(),
                          SizedBox(height: 16.h),
                          if (_alimonyDetails == null && _paymentsDue.isEmpty)
                            Padding(
                              padding: EdgeInsets.symmetric(vertical: 40.h),
                              child: const Center(
                                child: Text(
                                  'لا يوجد بيانات للنفقات حالياً',
                                  style: TextStyle(
                                    color: Color(0xFF6B7280),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            )
                          else ...[
                            if (isFather) ...[
                              _buildUnpaidWarningCard(),
                              SizedBox(height: 16.h),
                              _buildUpcomingAlimonyCard(),
                              SizedBox(height: 16.h),
                              _buildPaymentHistoryHeader(context),
                              SizedBox(height: 12.h),
                              // عرض آخر 3 دفعات مدفوعة فعلاً
                              Builder(
                                builder: (context) {
                                  final paidList = _paymentsDue
                                      .where((p) => p.isPaid)
                                      .toList();
                                  paidList.sort(
                                    (a, b) => (b.paidAt ?? b.dueDate).compareTo(
                                      a.paidAt ?? a.dueDate,
                                    ),
                                  );
                                  if (paidList.isEmpty) {
                                    return const Center(
                                      child: Text('لا يوجد سجل مدفوعات حالياً'),
                                    );
                                  }
                                  return Column(
                                    children: paidList.take(3).map((payment) {
                                      final dateFmt = _formatDate(
                                        payment.paidAt ?? payment.dueDate,
                                      );
                                      return _buildPaymentHistoryItem(
                                        month: payment.billingMonth ?? '',
                                        date: dateFmt,
                                        amount:
                                            '${payment.amount.toStringAsFixed(0)} ج.م',
                                        status: 'مدفوع',
                                        isSuccess: true,
                                      );
                                    }).toList(),
                                  );
                                },
                              ),
                            ] else ...[
                              _buildNotificationsCard(),
                              SizedBox(height: 16.h),
                              _buildMotherWithdrawSection(context),
                              if (_paymentsDue.any(
                                (p) => p.status?.toLowerCase() == 'overdue',
                              )) ...[
                                SizedBox(height: 16.h),
                                _buildUnpaidWarningCard(),
                              ],
                            ],
                          ],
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
    );
  }

  // ── Helpers ──────────────────────────────────────────────────────────────

  String _formatDate(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return '';
    try {
      final date = DateTime.parse(dateStr);
      return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    } catch (_) {
      return dateStr;
    }
  }

  String _formatAmount(double amount) {
    return amount
        .toStringAsFixed(0)
        .replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (m) => '${m[1]},',
        );
  }

  // ── Widgets ───────────────────────────────────────────────────────────────

  Widget _buildHeader(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF1E3A8A), Color(0xFF1E40AF)],
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(32.r),
          bottomRight: Radius.circular(32.r),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.15),
            blurRadius: 12.r,
            offset: Offset(0, 4.h),
          ),
        ],
      ),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 600.w),
          child: Padding(
            padding: EdgeInsets.only(left: 24.r, right: 24.r, bottom: 4.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: InkWell(
                    onTap: () => Navigator.pop(context),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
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
                            color: Colors.white.withOpacity(0.8),
                            fontSize: 12.sp,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: 8.h),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    'النفقة',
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
    );
  }

  Widget _buildNotificationsCard() {
    // أول دفعة pending هي القادمة
    final nextPayment =
        _paymentsDue.where((p) => p.status?.toLowerCase() == 'pending').toList()
          ..sort((a, b) => a.dueDate.compareTo(b.dueDate));

    final next = nextPayment.isNotEmpty ? nextPayment.first : null;

    // آخر دفعة مدفوعة
    final lastPaid = _paymentsDue.where((p) => p.isPaid).toList();

    final lastPaidPayment = lastPaid.isNotEmpty ? lastPaid.last : null;

    if (next == null && lastPaidPayment == null) {
      return Container(
        padding: EdgeInsets.all(16.r),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(color: const Color(0xFFE5E7EB)),
        ),
        child: const Center(child: Text('لا يوجد إشعارات حالياً')),
      );
    }

    return Container(
      padding: EdgeInsets.all(16.r),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: const Color(0xFFDBEAFE)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(8.r),
                decoration: const BoxDecoration(
                  color: Color(0xFF3B82F6),
                  shape: BoxShape.circle,
                ),
                child: SvgPicture.asset(
                  'assets/icons/lucide--bell.svg',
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
                      'إشعارات النفقة',
                      style: TextStyle(
                        color: const Color(0xFF1E3A8A),
                        fontSize: 14.sp,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'آخر التحديثات والمواعيد',
                      style: TextStyle(
                        color: const Color(0xFF3B82F6),
                        fontSize: 11.sp,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: 16.h),
          if (next != null)
            _buildNotificationStatusItem(
              title: 'النفقة القادمة مستحقة قريباً',
              amount: '${_formatAmount(next.amount)} ج.م',
              icon: FontAwesomeIcons.clock,
              color: const Color(0xFFD08700),
              bgColor: const Color(0xFFFFFBEB),
            ),
          if (next != null && lastPaidPayment != null) SizedBox(height: 12.h),
          if (lastPaidPayment != null)
            _buildNotificationStatusItem(
              title: 'تم استلام النفقة',
              amount: '${_formatAmount(lastPaidPayment.amount)} ج.م',
              status: 'مستلمة',
              icon: FontAwesomeIcons.circleCheck,
              color: const Color(0xFF166534),
              bgColor: const Color(0xFFF0FDF4),
            ),
        ],
      ),
    );
  }

  Widget _buildNotificationStatusItem({
    required String title,
    required String amount,
    String? status,
    required IconData icon,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      padding: EdgeInsets.all(12.r),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12.r),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 16.r),
          SizedBox(width: 8.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: color,
                    fontSize: 12.sp,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  amount,
                  style: TextStyle(color: color, fontSize: 11.sp),
                ),
              ],
            ),
          ),
          if (status != null)
            Container(
              padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 2.h),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(20.r),
              ),
              child: Text(
                status,
                style: TextStyle(color: Colors.white, fontSize: 10.sp),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildUnpaidWarningCard() {
    // overdue = status == 'overdue' (case-insensitive)
    final overduePayments = _paymentsDue.where((p) {
      return p.status?.toLowerCase() == 'overdue';
    }).toList();

    if (overduePayments.isEmpty) return const SizedBox.shrink();

    final totalOverdue = overduePayments.fold(0.0, (sum, p) => sum + p.amount);
    final totalOverdueStr = _formatAmount(totalOverdue);

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: const Color(0xFFFFC9C9)),
      ),
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.all(16.r),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'نفقات غير مدفوعة',
                        style: TextStyle(
                          color: const Color(0xFF991B1B),
                          fontSize: 14.sp,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'لديك ${overduePayments.length} أشهر متأخرة',
                        style: TextStyle(
                          color: const Color(0xFFEF4444),
                          fontSize: 12.sp,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: EdgeInsets.all(10.r),
                  decoration: const BoxDecoration(
                    color: Color(0xFFFB2C36),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.error_outline,
                    color: Colors.white,
                    size: 24.r,
                  ),
                ),
              ],
            ),
          ),
          Container(
            margin: EdgeInsets.symmetric(horizontal: 16.w),
            padding: EdgeInsets.all(16.r),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12.r),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '$totalOverdueStr ج.م',
                      style: TextStyle(
                        color: const Color(0xFFEF4444),
                        fontSize: 18.sp,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'إجمالي المتأخرات:',
                      style: TextStyle(
                        color: const Color(0xFF9CA3AF),
                        fontSize: 12.sp,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 12.h),
                ...overduePayments.take(3).map((p) {
                  return _buildLateMonthRow(
                    p,
                    _formatDate(p.dueDate),
                    '${p.amount.toStringAsFixed(0)} ج.م',
                  );
                }),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.all(16.r),
            child: Container(
              padding: EdgeInsets.all(12.r),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF9C3),
                borderRadius: BorderRadius.circular(10.r),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline,
                    color: const Color(0xFF92400E),
                    size: 18.r,
                  ),
                  SizedBox(width: 8.w),
                  Expanded(
                    child: Text(
                      'لدفع المتأخرات، يرجى التواصل مع الجهة المختصة أو المحكمة لإعادة جدولة الدفعات.',
                      style: TextStyle(
                        color: const Color(0xFF92400E),
                        fontSize: 12.sp,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLateMonthRow(PaymentDue p, String month, String amount) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 6.h),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Text(
                amount,
                style: TextStyle(
                  color: const Color(0xFFEF4444),
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w500,
                ),
              ),
              SizedBox(width: 12.w),
              Text(
                month,
                style: TextStyle(
                  color: const Color(0xFF6B7280),
                  fontSize: 11.sp,
                ),
              ),
            ],
          ),
          if (isFather)
            ElevatedButton(
              onPressed: () async {
                final success = await PaymentManager.payAlimony(
                  context: context,
                  paymentDueId: p.id,
                  amount: p.amount,
                  description: 'دفع متأخرات - ${p.billingMonth ?? p.dueDate}',
                );
                if (success && mounted) _fetchData();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444),
                padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 0),
                minimumSize: Size(0, 26.h),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6.r),
                ),
              ),
              child: Text(
                'ادفع',
                style: TextStyle(
                  fontSize: 11.sp,
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildUpcomingAlimonyCard() {
    final today = DateTime(
      DateTime.now().year,
      DateTime.now().month,
      DateTime.now().day,
    );

    // نجلب الدفعات المعلقة (Pending) التي تاريخها >= اليوم فقط
    final pendingFromToday = _paymentsDue.where((p) {
      if (p.status?.toLowerCase() != 'pending') return false;
      final dueDate = DateTime.tryParse(p.dueDate);
      if (dueDate == null) return false;
      final dueDateOnly = DateTime(dueDate.year, dueDate.month, dueDate.day);
      return !dueDateOnly.isBefore(today);
    }).toList()..sort((a, b) => a.dueDate.compareTo(b.dueDate));

    // أقرب نفقة لم يتم دفعها من تاريخ اليوم فأكثر
    final nextPayment = pendingFromToday.isNotEmpty
        ? pendingFromToday.first
        : null;

    final amountRaw = nextPayment?.amount ?? _alimonyDetails?.amount ?? 0;
    final amountStr = _formatAmount(amountRaw);

    final dueDateStr =
        nextPayment?.dueDate ??
        _alimonyDetails?.nextPaymentDate ??
        _alimonyDetails?.startDate ??
        '';
    final dueDate = DateTime.tryParse(dueDateStr);

    final remainingDays = dueDate != null
        ? dueDate.difference(DateTime.now()).inDays.clamp(0, 9999)
        : 0;

    return Container(
      padding: EdgeInsets.all(16.r),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16.r),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'النفقة المستحقة',
                      style: TextStyle(
                        color: const Color(0xFF9CA3AF),
                        fontSize: 12.sp,
                      ),
                    ),
                    SizedBox(height: 4.h),
                    Row(
                      children: [
                        Text(
                          '$amountStr ج.م',
                          style: TextStyle(
                            color: const Color(0xFF1F2937),
                            fontSize: 22.sp,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(width: 8.w),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 8.w,
                            vertical: 2.h,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF59E0B),
                            borderRadius: BorderRadius.circular(20.r),
                          ),
                          child: Text(
                            'مستحقة',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10.sp,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Container(
                height: 48.r,
                width: 48.r,
                decoration: const BoxDecoration(
                  color: Color(0xFFFFFBEB),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  FontAwesomeIcons.dollarSign,
                  color: const Color(0xFFF59E0B),
                  size: 20.r,
                ),
              ),
            ],
          ),
          SizedBox(height: 16.h),
          Container(
            padding: EdgeInsets.all(12.r),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(12.r),
              border: Border.all(color: const Color(0xFFFEF3C7)),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline,
                  color: const Color(0xFFF59E0B),
                  size: 20.r,
                ),
                SizedBox(width: 8.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'تاريخ الاستحقاق: ${_formatDate(dueDateStr)}',
                        style: TextStyle(
                          color: const Color(0xFFD97706),
                          fontSize: 12.sp,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 4.h),
                      Text(
                        'متبقي $remainingDays أيام على موعد الدفع',
                        style: TextStyle(
                          color: const Color(0xFFD97706),
                          fontSize: 12.sp,
                          fontWeight: FontWeight.bold,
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
            height: 44.h,
            child: ElevatedButton(
              onPressed: nextPayment == null
                  ? null
                  : () async {
                      if (isFather) {
                        // الأب يدفع عبر Stripe
                        final success = await PaymentManager.payAlimony(
                          context: context,
                          paymentDueId: nextPayment.id,
                          amount: nextPayment.amount,
                          description:
                              'دفع النفقة الشهرية - ${nextPayment.billingMonth ?? nextPayment.dueDate}',
                        );
                        if (success && mounted) _fetchData();
                      } else {
                        // الأم تسحب
                        final res = await ApiService.withdrawPayment(
                          nextPayment.id,
                          'BankTransfer',
                        );
                        if (res['success']) {
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('تم إرسال طلب السحب بنجاح'),
                              backgroundColor: Color(0xFF166534),
                            ),
                          );
                          _fetchData();
                        } else {
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                res['message'] ?? 'فشل إرسال طلب السحب',
                              ),
                              backgroundColor: const Color(0xFFEF4444),
                            ),
                          );
                        }
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF166534),
                foregroundColor: Colors.white,
                disabledBackgroundColor: const Color(0xFF9CA3AF),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8.r),
                ),
                elevation: 0,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    isFather
                        ? Icons.credit_card
                        : Icons.account_balance_wallet_outlined,
                    size: 18.r,
                  ),
                  SizedBox(width: 8.w),
                  Text(
                    isFather ? 'ادفع الآن' : 'سحب الآن',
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
    );
  }

  Widget _buildAlimonyDetailsCard() {
    final amountRaw = _alimonyDetails?.amount ?? 0;
    final amountStr = _formatAmount(amountRaw);

    // AlimonyResponse.frequency هو string من الـ Swagger
    final frequencyRaw = _alimonyDetails?.frequency ?? '';
    final frequencyLabel = frequencyRaw.isNotEmpty ? frequencyRaw : 'غير محددة';

    // label المبلغ يعتمد على frequency
    String amountTitle = 'المبلغ:';
    final freqLower = frequencyRaw.toLowerCase();
    if (freqLower.contains('weekly') ||
        freqLower.contains('أسبوعي') ||
        freqLower.contains('اسبوعي')) {
      amountTitle = 'المبلغ الأسبوعي:';
    } else if (freqLower.contains('monthly') || freqLower.contains('شهري')) {
      amountTitle = 'المبلغ الشهري:';
    } else if (freqLower.contains('yearly') || freqLower.contains('سنوي')) {
      amountTitle = 'المبلغ السنوي:';
    }

    // AlimonyResponse.status غير موجود في الـ Swagger — نعرض فقط الحقول المتاحة
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16.r),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: EdgeInsets.all(16.r),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(bottom: 16.h),
            child: Text(
              'تفاصيل النفقة',
              style: TextStyle(
                fontSize: 15.sp,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF1A1A2E),
              ),
            ),
          ),
          Container(
            padding: EdgeInsets.all(16.r),
            decoration: BoxDecoration(
              color: const Color(0xFFF9FAFB),
              borderRadius: BorderRadius.circular(12.r),
            ),
            child: Column(
              children: [
                _buildDetailsRow(amountTitle, '$amountStr ج.م'),
                SizedBox(height: 12.h),
                // ✅ صح: "التكرار" وليس "الحالة"
                _buildDetailsRow('التكرار:', frequencyLabel),
                if (_alimonyDetails?.startDate != null) ...[
                  SizedBox(height: 12.h),
                  _buildDetailsRow(
                    'تاريخ البداية:',
                    _formatDate(_alimonyDetails!.startDate),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailsRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(color: const Color(0xFF9CA3AF), fontSize: 13.sp),
        ),
        Text(
          value,
          style: TextStyle(
            color: const Color(0xFF1A1A2E),
            fontSize: 13.sp,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildPaymentHistoryHeader(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          'سجل المدفوعات',
          style: TextStyle(
            fontSize: 15.sp,
            fontWeight: FontWeight.bold,
            color: const Color(0xFF1A1A2E),
          ),
        ),
        TextButton(
          onPressed: () {
            final paidPayments = _paymentsDue.where((p) => p.isPaid).toList()
              ..sort(
                (a, b) =>
                    (b.paidAt ?? b.dueDate).compareTo(a.paidAt ?? a.dueDate),
              );

            final father = _familyData?['father'] as Map<String, dynamic>?;
            final mother = _familyData?['mother'] as Map<String, dynamic>?;

            final mappedHistory = paidPayments
                .map(
                  (p) => {
                    'billingMonth': p.billingMonth ?? '',
                    'amount': p.amount,
                    'dueDate': p.dueDate,
                    'paymentDate': p.paidAt ?? '',
                    'paymentMethod': 'بطاقة بنكية',
                    'referenceNumber': p.id,
                    'status': 'Success',
                  },
                )
                .toList();

            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => AlimonyHistoryScreen(
                  history: mappedHistory,
                  fatherName: father?['fullName']?.toString() ?? '',
                  fatherNationalId: father?['nationalId']?.toString() ?? '',
                  motherName: mother?['fullName']?.toString() ?? '',
                  motherNationalId: mother?['nationalId']?.toString() ?? '',
                  alimonyType: _alimonyDetails?.frequency ?? 'نفقة دورية',
                ),
              ),
            );
          },
          child: Text(
            'عرض الكل',
            style: TextStyle(fontSize: 13.sp, color: const Color(0xFF1E3A8A)),
          ),
        ),
      ],
    );
  }

  Widget _buildPaymentHistoryItem({
    required String month,
    required String date,
    required String amount,
    required String status,
    required bool isSuccess,
  }) {
    return Container(
      margin: EdgeInsets.only(bottom: 12.h),
      padding: EdgeInsets.all(16.r),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16.r),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 4.h),
                decoration: BoxDecoration(
                  color: isSuccess
                      ? const Color(0xFFDCFCE7)
                      : const Color(0xFFFEF9C3),
                  borderRadius: BorderRadius.circular(12.r),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    color: isSuccess
                        ? const Color(0xFF166534)
                        : const Color(0xFF854D0E),
                    fontSize: 11.sp,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      month,
                      style: TextStyle(
                        fontSize: 14.sp,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF1F2937),
                      ),
                    ),
                    Text(
                      date,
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
          SizedBox(height: 16.h),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                amount,
                style: TextStyle(
                  fontSize: 14.sp,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF1F2937),
                ),
              ),
              Text(
                isFather ? 'المبلغ المدفوع' : 'المبلغ المستلم',
                style: TextStyle(
                  color: const Color(0xFF6B7280),
                  fontSize: 12.sp,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─── Mother Withdraw Section ───────────────────────────────────────────────

  Widget _buildMotherWithdrawSection(BuildContext context) {
    // النفقات المدفوعة من الأب ولم تُسحب بعد (status == 'paid' or isPaid)
    final paidDues = _paymentsDue.where((p) => p.isPaid).toList()
      ..sort(
        (a, b) => (b.paidAt ?? b.dueDate).compareTo(a.paidAt ?? a.dueDate),
      );

    if (paidDues.isEmpty) {
      return Container(
        padding: EdgeInsets.all(16.r),
        decoration: BoxDecoration(
          color: const Color(0xFFF0FDF4),
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(color: const Color(0xFFBBF7D0)),
        ),
        child: Row(
          children: [
            Container(
              padding: EdgeInsets.all(10.r),
              decoration: const BoxDecoration(
                color: Color(0xFF166534),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.account_balance_wallet_outlined,
                color: Colors.white,
                size: 20.r,
              ),
            ),
            SizedBox(width: 12.w),
            Expanded(
              child: Text(
                'لا توجد نفقات جاهزة للسحب حالياً',
                style: TextStyle(
                  color: const Color(0xFF166534),
                  fontSize: 13.sp,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16.r),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Padding(
            padding: EdgeInsets.all(16.r),
            child: Row(
              children: [
                Container(
                  padding: EdgeInsets.all(10.r),
                  decoration: const BoxDecoration(
                    color: Color(0xFF166534),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.account_balance_wallet_outlined,
                    color: Colors.white,
                    size: 20.r,
                  ),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'النفقات المتاحة للسحب',
                        style: TextStyle(
                          color: const Color(0xFF166534),
                          fontSize: 14.sp,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '${paidDues.length} دفعة جاهزة',
                        style: TextStyle(
                          color: const Color(0xFF4ADE80),
                          fontSize: 11.sp,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE5E7EB)),
          // List of paid dues
          ...paidDues.map((p) => _buildMotherWithdrawCard(context, p)),
        ],
      ),
    );
  }

  Widget _buildMotherWithdrawCard(BuildContext context, PaymentDue p) {
    final dateStr = _formatDate(p.paidAt ?? p.dueDate);
    final amountStr = '${_formatAmount(p.amount)} ج.م';
    final label = p.billingMonth ?? dateStr;

    return Container(
      margin: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
      padding: EdgeInsets.all(14.r),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: const Color(0xFFBBF7D0)),
      ),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(8.r),
            decoration: BoxDecoration(
              color: const Color(0xFF166534).withOpacity(0.1),
              borderRadius: BorderRadius.circular(8.r),
            ),
            child: Icon(
              Icons.check_circle_outline,
              color: const Color(0xFF166534),
              size: 20.r,
            ),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: const Color(0xFF1F2937),
                    fontSize: 13.sp,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  amountStr,
                  style: TextStyle(
                    color: const Color(0xFF166534),
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: () => _handleWithdraw(context, p),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF166534),
              foregroundColor: Colors.white,
              padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 0),
              minimumSize: Size(0, 34.h),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8.r),
              ),
              elevation: 0,
            ),
            child: Text(
              'سحب',
              style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleWithdraw(BuildContext context, PaymentDue p) async {
    // Show loading dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: Color(0xFF166534)),
              const SizedBox(height: 16),
              const Text(
                'جاري معالجة طلب السحب...',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF166634),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    try {
      // Try withdraw with Stripe method
      final res = await ApiService.withdrawPayment(p.id, 'Stripe');

      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop(); // close loading

      if (res['success']) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ تم تقديم طلب السحب بنجاح!'),
            backgroundColor: Color(0xFF166534),
            duration: Duration(seconds: 4),
          ),
        );
        _fetchData();
      } else {
        // If withdrawal fails (no Stripe account) → offer onboarding
        final shouldOnboard = await showDialog<bool>(
          context: context,
          builder: (ctx) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: const Text(
                'ربط الحساب البنكي',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              content: const Text(
                'يجب ربط حسابك البنكي مع Stripe أولاً لاستلام المبالغ. هل تريد ربط حسابك الآن؟',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('لاحقاً'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF166534),
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('ربط الحساب'),
                ),
              ],
            ),
          ),
        );

        if (shouldOnboard == true && context.mounted) {
          await _startStripeOnboarding(context);
        }
      }
    } catch (e) {
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('خطأ غير متوقع: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _startStripeOnboarding(BuildContext context) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: AlertDialog(
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: Color(0xFF166534)),
              SizedBox(height: 16),
              Text('جاري تجهيز رابط التسجيل...'),
            ],
          ),
        ),
      ),
    );

    try {
      final res = await ApiService.createOnboardingSession(
        refreshUrl: 'https://wesal.app/onboarding/refresh',
        returnUrl: 'https://wesal.app/onboarding/return',
      );

      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();

      if (res['success']) {
        final sessionUrl = res['data']?['url']?.toString();
        if (sessionUrl != null && sessionUrl.isNotEmpty) {
          final uri = Uri.parse(sessionUrl);
          if (await canLaunchUrl(uri)) {
            await launchUrl(uri, mode: LaunchMode.externalApplication);
          } else {
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('تعذر فتح رابط التسجيل'),
                backgroundColor: Colors.red,
              ),
            );
          }
        }
      } else {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res['message'] ?? 'فشل إنشاء جلسة التسجيل'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }
}
