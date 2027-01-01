import 'package:flutter_test/flutter_test.dart';
import 'package:tinyasr_offline/tinyasr_offline.dart';

void main() {
  test('TinyAsrException is throwable', () {
    expect(() => throw TinyAsrException('test error'),
        throwsA(isA<TinyAsrException>()));
  });
}
