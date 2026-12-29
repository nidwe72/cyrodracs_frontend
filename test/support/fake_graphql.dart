import 'dart:async';

import 'package:cyrodracs_frontend/app_config_editor/app_config_service.dart';
import 'package:cyrodracs_frontend/graphql_client.dart' as gc;
import 'package:graphql/client.dart';
// The printer of the client's own GraphQL parser (a dependency of graphql)
// ignore: depend_on_referenced_packages
import 'package:gql/language.dart' show printNode;

/// Answers a GraphQL operation in a widget test: returns the `data` map
/// for the operation, or null for "no data".
typedef FakeHandler = Map<String, dynamic>? Function(
    String operationName, Map<String, dynamic> variables);

/// A recorded GraphQL request.
class FakeCall {
  final String operationName;
  final Map<String, dynamic> variables;
  /// The document as the client sends it (printed from its parsed form).
  final String? document;
  FakeCall(this.operationName, this.variables, {this.document});
  @override
  String toString() => '$operationName $variables';
}

/// A link that answers every request from [handler] and records it.
class FakeLink extends Link {
  final FakeHandler handler;
  final List<FakeCall> calls = [];
  /// Optional: how long the answer to a request takes (null = at once),
  /// to let answers arrive out of order.
  Duration? Function(String operationName, Map<String, dynamic> variables)? delay;
  FakeLink(this.handler);

  @override
  Stream<Response> request(Request request, [NextLink? forward]) {
    final name = request.operation.operationName ?? _nameOf(request);
    calls.add(FakeCall(name, Map<String, dynamic>.from(request.variables),
        document: printNode(request.operation.document)));
    var data = handler(name, request.variables);
    // a handler answers an error with {'__errors': [{'message': …, 'extensions': {…}}]}
    final errors = data?['__errors'] as List?;
    if (errors != null) data = null;
    final response = Response(
      data: data,
      errors: errors == null
          ? null
          : [
              for (final e in errors)
                GraphQLError(
                    message: (e as Map)['message'] as String,
                    extensions: (e['extensions'] as Map?)?.cast<String, dynamic>()),
            ],
      response: {'data': data},
    );
    final wait = delay?.call(name, request.variables);
    if (wait == null) return Stream.value(response);
    return Stream.fromFuture(Future.delayed(wait, () => response));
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
