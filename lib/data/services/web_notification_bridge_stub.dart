Future<String> getWebNotificationPermission() async => 'unsupported';

Future<String> requestWebNotificationPermission() async => 'unsupported';

bool showWebBrowserNotification({
  required String title,
  required String body,
  String iconUrl = 'icons/Icon-192.png',
  String badgeUrl = 'icons/Icon-192.png',
  String? tag,
  void Function()? onClick,
}) =>
    false;

void updateWebDocumentTitle(int unreadCount) {}

Future<void> registerWebMessagingServiceWorker() async {}
