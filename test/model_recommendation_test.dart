import 'package:flutter_test/flutter_test.dart';
import 'package:lecture_sync/core/model_manager.dart';

void main() {
  test('recommends the small model for low-RAM phones', () {
    expect(
      recommendModelForDevice(physicalRamMb: 3072, isLowRamDevice: true).id,
      'en-20m',
    );
  });

  test('recommends INT8 medium on mid-range phones', () {
    expect(
      recommendModelForDevice(physicalRamMb: 6144, isLowRamDevice: false).id,
      'en-70m',
    );
  });

  test('recommends full precision only for high-memory phones', () {
    expect(
      recommendModelForDevice(physicalRamMb: 8192, isLowRamDevice: false).id,
      'en-70m-fp32',
    );
  });
}
