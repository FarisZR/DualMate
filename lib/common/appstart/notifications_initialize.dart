import 'dart:io';

import 'package:dualmate/common/ui/notification_api.dart';
import 'package:kiwi/kiwi.dart';

class NotificationsInitialize {
  Future<void> setupNotifications({
    bool requestRuntimePermission = true,
  }) async {
    if (Platform.isAndroid || Platform.isIOS) {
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
