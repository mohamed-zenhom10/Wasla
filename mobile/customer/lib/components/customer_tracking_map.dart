import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:main/models/shipment.dart';
import 'package:main/models/shipment_group.dart';
import 'package:main/services/tomtom_routing_service.dart';
import 'package:url_launcher/url_launcher.dart';

class CustomerTrackingMap extends StatefulWidget {
  const CustomerTrackingMap({
    super.key,
    required this.shipment,
    this.tracking,
    this.height = 280,
    this.routing,
  }) : group = null,
       assert(shipment != null);

  const CustomerTrackingMap.forGroup({
    super.key,
    required this.group,
    this.height = 280,
    this.routing,
  }) : shipment = null,
       tracking = null,
       assert(group != null);

  final Shipment? shipment;
  final ShipmentGroup? group;
  final ShipmentTracking? tracking;
  final double height;
  final TomTomRoutingService? routing;

  @override
  State<CustomerTrackingMap> createState() => _CustomerTrackingMapState();
}

class _CustomerTrackingMapState extends State<CustomerTrackingMap> {
  static const _fallbackCenter = LatLng(30.0444, 31.2357);
  static const _night = Color(0xFF0E1721);
  static const _accent = Color(0xFF55E6B1);
  static const _pickupColor = Color(0xFF1F8A70);
  static const _deliveryColor = Color(0xFFFFC857);

  final _mapController = MapController();
  final _defaultRouting = TomTomRoutingService();
  TomTomRoute? _route;
  String? _routeError;
  bool _loadingRoute = false;
  bool _mapReady = false;
  bool _followDriver = true;
  bool _tileError = false;
  String? _requestedStage;
  int _groupRouteGeneration = 0;
  TomTomRoutingService get _routing => widget.routing ?? _defaultRouting;

  ShipmentLocation? get _pickup => widget.shipment?.pickup;
  ShipmentLocation? get _dropoff => widget.shipment?.dropoff;
  ShipmentLocation? get _driver => widget.tracking?.driverLocation;
  GroupPickup? get _groupPickup => widget.group?.pickup;

  List<GroupStop> get _orderedGroupStops {
    final stops = [...?widget.group?.stops];
    stops.sort((a, b) => a.order.compareTo(b.order));
    return stops;
  }

