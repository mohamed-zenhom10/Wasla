import 'package:flutter/material.dart';
import 'package:main/models/policy.dart';
import 'package:main/services/language_service.dart';
import 'package:main/theme/app_theme.dart';

class PolicyScreen extends StatelessWidget {
  const PolicyScreen({
    super.key,
    required this.policy,
    this.onAccept,
    this.showAcceptButton = false,
    this.acceptButtonText = 'Accept',
  });

  final Policy policy;
  final VoidCallback? onAccept;
  final bool showAcceptButton;
  final String acceptButtonText;

  @override
  Widget build(BuildContext context) {
    final isArabic = LanguageService.isArabic;
    final content = policy.getContent(isArabic ? 'ar' : 'en');
    final title = _getTitleForType(policy.type, isArabic);

    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            isArabic ? Icons.arrow_forward : Icons.arrow_back,
            color: AppColors.darkGreen,
          ),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          title,
          style: AppTypography.headingMd.copyWith(color: AppColors.darkGreen),
        ),
        centerTitle: true,
      ),
      body: Directionality(
        textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: SelectableText(
                  content,
                  style: AppTypography.bodyMd.copyWith(
                    color: AppColors.darkGreen,
                    height: 1.6,
                  ),
                  textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
                ),
              ),
            ),
            if (showAcceptButton && onAccept != null)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                  child: SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton(
                      onPressed: onAccept,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.darkGreen,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        elevation: 0,
                      ),
                      child: Text(
                        acceptButtonText,
                        style: AppTypography.buttonLabel,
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

  String _getTitleForType(String type, bool isArabic) {
    switch (type) {
      case 'terms':
        return isArabic ? 'الشروط والأحكام' : 'Terms & Conditions';
      case 'privacy':
        return isArabic ? 'سياسة الخصوصية' : 'Privacy Policy';
      case 'safety':
        return isArabic ? 'سياسة السلامة' : 'Safety Policy';
      default:
        return isArabic ? type : type;
    }
  }
}

/// A screen that shows all policies in a list, allowing the user to navigate to each
class PoliciesListScreen extends StatelessWidget {
  const PoliciesListScreen({
    super.key,
    required this.policies,
    this.onAcceptAll,
    this.acceptButtonText = 'Accept All',
  });

  final List<Policy> policies;
  final VoidCallback? onAcceptAll;
  final String acceptButtonText;

  @override
  Widget build(BuildContext context) {
    final isArabic = LanguageService.isArabic;

    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            isArabic ? Icons.arrow_forward : Icons.arrow_back,
            color: AppColors.darkGreen,
          ),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          isArabic ? 'السياسات' : 'Policies',
          style: AppTypography.headingMd.copyWith(color: AppColors.darkGreen),
        ),
        centerTitle: true,
      ),
      body: Directionality(
        textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: policies.length,
                itemBuilder: (context, index) {
                  final policy = policies[index];
                  final title = _getTitleForType(policy.type, isArabic);

                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    elevation: 0,
                    color: AppColors.light,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: AppColors.borderLight),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      leading: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.darkGreen.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          _getIconForType(policy.type),
                          color: AppColors.darkGreen,
                          size: 24,
                        ),
                      ),
                      title: Text(
                        title,
                        style: AppTypography.bodyMd.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.darkGreen,
                        ),
                      ),
                      subtitle: Text(
                        'Version ${policy.version} · ${_formatDate(policy.publishedAt, isArabic)}',
                        style: AppTypography.bodySm.copyWith(
                          color: AppColors.gray,
                        ),
                      ),
                      trailing: Icon(
                        isArabic
                            ? Icons.chevron_left
                            : Icons.chevron_right,
                        color: AppColors.darkGreen,
                      ),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => PolicyScreen(
                            policy: policy,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (onAcceptAll != null)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                  child: SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton(
                      onPressed: onAcceptAll,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.darkGreen,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        elevation: 0,
                      ),
                      child: Text(
                        acceptButtonText,
                        style: AppTypography.buttonLabel,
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

  IconData _getIconForType(String type) {
    switch (type) {
      case 'terms':
        return Icons.description_outlined;
      case 'privacy':
        return Icons.privacy_tip_outlined;
      case 'safety':
        return Icons.shield_outlined;
      default:
        return Icons.policy_outlined;
    }
  }

  String _getTitleForType(String type, bool isArabic) {
    switch (type) {
      case 'terms':
        return isArabic ? 'الشروط والأحكام' : 'Terms & Conditions';
      case 'privacy':
        return isArabic ? 'سياسة الخصوصية' : 'Privacy Policy';
      case 'safety':
        return isArabic ? 'سياسة السلامة' : 'Safety Policy';
      default:
        return isArabic ? type : type;
    }
  }

  String _formatDate(DateTime date, bool isArabic) {
    // Simple date formatting
    final monthsEn = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final monthsAr = [
      'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
      'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'
    ];
    final months = isArabic ? monthsAr : monthsEn;
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }
}

/// Empty state shown when no policies are available
class EmptyPoliciesScreen extends StatelessWidget {
  const EmptyPoliciesScreen({
    super.key,
    this.onRetry,
    this.retryButtonText = 'Retry',
  });

  final VoidCallback? onRetry;
  final String retryButtonText;

  @override
  Widget build(BuildContext context) {
    final isArabic = LanguageService.isArabic;

    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            isArabic ? Icons.arrow_forward : Icons.arrow_back,
            color: AppColors.darkGreen,
          ),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          isArabic ? 'السياسات' : 'Policies',
          style: AppTypography.headingMd.copyWith(color: AppColors.darkGreen),
        ),
        centerTitle: true,
      ),
      body: Directionality(
        textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.policy_outlined,
                  size: 80,
                  color: AppColors.darkGreen.withValues(alpha: 0.3),
                ),
                const SizedBox(height: 24),
                Text(
                  isArabic
                      ? 'لا توجد سياسات متاحة حالياً'
                      : 'No policies available at this time',
                  style: AppTypography.headingSm.copyWith(
                    color: AppColors.darkGreen,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  isArabic
                      ? 'يرجى المحاولة مرة أخرى لاحقاً'
                      : 'Please try again later',
                  style: AppTypography.bodyMd.copyWith(
                    color: AppColors.gray,
                  ),
                  textAlign: TextAlign.center,
                ),
                if (onRetry != null) ...[
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton(
                      onPressed: onRetry,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.darkGreen,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        elevation: 0,
                      ),
                      child: Text(
                        retryButtonText,
                        style: AppTypography.buttonLabel,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class PolicyVerificationErrorScreen extends StatelessWidget {
  const PolicyVerificationErrorScreen({
    super.key,
    required this.message,
    this.onRetry,
    this.onSignIn,
  });

  final String message;
  final VoidCallback? onRetry;
  final VoidCallback? onSignIn;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        foregroundColor: AppColors.darkGreen,
        elevation: 0,
        title: const Text('Policy verification'),
      ),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.shield_outlined,
                  size: 72,
                  color: AppColors.accent,
                ),
                const SizedBox(height: 18),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMd,
                ),
                if (onRetry != null) ...[
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton(
                      onPressed: onRetry,
                      child: const Text('Retry'),
                    ),
                  ),
                ],
                if (onSignIn != null) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: OutlinedButton(
                      onPressed: onSignIn,
                      child: const Text('Sign in'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}