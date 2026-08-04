import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';

// Valores tem que bater com lib/bluetooth/bluetooth.h do firmware
// (codigo_romenia/firmware) - se um mudar, o outro tem que mudar junto.
class BleConstants {
  static const String deviceName = 'Phoenix RC-ROU';

  static final Uuid serviceUuid =
      Uuid.parse('7e5a2f10-3c4b-4d8e-9a1f-6b2c8e4d7f30');
  static final Uuid messageCharacteristicUuid =
      Uuid.parse('9c3e7a20-1b5d-4f6a-8e2c-3a7f9d1b4e60');

  static const int mtuSize = 517;
  static const Duration connectionTimeout = Duration(seconds: 10);
  static const Duration scanTimeout = Duration(seconds: 15);
}
