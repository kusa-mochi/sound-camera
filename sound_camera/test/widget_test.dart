import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:sound_camera/main.dart';
import 'package:sound_camera/src/tempo_pixel_sampler.dart';

void main() {
  test('テンポに合わせて最新フレームの各画素値を保存する', () {
    var elapsedMicroseconds = 0;
    final sampler = TempoPixelSampler(() => elapsedMicroseconds);
    final firstPlane = Uint8List.fromList(<int>[1, 2, 3]);

    expect(sampler.captureIfDue(<Uint8List>[firstPlane], 250), isTrue);
    firstPlane[0] = 9;
    expect(sampler.planeValues.single, <int>[1, 2, 3]);

    elapsedMicroseconds = 239999;
    expect(
      sampler.captureIfDue(<Uint8List>[
        Uint8List.fromList(<int>[4, 5, 6]),
      ], 250),
      isFalse,
    );

    elapsedMicroseconds = 240000;
    expect(
      sampler.captureIfDue(<Uint8List>[
        Uint8List.fromList(<int>[4, 5, 6]),
      ], 250),
      isTrue,
    );
    expect(sampler.planeValues.single, <int>[4, 5, 6]);
  });

  testWidgets('画面を上下2分割してカメラ領域とテンポスライダーを表示する', (WidgetTester tester) async {
    await tester.pumpWidget(MyApp(cameraLoader: () async => []));

    final cameraRegion = find.byKey(const Key('camera-preview-region'));
    final tempoRegion = find.byKey(const Key('tempo-control-region'));

    expect(cameraRegion, findsOneWidget);
    expect(tempoRegion, findsOneWidget);
    expect(find.text('工事中'), findsNothing);

    final cameraRect = tester.getRect(cameraRegion);
    final tempoRect = tester.getRect(tempoRegion);
    expect(cameraRect.height, moreOrLessEquals(tempoRect.height));
    expect(cameraRect.bottom, tempoRect.top);

    final slider = tester.widget<Slider>(find.byKey(const Key('tempo-slider')));
    expect(slider.min, 10);
    expect(slider.max, 250);
    expect(slider.divisions, 240);
    expect(slider.value, 100);
  });

  testWidgets('スライダーの変更に合わせてテンポの数値を更新する', (WidgetTester tester) async {
    await tester.pumpWidget(MyApp(cameraLoader: () async => []));

    tester.widget<Slider>(find.byKey(const Key('tempo-slider'))).onChanged!(
      214,
    );
    await tester.pump();

    expect(find.text('214'), findsOneWidget);
    expect(
      tester.widget<Slider>(find.byKey(const Key('tempo-slider'))).value,
      214,
    );
  });
}
