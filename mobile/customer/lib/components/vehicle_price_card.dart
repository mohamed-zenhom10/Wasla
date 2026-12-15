import 'package:flutter/material.dart';
import 'package:main/theme/app_theme.dart';

class VehiclePriceCard extends StatelessWidget {
  const VehiclePriceCard({
    super.key,
    required this.vehicleName,
    required this.price,
    required this.selected,
    this.imageUrl,
    this.recommended = false,
    this.aiSuggested = false,
    this.expiryText,
    this.expiryIsWarning = false,
    this.statusText,
    this.details = const [],
    this.footer,
    this.warning = false,
    this.onTap,
  });

  final String vehicleName;
  final String price;
  final String? imageUrl;
  final bool selected;
  final bool recommended;
  final bool aiSuggested;
  final String? expiryText;
  final bool expiryIsWarning;
  final String? statusText;
  final List<String> details;
  final Widget? footer;
  final bool warning;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final borderColor = warning || selected
        ? AppColors.accent
        : AppColors.light;
    return Card(
      color: warning || selected ? const Color(0xFFFFF2EF) : AppColors.white,
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color: borderColor,
          width: warning || selected ? 2 : 1,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _vehicleImage(),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      vehicleName,
                      style: AppTypography.bodyMd.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if (aiSuggested)
                    const Chip(
                      label: Text('AI suggested'),
                      visualDensity: VisualDensity.compact,
                    )
                  else if (recommended)
                    const Chip(
                      label: Text('Recommended'),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                price,
                style: AppTypography.headingSm.copyWith(
                  color: AppColors.darkGreen,
                ),
              ),
              for (final detail in details) ...[
                const SizedBox(height: 4),
                Text(detail, style: AppTypography.bodyXs),
              ],
              if (expiryText != null) ...[
                const SizedBox(height: 4),
                Text(
                  expiryText!,
                  style: AppTypography.bodyXs.copyWith(
                    color: expiryIsWarning ? AppColors.accent : null,
                  ),
                ),
              ],
              if (statusText != null) ...[
                const SizedBox(height: 8),
                Text(statusText!, style: AppTypography.labelSm),
              ],
              if (footer != null) ...[const SizedBox(height: 8), footer!],
            ],
          ),
        ),
      ),
    );
  }

  Widget _vehicleImage() {
    final url = imageUrl;
    if (url == null || url.isEmpty) {
      return Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: AppColors.light,
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Icon(
          Icons.local_shipping_outlined,
          color: AppColors.darkGreen,
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(
        url,
        width: 52,
        height: 52,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: AppColors.light,
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(
            Icons.local_shipping_outlined,
            color: AppColors.darkGreen,
          ),
        ),
      ),
    );
  }
}
