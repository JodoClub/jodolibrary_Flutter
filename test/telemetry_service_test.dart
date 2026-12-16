import 'package:flutter_test/flutter_test.dart';
import 'package:jodo_library/models/app_models.dart';
import 'package:jodo_library/services/telemetry_service.dart';

void main() {
  test('TelemetryService safely no-ops when Firebase is not initialized', () async {
    expect(TelemetryService.instance.buildNavigatorObserver(), isNull);
    await TelemetryService.instance.initialize();
    await TelemetryService.instance.setUserContext(
      userId: 'user-123',
      role: UserRole.student,
    );
    await TelemetryService.instance.logEvent('test_event', parameters: {'ok': 1});
    await TelemetryService.instance.recordError(
      StateError('non-fatal test'),
      StackTrace.current,
      reason: 'unit test',
    );
    await TelemetryService.instance.clearUserContext();
  });
}
