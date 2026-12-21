Pod::Spec.new do |s|
  s.name             = 'busard_media'
  s.version          = '0.1.0'
  s.summary          = 'Encodage des médias de SauvBusard sur l\'appareil.'
  s.homepage         = 'https://github.com/sauvbusard'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'SauvBusard' => 'contact@example.test' }
  s.source           = { :path => '.' }
  s.source_files     = 'busard_media/Sources/busard_media/**/*.swift'
  s.dependency 'Flutter'
  s.platform         = :ios, '15.0'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version    = '5.0'
end
