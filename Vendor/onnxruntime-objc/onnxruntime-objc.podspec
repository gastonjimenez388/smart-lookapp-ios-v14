Pod::Spec.new do |s|
  s.name = 'onnxruntime-objc'
  s.module_name = 'onnxruntime_objc'
  s.version = '1.15.1'
  s.summary = 'ONNX Runtime Objective-C API for iOS'
  s.authors = { 'Microsoft' => 'https://github.com/microsoft/onnxruntime' }
  s.license = { :type => 'MIT' }
  s.homepage = 'https://onnxruntime.ai/'
  s.source = {
    :http => 'https://github.com/turzi-org/ios-vendor-pods/releases/download/onnxruntime-1.15.1/pod-archive-onnxruntime-objc-1.15.1.zip',
    :sha256 => '68947ddc67faff0ed17c2998bbb65fd439352ccc5718303bcb45ecbcfbbcf033'
  }
  s.ios.deployment_target = '16.0'
  s.source_files = 'objectivec/**/*.{h,mm}'
  s.public_header_files = 'objectivec/include/**/*.h'
  s.header_mappings_dir = 'objectivec/include'
  s.dependency 'onnxruntime-c', '1.15.1'
  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'CLANG_CXX_LANGUAGE_STANDARD' => 'c++17',
    'CLANG_CXX_LIBRARY' => 'libc++',
    'HEADER_SEARCH_PATHS' => '$(inherited) "${PODS_TARGET_SRCROOT}/objectivec/include"'
  }
end
