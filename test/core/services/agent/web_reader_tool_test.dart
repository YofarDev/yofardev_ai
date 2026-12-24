import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/services/agent/web_reader_tool.dart';

void main() {
  test('forwards the parsed url to the fetcher', () async {
    final List<Uri> seen = <Uri>[];
    final WebReaderTool tool = WebReaderTool(
      fetchText: (Uri uri) async {
        seen.add(uri);
        return 'page text';
      },
    );

    final String out = await tool.execute(<String, dynamic>{
      'url': 'https://example.com/a?b=1',
    }, <String, dynamic>{});

    expect(out, 'page text');
    expect(seen.single.toString(), 'https://example.com/a?b=1');
  });

  test('reads web pages only', () async {
    final List<Uri> seen = <Uri>[];
    final WebReaderTool tool = WebReaderTool(
      fetchText: (Uri uri) async {
        seen.add(uri);
        return 'read';
      },
    );

    for (final String? url in <String?>[
      null,
      'example.com',
      'https://',
      'file:///data/data/app/shared_prefs/keys.xml',
      'javascript:alert(1)',
    ]) {
      final String out = await tool.execute(<String, dynamic>{
        'url': ?url,
      }, <String, dynamic>{});
      expect(out, startsWith('Error'), reason: '$url');
    }
    expect(seen, isEmpty);
  });

  test('a long page is cut', () async {
    final WebReaderTool tool = WebReaderTool(
      fetchText: (Uri uri) async => 'x' * (WebReaderTool.maxPageLength + 1),
    );

    final String out = await tool.execute(<String, dynamic>{
      'url': 'https://x.dev',
    }, <String, dynamic>{});

    expect(out, endsWith('x\n[page cut here]'));
    expect(out.length, lessThan(WebReaderTool.maxPageLength + 50));
  });

  test('a fetcher error propagates (the webview path completes the future '
      'with an error)', () async {
    final WebReaderTool tool = WebReaderTool(
      fetchText: (Uri uri) async => throw StateError('boom'),
    );

    await expectLater(
      tool.execute(<String, dynamic>{
        'url': 'https://x.dev',
      }, <String, dynamic>{}),
      throwsStateError,
    );
  });
}
