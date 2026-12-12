import 'dart:async';

import 'package:cyrodracs_frontend/app_config_editor/app_config_service.dart';
import 'package:cyrodracs_frontend/graphql_client.dart' as gc;
import 'package:graphql/client.dart';

/// Answers a GraphQL operation in a widget test: returns the `data` map
/// for the operation, or null for "no data".
typedef FakeHandler = Map<String, dynamic>? Function(
    String operationName, Map<String, dynamic> variables);

/// A recorded GraphQL request.
class FakeCall {
  final String operationName;
  final Map<String, dynamic> variables;
  FakeCall(this.operationName, this.variables);
  @override
  String toString() => '$operationName $variables';
}

/// A link that answers every request from [handler] and records it.
class FakeLink extends Link {
  final FakeHandler handler;
  final List<FakeCall> calls = [];
  FakeLink(this.handler);

  @override
  Stream<Response> request(Request request, [NextLink? forward]) {
    final name = request.operation.operationName ?? _nameOf(request);
    calls.add(FakeCall(name, Map<String, dynamic>.from(request.variables)));
    final data = handler(name, request.variables);
    return Stream.value(Response(data: data, response: {'data': data}));
  }
}

/// The name of the first operation in the request's document
/// (`query Evaluate(...)` → `Evaluate`); the client leaves
/// `operationName` empty when the request does not set it.
String _nameOf(Request request) {
  for (final dynamic def in request.operation.document.definitions) {
    final dynamic name = def.name;
    if (name != null) return name.value as String;
  }
  return '';
}

/// Routes both app clients (the shared one and AppConfigService's) to a
/// fake link. Returns the link to inspect the recorded calls.
FakeLink installFakeGraphQl(FakeHandler handler) {
  final link = FakeLink(handler);
  final client = GraphQLClient(
    link: link,
    cache: GraphQLCache(),
    defaultPolicies: DefaultPolicies(
      query: Policies(fetch: FetchPolicy.noCache),
      mutate: Policies(fetch: FetchPolicy.noCache),
    ),
  );
  gc.graphqlClient = client;
  AppConfigService.clientOverride = client;
  return link;
}
