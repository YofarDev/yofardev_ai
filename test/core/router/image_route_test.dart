import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:yofardev_ai/core/router/app_router.dart';
import 'package:yofardev_ai/core/router/route_constants.dart';

/// The attached picture's path reaches the full-screen page whole, whatever
/// characters it holds.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final String path in <String>[
    '/data/user/0/app/cache/photo.jpg',
    '/tmp/été & plage/100% ?#1.png',
  ]) {
    test('opens $path', () {
      final RouteMatchList match = AppRouter.router.configuration.findMatch(
        Uri.parse(RouteConstants.imageFullScreenLocation(path)),
      );

      expect(match.isError, isFalse);
      expect(match.fullPath, RouteConstants.imageFullScreen);
      expect(match.uri.queryParameters['path'], path);
    });
  }
}
