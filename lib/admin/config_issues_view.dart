import 'package:flutter/material.dart';

import '../app_config_editor/app_config_service.dart';
import '../widgets/test_id.dart';

/// The problems found in the stored configuration: pieces the backend
/// skipped while loading and integrity warnings (dangling references,
/// unknown attributes, duplicate rows …). Read from `configIssues`.
class ConfigIssuesView extends StatefulWidget {
  const ConfigIssuesView({super.key});

  @override
  State<ConfigIssuesView> createState() => _ConfigIssuesViewState();
}

class _ConfigIssuesViewState extends State<ConfigIssuesView> {
  final _service = AppConfigService();
  List<ConfigIssueInfo>? _issues;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final issues = await _service.fetchConfigIssues();
      if (mounted) setState(() => _issues = issues);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final issues = _issues;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(
              issues == null ? 'Config issues' : 'Config issues (${issues.length})',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const Spacer(),
            testId(
              'configIssues.reload',
              IconButton(
                tooltip: 'Check again',
                icon: const Icon(Icons.refresh),
                onPressed: _load,
              ),
            ),
          ]),
          const SizedBox(height: 8),
          if (_error != null)
            Text(_error!, style: const TextStyle(color: Colors.red))
          else if (issues == null)
            const LinearProgressIndicator()
          else if (issues.isEmpty)
            testId('configIssues.none', const Text('No problems found.'))
          else
            Expanded(
              child: ListView.builder(
                itemCount: issues.length,
                itemBuilder: (context, i) {
                  final issue = issues[i];
                  return testId(
                    'configIssues.item.$i',
                    ListTile(
                      dense: true,
                      leading: Icon(
                        issue.severity == 'WARNING' ? Icons.warning_amber : Icons.info_outline,
                        color: issue.severity == 'WARNING' ? Colors.orange : Colors.blueGrey,
                      ),
                      title: Text(issue.message),
                      subtitle: Text(issue.nodeId == null ? issue.code : '${issue.code} · row ${issue.nodeId}'),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
