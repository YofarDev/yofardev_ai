/// How long a tool waits for a service or for the device's position.
const Duration toolTimeout = Duration(seconds: 15);

/// The text of [error] that may reach the model, the logs and the stored
/// chat. HTTP errors quote the whole URL, whose query holds the API key: the
/// query is dropped.
String describeToolError(Object error) => error.toString().replaceAllMapped(
  RegExp(r'(https?://[^\s?]+)\?\S*'),
  (Match url) => url.group(1)!,
);
