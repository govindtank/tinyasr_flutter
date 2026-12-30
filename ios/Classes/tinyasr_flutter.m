#import "tinyasr_flutter.h"

@implementation TinyAsrFlutterPlugin

+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar>*)registrar {
  // Plugin registration - native FFI is loaded from Dart via DynamicLibrary.
  // No method channel needed for the core API.
}

@end