  static LatLng? _validPoint(double latitude, double longitude) {
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180 ||
        (latitude == 0 && longitude == 0)) {
      return null;
    }
    return LatLng(latitude, longitude);
  }

  LatLng? get _groupPickupPoint {
    final pickup = _groupPickup;
    if (pickup == null) return null;
    return _validPoint(pickup.latitude, pickup.longitude);
  }

  List<({GroupStop stop, LatLng point})> get _groupStopPoints => [
    for (final stop in _orderedGroupStops)
      if (_validPoint(stop.latitude, stop.longitude) case final point?)
        (stop: stop, point: point),
  ];

  List<LatLng> get _groupPoints => _groupPointsFor(widget);

  List<LatLng> _groupPointsFor(CustomerTrackingMap page) {
    final group = page.group;
    if (group == null) return const [];
    final points = <LatLng>[];
    final pickup = group.pickup;
    if (pickup != null) {
      final point = _validPoint(pickup.latitude, pickup.longitude);
      if (point != null) points.add(point);
    }
    final stops = [...group.stops]..sort((a, b) => a.order.compareTo(b.order));
    for (final stop in stops) {
      final point = _validPoint(stop.latitude, stop.longitude);
      if (point != null) points.add(point);
    }
    return points;
  }

  bool _samePoints(List<LatLng> first, List<LatLng> second) {
    if (first.length != second.length) return false;
    for (var index = 0; index < first.length; index++) {
      if (first[index].latitude != second[index].latitude ||
          first[index].longitude != second[index].longitude) {
        return false;
      }
    }
    return true;
  }

  bool get _hasIncompleteGroupLocations =>
      widget.group != null &&
      (_groupPickupPoint == null ||
          _groupStopPoints.length != _orderedGroupStops.length);

  String get _stage {
    if (widget.group != null) return 'group';
    final nextStop = widget.tracking?.nextStop;
    if (nextStop == 'pickup' || nextStop == 'dropoff') return nextStop!;
    final status = widget.tracking?.tripStatus ?? widget.shipment?.trip?.status;
    if (status == 'assigned' ||
        status == 'heading_to_pickup' ||
        status == 'arrived_at_pickup') {
      return 'pickup';
    }
    if (status == 'loaded' ||
        status == 'heading_to_dropoff' ||
        status == 'arrived_at_dropoff') {
      return 'dropoff';
    }
    return 'shipment';
  }

  LatLng? get _driverPoint {
    final location = _driver;
    if (location == null) return null;
    return LatLng(location.latitude, location.longitude);
  }

  LatLng? get _routeStart {
    if (_stage == 'shipment') {
      final pickup = _pickup;
      return pickup == null ? null : LatLng(pickup.latitude, pickup.longitude);
    }
    return _driverPoint;
  }

  LatLng? get _routeEnd {
    final location = _stage == 'dropoff' ? _dropoff : _pickup;
    if (_stage == 'shipment') {
      final dropoff = _dropoff;
      return dropoff == null
          ? null
          : LatLng(dropoff.latitude, dropoff.longitude);
    }
    return location == null
        ? null
        : LatLng(location.latitude, location.longitude);
  }

  String get _stageLabel => switch (_stage) {
    'pickup' => 'Driver heading to pickup',
    'dropoff' => 'Shipment on the way',
    'group' => 'Group order route',
    _ => 'Shipment route',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadRoute());
  }

  @override
  void didUpdateWidget(covariant CustomerTrackingMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldStage = _stageFor(oldWidget);
    final locationAppeared =
        oldWidget.tracking?.driverLocation == null && _driver != null;
    final groupLocationsChanged = !_samePoints(
      _groupPointsFor(oldWidget),
      _groupPoints,
    );
    if (oldStage != _stage || groupLocationsChanged) {
      _route = null;
      _routeError = null;
      _requestedStage = null;
      _loadingRoute = false;
      if (groupLocationsChanged) _groupRouteGeneration++;
    }
    if (oldStage != _stage || locationAppeared || groupLocationsChanged) {
      if (groupLocationsChanged) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _fitRoute());
      }
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadRoute());
    }
    if (_followDriver && _mapReady && _driverPoint != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _followDriver) {
          _mapController.move(_driverPoint!, 15);
        }
      });
    }
  }

  String _stageFor(CustomerTrackingMap page) {
    if (page.group != null) return 'group';
    final nextStop = page.tracking?.nextStop;
    if (nextStop == 'pickup' || nextStop == 'dropoff') return nextStop!;
    final status = page.tracking?.tripStatus ?? page.shipment?.trip?.status;
    if (status == 'assigned' ||
        status == 'heading_to_pickup' ||
        status == 'arrived_at_pickup') {
      return 'pickup';
    }
    if (status == 'loaded' ||
        status == 'heading_to_dropoff' ||
        status == 'arrived_at_dropoff') {
      return 'dropoff';
    }
    return 'shipment';
  }

  Future<void> _loadRoute({bool retry = false}) async {
    if (widget.group != null) {
      await _loadGroupRoute(retry: retry);
      return;
    }
    final stage = _stage;
    final start = _routeStart;
    final end = _routeEnd;
    if (start == null || end == null) return;
    if (!retry && _requestedStage == stage) return;
    _requestedStage = stage;
    setState(() {
      _loadingRoute = true;
      _routeError = null;
      _route = null;
    });
    try {
      final route = await _routing.calculateRoute(
        start: start,
        destination: end,
      );
      if (!mounted || stage != _stage) return;
      setState(() => _route = route);
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitRoute());
    } catch (error) {
      if (!mounted || stage != _stage) return;
      setState(() => _routeError = error.toString());
    } finally {
      if (mounted && stage == _stage) {
        setState(() => _loadingRoute = false);
      }
    }
  }

  Future<void> _loadGroupRoute({bool retry = false}) async {
    final pickup = _groupPickupPoint;
    final stops = _groupStopPoints;
    if (pickup == null || stops.isEmpty) return;
    if (!retry && _requestedStage == 'group') return;
    final generation = ++_groupRouteGeneration;
    _requestedStage = 'group';
    setState(() {
      _loadingRoute = true;
      _routeError = null;
      _route = null;
    });
    try {
      final points = <LatLng>[];
      var distanceMeters = 0;
      var travelTimeSeconds = 0;
      var trafficDelaySeconds = 0;
      final destinations = stops.map((item) => item.point).toList();
      var start = pickup;
      for (final destination in destinations) {
        if (!mounted || generation != _groupRouteGeneration) return;
        final segment = await _routing.calculateRoute(
          start: start,
          destination: destination,
        );
        if (points.isEmpty) {
          points.addAll(segment.points);
        } else {
          points.addAll(segment.points.skip(1));
        }
        distanceMeters += segment.distanceMeters;
        travelTimeSeconds += segment.travelTimeSeconds;
        trafficDelaySeconds += segment.trafficDelaySeconds;
        start = destination;
      }
      if (!mounted ||
          widget.group == null ||
          generation != _groupRouteGeneration) {
        return;
      }
      setState(() {
        _route = TomTomRoute(
          points: points,
          distanceMeters: distanceMeters,
          travelTimeSeconds: travelTimeSeconds,
          trafficDelaySeconds: trafficDelaySeconds,
        );
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitRoute());
    } catch (error) {
      if (!mounted || generation != _groupRouteGeneration) return;
      setState(() => _routeError = error.toString());
    } finally {
      if (mounted && generation == _groupRouteGeneration) {
        setState(() => _loadingRoute = false);
      }
    }
  }

  void _fitRoute() {
    if (!_mapReady || !mounted) return;
    if (widget.group != null) {
      final points = _route?.points ?? _groupPoints;
      if (points.length > 1) {
        _mapController.fitCamera(
          CameraFit.bounds(
            bounds: LatLngBounds.fromPoints(points),
            padding: const EdgeInsets.all(38),
          ),
        );
      } else if (points.length == 1) {
        _mapController.move(points.single, 14);
      }
      return;
    }
    if (_route == null) return;
    final points = [..._route!.points, ?_driverPoint];
    if (points.length < 2) return;
    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(points),
        padding: const EdgeInsets.all(38),
      ),
    );
  }

  void _onTileError(Object error, StackTrace? stackTrace) {
    if (_tileError || !mounted) return;
    setState(() => _tileError = true);
  }

  List<Marker> get _markers {
    final markers = <Marker>[];
    if (widget.group != null) {
      final pickup = _groupPickupPoint;
      if (pickup != null) {
        markers.add(
          Marker(
            point: pickup,
            width: 48,
            height: 58,
            alignment: Alignment.topCenter,
            child: const Tooltip(
              message: 'Pickup',
              child: _PlacePin(icon: Icons.storefront, color: _pickupColor),
            ),
          ),
        );
      }
      for (final item in _groupStopPoints) {
        markers.add(
          Marker(
            point: item.point,
            width: 48,
            height: 58,
            alignment: Alignment.topCenter,
            child: Tooltip(
              message: 'Stop ${item.stop.order}',
              child: _NumberedPlacePin(number: item.stop.order),
            ),
          ),
        );
      }
      return markers;
    }
    final driver = _driverPoint;
    if (driver != null) {
      markers.add(
        Marker(
          point: driver,
          width: 44,
          height: 44,
          child: const _LocationDot(),
        ),
      );
    }
    final pickup = _pickup;
    if (pickup != null) {
      markers.add(
        Marker(
          point: LatLng(pickup.latitude, pickup.longitude),
          width: 48,
          height: 58,
          alignment: Alignment.topCenter,
          child: const _PlacePin(icon: Icons.storefront, color: _pickupColor),
        ),
      );
    }
    final dropoff = _dropoff;
    if (dropoff != null) {
      markers.add(
        Marker(
          point: LatLng(dropoff.latitude, dropoff.longitude),
          width: 48,
          height: 58,
          alignment: Alignment.topCenter,
          child: const _PlacePin(icon: Icons.flag, color: _deliveryColor),
        ),
      );
    }
    return markers;
  }

  String _distance(int meters) =>
      meters >= 1000 ? '${(meters / 1000).toStringAsFixed(1)} km' : '$meters m';

  String _duration(int seconds) {
    final minutes = (seconds / 60).ceil();
    if (minutes < 60) return '$minutes min';
    return '${minutes ~/ 60} h ${minutes % 60} min';
  }

  String _eta(int durationSeconds) {
    final arrival = DateTime.now().add(Duration(seconds: durationSeconds));
    final hour = arrival.hour % 12 == 0 ? 12 : arrival.hour % 12;
    final minute = arrival.minute.toString().padLeft(2, '0');
    final suffix = arrival.hour < 12 ? 'AM' : 'PM';
    return 'ETA $hour:$minute $suffix';
  }

  Future<void> _openInExternalMaps() async {
    if (widget.group != null) {
      final pickup = _groupPickupPoint;
      final stops = _groupStopPoints;
      if (pickup == null || stops.isEmpty) return;
      final googleMapsUrl = Uri.https('www.google.com', '/maps/dir/', {
        'api': '1',
        'origin': '${pickup.latitude},${pickup.longitude}',
        'destination':
            '${stops.last.point.latitude},${stops.last.point.longitude}',
        if (stops.length > 1)
          'waypoints': stops
              .take(stops.length - 1)
              .map((stop) => '${stop.point.latitude},${stop.point.longitude}')
              .join('|'),
        'travelmode': 'driving',
      });
      if (await canLaunchUrl(googleMapsUrl)) {
        await launchUrl(googleMapsUrl, mode: LaunchMode.externalApplication);
      }
      return;
    }

    final pickup = _pickup;
    final dropoff = _dropoff;
    if (pickup == null || dropoff == null) return;

    final String googleMapsUrl =
        'https://www.google.com/maps/dir/?api=1&origin=${pickup.latitude},${pickup.longitude}&destination=${dropoff.latitude},${dropoff.longitude}&travelmode=driving';
    final String appleMapsUrl =
        'http://maps.apple.com/?saddr=${pickup.latitude},${pickup.longitude}&daddr=${dropoff.latitude},${dropoff.longitude}&dirflg=d';
    final String wazeUrl =
        'https://waze.com/ul?ll=${dropoff.latitude},${dropoff.longitude}&navigate=yes';

    final List<String> urls = [googleMapsUrl, appleMapsUrl, wazeUrl];

    for (final url in urls) {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return;
      }
    }

    // Fallback to Google Maps web if no app can handle it
    final fallbackUri = Uri.parse(googleMapsUrl);
    if (await canLaunchUrl(fallbackUri)) {
      await launchUrl(fallbackUri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pickup = _pickup;
    final dropoff = _dropoff;
    final points = widget.group != null
        ? _groupPoints
        : [
            ?_driverPoint,
            ?(pickup == null
                ? null
                : LatLng(pickup.latitude, pickup.longitude)),
            ?(dropoff == null
                ? null
                : LatLng(dropoff.latitude, dropoff.longitude)),
          ];
    final center =
        _driverPoint ?? (points.isNotEmpty ? points.first : _fallbackCenter);

    if (widget.group != null && points.isEmpty) {
      return SizedBox(
        height: widget.height,
        child: DecoratedBox(
          decoration: const BoxDecoration(color: _night),
          child: Center(
            child: Text(
              'Group Order location coordinates are unavailable.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: widget.height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: center,
                initialZoom: 13,
                minZoom: 3,
                maxZoom: 19,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all,
                ),
                onMapReady: () {
                  _mapReady = true;
                  _fitRoute();
                },
                onPositionChanged: (_, hasGesture) {
                  if (hasGesture) _followDriver = false;
                },
              ),
              children: [
                if (TomTomRoutingService.apiKey.isNotEmpty)
                  TileLayer(
                    urlTemplate:
                        'https://api.tomtom.com/map/1/tile/basic/night/'
                        '{z}/{x}/{y}.png?view=Unified&tileSize=512&key={key}',
                    additionalOptions: {'key': TomTomRoutingService.apiKey},
                    tileDimension: 512,
                    zoomOffset: -1,
                    maxNativeZoom: 19,
                    keepBuffer: 2,
                    panBuffer: 0,
                    userAgentPackageName: 'com.wasla.customer',
                    errorTileCallback: (_, error, stackTrace) =>
                        _onTileError(error, stackTrace),
                  ),
                if (_route != null && TomTomRoutingService.apiKey.isNotEmpty)
                  Opacity(
                    opacity: 0.58,
                    child: TileLayer(
                      urlTemplate:
                          'https://api.tomtom.com/traffic/map/4/tile/flow/relative/'
                          '{z}/{x}/{y}.png?tileSize=512&key={key}',
                      additionalOptions: {'key': TomTomRoutingService.apiKey},
                      tileDimension: 512,
                      zoomOffset: -1,
                      maxNativeZoom: 18,
                      keepBuffer: 2,
                      panBuffer: 0,
                      userAgentPackageName: 'com.wasla.customer',
                      errorTileCallback: (_, error, stackTrace) =>
                          _onTileError(error, stackTrace),
                    ),
                  ),
                if (_route != null)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: _route!.points,
                        color: _accent,
                        strokeWidth: 8,
                        borderStrokeWidth: 2.5,
                        borderColor: _night,
                      ),
                    ],
                  ),
                MarkerLayer(markers: _markers),
              ],
            ),
            Positioned(
              top: 14,
              left: 14,
              child: _MapBadge(icon: Icons.route, label: _stageLabel),
            ),
            Positioned(
              top: 14,
              right: 14,
              child: _MapControl(
                tooltip: 'Center on driver',
                onPressed: _driverPoint == null ? null : _centerOnDriver,
              ),
            ),
            if (_route != null)
              const Positioned(
                top: 60,
                left: 14,
                child: _MapBadge(
                  icon: Icons.traffic,
                  label: 'Live traffic',
                  compact: true,
                ),
              ),
            const Positioned(
              left: 14,
              bottom: 105,
              child: Text(
                '© TomTom',
                style: TextStyle(
                  color: Color(0xFFF3F7FA),
                  fontSize: 10,
                  shadows: [Shadow(color: Colors.black, blurRadius: 5)],
                ),
              ),
            ),
            if (_loadingRoute)
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: LinearProgressIndicator(minHeight: 3),
              ),
            if (_hasIncompleteGroupLocations)
              const Positioned(
                top: 60,
                left: 14,
                right: 14,
                child: _MapInfoBadge(
                  icon: Icons.pin_drop_outlined,
                  message: 'Some saved Group Order locations are unavailable.',
                ),
              ),
            if (!_loadingRoute &&
                _routeError == null &&
                _stage != 'shipment' &&
                _stage != 'group' &&
                _driverPoint == null)
              const Positioned(
                top: 60,
                left: 14,
                right: 14,
                child: _MapInfoBadge(
                  icon: Icons.location_searching,
                  message: 'Waiting for driver location',
                ),
              ),
            if (_routeError != null ||
                _tileError ||
                TomTomRoutingService.apiKey.isEmpty)
              Positioned(
                top: 60,
                left: 14,
                right: 14,
                child: _MapErrorBanner(
                  message:
                      _routeError ??
                      (_tileError
                          ? 'TomTom map tiles are unavailable. Check your connection.'
                          : 'TomTom API key is required to load the map.'),
                  onRetry: _routeError == null
                      ? null
                      : () => _loadRoute(retry: true),
                ),
              ),
            if (_route != null)
              Positioned(
                left: 14,
                right: 14,
                bottom: 14,
                child: _RouteSummary(
                  route: _route!,
                  distance: _distance,
                  duration: _duration,
                  eta: _eta,
                  stageLabel: _stageLabel,
                ),
              ),
            if (widget.group != null
                ? _groupPoints.length > 1
                : _pickup != null && _dropoff != null)
              Positioned(
                left: 14,
                right: 14,
                bottom: _route != null ? 110 : 14,
                child: _OpenInMapsButton(onPressed: _openInExternalMaps),
              ),
          ],
        ),
      ),
    );
  }

  void _centerOnDriver() {
    final driver = _driverPoint;
    if (driver == null) return;
    _followDriver = true;
    _mapController.move(driver, 15);
  }
}

