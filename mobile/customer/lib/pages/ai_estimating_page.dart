import 'package:flutter/material.dart';
import 'package:main/components/main_button.dart';
import 'package:main/pages/vehicle_small_page.dart';
import 'package:main/services/cargo_order_service.dart';
import 'package:main/theme/app_theme.dart';

class AiEstimatingPage extends StatelessWidget {
  const AiEstimatingPage({super.key, required this.draft});

  final CargoOrderDraft draft;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    tooltip: 'Back',
                    icon: const Icon(Icons.arrow_back, size: 24),
                  ),
                  const Spacer(),
                  Text('WASLA AI', style: AppTypography.eyebrow),
                  const SizedBox(width: 48),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                children: [
                  const SizedBox(height: 32),
                  const Icon(
                    Icons.auto_awesome,
                    size: 64,
                    color: AppColors.accent,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    draft.aiProducts.isEmpty
                        ? 'No cargo photo has been analyzed'
                        : 'Cargo photo estimate',
                    style: AppTypography.headingSm.copyWith(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      height: 1.45,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    draft.aiProducts.isEmpty
                        ? 'Go back to cargo photos, add a photo, and choose Analyze cargo photo to get dimensions and weight estimates.'
                        : 'These visual estimates were added to your cargo details. Review them before choosing a vehicle.',
                    style: AppTypography.bodyMd,
                    textAlign: TextAlign.center,
                  ),
                  if (draft.aiProducts.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    for (final product in draft.aiProducts)
                      Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(product.name, style: AppTypography.labelMd),
                              const SizedBox(height: 8),
                              Text(
                                'Quantity: ${product.quantity} · '
                                'Assembled dimensions (L × W × H): '
                                '${product.dimensionsLabel} cm',
                                style: AppTypography.bodySm,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                product.disassemblyDescription,
                                style: AppTypography.bodySm,
                              ),
                              if (product.isDisassemblable == true) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Largest part after disassembly (L × W × H): '
                                  '${product.disassembledDimensionsLabel} cm',
                                  style: AppTypography.bodySm,
                                ),
                              ],
                              const SizedBox(height: 4),
                              Text(
                                'Packed loading envelope (L × W × H): '
                                '${product.packedDimensionsLabel} cm · '
                                'space per item: ${product.packedSpaceLabel} m³',
                                style: AppTypography.bodySm,
                              ),
                              if (product.packingNote.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Packing estimate: ${product.packingNote}',
                                  style: AppTypography.bodySm,
                                ),
                              ],
                              if (product
                                  .visibleProductReference
                                  .isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Visible label/spec: '
                                  '${product.visibleProductReference}',
                                  style: AppTypography.bodySm,
                                ),
                              ],
                              const SizedBox(height: 4),
                              Text(
                                'Dimension source: '
                                '${product.dimensionSourceDescription}',
                                style: AppTypography.bodySm,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Estimated weight: ${product.weightLabel} kg · '
                                'Material: ${product.material}',
                                style: AppTypography.bodySm,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Suggested vehicle: ${product.vehicleType} · '
                                'Confidence: ${(product.confidence * 100).round()}%',
                                style: AppTypography.bodySm,
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (draft.aiRecommendedVehicleTypeCode case final code?)
                      Card(
                        color: AppColors.light,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'AI-recommended vehicle: '
                                '${draft.aiRecommendedVehicleTypeName ?? code}',
                                style: AppTypography.labelMd,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'This vehicle will be selected by default. You can choose a different available vehicle.',
                                style: AppTypography.bodySm,
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (draft.totalAiPackedSpaceMinM3 case final min?) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Estimated total cargo space after packing: '
                        '${min.toStringAsFixed(2)}–'
                        '${(draft.totalAiPackedSpaceMaxM3 ?? min).toStringAsFixed(2)} m³',
                        style: AppTypography.labelMd,
                        textAlign: TextAlign.center,
                      ),
                    ],
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.light,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'AI dimensions and weights are approximate visual estimates, not physical measurements.',
                        style: AppTypography.bodySm,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: WaslaButton(
                text: 'Review vehicle prices',
                variant: WaslaButtonVariant.primary,
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => VehiclesSmallPage(draft: draft),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
