import 'package:flutter/material.dart';
import 'package:main/models/policy.dart';
import 'package:main/services/language_service.dart';
import 'package:main/services/policies_service.dart';
import 'package:main/theme/app_theme.dart';

/// A screen that fetches policies and displays the requested type.
/// Used for informational viewing from Profile (does NOT trigger acceptance).
class PolicyViewerScreen extends StatefulWidget {
  const PolicyViewerScreen({
    super.key,
    required this.policyType,
  });

  final String policyType;

  @override
  State<PolicyViewerScreen> createState() => _PolicyViewerScreenState();
}

class _PolicyViewerScreenState extends State<PolicyViewerScreen> {
  bool _isLoading = true;
  Object? _error;
  List<Policy> _policies = const [];

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final response = await PoliciesService().getPolicies();
      if (!mounted) return;
      setState(() {
        _policies = response.policies;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _isLoading = false;
      });
    }
  }

  Policy? get _policy {
    try {
      return _policies.firstWhere((p) => p.type == widget.policyType);
    } catch (_) {
      return null;
    }
  }

  String _titleForType(bool isArabic) {
    switch (widget.policyType) {
      case 'terms':
        return isArabic ? 'الشروط والأحكام' : 'Terms & Conditions';
      case 'privacy':
        return isArabic ? 'سياسة الخصوصية' : 'Privacy Policy';
      case 'safety':
        return isArabic ? 'سياسة السلامة' : 'Safety Policy';
      default:
        return widget.policyType;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isArabic = LanguageService.isArabic;
    final isRtl = isArabic;

    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Back to profile',
          icon: Icon(
            isArabic ? Icons.arrow_forward : Icons.arrow_back,
            color: AppColors.darkGreen,
          ),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          _titleForType(isArabic),
          style: AppTypography.headingMd.copyWith(color: AppColors.darkGreen),
        ),
        centerTitle: true,
      ),
      body: Directionality(
        textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
        child: _buildBody(isArabic),
      ),
    );
  }

  Widget _buildBody(bool isArabic) {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.accent),
      );
    }

    if (_error != null) {
      return _emptyState(
        isArabic: isArabic,
        icon: Icons.cloud_off_outlined,
        title: isArabic ? 'تعذر تحميل السياسات' : 'Could not load policies',
        message: isArabic
            ? 'يرجى المحاولة مرة أخرى'
            : 'Please try again later',
      );
    }

    if (_policies.isEmpty) {
      return _emptyState(
        isArabic: isArabic,
        icon: Icons.policy_outlined,
        title: isArabic ? 'لا توجد سياسات متاحة' : 'No policies available',
        message: isArabic
            ? 'لم يتم نشر أي سياسات بعد'
            : 'No policies have been published yet',
      );
    }

    final policy = _policy;
    if (policy == null) {
      return _emptyState(
        isArabic: isArabic,
        icon: Icons.policy_outlined,
        title: isArabic ? 'السياسة غير متاحة' : 'Policy not available',
        message: isArabic
            ? 'لم يتم العثور على هذه السياسة'
            : 'This policy could not be found',
      );
    }

    final content = policy.getContent(isArabic ? 'ar' : 'en');
    if (content.trim().isEmpty) {
      return _emptyState(
        isArabic: isArabic,
        icon: Icons.article_outlined,
        title: isArabic ? 'المحتوى غير متاح' : 'Content unavailable',
        message: isArabic
            ? 'محتوى هذه السياسة غير متاح باللغة المحددة'
            : 'Content for this policy is not available in the selected language',
      );
    }

    // Show content
    return Column(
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
      ],
    );
  }

  Widget _emptyState({
    required bool isArabic,
    required IconData icon,
    required String title,
    required String message,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 80,
              color: AppColors.darkGreen.withValues(alpha: 0.3),
            ),
            const SizedBox(height: 24),
            Text(
              title,
              style: AppTypography.headingSm.copyWith(
                color: AppColors.darkGreen,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              style: AppTypography.bodyMd.copyWith(
                color: AppColors.gray,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: _fetch,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.darkGreen,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  isArabic ? 'إعادة المحاولة' : 'Retry',
                  style: AppTypography.buttonLabel,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}