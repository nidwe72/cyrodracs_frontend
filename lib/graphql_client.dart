import 'package:graphql/client.dart';
import 'backend_url.dart';

/// Shared GraphQL client instance for the app.
///
/// Not final: widget tests replace it with a client on a fake link
/// (`test/support/fake_graphql.dart`), so forms can be tested without a
/// backend.
GraphQLClient graphqlClient = GraphQLClient(
  link: HttpLink('$backendUrl/graphql'),
  cache: GraphQLCache(),
);