class CustomerMapPreview extends StatefulWidget {
  const CustomerMapPreview({
    super.key,
    this.pickup,
    this.destination,
    this.height = 250,
  });

  final LatLng? pickup;
  final LatLng? destination;
  final double height;

  @override
  State<CustomerMapPreview> createState() => _CustomerMapPreviewState();
}

class _CustomerMapPreviewState extends State<CustomerMapPreview> {
  static const _fallbackCenter = LatLng(30.0444, 31.2357);
  static const _night = Color(0xFF0E1721);
  static const _accent = Color(0xFF55E6B1);
  static const _pickupColor = Color(0xFF1F8A70);
  static const _destinationColor = Color(0xFFFFC857);

  final _mapController = MapController();
  final _routing = TomTomRoutingService();
  TomTomRoute? _route;
  String? _routeError;
  bool _loadingRoute = false;
  bool _mapReady = false;
  bool _tileError = false;
  int _requestGeneration = 0;
  bool _isExpanded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadRoute());
  }

  @override
  void didUpdateWidget(covariant CustomerMapPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pickup != widget.pickup ||
        oldWidget.destination != widget.destination) {
      _requestGeneration++;
      setState(() {
        _route = null;
        _routeError = null;
        _loadingRoute = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _fitSelection();
        _loadRoute();
      });
    }
  }

  Future<void> _loadRoute() async {
    final pickup = widget.pickup;
    final destination = widget.destination;
    if (pickup == null || destination == null) return;

    final generation = ++_requestGeneration;
    setState(() {
      _loadingRoute = true;
      _routeError = null;
    });
    try {
      final route = await _routing.calculateRoute(
        start: pickup,
        destination: destination,
      );
      if (!mounted || generation != _requestGeneration) return;
      setState(() => _route = route);
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitSelection());
    } catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      setState(() => _routeError = error.toString());
    } finally {
      if (mounted && generation == _requestGeneration) {
        setState(() => _loadingRoute = false);
      }
    }
  }

  void _fitSelection() {
    if (!_mapReady || !mounted) return;
    final points = _route?.points ?? [?widget.pickup, ?widget.destination];
    if (points.length > 1) {
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(points),
          padding: const EdgeInsets.all(34),
        ),
      );
    } else if (points.length == 1) {
      _mapController.move(points.single, 14);
    }
  }

  void _centerMap() {
    if (_route != null || widget.pickup != null || widget.destination != null) {
      _fitSelection();
    } else {
      _mapController.move(_fallbackCenter, 12);
    }
  }

  void _onTileError() {
    if (_tileError || !mounted) return;
    setState(() => _tileError = true);
  }

  String _distance(int meters) =>
      meters >= 1000 ? '${(meters / 1000).toStringAsFixed(1)} km' : '$meters m';

  String _duration(int seconds) {
    final minutes = (seconds / 60).ceil();
    if (minutes < 60) return '$minutes min';
    return '${minutes ~/ 60} h ${minutes % 60} min';
  }

  String _eta(int durationSeconds) {
    final arrival = DateTime.now().add(Duration(seconds: durationSeconds));
    final hour = arrival.hour % 12 == 0 ? 12 : arrival.hour % 12;
    final minute = arrival.minute.toString().padLeft(2, '0');
    final suffix = arrival.hour < 12 ? 'AM' : 'PM';
    return 'ETA $hour:$minute $suffix';
  }

  Future<void> _openInExternalMaps() async {
    final pickup = widget.pickup;
    final destination = widget.destination;
    if (pickup == null || destination == null) return;

    final String googleMapsUrl =
        'https://www.google.com/maps/dir/?api=1&origin=${pickup.latitude},${pickup.longitude}&destination=${destination.latitude},${destination.longitude}&travelmode=driving';
    final String appleMapsUrl =
        'http://maps.apple.com/?saddr=${pickup.latitude},${pickup.longitude}&daddr=${destination.latitude},${destination.longitude}&dirflg=d';
    final String wazeUrl =
        'https://waze.com/ul?ll=${destination.latitude},${destination.longitude}&navigate=yes';

    final List<String> urls = [googleMapsUrl, appleMapsUrl, wazeUrl];

    for (final url in urls) {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return;
      }
    }

    // Fallback to Google Maps web if no app can handle it
    final fallbackUri = Uri.parse(googleMapsUrl);
    if (await canLaunchUrl(fallbackUri)) {
      await launchUrl(fallbackUri, mode: LaunchMode.externalApplication);
    }
  }

  List<Marker> get _markers => [
    if (widget.pickup case final pickup?)
      Marker(
        point: pickup,
        width: 48,
        height: 58,
        alignment: Alignment.topCenter,
        child: const Tooltip(
          message: 'Pickup',
          child: _PlacePin(icon: Icons.storefront, color: _pickupColor),
        ),
      ),
    if (widget.destination case final destination?)
      Marker(
        point: destination,
        width: 48,
        height: 58,
        alignment: Alignment.topCenter,
        child: const Tooltip(
          message: 'Destination',
          child: _PlacePin(icon: Icons.flag, color: _destinationColor),
        ),
      ),
  ];

  @override
  void dispose() {
    _requestGeneration++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: _isExpanded ? MediaQuery.of(context).size.height : widget.height,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _isExpanded = true),
              child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter:
                      widget.pickup ?? widget.destination ?? _fallbackCenter,
                  initialZoom: 12,
                  minZoom: 3,
                  maxZoom: 19,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all,
                  ),
                  onMapReady: () {
                    _mapReady = true;
                    _fitSelection();
                  },
                ),
                children: [
                  if (TomTomRoutingService.apiKey.isNotEmpty)
                    TileLayer(
                      urlTemplate:
                          'https://api.tomtom.com/map/1/tile/basic/night/'
                          '{z}/{x}/{y}.png?view=Unified&tileSize=512&key={key}',
                      additionalOptions: {'key': TomTomRoutingService.apiKey},
                      tileDimension: 512,
                      zoomOffset: -1,
                      maxNativeZoom: 19,
                      keepBuffer: 2,
                      panBuffer: 0,
                      userAgentPackageName: 'com.wasla.customer',
                      errorTileCallback: (_, _, _) => _onTileError(),
                    ),
                  if (_route != null && TomTomRoutingService.apiKey.isNotEmpty)
                    Opacity(
                      opacity: 0.58,
                      child: TileLayer(
                        urlTemplate:
                            'https://api.tomtom.com/traffic/map/4/tile/flow/relative/'
                            '{z}/{x}/{y}.png?tileSize=512&key={key}',
                        additionalOptions: {'key': TomTomRoutingService.apiKey},
                        tileDimension: 512,
                        zoomOffset: -1,
                        maxNativeZoom: 18,
                        keepBuffer: 2,
                        panBuffer: 0,
                        userAgentPackageName: 'com.wasla.customer',
                        errorTileCallback: (_, _, _) => _onTileError(),
                      ),
                    ),
                  if (_route case final route?)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: route.points,
                          color: _accent,
                          strokeWidth: 8,
                          borderStrokeWidth: 2.5,
                          borderColor: _night,
                        ),
                      ],
                    ),
                  MarkerLayer(markers: _markers),
                ],
              ),
            ),
          ),
          const Positioned(
            top: 14,
            left: 14,
            child: IgnorePointer(
              child: _MapBadge(icon: Icons.route, label: 'TomTom map'),
            ),
          ),
          Positioned(
            top: 14,
            right: 14,
            child: _MapControl(tooltip: 'Center map', onPressed: _centerMap),
          ),
          if (_isExpanded)
            Positioned(
              top: 14,
              right: 14,
              child: Material(
                color: _night,
                shape: const CircleBorder(),
                elevation: 4,
                child: IconButton(
                  tooltip: 'Close map',
                  onPressed: () => setState(() => _isExpanded = false),
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
              ),
            ),
          if (_route != null)
            const Positioned(
              top: 60,
              left: 14,
              child: IgnorePointer(
                child: _MapBadge(
                  icon: Icons.traffic,
                  label: 'Live traffic',
                  compact: true,
                ),
              ),
            ),
          if (_loadingRoute)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(minHeight: 3),
            ),
          if (_routeError != null ||
              _tileError ||
              TomTomRoutingService.apiKey.isEmpty)
            Positioned(
              top: 60,
              left: 14,
              right: 14,
              child: _MapErrorBanner(
                message:
                    _routeError ??
                    (_tileError
                        ? 'TomTom map tiles are unavailable. Check your connection.'
                        : 'TomTom API key is required to load the map.'),
                onRetry: _routeError == null ? null : () => _loadRoute(),
              ),
            ),
          if (widget.pickup == null || widget.destination == null)
            const Positioned(
              left: 14,
              right: 14,
              bottom: 14,
              child: _MapInfoBadge(
                icon: Icons.pin_drop_outlined,
                message: 'Choose pickup and destination to preview your route',
              ),
            ),
          if (_route != null)
            Positioned(
              left: 14,
              right: 14,
              bottom: 14,
              child: _RouteSummary(
                route: _route!,
                distance: _distance,
                duration: _duration,
                eta: _eta,
                stageLabel: 'Route estimate',
              ),
            ),
          if (widget.pickup != null && widget.destination != null)
            Positioned(
              left: 14,
              right: 14,
              bottom: _route != null ? 110 : 14,
              child: _OpenInMapsButton(onPressed: _openInExternalMaps),
            ),
          Positioned(
            left: 14,
            bottom: _route == null ? 60 : 105,
            child: const Text(
              '© TomTom',
              style: TextStyle(
                color: Color(0xFFF3F7FA),
                fontSize: 10,
                shadows: [Shadow(color: Colors.black, blurRadius: 5)],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _MapBadge extends StatelessWidget {
  const _MapBadge({
    required this.icon,
    required this.label,
    this.compact = false,
  });

  final IconData icon;
  final String label;
  final bool compact;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: compact ? 10 : 12,
      vertical: compact ? 7 : 9,
    ),
    decoration: BoxDecoration(
      color: const Color(0xF20E1721),
      border: Border.all(color: const Color(0xFF2C3946)),
      borderRadius: BorderRadius.circular(13),
      boxShadow: const [
        BoxShadow(
          color: Color(0x44000000),
          blurRadius: 12,
          offset: Offset(0, 3),
        ),
      ],
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: const Color(0xFF55E6B1)),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFFF3F7FA),
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

class _MapControl extends StatelessWidget {
  const _MapControl({required this.tooltip, required this.onPressed});

  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xFF111B25),
    shape: const CircleBorder(),
    elevation: 3,
    child: IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: const Icon(Icons.my_location, color: Color(0xFF55E6B1)),
    ),
  );
}

