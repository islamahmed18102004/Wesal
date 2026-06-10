import 'package:flutter/material.dart';
import 'package:flutter_stripe/flutter_stripe.dart';
import '../services/api_service.dart';

/// Handles alimony payments via Stripe Payment Sheet.
///
/// Flow (matches Swagger exactly):
///   1. POST /api/alimony-dues/{alimonyDueId}/payments
///      → response: { clientSecret: string }   (PaymentIntentResponse)
///   2. Initialize Stripe Payment Sheet with clientSecret
///   3. Present Payment Sheet to user
///   4. On success return true; caller refreshes data
class PaymentManager {
  // ─────────────────────────────────────────────────────────────────────────
  // Public API
  // ─────────────────────────────────────────────────────────────────────────

  /// Initiates an alimony payment for [paymentDueId].
  /// Returns `true` if the payment was completed successfully.
  static Future<bool> payAlimony({
    required BuildContext context,
    required String paymentDueId,
    required double amount,
    required String description,
  }) async {
    // Guard: منع الـ id الفاضي أو الـ "null" كـ string
    if (paymentDueId.trim().isEmpty || paymentDueId.trim() == 'null') {
      _showError(context, 'معرّف الدفعة غير صالح.');
      return false;
    }

    _showLoading(context, description);

    try {
      // ── Step 1: POST /api/payments-due/{paymentDueId}/payments ──────────
      // الـ Swagger بيقول الـ response هو PaymentIntentResponse = { clientSecret }
      final res = await ApiService.initiatePayment(paymentDueId);

      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }

      if (!res['success']) {
        if (context.mounted) {
          _showError(context, res['message'] ?? 'فشل بدء عملية الدفع.');
        }
        return false;
      }

      final data = res['data'] as Map<String, dynamic>?;
      final clientSecret = data?['clientSecret']?.toString();

      if (clientSecret == null || clientSecret.trim().isEmpty) {
        if (context.mounted) {
          _showError(context, 'لم يتم استلام بيانات الدفع من السيرفر.');
        }
        return false;
      }

      debugPrint(
        'CLIENT_SECRET prefix: ${clientSecret.substring(0, clientSecret.length.clamp(0, 20))}...',
      );

      // ── Step 2: Initialize & present Stripe Payment Sheet ───────────────
      return await _handlePaymentSheet(context, clientSecret);
    } on StripeException catch (e) {
      _dismissLoading(context);

      // المستخدم ضغط إلغاء — مش error
      if (e.error.code == FailureCode.Canceled) return false;

      if (context.mounted) {
        _showError(
          context,
          e.error.localizedMessage ?? 'فشل في إتمام الدفع. حاول مجدداً.',
        );
      }
      return false;
    } catch (e) {
      _dismissLoading(context);
      if (context.mounted) _showError(context, 'خطأ غير متوقع: $e');
      return false;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Private
  // ─────────────────────────────────────────────────────────────────────────

  static Future<bool> _handlePaymentSheet(
    BuildContext context,
    String clientSecret,
  ) async {
    debugPrint(
      'STRIPE _handlePaymentSheet clientSecret prefix: ${clientSecret.substring(0, clientSecret.length.clamp(0, 20))}...',
    );

    await Stripe.instance.initPaymentSheet(
      paymentSheetParameters: SetupPaymentSheetParameters(
        paymentIntentClientSecret: clientSecret,
        merchantDisplayName: 'وصل - نفقة',
        style: ThemeMode.light,
        appearance: const PaymentSheetAppearance(
          colors: PaymentSheetAppearanceColors(primary: Color(0xFF1E3A8A)),
        ),
      ),
    );

    if (!context.mounted) return false;
    await Stripe.instance.presentPaymentSheet();

    // لو وصلنا هنا يبقى الدفع نجح
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ تم الدفع بنجاح!'),
          duration: Duration(seconds: 4),
          backgroundColor: Color(0xFF166534),
        ),
      );
    }
    return true;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Helpers
  // ─────────────────────────────────────────────────────────────────────────

  static void _dismissLoading(BuildContext context) {
    if (context.mounted) {
      try {
        Navigator.of(context, rootNavigator: true).pop();
      } catch (_) {}
    }
  }

  static void _showLoading(BuildContext context, String description) {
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
              const CircularProgressIndicator(color: Color(0xFF1E3A8A)),
              const SizedBox(height: 16),
              const Text(
                'جاري تجهيز الدفع...',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1E3A8A),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  static void _showError(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFFEF4444),
        duration: const Duration(seconds: 4),
      ),
    );
  }
}
