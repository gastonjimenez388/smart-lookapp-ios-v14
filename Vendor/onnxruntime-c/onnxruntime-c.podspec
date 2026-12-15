Pod::Spec.new do |s|
  s.name = 'onnxruntime-c'
  s.module_name = 'onnxruntime_c'
  s.version = '1.15.1'
  s.summary = 'ONNX Runtime C API for iOS'
  s.authors = { 'Microsoft' => 'https://github.com/microsoft/onnxruntime' }
  s.license = { :type => 'MIT' }
  s.homepage = 'https://onnxruntime.ai/'
  s.source = {
    :http => 'https://github.com/turzi-org/ios-vendor-pods/releases/download/onnxruntime-1.15.1/pod-archive-onnxruntime-c-1.15.1.zip',
    :sha256 => '8498752030e3c50d18c36335e1ad0460cb426c244d878f874a81b21d8780ff8c'
  }
  s.ios.deployment_target = '16.0'
  s.static_framework = true
  s.library = 'c++'
  s.weak_framework = 'CoreML'
  s.vendored_frameworks = 'onnxruntime.xcframework'
  s.source_files = 'Headers/**/*.h'
  s.public_header_files = 'Headers/**/*.h'
  s.header_mappings_dir = 'Headers'
  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES'
  }
end
