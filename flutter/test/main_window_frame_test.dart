import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/utils/multi_window_manager.dart';
import 'package:flutter_test/flutter_test.dart' hide isLinux, isWindows;
import 'package:window_manager/window_manager.dart';

const _key = '${kWindowPrefix}Main';

class _Binding extends Fake implements RustdeskImpl {
  final options = <String, String>{};

  @override
  String mainGetEnv({required String key, dynamic hint}) => '';

  @override
  String getLocalFlutterOption({required String k, dynamic hint}) =>
      options[k] ?? '';

  @override
  Future<void> setLocalFlutterOption(
      {required String k, required String v, dynamic hint}) async {
    options[k] = v;
  }

  @override
  bool isIncomingOnly({dynamic hint}) => false;

  @override
  bool isOutgoingOnly({dynamic hint}) => false;
}

void main() {
  final binding = _Binding();
  final positions = <Offset>[];

  void mock(WidgetTester tester, String channel, Object? Function(String) reply,
      {void Function(Map)? onSetBounds}) {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(MethodChannel(channel), (call) async {
      if (call.method == 'setBounds') onSetBounds?.call(call.arguments);
      return reply(call.method);
    });
    addTearDown(
        () => messenger.setMockMethodCallHandler(MethodChannel(channel), null));
  }

  void mockWindow(WidgetTester tester, double x, double y) {
    platformFFI.setBindingForTesting(binding);
    mock(tester, 'window_manager', (method) {
      if (method == 'isMaximized') return false;
      if (method != 'getBounds') return null;
      return {'x': x, 'y': y, 'width': 800.0, 'height': 600.0};
    }, onSetBounds: (args) {
      if (args['x'] != null) positions.add(Offset(args['x'], args['y']));
    });
  }

  testWidgets('main window is centered when its title bar is on no display',
      (tester) async {
    mockWindow(tester, 0, 0);
    // Saved on the left display, which was then moved down by 459 px: the top
    // 203 px of the window are above that display now.
    binding.options[_key] =
        '{"width":800.0,"height":600.0,"offsetWidth":593.0,"offsetHeight":256.0,"isMaximized":false,"isFullscreen":false}';
    const frames = [
      [1920.0, 0.0, 2560.0, 1440.0],
      [0.0, 459.0, 1920.0, 1080.0],
      [4480.0, 470.0, 1920.0, 1080.0],
    ];
    mock(
        tester,
        'flutter/windowsize',
        (_) => [
              for (final frame in frames)
                {'frame': frame, 'visibleFrame': frame, 'scaleFactor': 1.0},
            ]);
    const primary = {
      'id': 1,
      'size': {'width': 2560.0, 'height': 1440.0},
      'visiblePosition': {'x': 1920.0, 'y': 0.0},
      'visibleSize': {'width': 2560.0, 'height': 1440.0},
    };
    mock(tester, 'screen_retriever', (method) {
      if (method == 'getPrimaryDisplay') return primary;
      if (method == 'getAllDisplays')
        return {
          'displays': [primary]
        };
      return {'x': 3000.0, 'y': 700.0};
    });

    await restoreWindowPosition(WindowType.Main);

    expect(positions, [const Offset(2800, 420)]);
  }, skip: !(isLinux || isWindows));

  testWidgets('moving the Linux main window saves its position',
      (tester) async {
    mockWindow(tester, 2300, 300);
    final listener = DesktopTab(
      controller: DesktopTabController(tabType: DesktopTabType.main),
    ).createElement().state as WindowListener;

    listener.onWindowMove();
    await tester.pump(const Duration(seconds: 2));

    expect(binding.options[_key],
        contains('"offsetWidth":2300.0,"offsetHeight":300.0'));
  }, skip: !isLinux);
}
