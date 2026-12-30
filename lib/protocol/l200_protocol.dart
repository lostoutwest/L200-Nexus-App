/// Versioned transport contract shared by the Flutter app and L200 firmware.
class L200Protocol {
  static const deviceName = 'L200-NEXUS';
  static const wifiBaseUrl = 'http://192.168.4.1';
  static const diagnosticsSocket = 'ws://192.168.4.1:81/';
  static const diagnosticsUuid = 'D7F0A106-3E91-4C25-9D8A-001122334455';

  static const serviceUuid = 'D7F0A100-3E91-4C25-9D8A-001122334455';
  static const commandUuid = 'D7F0A101-3E91-4C25-9D8A-001122334455';
  static const statusUuid = 'D7F0A102-3E91-4C25-9D8A-001122334455';

  static const lock = 'LOCK';
  static const silentLock = 'LOCK_SILENT';
  static const unlock = 'UNLOCK';
  static const ignitionOn = 'IGNITION_ON';
  static const ignitionOff = 'IGNITION_OFF';
  static const startEngine = 'START_ENGINE';
  static const stopEngine = 'STOP_ENGINE';
  static const headlightsOn = 'HEADLIGHT_ON';
  static const headlightsOff = 'HEADLIGHT_OFF';
  static const horn = 'HORN';
  static const alarmArm = 'ALARM_ARM';
  static const alarmDisarm = 'ALARM_DISARM';
  static const status = 'STATUS';
  static const calibrateTilt = 'CALIBRATE_TILT';
  static const rgbAuto = 'RGB AUTO';
  static const rgbOff = 'RGB OFF';

  static String rgbColor(int red, int green, int blue) =>
      'RGB COLOR $red $green $blue';
  static String rgbBrightness(int value) => 'RGB BRIGHTNESS $value';
  static String rgbEffect(String effect) => 'RGB EFFECT $effect';
  static String rgbSpeed(int value) => 'RGB SPEED $value';
}
