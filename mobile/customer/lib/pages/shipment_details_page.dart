import 'package:flutter/material.dart';
import 'package:main/components/main_button.dart';
import 'package:main/models/shipment.dart';
import 'package:main/pages/chat_page.dart';
import 'package:main/pages/driver_matching_page.dart';
import 'package:main/screens/home_screen.dart';
import 'package:main/pages/review_tags_page.dart';
import 'package:main/services/chat_service.dart';
import 'package:main/services/shipment_service.dart';
import 'package:main/services/wallet_service.dart';
import 'package:main/theme/app_theme.dart';
import 'package:main/utils/pickup_time.dart';
import 'package:main/utils/restart_shipment_flow.dart';

class ShipmentDetailsPage extends StatefulWidget {
  const ShipmentDetailsPage({
    super.key,
    required this.shipmentId,
    this.initialShipment,
    this.readOnly = false,
  });

  final String shipmentId;
  final Shipment? initialShipment;
  final bool readOnly;

  @override
  State<ShipmentDetailsPage> createState() => _ShipmentDetailsPageState();
}

class _ShipmentDetailsPageState extends State<ShipmentDetailsPage> {
  final _service = ShipmentService();
  final _walletService = WalletService();
  Shipment? _shipment;
  String? _errorMessage;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _shipment = widget.initialShipment;
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      _shipment = await _service.getShipment(widget.shipmentId);
    } on ShipmentApiException catch (error) {
      _errorMessage = error.message;
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _requestShipment() async {
    final shipment = _shipment;
    if (shipment == null || _isLoading) return;
    if (!await _walletService.hasUsableBalance()) {
      setState(() {
        _errorMessage = 'Your wallet balance is negative. Top up your wallet before requesting this shipment.';
      });
      return;
    }
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final updated = await _service.requestShipment(shipment);
      if (shipment.paymentMethod == 'wallet') {
        await _walletService.getWallet();
      }
      if (!mounted) return;
      final homeState = HomeScreenState.instance;
      homeState?.markShipmentSubmitted(updated.id);
      setState(() => _shipment = updated);
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DriverMatchingPage(shipmentId: updated.id),
        ),
      );
    } on ShipmentApiException catch (error) {
      final message = error.code == 'WALLET_NEGATIVE'
          ? 'Your wallet balance is negative. Top up your wallet before requesting this shipment.'
          : error.code == 'WALLET_TOO_LOW'
          ? 'The wallet balance is too low for this shipment. Top up your wallet or choose cash for the recipient to pay.'
          : error.message;
      if (mounted) setState(() => _errorMessage = message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _openReviewTags() async {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const ReviewTagsPage()));
  }

  Future<void> _withdrawPrice() async {
    final shipment = _shipment;
    if (shipment == null || shipment.acceptedQuote == null || _isLoading) {
      return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Withdraw accepted price?'),
        content: const Text(
          'This cancels the accepted price. The shipment will become editable and require new prices.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep price'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Withdraw price'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      _shipment = await _service.withdrawPrice(shipment);
    } on ShipmentApiException catch (error) {
      _errorMessage = error.message;
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
    if (mounted) {
      await restartShipmentFlowFromFirstStep(
        context,
        shipment: _shipment,
        onCatalogError: (message) {
          if (mounted) {
            setState(() => _errorMessage = message);
          }
        },
      );
    }
  }

  Future<void> _editDraft(Shipment shipment) async {
    await restartShipmentFlowFromFirstStep(
      context,
      shipment: shipment,
      onCatalogError: (message) {
        if (mounted) {
          setState(() => _errorMessage = message);
        }
      },
    );
  }

  Future<void> _cancelDraft(Shipment shipment) async {
    if (_isLoading || shipment.status != 'draft') return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel draft shipment?'),
        content: const Text(
          'The draft will be cancelled and remain in your Cancelled activity.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep draft'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancel shipment'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      await _service.cancelShipment(
        shipment,
        reason: 'Customer cancelled draft',
      );
      await _refresh();
    } on ShipmentApiException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shipment = _shipment;
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        title: Text('Shipment #${widget.shipmentId}'),
        backgroundColor: AppColors.white,
        foregroundColor: AppColors.darkGreen,
        actions: [
          IconButton(
            onPressed: _isLoading ? null : _refresh,
            tooltip: 'Refresh shipment',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: shipment == null && _isLoading
          ? const Center(child: CircularProgressIndicator())
          : shipment == null
          ? _messageState(_errorMessage ?? 'Shipment details are unavailable.')
          : ListView(
              padding: const EdgeInsets.all(24),
              children: [
                if (_errorMessage != null) _messageState(_errorMessage!),
                _section('Status', [
                  Text(
                    TripStatusStyle.label(shipment.status),
                    style: AppTypography.headingSm,
                  ),
                  if (shipment.acceptedQuote != null)
                    Text(
                      'Price accepted · ${shipment.acceptedQuote!.customerAmount}',
                      style: AppTypography.bodyMd,
                    ),
                  if (shipment.acceptedQuote != null)
                    const Text(
                      'A driver has not been assigned by this action.',
                    ),
                ]),
                const SizedBox(height: 12),
                _section('Cargo', [
                  _row('Category ID', shipment.cargoCategoryId),
                  _row('Description', shipment.cargoDescription),
                  _row('Items', shipment.itemCount?.toString()),
                  _row('Helpers', shipment.helpersCount?.toString()),
                  _row('Fragile', shipment.isFragile?.toString()),
                ]),
                const SizedBox(height: 12),
                _section('Route', [
                  _row('Pickup', shipment.pickup?.address),
                  _row('Drop-off', shipment.dropoff?.address),
                  _row(
                    'Pickup time',
                    formatPickupTime(
                      shipment.pickupWindowStart ?? shipment.pickupAt,
                    ),
                  ),
                ]),
                if (shipment.acceptedQuote != null &&
                    shipment.deliveryCode != null) ...[
                  const SizedBox(height: 12),
                  _section('Delivery code', [
                    Text(
                      shipment.deliveryCode!,
                      style: AppTypography.headingSm,
                    ),
                    const Text(
                      'Share this code with the driver at delivery only.',
                    ),
                  ]),
                ],
                if (shipment.photos.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _section('Cargo photos', [
                    for (final photo in shipment.photos)
                      ListTile(
                        leading: const Icon(Icons.photo_outlined),
                        title: Text('Photo ${photo.id}'),
                        subtitle: const Text(
                          'Photo link expires one hour after retrieval.',
                        ),
                        trailing: IconButton(
                          onPressed: () => _openPhoto(photo),
                          icon: const Icon(Icons.open_in_new),
                        ),
                      ),
                  ]),
                ],
                if (shipment.timeline.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _section('Timeline', [
                    for (final entry in shipment.timeline)
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.circle, size: 10),
                        title: Text(entry.to),
                        subtitle: Text(
                          [
                            entry.by,
                            if (entry.at != null)
                              entry.at!.toLocal().toString(),
                          ].join(' · '),
                        ),
                      ),
                  ]),
                ],
                if (!widget.readOnly && shipment.status == 'delivered') ...[
                  WaslaButton(
                    text: 'How was your move?',
                    variant: WaslaButtonVariant.secondary,
                    isLoading: _isLoading,
                    onPressed: _isLoading ? null : _openReviewTags,
                  ),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 12),
                _ChatBadgeButton(shipmentId: shipment.id, chat: shipment.chat),
                const SizedBox(height: 18),
                if (!widget.readOnly &&
                    shipment.status != 'cancelled' &&
                    shipment.acceptedQuote != null) ...[
                  if (shipment.status != 'searching_driver' &&
                      shipment.status != 'driver_assigned' &&
                      shipment.status != 'in_progress' &&
                      shipment.status != 'delivered') ...[
                    WaslaButton(
                      text: 'Confirm shipment',
                      variant: WaslaButtonVariant.primary,
                      isLoading: _isLoading,
                      onPressed: _isLoading ? null : _requestShipment,
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (shipment.status != 'delivered' &&
                      shipment.status != 'in_progress')
                    WaslaButton(
                      text: 'Withdraw accepted price',
                      variant: WaslaButtonVariant.secondary,
                      isLoading: _isLoading,
                      onPressed: _isLoading ? null : _withdrawPrice,
                    ),
                ] else if (!widget.readOnly &&
                    shipment.status != 'cancelled' &&
                    shipment.isEditable) ...[
                  WaslaButton(
                    text: 'Edit draft shipment',
                    variant: WaslaButtonVariant.primary,
                    onPressed: _isLoading ? null : () => _editDraft(shipment),
                  ),
                  const SizedBox(height: 8),
                  WaslaButton(
                    text: 'Cancel draft shipment',
                    variant: WaslaButtonVariant.secondary,
                    isLoading: _isLoading,
                    onPressed: _isLoading ? null : () => _cancelDraft(shipment),
                  ),
                ],
              ],
            ),
    );
  }

  void _openPhoto(ShipmentPhoto photo) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Cargo photo')),
          body: Center(
            child: Image.network(
              photo.url,
              errorBuilder: (_, _, _) =>
                  const Text('This temporary photo link has expired.'),
            ),
          ),
        ),
      ),
    );
  }

  Widget _section(String title, List<Widget> children) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.light,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppTypography.labelSm),
        const SizedBox(height: 10),
        ...children,
      ],
    ),
  );

  Widget _row(String label, String? value) => Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 105, child: Text(label, style: AppTypography.bodyXs)),
        Expanded(child: Text(value?.isNotEmpty == true ? value! : '—')),
      ],
    ),
  );

  Widget _messageState(String message) => Padding(
    padding: const EdgeInsets.all(16),
    child: Text(message, style: AppTypography.bodySm),
  );
}

