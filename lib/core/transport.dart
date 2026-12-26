// The core's transport (widgetLibrary.md WG3.5): an operation name and
// its variables in, a result map out. No GraphQL library in the core; the
// binding passes the real GraphQL client or the test fake.

/// Sends one operation with its variables and returns the result map (WG3.5).
abstract interface class Transport {
  /// Runs [operation] (a GraphQL operation name such as `LoadFormData`)
  /// with [variables]; the result's data map. Throws on a failed call.
  Future<Map<String, Object?>> request(String operation, Map<String, Object?> variables);
}
