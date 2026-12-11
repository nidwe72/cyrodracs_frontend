import 'package:graphql/client.dart';
import 'backend_url.dart';

/// Shared GraphQL client instance for the app.
final graphqlClient = GraphQLClient(
  link: HttpLink('$backendUrl/graphql'),
  cache: GraphQLCache(),
);
