import 'dart:async';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import '../../models/function_info.dart';

import 'agent_tool.dart';

/// Reads the rendered text content of [uri].
typedef PageTextFetcher = Future<String> Function(Uri uri);

class WebReaderTool extends AgentTool {
  /// [fetchText] is a test seam (default: the headless webview reader).
  WebReaderTool({PageTextFetcher? fetchText})
    : _fetchText = fetchText ?? _readPageWithHeadlessWebView;

  final PageTextFetcher _fetchText;

  static Future<String> _readPageWithHeadlessWebView(Uri uri) async {
    final Completer<String> completer = Completer<String>();

    final HeadlessInAppWebView headlessWebView = HeadlessInAppWebView(
      initialUrlRequest: URLRequest(url: WebUri.uri(uri)),
      // A page may finish loading several times (redirects, frames): the
      // first answer counts.
      onLoadStop: (InAppWebViewController controller, WebUri? url) async {
        try {
          final Object? text = await controller.evaluateJavascript(
            source: "document.body.innerText;",
          );
          if (!completer.isCompleted) completer.complete('${text ?? ''}');
        } catch (e) {
          if (!completer.isCompleted) completer.completeError(e);
        }
      },
      onReceivedError:
          (
            InAppWebViewController controller,
            WebResourceRequest request,
            WebResourceError error,
          ) {
            if ((request.isForMainFrame ?? false) && !completer.isCompleted) {
              completer.completeError(Exception(error.description));
            }
          },
    );

    try {
      await headlessWebView.run();
      return await completer.future.timeout(_pageTimeout);
    } finally {
      await headlessWebView.dispose();
    }
  }

  static const Duration _pageTimeout = Duration(seconds: 30);

  /// The most characters of a page sent to the model: beyond, the request
  /// costs more than it tells, or no longer fits.
  static const int maxPageLength = 20000;

  @override
  String get name => 'getTextContentFromWebsite';

  @override
  String get description => 'Get the rendered text content of a webpage.';

  @override
  List<Parameter> get parameters => <Parameter>[
    Parameter(
      name: 'url',
      type: 'string',
      description: 'The URL of the webpage.',
    ),
  ];

  @override
  Map<String, String> get requiredConfigKeys => <String, String>{};

  @override
  Future<String> execute(
    Map<String, dynamic> args,
    Map<String, dynamic> configValues,
  ) async {
    final Uri? uri = Uri.tryParse((args['url'] as String? ?? '').trim());
    // Web pages only: a page can suggest its next URL to the model, and
    // `file:` would read the app's own storage.
    if (uri == null ||
        !(uri.isScheme('http') || uri.isScheme('https')) ||
        uri.host.isEmpty) {
      return 'Error: url must be a full http or https address';
    }
    final String text = await _fetchText(uri);
    return text.length <= maxPageLength
        ? text
        : '${text.substring(0, maxPageLength)}\n[page cut here]';
  }
}
