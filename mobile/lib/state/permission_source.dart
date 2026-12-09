import 'package:cloudcli_mobile/models/permission_request.dart';
import 'package:flutter/foundation.dart';

/// The slice of chat state the permission sheet needs.
///
/// Keeping this separate from the chat controller lets widget tests drive the
/// sheet with a fake source instead of a live socket.
abstract interface class PermissionSource implements Listenable {
  List<PermissionRequest> get permissions;

  void respondPermission(
    PermissionRequest request, {
    required bool allow,
    Object? updatedInput,
    String? message,
    String? rememberEntry,
  });
}
