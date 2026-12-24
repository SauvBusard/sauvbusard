import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class DeviceInfo {
  const DeviceInfo({required this.model, required this.os, this.abis = ''});

  final String model;
  final String os;
  final String abis;
}

abstract interface class DeviceInfoSource {
  Future<DeviceInfo> read();
}

class MethodChannelDeviceInfo implements DeviceInfoSource {
  const MethodChannelDeviceInfo();

  static const _methods = MethodChannel('org.sauvbusard.busard_media/video');

  @override
  Future<DeviceInfo> read() async {
    final native =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    if (native) {
      try {
        final map = await _methods.invokeMapMethod<String, Object?>('deviceInfo');
        if (map != null) {
          return DeviceInfo(
            model: '${map['model']}',
            os: '${map['os']}',
            abis: '${map['abis'] ?? ''}',
          );
        }
      } on PlatformException {
        return const DeviceInfo(model: 'inconnu', os: 'inconnu');
      } on MissingPluginException {
        return const DeviceInfo(model: 'inconnu', os: 'plugin absent');
      }
    }
    return DeviceInfo(model: 'inconnu', os: defaultTargetPlatform.name);
  }
}
