import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class AlimonyHistoryScreen extends StatelessWidget {
  final List<dynamic>? history;
  final String fatherName;
  final String fatherNationalId;
  final String motherName;
  final String motherNationalId;
  final String alimonyType;

  const AlimonyHistoryScreen({
    super.key,
    this.history,
    this.fatherName = '',
    this.fatherNationalId = '',
    this.motherName = '',
    this.motherNationalId = '',
    this.alimonyType = 'نفقة دورية',
  });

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
                              final rawDate =
                                  h['paymentDate']?.toString() ?? '';
                              String formattedDate = rawDate;
                              try {
                                if (rawDate.isNotEmpty) {
                                  final d = DateTime.parse(rawDate);
                                  formattedDate =
                                      '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
                                }
                              } catch (_) {
                                formattedDate = rawDate.split('T').first;
                              }

                              final rawRef =
                                  h['referenceNumber']?.toString() ?? '';
                              String formattedRef = rawRef;
                              if (rawRef.isNotEmpty) {
                                final parts = rawRef.split('-');
                                formattedRef = '#${parts[0].toUpperCase()}';
                              }

                              return _buildHistoryItem(
                                ctx: context,
                                month: h['billingMonth'] ?? '',
                                amount: '${h['amount']} ج.م',
                                dueDate: h['dueDate'] ?? '',
                                paymentDate: formattedDate,
                                paymentDateRaw: rawDate,
                                method:
                                    h['paymentMethod'] ??
                                    'Stripe / بطاقة بنكية',
                                refNumber: formattedRef,
                                refNumberFull: rawRef,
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
    required BuildContext ctx,
    required String month,
    required String amount,
    required String dueDate,
    required String paymentDate,
    required String paymentDateRaw,
    required String method,
    required String refNumber,
    required String refNumberFull,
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
                SizedBox(height: 16.h),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _generateAndDownloadReceipt(
                      ctx: ctx,
                      month: month,
                      amount: amount,
                      dueDate: dueDate,
                      paymentDateFormatted: paymentDate,
                      paymentDateRaw: paymentDateRaw,
                      method: method,
                      refNumber: refNumber,
                      refNumberFull: refNumberFull,
                      status: status,
                    ),
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: const Text('تحميل الإيصال (PDF)'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF1E3A8A),
                      side: const BorderSide(color: Color(0xFF1E3A8A)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8.r),
                      ),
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
              color: isGreen
                  ? const Color(0xFF00C950)
                  : const Color(0xFF1A1A2E),
              fontSize: 11.sp,
              fontWeight: isGreen ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
      ],
    );
  }

  // ─── Arabic month names helper ───────────────────────────────────────────
  static const _arabicMonths = [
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

  Future<void> _generateAndDownloadReceipt({
    required BuildContext ctx,
    required String month,
    required String amount,
    required String dueDate,
    required String paymentDateFormatted,
    required String paymentDateRaw,
    required String method,
    required String refNumber,
    required String refNumberFull,
    required String status,
  }) async {
    try {
      final pdf = pw.Document();

      pw.Font? baseFont;
      pw.Font? boldFont;
      try {
        final regularData = await rootBundle.load(
          'assets/fonts/Cairo-Regular.ttf',
        );
        baseFont = pw.Font.ttf(regularData);
        final boldData = await rootBundle.load('assets/fonts/Cairo-Bold.ttf');
        boldFont = pw.Font.ttf(boldData);
      } catch (e) {
        debugPrint('Font load error: $e');
      }

      final theme = pw.ThemeData.withFont(base: baseFont, bold: boldFont);

      // ── Format dates ───────────────────────────────────────────────────
      String paymentDateDisplay = paymentDateFormatted;
      String paymentTimeDisplay = '';
      String extractionDate = '';
      try {
        if (paymentDateRaw.isNotEmpty) {
          final dt = DateTime.parse(paymentDateRaw).toLocal();
          final h12 = dt.hour == 0
              ? 12
              : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
          final ampm = dt.hour < 12 ? 'ص' : 'م';
          final mm = dt.minute.toString().padLeft(2, '0');
          paymentTimeDisplay = '  $h12:$mm $ampm';
          paymentDateDisplay =
              '${dt.year}/${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')}';
        }
        final now = DateTime.now();
        final h12n = now.hour == 0
            ? 12
            : (now.hour > 12 ? now.hour - 12 : now.hour);
        final ampmn = now.hour < 12 ? 'ص' : 'م';
        final mmn = now.minute.toString().padLeft(2, '0');
        extractionDate =
            '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')} $h12n:$mmn $ampmn';
      } catch (_) {}

      String dueDateDisplay = dueDate;
      try {
        if (dueDate.isNotEmpty) {
          final dt = DateTime.parse(dueDate);
          dueDateDisplay =
              '${dt.day} ${_arabicMonths[dt.month - 1]} ${dt.year}';
        }
      } catch (_) {}

      pdf.addPage(
        pw.Page(
          textDirection: pw.TextDirection.rtl,
          theme: theme,
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.symmetric(horizontal: 40, vertical: 36),
          build: (pw.Context pdfCtx) {
            // ── Colors ──────────────────────────────────────────────────
            const blue = PdfColor(0.118, 0.227, 0.541);
            const lightGreen = PdfColor(0.898, 0.961, 0.902);
            const textDark = PdfColor(0.08, 0.08, 0.08);
            const textGrey = PdfColor(0.42, 0.42, 0.42);
            const borderColor = PdfColor(0.85, 0.85, 0.85);

            // ── Helper: section box ─────────────────────────────────────
            pw.Widget sectionBox(pw.Widget child, {bool greenBg = false}) =>
                pw.Container(
                  width: double.infinity,
                  decoration: pw.BoxDecoration(
                    color: greenBg
                        ? lightGreen
                        : const PdfColor(0.976, 0.98, 0.996),
                    border: pw.Border.all(color: borderColor, width: 0.5),
                    borderRadius: const pw.BorderRadius.all(
                      pw.Radius.circular(6),
                    ),
                  ),
                  padding: const pw.EdgeInsets.all(12),
                  child: child,
                );

            // ── Helper: label–value row ─────────────────────────────────
            pw.Widget labelValue(
              String label,
              String value, {
              bool valueBold = false,
            }) => pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  label,
                  style: pw.TextStyle(fontSize: 11, color: textGrey),
                ),
                pw.Text(
                  value,
                  style: pw.TextStyle(
                    fontSize: 11,
                    fontWeight: valueBold
                        ? pw.FontWeight.bold
                        : pw.FontWeight.normal,
                    color: textDark,
                  ),
                ),
              ],
            );

            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                // ── Ministry header ─────────────────────────────────────
                pw.Center(
                  child: pw.Column(
                    children: [
                      pw.Text(
                        'وزارة العدل - محكمة الأسرة',
                        style: pw.TextStyle(
                          fontSize: 15,
                          fontWeight: pw.FontWeight.bold,
                          color: blue,
                          decoration: pw.TextDecoration.underline,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        '(نظام وصال الإلكتروني)',
                        style: pw.TextStyle(fontSize: 10, color: textGrey),
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(height: 12),

                // ── Title box ───────────────────────────────────────────
                pw.Container(
                  width: double.infinity,
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: borderColor),
                    borderRadius: const pw.BorderRadius.all(
                      pw.Radius.circular(4),
                    ),
                  ),
                  padding: const pw.EdgeInsets.symmetric(vertical: 8),
                  child: pw.Center(
                    child: pw.Text(
                      'إيصال سداد نفقة إلكتروني',
                      style: pw.TextStyle(
                        fontSize: 14,
                        fontWeight: pw.FontWeight.bold,
                        color: textDark,
                      ),
                    ),
                  ),
                ),
                pw.SizedBox(height: 6),
                pw.Divider(color: blue, thickness: 1),
                pw.SizedBox(height: 8),

                // ── Case info row ───────────────────────────────────────
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Row(
                      children: [
                        pw.Text(
                          'رقم المرجع:  ',
                          style: pw.TextStyle(fontSize: 10, color: textGrey),
                        ),
                        pw.Text(
                          refNumber,
                          style: pw.TextStyle(
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold,
                            color: textDark,
                          ),
                        ),
                      ],
                    ),
                    pw.Row(
                      children: [
                        pw.Text(
                          'طبيعة النفقة:  ',
                          style: pw.TextStyle(fontSize: 10, color: textGrey),
                        ),
                        pw.Text(
                          alimonyType,
                          style: pw.TextStyle(
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold,
                            color: textDark,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                pw.SizedBox(height: 12),

                // ── Father box ──────────────────────────────────────────
                if (fatherName.isNotEmpty) ...[
                  sectionBox(
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'الطرف الملتزم بالسداد (الأب)',
                          style: pw.TextStyle(
                            fontSize: 11,
                            fontWeight: pw.FontWeight.bold,
                            color: blue,
                          ),
                        ),
                        pw.SizedBox(height: 8),
                        labelValue('الاسم الرباعي:', fatherName),
                        if (fatherNationalId.isNotEmpty) ...[
                          pw.SizedBox(height: 4),
                          labelValue('الرقم القومي:', fatherNationalId),
                        ],
                      ],
                    ),
                  ),
                  pw.SizedBox(height: 8),
                ],

                // ── Mother box ──────────────────────────────────────────
                if (motherName.isNotEmpty) ...[
                  sectionBox(
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'الطرف المستفيد (الأم)',
                          style: pw.TextStyle(
                            fontSize: 11,
                            fontWeight: pw.FontWeight.bold,
                            color: blue,
                          ),
                        ),
                        pw.SizedBox(height: 8),
                        labelValue('الاسم الرباعي:', motherName),
                        if (motherNationalId.isNotEmpty) ...[
                          pw.SizedBox(height: 4),
                          labelValue('الرقم القومي:', motherNationalId),
                        ],
                      ],
                    ),
                  ),
                  pw.SizedBox(height: 12),
                ],

                // ── Payment details (green bg) ───────────────────────────
                sectionBox(
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'تفاصيل الدفعة المسددة',
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                          color: blue,
                        ),
                      ),
                      pw.SizedBox(height: 10),
                      labelValue('المبلغ المسدد:', amount, valueBold: true),
                      pw.SizedBox(height: 6),
                      labelValue('عن استحقاق تاريخ:', dueDateDisplay),
                      pw.SizedBox(height: 6),
                      labelValue(
                        'تاريخ ووقت السداد الفعلي:',
                        '$paymentDateDisplay$paymentTimeDisplay',
                      ),
                      pw.SizedBox(height: 10),
                      // Transaction ID box
                      pw.Container(
                        width: double.infinity,
                        decoration: pw.BoxDecoration(
                          color: PdfColors.white,
                          border: pw.Border.all(color: borderColor),
                          borderRadius: const pw.BorderRadius.all(
                            pw.Radius.circular(4),
                          ),
                        ),
                        padding: const pw.EdgeInsets.all(8),
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.center,
                          children: [
                            pw.Text(
                              '(Transaction ID) الرقم المرجعي للعملية',
                              style: pw.TextStyle(fontSize: 9, color: textGrey),
                            ),
                            pw.SizedBox(height: 4),
                            pw.Text(
                              refNumberFull.isNotEmpty
                                  ? refNumberFull
                                  : refNumber,
                              style: pw.TextStyle(
                                fontSize: 10,
                                fontWeight: pw.FontWeight.bold,
                                color: textDark,
                              ),
                              textAlign: pw.TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  greenBg: true,
                ),
                pw.SizedBox(height: 14),

                // ── Footer ─────────────────────────────────────────────
                pw.Text(
                  'يعد هذا المستند إيصال إلكتروني رسمي بسداد قيمة النفقة الموضحة أعلاه، ومسجل لدى قاعدة بيانات وزارة العدل المصرية. ',
                  style: pw.TextStyle(fontSize: 8, color: textGrey),
                  textAlign: pw.TextAlign.center,
                ),
                pw.Text(
                  'ولا يتطلب ختم الجهة أو التوقيع.',
                  style: pw.TextStyle(fontSize: 8, color: textGrey),
                  textAlign: pw.TextAlign.center,
                ),

                pw.SizedBox(height: 4),
                pw.Text(
                  'تاريخ الاستخراج: $extractionDate - نظام وصال',
                  style: pw.TextStyle(fontSize: 8, color: textGrey),
                  textAlign: pw.TextAlign.center,
                ),
              ],
            );
          },
        ),
      );

      final safeRef = refNumber.replaceAll('#', '').replaceAll(' ', '');
      await Printing.sharePdf(
        bytes: await pdf.save(),
        filename: 'Wesal_Receipt_$safeRef.pdf',
      );
    } catch (e) {
      debugPrint('PDF generation error: $e');
      if (ctx.mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(
          SnackBar(
            content: Text('حدث خطأ أثناء إنشاء الإيصال: $e'),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    }
  }
}
