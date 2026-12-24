import 'package:busard_media/busard_media.dart';

class FakeDeviceInfo implements DeviceInfoSource {
  const FakeDeviceInfo();

  @override
  Future<DeviceInfo> read() async => const DeviceInfo(model: 'Appareil QA', os: 'QA 1', abis: 'qa');
}