class _LocationDot extends StatelessWidget {
  const _LocationDot();

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: const Color(0xFF2878F0),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 4),
        boxShadow: const [
          BoxShadow(color: Color(0x55000000), blurRadius: 8, spreadRadius: 2),
        ],
      ),
    ),
  );
}

class _PlacePin extends StatelessWidget {
  const _PlacePin({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Icon(
    icon,
    color: color,
    size: 38,
    shadows: const [Shadow(color: Colors.white, blurRadius: 7)],
  );
}

class _NumberedPlacePin extends StatelessWidget {
  const _NumberedPlacePin({required this.number});

  final int number;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 48,
    height: 58,
    child: Stack(
      alignment: Alignment.topCenter,
      children: [
        const Icon(
          Icons.location_on,
          color: Color(0xFFFFC857),
          size: 40,
          shadows: [Shadow(color: Colors.white, blurRadius: 7)],
        ),
        Positioned(
          top: 4,
          child: Text(
            '$number',
            style: const TextStyle(
              color: Color(0xFF0E1721),
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    ),
  );
}

class _MapInfoBadge extends StatelessWidget {
  const _MapInfoBadge({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xF0101820),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Padding(
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          Icon(icon, size: 17, color: Colors.white70),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: Colors.white, fontSize: 11),
            ),
          ),
        ],
      ),
    ),
  );
}

