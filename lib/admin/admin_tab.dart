import 'package:flutter/material.dart';
import '../app_config_editor/app_config_editor_view.dart';
import '../gallery/widget_gallery.dart';
import 'config_issues_view.dart';

class AdminTab extends StatelessWidget {
  const AdminTab({super.key});

  @override
  Widget build(BuildContext context) {
    return const DefaultTabController(
      length: 3,
      child: Column(
        children: [
          TabBar(
            tabs: [
              Tab(text: 'Config editor'),
              Tab(text: 'Config issues'),
              Tab(text: 'Widgets'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                AppConfigEditorView(),
                ConfigIssuesView(),
                WidgetGallery(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
