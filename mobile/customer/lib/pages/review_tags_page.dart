import 'package:flutter/material.dart';
import 'package:main/components/app_page_header.dart';
import 'package:main/components/main_button.dart';
import 'package:main/models/shipment.dart';
import 'package:main/services/language_service.dart';
import 'package:main/services/shipment_service.dart';
import 'package:main/theme/app_theme.dart';

class ReviewTagsPage extends StatefulWidget {
  const ReviewTagsPage({super.key, this.tags = const []});

  final List<ShipmentReviewTag> tags;

  @override
  State<ReviewTagsPage> createState() => _ReviewTagsPageState();
}

class _ReviewTagsPageState extends State<ReviewTagsPage> {
  final _service = ShipmentService();
  late List<ShipmentReviewTag> _tags;
  bool _isLoading = true;
  String? _error;
  final List<String> _selectedTagIds = [];
  int? _rating;
  final TextEditingController _commentController = TextEditingController();
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _tags = widget.tags;
    if (widget.tags.isEmpty) {
      _load();
    }
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final catalog = await _service.getCatalog();
      if (!mounted) return;
      setState(() => _tags = catalog.reviewTags);
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Review tags could not be loaded.');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        foregroundColor: AppColors.darkGreen,
        elevation: 0,
        leading: BackButton(),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          children: [
            const AppPageHeader(title: 'How was your move?'),
            const SizedBox(height: 18),
            if (_isLoading)
              const Center(child: CircularProgressIndicator())
            else ...[
              if (_error != null) ...[
                Text(
                  _error!,
                  style: const TextStyle(color: AppColors.accent),
                ),
                const SizedBox(height: 12),
              ],
              if (_tags.isEmpty)
                const Text('No review tags are available yet.')
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final tag in _tags.where((item) => item.isActive))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: ChoiceChip(
                          label: Text(
                            LanguageService.displayName(tag.nameAr, tag.nameEn),
                          ),
                          selected: _selectedTagIds.contains(tag.id),
                          onSelected: (selected) {
                            setState(() {
                              if (selected) {
                                if (!_selectedTagIds.contains(tag.id)) {
                                  _selectedTagIds.add(tag.id);
                                }
                              } else {
                                _selectedTagIds.remove(tag.id);
                              }
                            });
                          },
                        ),
                      ),
                  ],
                ),
              const SizedBox(height: 24),
              _buildStarRating(),
              if (_tags.isNotEmpty) ...[
                const SizedBox(height: 16),
                TextField(
                  controller: _commentController,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'Add a comment (optional)',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                  ),
                ),
              ],
              if (_submitted)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    'Thanks! Your feedback was recorded.',
                    style: AppTypography.bodySm.copyWith(color: AppColors.success),
                    textAlign: TextAlign.center,
                  ),
                ),
              const SizedBox(height: 24),
              WaslaButton(
                text: 'Submit',
                isLoading: _isLoading,
                onPressed: (_selectedTagIds.isNotEmpty ||
                        _rating != null ||
                        _commentController.text.trim().isNotEmpty)
                    ? _submitFeedback
                    : null,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStarRating() {
    final starWidgets = <Widget>[];
    for (var value = 1; value <= 5; value++) {
      final selected = _rating != null && _rating! >= value;
      starWidgets.add(
        IconButton(
          onPressed: () => setState(() => _rating = value),
          icon: Icon(
            selected ? Icons.star : Icons.star_border,
            size: 40,
            color: selected ? AppColors.accent : AppColors.gray,
          ),
        ),
      );
      if (value < 5) {
        starWidgets.add(const SizedBox(width: 8));
      }
    }
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: starWidgets,
        ),
        const SizedBox(height: 8),
        Text(
          _rating == null
              ? 'Tap a star to rate your move.'
              : 'You rated your move $_rating out of 5 stars.',
          style: AppTypography.bodySm,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  void _submitFeedback() {
    if (_selectedTagIds.isEmpty &&
        _rating == null &&
        _commentController.text.trim().isEmpty) {
      return;
    }
    setState(() => _submitted = true);
  }
}
