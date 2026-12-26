import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../services/sync/hybrid_sync_client.dart';

class SyncClientButton extends StatefulWidget {
  final Future<void> Function()? onSynced;

  const SyncClientButton({super.key, this.onSynced});

  @override
  State<SyncClientButton> createState() => _SyncClientButtonState();
}

class _SyncClientButtonState extends State<SyncClientButton> {
  bool _syncing = false;

  Future<void> _runSync() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    final result = await HybridSyncClient.instance.syncNow();
    if (result.success && widget.onSynced != null) {
      await widget.onSynced!();
    }
    if (!mounted) return;
    setState(() => _syncing = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: result.success ? const Color(0xFF0E3B25) : const Color(0xFF4A0A26),
        content: Text(result.message, style: const TextStyle(color: Colors.white)),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_syncing) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 12),
        child: Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accentCyan),
          ),
        ),
      );
    }
    return IconButton(
      tooltip: 'Sincronizar con PC / Servidor',
      icon: const Icon(Icons.sync, color: AppTheme.accentCyan),
      onPressed: _runSync,
    );
  }
}
