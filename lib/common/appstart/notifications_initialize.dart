import 'dart:io';

import 'package:dualmate/common/ui/notification_api.dart';
import 'package:kiwi/kiwi.dart';

/// Notifications only work reliably on Android; other platforms get a no-op API.
class NotificationsInitialize {
  Future<void> setupNotifications({
    bool requestRuntimePermission = true,
  }) async {
    if (Platform.isAndroid) {
      var notificationApi = NotificationApi();

      KiwiContainer().registerInstance(notificationApi);

      await notificationApi.initialize(
        requestRuntimePermission: requestRuntimePermission,
      );
    } else {
      KiwiContainer().registerInstance<NotificationApi>(VoidNotificationApi());
    }
  }
}
