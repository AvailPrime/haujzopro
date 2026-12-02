import 'package:flutter_test/flutter_test.dart';
import 'package:truck_booking_drivers/data/repositories/support/support_config_repository.dart';

void main() {
  group('SupportConfigRepository.buildMailtoUri', () {
    test('uses %20 instead of + for spaces and encodes special characters', () {
      final uri = SupportConfigRepository.buildMailtoUri(
        email: 'support@haujzo.com',
        subject: 'Haujzo Pro Driver Support Request',
        body: 'Trip Ref: #ABC123\nIssue: Delay',
      );

      expect(uri.scheme, 'mailto');
      expect(uri.path, 'support@haujzo.com');
      expect(uri.toString(), contains('subject=Haujzo%20Pro%20Driver%20Support%20Request'));
      expect(uri.toString(), contains('body=Trip%20Ref%3A%20%23ABC123%0AIssue%3A%20Delay'));
      expect(uri.toString().contains('+'), isFalse);
    });

    test('omits query parameters when subject and body are empty', () {
      final uri = SupportConfigRepository.buildMailtoUri(
        email: '  support@haujzo.com  ',
        subject: '   ',
        body: '',
      );

      expect(uri.toString(), 'mailto:support@haujzo.com');
    });
  });
}
