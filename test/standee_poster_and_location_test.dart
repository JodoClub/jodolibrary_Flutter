import 'package:flutter_test/flutter_test.dart';
import 'package:jodo_library/services/location_service.dart';
import 'package:jodo_library/utils/standee_poster_service.dart';

void main() {
  group('StandeePosterService & LocationResult tests', () {
    test('buildStandeePosterPdf generates valid non-empty PDF bytes', () async {
      final bytes = await StandeePosterService.buildStandeePosterPdf(
        libraryName: 'Takshashila Study Hub',
        qrPayload: 'JODO.11111111-1111-1111-1111-111111111111.abcdef1234567890abcdef12',
        libraryAddress: 'Boring Road, Patna',
      );
      expect(bytes.length, greaterThan(1000));
      // PDF header starts with %PDF-
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    });

    test('LocationResult preserves isMockLocation flag cleanly', () {
      const mockErr = LocationResult(
        isSuccess: false,
        isMockLocation: true,
        errorMessage: 'Mock location blocked',
      );
      expect(mockErr.isSuccess, isFalse);
      expect(mockErr.isMockLocation, isTrue);
      expect(mockErr.errorMessage, 'Mock location blocked');
    });
  });
}
