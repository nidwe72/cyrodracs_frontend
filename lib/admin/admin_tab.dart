import 'package:flutter/material.dart';
import '../app_config_editor/app_config_editor_view.dart';
import 'config_issues_view.dart';
import 'config_view.dart';

class AdminTab extends StatelessWidget {
  const AdminTab({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: 'Config editor'),
              Tab(text: 'Config'),
              Tab(text: 'Config issues'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                const AppConfigEditorView(),
                ConfigView(),
                const ConfigIssuesView(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
