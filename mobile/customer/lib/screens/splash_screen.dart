import 'package:flutter/material.dart';
import 'package:main/pages/auth/policy_screen.dart';
import 'package:main/pages/auth/login_screen.dart';
import 'package:main/screens/home_screen.dart';
import 'package:main/screens/onboarding_screen.dart';
import 'package:main/screens/welcome_screen.dart';
import 'package:main/services/auth_service.dart';
import 'package:main/services/onboarding_service.dart';
import 'package:main/services/policies_service.dart';
import 'package:main/theme/app_theme.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _floatingController;
  late final Animation<double> _floatingAnimation;

  @override
  void initState() {
    super.initState();
    _floatingController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);
    _floatingAnimation = Tween<double>(begin: 0, end: -10).animate(
      CurvedAnimation(parent: _floatingController, curve: Curves.easeInOut),
    );
    _continueAfterSplash();
  }

  @override
  void dispose() {
    _floatingController.dispose();
    super.dispose();
  }

  Future<void> _continueAfterSplash() async {
    await Future<void>.delayed(const Duration(seconds: 2));
    if (!mounted) return;

    final isAuthenticated = await AuthService.hasValidSession();
    if (!mounted) return;

    if (AuthService.sessionExpired.value) {
      return;
    }

    if (isAuthenticated) {
      await _verifyPoliciesAndNavigate();
      return;
    }

    final onboardingCompleted = await OnboardingService.isCompleted();
    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => onboardingCompleted
            ? const WelcomeScreen()
            : const OnboardingScreen(),
      ),
    );
  }

  Future<void> _verifyPoliciesAndNavigate() async {
    if (!mounted) return;
    try {
      final verification =
          await PoliciesService().verifyCurrentUserPolicies();
      if (!mounted) return;
      if (!verification.needsAcceptance) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => const HomeScreen()),
        );
        return;
      }

      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => PoliciesListScreen(
            policies: verification.policies!.policies,
            onAcceptAll: () async {
              try {
                final accepted =
                    await PoliciesService().acceptPolicies();
                final user = accepted['user'] is Map
                    ? Map<String, dynamic>.from(accepted['user'] as Map)
                    : accepted;
                if (user['needsPolicyAcceptance'] is! bool ||
                    user['needsPolicyAcceptance'] == true) {
                  throw const FormatException(
                    'Policy acceptance returned an invalid response.',
                  );
                }
                if (!mounted) return;
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute<void>(
                    builder: (_) => const HomeScreen(),
                  ),
                );
              } catch (_) {
                if (!mounted) return;
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute<void>(
                    builder: (_) => PolicyVerificationErrorScreen(
                      message:
                          'Policy acceptance could not be verified. Please retry.',
                      onRetry: _verifyPoliciesAndNavigate,
                      onSignIn: () => Navigator.of(context).pushReplacement(
                        MaterialPageRoute<void>(
                          builder: (_) => const LoginScreen(),
                        ),
                      ),
                    ),
                  ),
                );
              }
            },
            acceptButtonText: 'Accept All',
          ),
        ),
      );
    } on PoliciesApiException catch (error) {
      if (!mounted) return;
      if (PoliciesService().isUnauthorized(error)) {
        await AuthService.clearSession();
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => const LoginScreen(),
          ),
        );
        return;
      }
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => PolicyVerificationErrorScreen(
            message:
                'We could not verify your policy status. Check your connection and try again.',
            onRetry: _verifyPoliciesAndNavigate,
            onSignIn: () => Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => const LoginScreen(),
              ),
            ),
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => PolicyVerificationErrorScreen(
            message:
                'We could not verify your policy status. Please try again.',
            onRetry: _verifyPoliciesAndNavigate,
            onSignIn: () => Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => const LoginScreen(),
              ),
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkGreen,
      body: SizedBox(
        width: double.infinity,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedBuilder(
              animation: _floatingAnimation,
              builder: (context, child) {
                return Transform.translate(
                  offset: Offset(0, _floatingAnimation.value),
                  child: child,
                );
              },
              child: Image.asset(
                'assets/images/app_icon.png',
                width: 120,
                height: 120,
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Wasla',
              style: TextStyle(
                color: Colors.white,
                fontSize: 36,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'MAKE LOGISTICS SIMPLE',
              style: TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w200,
                letterSpacing: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
