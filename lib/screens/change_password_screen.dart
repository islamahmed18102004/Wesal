import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import 'home_screen.dart';
import 'login_screen.dart';

class ChangePasswordScreen extends StatefulWidget {
  /// Pass [tempPassword] when navigating from login to force password change.
  /// This will pre-fill the current password field and make it read-only.
  final String? tempPassword;

  /// The national ID of the user — needed for auto re-login after forced change.
  final String? nationalId;
  const ChangePasswordScreen({super.key, this.tempPassword, this.nationalId});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();

  final TextEditingController _oldPasswordController = TextEditingController();
  final TextEditingController _newPasswordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();

  bool _isLoading = false;
  bool get _isForcedChange => widget.tempPassword != null;

  bool _currentVisibility = false;
  bool _newVisibility = false;
  bool _confirmVisibility = false;

  // Validation State
  bool _hasMinLength = false;
  bool _hasMixedCase = false;
  bool _hasNumber = false;

  @override
  void initState() {
    super.initState();
    if (widget.tempPassword != null) {
      _oldPasswordController.text = widget.tempPassword!;
    }
    _newPasswordController.addListener(_updateValidation);
  }

  @override
  void dispose() {
    _oldPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _updateValidation() {
    final value = _newPasswordController.text;
    setState(() {
      _hasMinLength = value.length >= 8;
      _hasMixedCase =
          value.contains(RegExp(r'[A-Z]')) && value.contains(RegExp(r'[a-z]'));
      _hasNumber = value.contains(RegExp(r'[0-9]'));
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(20.0.r),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Lock Icon
                Center(
                  child: Container(
                    padding: EdgeInsets.all(20.r),
                    decoration: const BoxDecoration(
                      color: Color(0xFF1B5E20), // Green shade
                      shape: BoxShape.circle,
                    ),
                    child: SvgPicture.asset(
                      'assets/icons/mynaui--lock.svg',
                      width: 60.r,
                      height: 60.r,
                      colorFilter: const ColorFilter.mode(
                        Colors.white,
                        BlendMode.srcIn,
                      ),
                    ),
                  ),
                ),
                SizedBox(height: 20.h),

                // Title
                Center(
                  child: Text(
                    'تغيير كلمة المرور',
                    style: TextStyle(
                      fontSize: 20.sp,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF1A1A2E),
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                SizedBox(height: 8.h),

                // Subtitle
                Center(
                  child: Text(
                    'أول تسجيل دخول - يجب تغيير كلمة المرور',
                    style: TextStyle(
                      fontSize: 13.sp,
                      color: const Color(0xFF6B7280),
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                SizedBox(height: 30.h),

                // Details Card
                Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: 420.w),
                    child: Card(
                      elevation: 4,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15.r),
                      ),
                      child: Padding(
                        padding: EdgeInsets.all(24.0.r),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Current Password
                              Text(
                                'كلمة المرور الحالية',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.sp,
                                ),
                              ),
                              SizedBox(height: 8.h),
                              _buildPasswordField(
                                controller: _oldPasswordController,
                                hint: 'أدخل كلمة المرور الحالية',
                                isVisible: _currentVisibility,
                                readOnly: _isForcedChange,
                                onVisibilityChanged: () {
                                  setState(() {
                                    _currentVisibility = !_currentVisibility;
                                  });
                                },
                                extraValidator: _isForcedChange
                                    ? (value) {
                                        if (value != widget.tempPassword) {
                                          return 'كلمة المرور الحالية غير صحيحة';
                                        }
                                        return null;
                                      }
                                    : null,
                              ),
                              SizedBox(height: 16.h),

                              // New Password
                              Text(
                                'كلمة المرور الجديدة',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.sp,
                                ),
                              ),
                              SizedBox(height: 8.h),
                              _buildPasswordField(
                                controller: _newPasswordController,
                                hint: 'أدخل كلمة المرور الجديدة',
                                isVisible: _newVisibility,
                                onVisibilityChanged: () {
                                  setState(() {
                                    _newVisibility = !_newVisibility;
                                  });
                                },
                              ),
                              SizedBox(height: 16.h),

                              // Confirm Password
                              Text(
                                'تأكيد كلمة المرور',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14.sp,
                                ),
                              ),
                              SizedBox(height: 8.h),
                              _buildPasswordField(
                                controller: _confirmPasswordController,
                                hint: 'أعد إدخال كلمة المرور الجديدة',
                                isVisible: _confirmVisibility,
                                onVisibilityChanged: () {
                                  setState(() {
                                    _confirmVisibility = !_confirmVisibility;
                                  });
                                },
                              ),
                              SizedBox(height: 20.h),

                              // Requirements Box
                              Container(
                                padding: EdgeInsets.all(16.r),
                                decoration: BoxDecoration(
                                  color: Colors.grey[100],
                                  borderRadius: BorderRadius.circular(8.r),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'متطلبات كلمة المرور:',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14.sp,
                                      ),
                                    ),
                                    SizedBox(height: 8.h),
                                    _buildRequirementRow(
                                      '8 أحرف على الأقل',
                                      _hasMinLength,
                                    ),
                                    _buildRequirementRow(
                                      'أحرف كبيرة وصغيرة',
                                      _hasMixedCase,
                                    ),
                                    _buildRequirementRow(
                                      'رقم واحد على الأقل',
                                      _hasNumber,
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(height: 20.h),

                              // Confirm Button
                              ElevatedButton(
                                onPressed: _isLoading
                                    ? null
                                    : () async {
                                        if (_formKey.currentState!.validate()) {
                                          if (_hasMinLength &&
                                              _hasMixedCase &&
                                              _hasNumber) {
                                            if (_newPasswordController.text ==
                                                _confirmPasswordController
                                                    .text) {
                                              setState(() => _isLoading = true);
                                              try {
                                                final res =
                                                    await ApiService.changePassword(
                                                      _oldPasswordController
                                                          .text,
                                                      _newPasswordController
                                                          .text,
                                                      nationalId:
                                                          widget.nationalId,
                                                    );
                                                if (res['success']) {
                                                  if (mounted) {
                                                    if (_isForcedChange &&
                                                        widget.nationalId !=
                                                            null) {
                                                      // Auto re-login with new password to get a fresh token
                                                      final loginRes =
                                                          await AuthService.signInParent(
                                                            widget.nationalId!,
                                                            _newPasswordController
                                                                .text,
                                                          );
                                                      if (!mounted) return;
                                                      if (loginRes['success'] ==
                                                              true &&
                                                          loginRes['needsPasswordChange'] !=
                                                              true) {
                                                        String userRole =
                                                            'father';
                                                        final d =
                                                            loginRes['data'];
                                                        if (d is Map &&
                                                            d['parentRole'] !=
                                                                null) {
                                                          userRole =
                                                              d['parentRole']
                                                                  .toString();
                                                        } else if (d is Map &&
                                                            d['role'] != null) {
                                                          userRole = d['role']
                                                              .toString();
                                                        }
                                                        ScaffoldMessenger.of(
                                                          context,
                                                        ).showSnackBar(
                                                          const SnackBar(
                                                            content: Text(
                                                              'تم تغيير كلمة المرور بنجاح',
                                                            ),
                                                            backgroundColor:
                                                                Colors.green,
                                                          ),
                                                        );
                                                        Navigator.of(
                                                          context,
                                                        ).pushAndRemoveUntil(
                                                          MaterialPageRoute(
                                                            builder:
                                                                (
                                                                  context,
                                                                ) => HomeScreen(
                                                                  userRole:
                                                                      userRole,
                                                                ),
                                                          ),
                                                          (route) => false,
                                                        );
                                                      } else {
                                                        // Login failed after change — go to login screen
                                                        ScaffoldMessenger.of(
                                                          context,
                                                        ).showSnackBar(
                                                          const SnackBar(
                                                            content: Text(
                                                              'تم تغيير كلمة المرور. يرجى تسجيل الدخول.',
                                                            ),
                                                            backgroundColor:
                                                                Colors.green,
                                                          ),
                                                        );
                                                        Navigator.of(
                                                          context,
                                                        ).pushAndRemoveUntil(
                                                          MaterialPageRoute(
                                                            builder: (context) =>
                                                                const LoginScreen(),
                                                          ),
                                                          (route) => false,
                                                        );
                                                      }
                                                    } else {
                                                      // Normal (non-forced) password change
                                                      ScaffoldMessenger.of(
                                                        context,
                                                      ).showSnackBar(
                                                        const SnackBar(
                                                          content: Text(
                                                            'تم تغيير كلمة المرور بنجاح',
                                                          ),
                                                          backgroundColor:
                                                              Colors.green,
                                                        ),
                                                      );
                                                      Navigator.of(
                                                        context,
                                                      ).pushAndRemoveUntil(
                                                        MaterialPageRoute(
                                                          builder: (context) =>
                                                              const LoginScreen(),
                                                        ),
                                                        (route) => false,
                                                      );
                                                    }
                                                  }
                                                } else {
                                                  if (mounted) {
                                                    ScaffoldMessenger.of(
                                                      context,
                                                    ).showSnackBar(
                                                      SnackBar(
                                                        content: Text(
                                                          res['message'] ??
                                                              'فشل تغيير كلمة المرور',
                                                        ),
                                                        backgroundColor:
                                                            Colors.red,
                                                      ),
                                                    );
                                                  }
                                                }
                                              } catch (e) {
                                                if (mounted) {
                                                  ScaffoldMessenger.of(
                                                    context,
                                                  ).showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        'حدث خطأ: $e',
                                                      ),
                                                      backgroundColor:
                                                          Colors.red,
                                                    ),
                                                  );
                                                }
                                              } finally {
                                                if (mounted) {
                                                  setState(
                                                    () => _isLoading = false,
                                                  );
                                                }
                                              }
                                            } else {
                                              ScaffoldMessenger.of(
                                                context,
                                              ).showSnackBar(
                                                const SnackBar(
                                                  content: Text(
                                                    'كلمات المرور غير متطابقة',
                                                  ),
                                                ),
                                              );
                                            }
                                          } else {
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'يرجى استيفاء جميع شروط كلمة المرور',
                                                ),
                                              ),
                                            );
                                          }
                                        }
                                      },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF1E3A8A),
                                  padding: EdgeInsets.symmetric(vertical: 6.h),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8.r),
                                  ),
                                ),
                                child: _isLoading
                                    ? SizedBox(
                                        height: 20.r,
                                        width: 20.r,
                                        child: const CircularProgressIndicator(
                                          color: Colors.white,
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : Text(
                                        'تأكيد التغيير',
                                        style: TextStyle(
                                          fontSize: 16.sp,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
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
        ),
      ),
    );
  }

  Widget _buildPasswordField({
    required String hint,
    required bool isVisible,
    required VoidCallback onVisibilityChanged,
    TextEditingController? controller,
    bool readOnly = false,
    String? Function(String?)? extraValidator,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: !isVisible,
      readOnly: readOnly,
      decoration: InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: readOnly ? const Color(0xFFE5E7EB) : const Color(0xFFF3F3F5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8.r),
          borderSide: BorderSide.none,
        ),
        suffixIcon: IconButton(
          icon: Icon(
            isVisible ? Icons.visibility : Icons.visibility_off,
            color: Color(0xFF6B7280),
          ),
          onPressed: onVisibilityChanged,
        ),
        contentPadding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
      ),
      validator: (value) {
        if (value == null || value.isEmpty) {
          return 'هذا الحقل مطلوب';
        }
        if (extraValidator != null) {
          return extraValidator(value);
        }
        return null;
      },
    );
  }

  Widget _buildRequirementRow(String text, bool met) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.0),
      child: Row(
        children: [
          Icon(
            Icons.check_circle_outline, // Always outline as requested
            color: met ? Colors.green : const Color(0xFF6B7280),
            size: 20.r,
          ),
          SizedBox(width: 10.w),
          Text(
            text,
            style: TextStyle(
              color: met ? Colors.black : const Color(0xFF6B7280),
              fontSize: 14.sp,
            ),
          ),
        ],
      ),
    );
  }
}