class _MapErrorBanner extends StatelessWidget {
  const _MapErrorBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xF0101820),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: Colors.redAccent),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          const Icon(Icons.route_outlined, color: Colors.redAccent, size: 17),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 11),
            ),
          ),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    ),
  );
}

class _RouteSummary extends StatelessWidget {
  const _RouteSummary({
    required this.route,
    required this.distance,
    required this.duration,
    required this.eta,
    required this.stageLabel,
  });

  final TomTomRoute route;
  final String Function(int) distance;
  final String Function(int) duration;
  final String Function(int) eta;
  final String stageLabel;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xF20E1721),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFF2C3946)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x66000000),
          blurRadius: 18,
          offset: Offset(0, 6),
        ),
      ],
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.navigation, color: Color(0xFF55E6B1), size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  stageLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFF3F7FA),
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Icon(Icons.traffic, color: Color(0xFF55E6B1), size: 16),
              const SizedBox(width: 5),
              const Text(
                'Live',
                style: TextStyle(
                  color: Color(0xFF55E6B1),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const Divider(height: 12, color: Color(0xFF2C3946)),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              _RouteStat(
                icon: Icons.schedule,
                label: eta(route.travelTimeSeconds),
              ),
              _RouteStat(
                icon: Icons.route,
                label: distance(route.distanceMeters),
              ),
              if (route.trafficDelaySeconds > 0)
                _RouteStat(
                  icon: Icons.traffic,
                  label: '+${duration(route.trafficDelaySeconds)} traffic',
                  color: const Color(0xFFFFC857),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _OpenInMapsButton extends StatelessWidget {
  const _OpenInMapsButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xF20E1721),
    borderRadius: BorderRadius.circular(10),
    child: InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.open_in_new, size: 16, color: Color(0xFF55E6B1)),
            const SizedBox(width: 8),
            const Text(
              'Open in Maps',
              style: TextStyle(
                color: Color(0xFF55E6B1),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _RouteStat extends StatelessWidget {
  const _RouteStat({
    required this.icon,
    required this.label,
    this.color = const Color(0xFFB7C4D0),
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 15, color: color),
      const SizedBox(width: 5),
      Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    ],
  );
}
