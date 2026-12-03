import 'package:flutter_test/flutter_test.dart';
import 'package:main/theme/app_theme.dart';

void main() {
  test('exposes a human readable label for every shipment status', () {
    expect(TripStatusStyle.label('active'), 'Active');
    expect(TripStatusStyle.label('draft'), 'Draft');
    expect(TripStatusStyle.label('searching_driver'), 'Searching driver');
    expect(TripStatusStyle.label('driver_assigned'), 'Driver assigned');
    expect(TripStatusStyle.label('in_progress'), 'In Progress');
    expect(TripStatusStyle.label('delivered'), 'Delivered');
    expect(TripStatusStyle.label('cancelled'), 'Cancelled');
  });

  test('exposes a human readable label for every trip flow status', () {
    expect(TripStatusStyle.label('assigned'), 'Driver Assigned');
    expect(TripStatusStyle.label('heading_to_pickup'), 'Heading to Pickup');
    expect(TripStatusStyle.label('arrived_at_pickup'), 'Arrived at Pickup');
    expect(TripStatusStyle.label('loaded'), 'Cargo Loaded');
    expect(TripStatusStyle.label('heading_to_dropoff'), 'Heading to Drop-off');
    expect(TripStatusStyle.label('arrived_at_dropoff'), 'Arrived at Drop-off');
  });
}
