import 'dart:io';

import 'package:flutter/material.dart';

/// Terminal sederhana (shell Android) bila Termux tidak terpasang.
class TerminalScreen extends StatefulWidget {
  const TerminalScreen({super.key});

  @override
  State<TerminalScreen> createState() => _TerminalState();
}

class _TerminalState extends State<TerminalScreen> {
  final _input = TextEditingController();
  final _focus = FocusNode();
  String _log = 'Shell Android. Coba: df -h, getprop ro.product.model\n';

  Future<void> _run(String command) async {
    _input.clear();
    _focus.requestFocus();
    if (command == 'clear') {
      setState(() => _log = '');
      return;
    }
    setState(() => _log += '\$ $command\n');
    String out;
    try {
      final r = await Process.run('sh', ['-c', command]).timeout(const Duration(seconds: 15));
      out = '${r.stdout}${r.stderr}';
    } catch (e) {
      out = 'Gagal: $e\n';
    }
    if (mounted) setState(() => _log += out);
  }

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontFamily: 'monospace', fontSize: 13, color: Color(0xFF6BF29A));
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: const Text('Terminal')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            Expanded(
              child: SingleChildScrollView(
                reverse: true,
                child: SizedBox(width: double.infinity, child: SelectableText(_log, style: style)),
              ),
            ),
            TextField(
              controller: _input,
              focusNode: _focus,
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              style: style,
              decoration: const InputDecoration(prefixText: '\$ ', prefixStyle: style),
              onSubmitted: _run,
            ),
          ]),
        ),
      ),
    );
  }
}
