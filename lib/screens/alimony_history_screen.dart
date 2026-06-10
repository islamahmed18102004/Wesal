import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/flutter_svg.dart';

class AlimonyHistoryScreen extends StatelessWidget {
  final List<dynamic>? history;

  const AlimonyHistoryScreen({super.key, this.history});

  @override
  Widget build(BuildContext context) {
    final historyList = history ?? [];
    final totalPaid = historyList
        .where((h) => h['status'] == 'Success')
        .fold(0.0, (sum, h) => sum + (h['amount'] ?? 0));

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
                      padding: EdgeInsets.all(16.r),
                      child: Column(
                        children: [
                          _buildSummaryCard(totalPaid, historyList.length),
                          SizedBox(height: 16.h),
                          if (historyList.isEmpty)
                            const Center(
                              child: Text('لا يوجد سجل مدفوعات حالياً'),
                            )
                          else
                            ...historyList.map((h) {
                              String rawDate = h['paymentDate']?.toString() ?? '';
                              String formattedDate = rawDate;
                              try {
                                if (rawDate.isNotEmpty) {
                                  final d = DateTime.parse(rawDate);
                                  formattedDate = '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
                                }
                              } catch (_) {
                                formattedDate = rawDate.split('T').first;
                              }

                              String rawRef = h['referenceNumber']?.toString() ?? '';
                              String formattedRef = rawRef;
                              if (rawRef.isNotEmpty) {
                                final parts = rawRef.split('-');
                                formattedRef = '#${parts[0].toUpperCase()}';
                              }

                              return _buildHistoryItem(
                                month: h['billingMonth'] ?? '',
                                amount: '${h['amount']} ج.م',
                                dueDate: h['dueDate'] ?? '',
                                paymentDate: formattedDate,
                                method:
                                    h['paymentMethod'] ??
                                    'Stripe / بطاقة بنكية',
                                refNumber: formattedRef,
                                status: h['status'] == 'Success'
                                    ? 'مدفوع'
                                    : 'فشل',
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
    );
  }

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
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 12.r,
            offset: Offset(0, 4.h),
          ),
        ],
      ),
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            left: 24.r,
            right: 24.r,
            bottom: 4.h,
            top: 10.h,
          ),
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
                          color: Colors.white.withValues(alpha: 0.8),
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
                  'سجل المدفوعات',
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
    );
  }

  Widget _buildSummaryCard(double totalAmount, int count) {
    return Container(
      padding: EdgeInsets.all(20.r),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F5E9).withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(
          color: const Color(0xFFA5D6A7).withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              Container(
                padding: EdgeInsets.all(12.r),
                decoration: const BoxDecoration(
                  color: Color(0xFF1B5E20),
                  shape: BoxShape.circle,
                ),
                child: SvgPicture.asset(
                  'assets/icons/prime--check-circle.svg',
                  colorFilter: const ColorFilter.mode(
                    Colors.white,
                    BlendMode.srcIn,
                  ),
                  width: 28.r,
                ),
              ),
              SizedBox(width: 12.w),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'إجمالي المدفوعات',
                    style: TextStyle(
                      color: const Color(0xFF6B7280),
                      fontSize: 12.sp,
                    ),
                  ),
                  Text(
                    '${totalAmount.toStringAsFixed(0)} ج.م',
                    style: TextStyle(
                      color: const Color(0xFF1B5E20),
                      fontSize: 22.sp,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ],
          ),
          SizedBox(height: 16.h),
          Divider(color: const Color(0xFFA5D6A7).withValues(alpha: 0.5)),
          SizedBox(height: 8.h),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'عدد المدفوعات:',
                style: TextStyle(
                  color: const Color(0xFF6B7280),
                  fontSize: 12.sp,
                ),
              ),
              Text(
                '$count دفعات',
                style: TextStyle(
                  color: const Color(0xFF1B5E20),
                  fontSize: 12.sp,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryItem({
    required String month,
    required String amount,
    required String dueDate,
    required String paymentDate,
    required String method,
    required String refNumber,
    required String status,
  }) {
    return Container(
      margin: EdgeInsets.only(bottom: 16.h),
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
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    month,
                    style: TextStyle(
                      fontSize: 14.sp,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF1A1A2E),
                    ),
                  ),
                  SizedBox(height: 4.h),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 10.w,
                      vertical: 2.h,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF00C950),
                      borderRadius: BorderRadius.circular(8.r),
                    ),
                    child: Text(
                      status,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10.sp,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                amount,
                style: TextStyle(
                  fontSize: 14.sp,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF1A1A2E),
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
                _buildInfoRow('تاريخ الاستحقاق:', dueDate),
                SizedBox(height: 8.h),
                _buildInfoRow('تاريخ الدفع:', paymentDate, isGreen: true),
                SizedBox(height: 8.h),
                _buildInfoRow('طريقة الدفع:', method),
                SizedBox(height: 8.h),
                _buildInfoRow('رقم المرجع:', refNumber),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, {bool isGreen = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: const Color(0xFF6B7280), fontSize: 11.sp),
        ),
        SizedBox(width: 12.w),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: isGreen ? const Color(0xFF00C950) : const Color(0xFF1A1A2E),
              fontSize: 11.sp,
              fontWeight: isGreen ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
      ],
    );
  }
}
