import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/event.dart';

void main() {
  test('isStravaEventUrl accepts only Strava group event pages', () {
    expect(
      isStravaEventUrl('https://www.strava.com/clubs/1001/group_events/201'),
      isTrue,
    );
    expect(
      isStravaEventUrl('https://strava.com/clubs/dorigny-cc/group_events/7/'),
      isTrue,
    );
    expect(isStravaEventUrl('https://www.strava.com/clubs/1001'), isFalse);
    expect(
      isStravaEventUrl('http://www.strava.com/clubs/1/group_events/2'),
      isFalse,
    );
    expect(
      isStravaEventUrl('https://evil.example/clubs/1/group_events/2'),
      isFalse,
    );
    expect(isStravaEventUrl(null), isFalse);
    expect(isStravaEventUrl(''), isFalse);
  });
}