class _ChatBadgeButton extends StatefulWidget {
  const _ChatBadgeButton({required this.shipmentId, this.chat});

  final String shipmentId;
  final Map<String, dynamic>? chat;

  @override
  State<_ChatBadgeButton> createState() => _ChatBadgeButtonState();
}

class _ChatBadgeButtonState extends State<_ChatBadgeButton> {
  final _chatService = ChatService();
  int _unreadCount = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    // If chat metadata is available from shipment, use it immediately
    final chatUnreadCount = widget.chat?['unreadCount'];
    if (chatUnreadCount is int) {
      _unreadCount = chatUnreadCount;
      _loading = false;
    } else {
      _loadUnreadCount();
    }
  }

  Future<void> _loadUnreadCount() async {
    try {
      final meta = await _chatService.getShipmentChatMeta(widget.shipmentId);
      if (mounted) {
        setState(() {
          _unreadCount = meta.unreadCount;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _onChatOpened() async {
    // Wait for chat page to close and then refresh unread count
    await _loadUnreadCount();
  }

  @override
  Widget build(BuildContext context) {
    // Chat is null before driver accepts - no button
    final chat = widget.chat;
    if (chat == null) {
      return const SizedBox.shrink();
    }

    // Check if chat is open (driver accepted)
    final isOpen = chat['open'] == true;
    final label = _loading
        ? 'Chat'
        : _unreadCount > 0
        ? 'Chat ($_unreadCount)'
        : 'Chat';

    return OutlinedButton.icon(
      onPressed: _loading
          ? null
          : () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ChatPage(
                    shipmentId: widget.shipmentId,
                    readOnly: !isOpen, // read-only when chat.open == false
                  ),
                ),
              );
              // Refresh unread count after returning from chat
              await _onChatOpened();
            },
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          const Icon(Icons.chat_bubble_outline),
          if (!_loading && _unreadCount > 0)
            Positioned(
              right: -6,
              top: -6,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: const BoxDecoration(
                  color: AppColors.accent,
                  shape: BoxShape.circle,
                ),
                constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                child: Text(
                  _unreadCount > 9 ? '9+' : '$_unreadCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
        ],
      ),
      label: Text(label),
    );
  }
}
