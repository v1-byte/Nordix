import 'package:flutter/material.dart';

import '../secops/dashboard_page.dart' show ShellCommand;
import '../secops/secops_bootstrap.dart';
import 'engine_status.dart';

/// Tab **S-Terminal**: satu layar SEC-OPS. Shell Linux berjalan di panel S-Terminal
/// yang sama (perintah `shell`), tanpa pindah halaman.
class TerminalHub extends StatefulWidget {
  const TerminalHub({super.key, this.initialCommand});

  final String? initialCommand;

  @override
  State<TerminalHub> createState() => _TerminalHubState();
}

class _TerminalHubState extends State<TerminalHub> {
  @override
  void initState() {
    super.initState();
    EngineMonitor.instance.start();
  }

  @override
  void dispose() {
    EngineMonitor.instance.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ShellCommand(command: widget.initialCommand, child: const SecOpsScreen());
}
