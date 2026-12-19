import 'package:flutter/material.dart';
import 'package:main/components/app_page_header.dart';
import 'package:main/components/main_button.dart';
import 'package:main/models/shipment.dart';
import 'package:main/services/shipment_service.dart';
import 'package:main/theme/app_theme.dart';

class RatingPage extends StatefulWidget {
  const RatingPage({
    super.key,
    required this.shipmentId,
    this.groupId,
    this.isGroup = false,
    this.existingReview,
  });

  final String shipmentId;
  final String? groupId;
  final bool isGroup;
  final ShipmentReview? existingReview;

  @override
  State<RatingPage> createState() => _RatingPageState();
}

class _RatingPageState extends State<RatingPage> {
  final _service = ShipmentService();
  final _commentController = TextEditingController();

  int? _rating;
  int? _vehicleRating;
  int? _serviceRating;
  final Set<String> _selectedTagIds = {};
  List<ShipmentReviewTag> _availableTags = [];
  bool _isLoadingCatalog = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    if (widget.existingReview != null) {
      _rating = widget.existingReview!.rating;
      _vehicleRating = widget.existingReview!.vehicleRating;
      _serviceRating = widget.existingReview!.serviceRating;
      _commentController.text = widget.existingReview!.comment ?? '';
      _selectedTagIds.addAll(widget.existingReview!.tagIds);
    }
    _loadCatalog();
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _loadCatalog() async {
    try {
      final catalog = await _service.getCatalog();
      if (!mounted) return;
      setState(() {
        _availableTags = catalog.reviewTags
            .where(
              (tag) =>
                  tag.isActive &&
                  (tag.direction == null ||
                      tag.direction == 'customer_to_driver'),
            )
            .toList();
        _isLoadingCatalog = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingCatalog = false);
    }
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    final rating = _rating;
    if (rating == null) {
      setState(
        () => _errorMessage = 'Select a driver rating before submitting.',
      );
      return;
    }
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      ShipmentReview review;
      if (widget.isGroup && widget.groupId != null) {
        review = await _service.submitShipmentGroupReview(
          groupId: widget.groupId!,
          rating: rating,
          vehicleRating: _vehicleRating,
          serviceRating: _serviceRating,
          comment: _commentController.text.trim(),
          tagIds: _selectedTagIds.toList(),
        );
      } else {
        review = await _service.submitShipmentReview(
          shipmentId: widget.shipmentId,
          rating: rating,
          vehicleRating: _vehicleRating,
          serviceRating: _serviceRating,
          comment: _commentController.text.trim(),
          tagIds: _selectedTagIds.toList(),
        );
      }

      if (!mounted) return;
      Navigator.of(context).pop(review);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Thank you for your rating!')),
      );
    } on ShipmentApiException catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = error.message);
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Failed to submit rating: $error');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAlreadyReviewed = widget.existingReview != null;

    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: AppPageHeader(
                title: isAlreadyReviewed ? 'Your Rating' : 'Rate Your Move',
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 16,
                ),
                children: [
                  Text(
                    'How was your experience with the driver?',
                    style: AppTypography.headingSm,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(5, (index) {
                        final star = index + 1;
                        return IconButton(
                          onPressed: isAlreadyReviewed
                              ? null
                              : () => setState(() => _rating = star),
                          icon: Icon(
                            star <= (_rating ?? 0)
                                ? Icons.star
                                : Icons.star_border,
                            color: Colors.amber,
                            size: 36,
                          ),
                        );
                      }),
                    ),
                  ),
                  const SizedBox(height: 24),
                  _buildSubRating('Vehicle rating', _vehicleRating, (val) {
                    if (!isAlreadyReviewed) {
                      setState(() => _vehicleRating = val);
                    }
                  }),
                  const SizedBox(height: 12),
                  _buildSubRating('Service rating', _serviceRating, (val) {
                    if (!isAlreadyReviewed) {
                      setState(() => _serviceRating = val);
                    }
                  }),
                  const SizedBox(height: 24),
                  if (_isLoadingCatalog)
                    const Center(child: CircularProgressIndicator())
                  else if (_availableTags.isNotEmpty) ...[
                    Text('What went well?', style: AppTypography.labelMd),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _availableTags.map((tag) {
                        final isSelected = _selectedTagIds.contains(tag.id);
                        return FilterChip(
                          label: Text(tag.nameEn),
                          selected: isSelected,
                          onSelected: isAlreadyReviewed
                              ? null
                              : (selected) {
                                  setState(() {
                                    if (selected) {
                                      if (_selectedTagIds.length >= 10) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'Maximum 10 tags allowed.',
                                                ),
                                              ),
                                            );
                                        return;
                                      }
                                      _selectedTagIds.add(tag.id);
                                    } else {
                                      _selectedTagIds.remove(tag.id);
                                    }
                                  });
                                },
                          selectedColor: AppColors.darkGreen.withValues(
                            alpha: 0.2,
                          ),
                          checkmarkColor: AppColors.darkGreen,
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 24),
                  ],
                  Text(
                    'Additional comments (optional)',
                    style: AppTypography.labelMd,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _commentController,
                    maxLines: 4,
                    maxLength: 500,
                    readOnly: isAlreadyReviewed,
                    decoration: InputDecoration(
                      hintText: 'Share your feedback about the trip...',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _errorMessage!,
                      style: const TextStyle(color: AppColors.accent),
                    ),
                  ],
                  const SizedBox(height: 32),
                  if (!isAlreadyReviewed)
                    WaslaButton(
                      text: 'Submit rating',
                      isLoading: _isSubmitting,
                      onPressed: _isSubmitting ? null : _submit,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSubRating(
    String title,
    int? currentVal,
    ValueChanged<int?> onChanged,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.light,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(child: Text(title, style: AppTypography.bodySm)),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(5, (index) {
              final star = index + 1;
              return InkWell(
                onTap: () => onChanged(currentVal == star ? null : star),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    currentVal != null && star <= currentVal
                        ? Icons.star
                        : Icons.star_border,
                    color: Colors.amber,
                    size: 20,
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}
