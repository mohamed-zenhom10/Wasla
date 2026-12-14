import 'dart:async';
import 'package:flutter/services.dart' show SystemNavigator;

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:main/components/app_page_header.dart';
import 'package:main/components/customer_tracking_map.dart';
import 'package:main/components/main_button.dart';
import 'package:main/components/second_button.dart';
import 'package:main/models/shipment.dart';
import 'package:main/pages/group_pickup_page.dart';
import 'package:main/pages/group_stops_page.dart';
import 'package:main/pages/group_quotes_page.dart';
import 'package:main/services/shipment_group_service.dart';
import 'package:main/pages/cargo_category_page.dart';
import 'package:main/pages/capture_cargo_page.dart';
import 'package:main/pages/location_picker_page.dart';
import 'package:main/pages/messages_page.dart';
import 'package:main/pages/notifications_page.dart';
import 'package:main/pages/profile_page.dart';
import 'package:main/pages/vehicle_small_page.dart';
import 'package:main/pages/your_activity_page.dart';
import 'package:main/pages/wallet_page.dart';
import 'package:main/models/wallet.dart';
import 'package:main/services/auth_service.dart';
import 'package:main/services/cargo_order_service.dart';
import 'package:main/services/notification_service.dart';
import 'package:main/services/shipment_service.dart';
import 'package:main/services/wallet_service.dart';
import 'package:main/theme/app_theme.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.isPreview = false, this.initialTab = 0});

  final bool isPreview;
  final int initialTab;

  @override
  HomeScreenState createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> {
  static HomeScreenState? _instance;
  final _pickupController = TextEditingController();
  final _destinationController = TextEditingController();
  final ShipmentService _service = ShipmentService();
  final WalletService _walletService = WalletService();
  ShipmentCatalog? _catalog;
  Wallet? _wallet;
  int _selectedTab = 0;
  String? _customerName;
  LatLng? _pickupPoint;
  LatLng? _destinationPoint;
  final List<CargoOrderDraft> _activeBookingDrafts = <CargoOrderDraft>[];
  final Set<String> _submittedShipmentIds = <String>{};
  int _unreadCount = 0;
  Timer? _pollingTimer;

  static HomeScreenState? get instance => _instance;

  void clearActiveBookingDraft() {
    _activeBookingDrafts.clear();
  }

  void resetLocationSelection() {
    _pickupController.clear();
    _destinationController.clear();
    _pickupPoint = null;
    _destinationPoint = null;
    if (mounted) setState(() {});
  }

  void markShipmentSubmitted(String shipmentId) {
    _submittedShipmentIds.add(shipmentId);
    _activeBookingDrafts.removeWhere(
      (draft) => draft.shipment?.id == shipmentId,
    );
  }

  @override
  void initState() {
    super.initState();
    _instance = this;
    _selectedTab = widget.initialTab.clamp(0, _tabNames.length - 1);
    if (!widget.isPreview) _loadCustomerName();
    _loadCatalog();
    _loadWallet();
    _scheduleNotificationPolling();
  }

  void _scheduleNotificationPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      _loadUnreadCount();
    });
    _loadUnreadCount();
  }

  Future<void> _loadUnreadCount() async {
    try {
      final countData = await NotificationService().getUnreadCount();
      if (!mounted) return;
      setState(() => _unreadCount = countData.count);
    } catch (_) {}
  }

  Future<void> _loadCustomerName() async {
    final session = await AuthService.loadSession();
    if (!mounted) return;
    setState(() => _customerName = session?.fullName);
  }

  Future<void> _loadCatalog() async {
    try {
      final catalog = await _service.getCatalog();
      if (mounted) setState(() => _catalog = catalog);
    } catch (error) {
      if (mounted) setState(() => _catalog = null);
    }
  }

  Future<void> _loadWallet() async {
    try {
      final wallet = await _walletService.getWallet();
      if (mounted) setState(() => _wallet = wallet);
    } catch (error) {
      if (mounted) setState(() => _wallet = null);
    }
  }

  void setTab(int index) {
    final safeIndex = index.clamp(0, _tabNames.length - 1);
    if (mounted && _selectedTab != safeIndex) {
      setState(() => _selectedTab = safeIndex);
    }
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    if (_instance == this) _instance = null;
    _pickupController.dispose();
    _destinationController.dispose();
    super.dispose();
  }

  Future<void> _pickLocation({required bool isPickup}) async {
    final result = await Navigator.of(context).push<PickedLocation>(
      MaterialPageRoute(
        builder: (_) => LocationPickerPage(
          title: isPickup ? 'Pickup location' : 'Drop-off location',
          initialPoint: isPickup ? _pickupPoint : _destinationPoint,
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      if (isPickup) {
        _pickupController.text = result.address;
        _pickupPoint = result.point;
      } else {
        _destinationController.text = result.address;
        _destinationPoint = result.point;
      }
    });
  }

  void _requestMove() {
    _startOrder();
  }

  void _createGroupOrder() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GroupPickupPage(
          onComplete: (data) async {
            final pickup = data.$1;
            final helpersCount = data.$2;
            final paymentMethod = data.$3;
            final farePaidBy = data.$4;
            // Step 1: Create the group order via API to get a groupId
            final service = ShipmentGroupService();
            try {
              final group = await service.createGroupOrder(
                pickup: pickup,
                helpersCount: helpersCount,
              );
              if (!mounted) return;

              // Step 2: Navigate to GroupStopsPage with the groupId to manage stops
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => GroupStopsPage(
                    groupId: group.id,
                    initialPickup: pickup,
                    initialHelpersCount: helpersCount,
                    paymentMethod: paymentMethod,
                    farePaidBy: farePaidBy,
                    onComplete: (stops) async {
                      // Stops have been added to the group via API in GroupStopsPage
                      // Step 3: Navigate to GroupQuotesPage with the groupId
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => GroupQuotesPage(
                            groupId: group.id,
                            onDriverRequested: () async {
                              try {
                                final service = ShipmentGroupService();
                                await service.requestDriver(group.id);
                                if (!mounted) return;
                                Navigator.of(context).pop(); // Pop GroupQuotesPage
                                Navigator.of(context).pop(); // Pop GroupStopsPage
                              } catch (e) {
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('Failed to request driver: $e')),
                                );
                              }
                            },
                          ),
                        ),
                      );
                    },
                  ),
                ),
              );
            } catch (e) {
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Failed to create group order: $e')),
              );
            }
          },
        ),
      ),
    );
  }

  bool _hasBookingData(CargoOrderDraft draft) {
    final pickup = draft.pickupAddress.trim();
    final destination = draft.dropoffAddress.trim();
    return pickup.isNotEmpty ||
        destination.isNotEmpty ||
        draft.pickupLatitude != null ||
        draft.dropoffLatitude != null;
  }

  void _startOrder({bool useAiEstimate = false}) {
    final draft = CargoOrderDraft()
      ..pickup = _pickupController.text.trim()
      ..destination = _destinationController.text.trim()
      ..pickupLatitude = _pickupPoint?.latitude
      ..pickupLongitude = _pickupPoint?.longitude
      ..dropoffLatitude = _destinationPoint?.latitude
      ..dropoffLongitude = _destinationPoint?.longitude
      ..useAiEstimate = useAiEstimate
      ..catalog = _catalog
      ..paymentMethod = _wallet?.defaultPaymentMethod ?? 'cash';
    if (draft.paymentMethod == 'wallet') {
      final balance = double.tryParse(_wallet?.balance ?? '0') ?? 0;
      if (balance < 0) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Top up your wallet before requesting a shipment.'),
            ),
          );
        }
        return;
      }
    }
    // Add draft to the list instead of replacing - each draft is independent
    setState(() {
      if (_hasBookingData(draft)) {
        // Check if a draft with the same shipment already exists
        final alreadyExists = _activeBookingDrafts.any(
          (existing) => existing.shipment?.id == draft.shipment?.id,
        );
        if (!alreadyExists) {
          _activeBookingDrafts.add(draft);
        }
      }
      // If draft has no data, don't clear existing drafts - just don't add a new one
    });
    // Clear Home map selections now that the booking data lives in the draft
    _pickupController.clear();
    _destinationController.clear();
    _pickupPoint = null;
    _destinationPoint = null;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => useAiEstimate
            ? CaptureCargoPage(draft: draft)
            : CargoCategoryPage(draft: draft),
      ),
    );
  }

  void _resumeDraft(CargoOrderDraft draft) {
    final shipment = draft.shipment;
    if (shipment != null && _submittedShipmentIds.contains(shipment.id)) {
      return;
    }
    if (shipment != null &&
        (shipment.status == 'searching_driver' ||
            shipment.status == 'driver_assigned' ||
            shipment.status == 'in_progress')) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => VehiclesSmallPage(draft: draft),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => CargoCategoryPage(draft: draft)),
    );
  }

  void _resumeOrder() {
    for (final draft in _activeBookingDrafts) {
      final shipment = draft.shipment;
      if (shipment != null && _submittedShipmentIds.contains(shipment.id)) {
        continue;
      }
      _resumeDraft(draft);
      return;
    }
  }

  void _handleTripsTap() {
    setTab(1);
  }

  void _goToHome() {
    setTab(0);
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const AppLogo(size: 40),
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        icon: const Icon(
                          Icons.notifications_none,
                          color: AppColors.darkGreen,
                        ),
                        onPressed: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const NotificationsPage(),
                            ),
                          );
                          if (mounted) _loadUnreadCount();
                        },
                      ),
                      if (_unreadCount > 0)
                        Positioned(
                          right: -6,
                          top: -6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.accent,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            constraints: const BoxConstraints(
                              minWidth: 16,
                              minHeight: 16,
                            ),
                            child: Text(
                              _unreadCount > 99 ? '99+' : '$_unreadCount',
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
                ],
              ),
              if (widget.isPreview) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.light,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'Preview only - not signed in',
                    style: TextStyle(color: AppColors.darkGreen, fontSize: 11),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                _customerName == null ? 'Welcome' : 'Morning, $_customerName',
                style: AppTypography.headingSm.copyWith(
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 16),
              CustomerMapPreview(
                pickup: _pickupPoint,
                destination: _destinationPoint,
                height: 250,
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => LocationPickerPage(
                        title: 'Map view',
                        viewOnly: true,
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.map_outlined, size: 18),
                  label: const Text('View map'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.darkGreen,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Where are you moving\nsomething?',
                style: TextStyle(
                  color: AppColors.darkGreen,
                  fontSize: 20,
                  height: 1.25,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.light,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    _LocationInput(
                      controller: _pickupController,
                      icon: Icons.radio_button_checked,
                      hint: 'Pickup location',
                      onTap: () => _pickLocation(isPickup: true),
                    ),
                    const Divider(height: 1),
                    _LocationInput(
                      controller: _destinationController,
                      icon: Icons.location_on_outlined,
                      hint: 'Where to?',
                      onTap: () => _pickLocation(isPickup: false),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              MainButton(
                text: 'Move something',
                onPressed: _requestMove,
                borderRadius: 8,
              ),
              const SizedBox(height: 12),
              WaslaButtonTwo(
                text: 'Create Group Order',
                onPressed: _createGroupOrder,
                borderRadius: 8,
              ),
              if (_activeBookingDrafts.isNotEmpty) ...[
                for (final draft in _activeBookingDrafts) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.light,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      boxShadow: [AppShadows.card],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                draft.category,
                                style: AppTypography.bodyMd.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.darkGreen,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.white,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.full,
                                ),
                                border: Border.all(
                                  color: AppColors.borderLight,
                                ),
                              ),
                              child: Text(
                                draft.shipment?.status ?? 'draft',
                                style: AppTypography.labelSm.copyWith(
                                  color: AppColors.darkGreen,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Shipment #${draft.shipment?.id ?? '—'}',
                          style: AppTypography.labelSm.copyWith(
                            color: AppColors.gray,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.white,
                            borderRadius: BorderRadius.circular(AppRadius.md),
                            border: Border.all(color: AppColors.borderLight),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _ResumeRouteLocation(
                                icon: Icons.location_on_outlined,
                                label: 'From',
                                address: draft.pickupAddress,
                              ),
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 8),
                                child: Icon(
                                  Icons.arrow_forward,
                                  size: 14,
                                  color: AppColors.accent,
                                ),
                              ),
                              _ResumeRouteLocation(
                                icon: Icons.location_on_outlined,
                                label: 'To',
                                address: draft.dropoffAddress,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        WaslaButton(
                          text: 'Resume move',
                          onPressed: _resumeOrder,
                          variant: WaslaButtonVariant.secondary,
                          borderRadius: AppRadius.md,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.light,
                  border: Border.all(color: AppColors.accent, width: 1.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.auto_awesome, size: 20),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Not sure which truck you need?',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Let Wasla choose it for you.',
                      style: TextStyle(fontSize: 12),
                    ),
                    TextButton.icon(
                      onPressed: () => _startOrder(useAiEstimate: true),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.darkGreen,
                        padding: const EdgeInsets.only(top: 8),
                      ),
                      iconAlignment: IconAlignment.end,
                      icon: const Icon(Icons.arrow_forward, size: 16),
                      label: const Text(
                        'Estimate my cargo',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      YourActivityPage(isPreview: widget.isPreview),
      const MessagesPage(),
      const WalletPage(),
      ProfilePage(isActive: _selectedTab == 4, onNavigateToTab: setTab),
    ];

    final scaffold = Scaffold(
      backgroundColor: AppColors.white,
      body: IndexedStack(index: _selectedTab, children: pages),
      bottomNavigationBar: SafeArea(
        top: false,
        child: BottomNavigationBar(
          currentIndex: _selectedTab,
          type: BottomNavigationBarType.fixed,
          selectedItemColor: AppColors.accent,
          unselectedItemColor: AppColors.darkGreen,
          selectedFontSize: 10,
          unselectedFontSize: 10,
          onTap: (index) {
            if (index == 1) {
              _handleTripsTap();
              return;
            }
            if (index == 0) {
              _goToHome();
              return;
            }
            setTab(index);
          },
          items: [
            BottomNavigationBarItem(
              icon: _BottomNavIcon(
                assetPath: 'assets/bottombar/home.png',
                selected: _selectedTab == 0,
                activeColor: AppColors.accent,
                inactiveColor: AppColors.darkGreen,
              ),
              label: 'Home',
            ),
            BottomNavigationBarItem(
              icon: _BottomNavIcon(
                assetPath: 'assets/bottombar/route.png',
                selected: _selectedTab == 1,
                activeColor: AppColors.accent,
                inactiveColor: AppColors.darkGreen,
              ),
              label: 'Trips',
            ),
            BottomNavigationBarItem(
              icon: _BottomNavIcon(
                assetPath: 'assets/bottombar/message-circle.png',
                selected: _selectedTab == 2,
                activeColor: AppColors.accent,
                inactiveColor: AppColors.darkGreen,
              ),
              label: 'Messages',
            ),
            BottomNavigationBarItem(
              icon: _BottomNavIcon(
                assetPath: 'assets/bottombar/wallet.png',
                selected: _selectedTab == 3,
                activeColor: AppColors.accent,
                inactiveColor: AppColors.darkGreen,
              ),
              label: 'Wallet',
            ),
            BottomNavigationBarItem(
              icon: _BottomNavIcon(
                assetPath: 'assets/bottombar/user-round.png',
                selected: _selectedTab == 4,
                activeColor: AppColors.accent,
                inactiveColor: AppColors.darkGreen,
              ),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) return;
        if (_selectedTab != 0) {
          setTab(0);
        } else {
          _showExitConfirmation();
        }
      },
      child: scaffold,
    );
  }

  Future<void> _showExitConfirmation() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Exit Wasla'),
        content: const Text('Are you sure you want to leave the app?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('No'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Yes'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      SystemNavigator.pop();
    }
  }
}

const _tabNames = ['Home', 'Trips', 'Messages', 'Wallet', 'Profile'];

class _LocationInput extends StatelessWidget {
  const _LocationInput({
    required this.controller,
    required this.icon,
    required this.hint,
    required this.onTap,
  });

  final TextEditingController controller;
  final IconData icon;
  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: AppColors.darkGreen, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: TextField(
            controller: controller,
            readOnly: true,
            onTap: onTap,
            style: const TextStyle(color: AppColors.darkGreen, fontSize: 13),
            decoration: InputDecoration(
              hintText: hint,
              border: InputBorder.none,
              hintStyle: const TextStyle(color: AppColors.darkGreen),
            ),
          ),
        ),
        const Icon(Icons.chevron_right, size: 18, color: AppColors.darkGreen),
      ],
    );
  }
}

class _BottomNavIcon extends StatelessWidget {
  const _BottomNavIcon({
    required this.assetPath,
    required this.selected,
    required this.activeColor,
    required this.inactiveColor,
  });

  final String assetPath;
  final bool selected;
  final Color activeColor;
  final Color inactiveColor;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      assetPath,
      width: 24,
      height: 24,
      color: selected ? activeColor : inactiveColor,
      colorBlendMode: BlendMode.srcIn,
    );
  }
}

class _ResumeRouteLocation extends StatelessWidget {
  const _ResumeRouteLocation({
    required this.icon,
    required this.label,
    required this.address,
  });

  final IconData icon;
  final String label;
  final String address;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppColors.accent),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: AppTypography.labelSm.copyWith(
                  color: AppColors.gray,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                address,
                style: AppTypography.bodySm.copyWith(
                  color: AppColors.darkGreen,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
