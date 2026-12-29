import 'package:flutter/material.dart';
import 'package:graphql/client.dart';
import 'admin/admin_tab.dart';
import 'app_page.dart';
import 'app/app_view.dart';
import 'graphql_client.dart';

/// The page around everything: the app bar with the application's name
/// (query `appInfo`, setting `cyrodracs.app.name` in the backend) and the
/// tabs App and Admin.
class HomePage extends StatefulWidget {
  /// Creates the page; [fallbackName] until the backend's name is loaded.
  const HomePage({super.key, required this.fallbackName, this.pages = const []});

  /// Shown until the backend answers, and when it cannot be reached; the
  /// application passes it to `runCyrodracsApp`.
  final String fallbackName;

  /// The application's own screens in the App tab's menu ([AppPage]).
  final List<AppPage> pages;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String? _appName;

  @override
  void initState() {
    super.initState();
    _loadAppName();
  }

  Future<void> _loadAppName() async {
    String name = widget.fallbackName;
    try {
      final result = await graphqlClient.query(QueryOptions(
        document: gql('query AppInfo { appInfo { name } }'),
        fetchPolicy: FetchPolicy.noCache,
      ));
      final loaded = (result.data?['appInfo'] as Map<String, dynamic>?)?['name'] as String?;
      if (!result.hasException && loaded != null && loaded.isNotEmpty) name = loaded;
    } catch (_) {
      // keep the fallback name
    }
    if (mounted) setState(() => _appName = name);
  }

  @override
  Widget build(BuildContext context) {
    final name = _appName;
    return Title(
      title: name ?? widget.fallbackName,
      color: Theme.of(context).primaryColor,
      child: DefaultTabController(
        length: 2,
        initialIndex: 0,
        child: Scaffold(
          appBar: AppBar(
            title: Text(name ?? ''),
          ),
          body: Column(
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: const TabBar(
                    tabs: [
                      Tab(text: 'App'),
                      Tab(text: 'Admin'),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    AppView(pages: widget.pages),
                    const AdminTab(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
