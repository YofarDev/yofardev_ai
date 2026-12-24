/// Centralized route path constants for the application.
class RouteConstants {
  RouteConstants._();

  // Home
  static const String home = '/';

  // Chat routes
  static const String chats = '/chats';
  static const String chatDetails = '/chats/:id';

  // Settings routes
  static const String settings = '/settings';
  static const String llmSelection = '/settings/llm';
  static const String llmConfig = '/settings/llm/config/:id';
  static const String newLlmConfig = '/settings/llm/config/new';
  static const String taskLlmConfig = '/settings/llm/task-llm';
  static const String functionCallingConfig = '/settings/function-calling';
  static const String memory = '/settings/memory';

  // Image routes
  /// The picture's file path goes in the `path` query parameter
  /// ([imageFullScreenLocation]).
  static const String imageFullScreen = '/image';

  static String imageFullScreenLocation(String path) => Uri(
    path: imageFullScreen,
    queryParameters: <String, String>{'path': path},
  ).toString();

  // Debug routes (registered only in debug builds)
  static const String riveLab = '/rive-lab';
  static const String uiLab = '/ui-lab';

  // fgen:route-constants
}
