import 'package:flutter/material.dart';
import 'package:main/pages/auth/policy_screen.dart';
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
      // Check if user needs to accept policies
      try {
        final meResponse = await PoliciesService().getMe();
        final needsAcceptance =
            meResponse['needsPolicyAcceptance'] as bool? ?? false;

        if (!mounted) return;

        if (needsAcceptance) {
          final policiesResponse = await PoliciesService().getPolicies();
          final policies = policiesResponse.policies;

          if (!mounted) return;

          if (policies.isNotEmpty) {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => PoliciesListScreen(
                  policies: policies,
                  onAcceptAll: () async {
                    try {
                      await PoliciesService().acceptPolicies();
                      if (!mounted) return;
                      Navigator.of(context).pushReplacement(
                        MaterialPageRoute<void>(
                          builder: (_) => const HomeScreen(),
                        ),
                      );
                    } catch (e) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Failed to accept policies: $e'),
                        ),
                      );
                    }
                  },
                  acceptButtonText: 'Accept All',
                ),
              ),
            );
            return;
          }
        }
      } catch (_) {
        // Fall back to home screen if getMe or getPolicies fails
      }

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const HomeScreen()),
      );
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
