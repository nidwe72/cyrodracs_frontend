import 'package:flutter/material.dart';
import '../app_config_editor/app_config_editor_view.dart';
import 'config_issues_view.dart';

class AdminTab extends StatelessWidget {
  const AdminTab({super.key});

  @override
  Widget build(BuildContext context) {
    return const DefaultTabController(
      length: 2,
      child: Column(
        children: [
          TabBar(
            tabs: [
              Tab(text: 'Config editor'),
              Tab(text: 'Config issues'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                AppConfigEditorView(),
                ConfigIssuesView(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
