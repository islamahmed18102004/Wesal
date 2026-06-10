import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'screens/login_screen.dart';
import 'screens/home_screen.dart';
import 'services/auth_service.dart';
import 'package:flutter_stripe/flutter_stripe.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // ✅ يجب ضبط publishableKey قبل applySettings
  Stripe.publishableKey =
      'pk_test_51STR69HQOAmw3IfkHb5zx53MK0s13vDzkGkfdbm5Zsad2APrnxLT4d7x8luLuVFkq0Xq2YaFAGoIzzLJzsnBAIw400SVoubLL4';
  await Stripe.instance.applySettings();
  
  final bool isLoggedIn = await AuthService.isLoggedIn();
  final String userRole = await AuthService.getUserRole();
  
  runApp(MyApp(isLoggedIn: isLoggedIn, userRole: userRole));
}

class MyApp extends StatelessWidget {
  final bool isLoggedIn;
  final String userRole;
  
  const MyApp({
    super.key, 
    required this.isLoggedIn, 
    this.userRole = 'father',
  });

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: const Size(360, 690),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (_, child) {
        return MaterialApp(
          title: 'وصال',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF1E3A8A),
            ),
            fontFamily: 'Cairo',
            fontFamilyFallback: const ['Cairo'],
            textTheme: const TextTheme().apply(fontFamily: 'Cairo'),
            primaryTextTheme: const TextTheme().apply(fontFamily: 'Cairo'),
            inputDecorationTheme: const InputDecorationTheme(
              hintStyle: TextStyle(fontFamily: 'Cairo'),
              labelStyle: TextStyle(fontFamily: 'Cairo'),
              helperStyle: TextStyle(fontFamily: 'Cairo'),
              errorStyle: TextStyle(fontFamily: 'Cairo'),
            ),
            appBarTheme: const AppBarTheme(
              titleTextStyle: TextStyle(fontFamily: 'Cairo', fontSize: 20),
            ),
            elevatedButtonTheme: ElevatedButtonThemeData(
              style: ElevatedButton.styleFrom(
                textStyle: const TextStyle(fontFamily: 'Cairo'),
              ),
            ),
            outlinedButtonTheme: OutlinedButtonThemeData(
              style: OutlinedButton.styleFrom(
                textStyle: const TextStyle(fontFamily: 'Cairo'),
              ),
            ),
            bottomNavigationBarTheme: const BottomNavigationBarThemeData(
              selectedLabelStyle: TextStyle(fontFamily: 'Cairo'),
              unselectedLabelStyle: TextStyle(fontFamily: 'Cairo'),
            ),
          ),
          home: isLoggedIn ? HomeScreen(userRole: userRole) : const LoginScreen(),
        );
      },
    );
  }
}

