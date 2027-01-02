import 'package:flutter_bloc/flutter_bloc.dart';

import '../domain/incoming_notification_status.dart';

/// Route-local demo preference, never a permission or registration grant.
final class IncomingNotificationStatusCubit
    extends Cubit<IncomingNotificationStatus> {
  IncomingNotificationStatusCubit() : super(const IncomingNotificationStatus());
  void setDemoPreference(bool requested) {
    if (isClosed) return;
    emit(
      IncomingNotificationStatus(
        preference: requested
            ? IncomingNotificationPreference.requested
            : IncomingNotificationPreference.off,
      ),
    );
  }
}
