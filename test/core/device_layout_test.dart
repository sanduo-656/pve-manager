import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/platform/device_layout.dart';

void main() {
  test('device classification uses display logical shortest side', () {
    bool classify(Size size, double ratio) => DeviceLayout.isTabletDisplay(
      physicalSize: size,
      devicePixelRatio: ratio,
    );

    expect(classify(const Size(3200, 2136), 2.5), isTrue);
    expect(classify(const Size(2136, 3200), 2.5), isTrue);
    expect(classify(const Size(1080, 2400), 3), isFalse);
    expect(classify(const Size(1200, 1920), 2), isTrue);
    expect(classify(const Size(1198, 1920), 2), isFalse);
    expect(classify(const Size(3200, 2136), 0), isFalse);
  });

  testWidgets('Pad stays a Pad when its window becomes a narrow split', (
    tester,
  ) async {
    final calls = <List<dynamic>>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemChrome.setPreferredOrientations') {
          calls.add(List<dynamic>.from(call.arguments as List));
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
      tester.view.resetPhysicalSize();
      tester.view.display.resetSize();
      tester.view.display.resetDevicePixelRatio();
    });
    tester.view.display.devicePixelRatio = 2;
    tester.view.display.size = const Size(2560, 1600);
    tester.view.physicalSize = const Size(2560, 1600);

    await tester.pumpWidget(
      DeviceLayoutScope(
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Builder(
            builder: (context) =>
                Text(DeviceLayout.isTabletOf(context) ? 'Pad' : 'Phone'),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Pad'), findsOneWidget);
    expect(calls.single, <String>[
      'DeviceOrientation.landscapeLeft',
      'DeviceOrientation.landscapeRight',
    ]);

    tester.view.physicalSize = const Size(800, 1600);
    await tester.pump();
    expect(find.text('Pad'), findsOneWidget);
    expect(calls, hasLength(1));

    tester.view.display.size = const Size(1080, 2400);
    tester.view.display.devicePixelRatio = 3;
    await tester.pump();
    expect(find.text('Phone'), findsOneWidget);
    expect(calls.last, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('phone resize preserves a console orientation request', (
    tester,
  ) async {
    final calls = <List<dynamic>>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemChrome.setPreferredOrientations') {
          calls.add(List<dynamic>.from(call.arguments as List));
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
      tester.view.resetPhysicalSize();
      tester.view.display.resetSize();
      tester.view.display.resetDevicePixelRatio();
    });
    tester.view.display.devicePixelRatio = 3;
    tester.view.display.size = const Size(1080, 2400);
    tester.view.physicalSize = const Size(2400, 1080);
    await tester.pumpWidget(const DeviceLayoutScope(child: SizedBox()));
    await tester.pump();
    expect(calls.single, isEmpty);

    await SystemChrome.setPreferredOrientations(<DeviceOrientation>[
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    tester.view.physicalSize = const Size(1080, 2400);
    await tester.pump();
    expect(calls, hasLength(2));
    expect(calls.last, <String>[
      'DeviceOrientation.landscapeLeft',
      'DeviceOrientation.landscapeRight',
    ]);
    await tester.pumpWidget(const SizedBox());
  });
}
