import 'package:flutter/foundation.dart';
import 'package:gateeaseapp/api_config.dart';

/// Service class to handle API calls related to notifications
class NotificationApiService {
  /// Register device token with the backend
  ///
  /// [loginId] - The login ID of the mentor
  /// [deviceToken] - The FCM device token
  /// [platform] - The platform (android/ios)
  static Future<bool> registerDeviceToken({
    required int loginId,
    required String deviceToken,
    required String platform,
  }) async {
    try {
      final response = await dio.post(
        '$baseurl/register_device_token/',
        data: {
          'login_id': loginId,
          'device_token': deviceToken,
          'platform': platform,
        },
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        debugPrint('✅ Device token registered successfully');
        return true;
      } else {
        debugPrint('❌ Failed to register device token: ${response.statusCode}');
        return false;
      }
    } catch (e) {
      debugPrint('❌ Error registering device token: ${e.runtimeType}');
      return false;
    }
  }
}
