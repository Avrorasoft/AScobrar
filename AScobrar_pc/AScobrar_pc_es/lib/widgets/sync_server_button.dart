import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/theme/app_theme.dart';
import '../services/sync/hybrid_sync_server.dart';

class SyncServerButton extends StatefulWidget {
  final VoidCallback? onSyncRefresh;

  const SyncServerButton({super.key, this.onSyncRefresh});

  @override
  State<SyncServerButton> createState() => _SyncServerButtonState();
}

class _SyncServerButtonState extends State<SyncServerButton> {
  @override
  void initState() {
    super.initState();
    _ensureStarted();
  }

  Future<void> _ensureStarted() async {
    await HybridSyncServer.instance.start();
    if (mounted) setState(() {});
  }

  Future<void> _showNetworkDialog() async {
    final ips = await HybridSyncServer.instance.getLocalIpv4Addresses();
    if (!mounted) return;
    final running = HybridSyncServer.instance.isRunning;
    final port = HybridSyncServer.instance.port;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.bgCard,
        title: const Text('Sincronización Híbrida — Servidor PC'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    running ? Icons.wifi_tethering : Icons.wifi_tethering_off,
                    color: running ? AppTheme.accentGreen : AppTheme.accentFuchsia,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    running ? 'Servidor ACTIVO en puerto $port' : 'Servidor DETENIDO',
                    style: TextStyle(
                      color: running ? AppTheme.accentGreen : AppTheme.accentFuchsia,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              if (HybridSyncServer.instance.lastError != null) ...[
                const SizedBox(height: 6),
                Text(
                  HybridSyncServer.instance.lastError!,
                  style: const TextStyle(color: AppTheme.accentFuchsia, fontSize: 12),
                ),
              ],
              const SizedBox(height: 12),
              const Text(
                'Coloca esta IP en AScobrar Móvil (Configuración → Preferencias → IP Intranet PC):',
                style: TextStyle(color: Colors.white70, fontSize: 12.5),
              ),
              const SizedBox(height: 8),
              if (ips.isEmpty)
                const Text('No se detectó IP de red local.', style: TextStyle(color: AppTheme.accentYellow))
              else
                ...ips.map(
                  (ip) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(ip, style: const TextStyle(color: AppTheme.accentCyan, fontWeight: FontWeight.bold, fontSize: 16)),
                    subtitle: Text('Puerto: $port'),
                    trailing: IconButton(
                      icon: const Icon(Icons.copy, size: 18),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: ip));
                        if (!ctx.mounted) return;
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(content: Text('IP $ip copiada.')),
                        );
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await HybridSyncServer.instance.stop();
              await HybridSyncServer.instance.start();
              widget.onSyncRefresh?.call();
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) setState(() {});
            },
            child: const Text('Reiniciar servidor'),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final running = HybridSyncServer.instance.isRunning;
    return IconButton(
      tooltip: running ? 'Servidor Wi-Fi Activo (Ver IP)' : 'Activar Servidor Wi-Fi',
      icon: Icon(
        running ? Icons.wifi_tethering : Icons.wifi_tethering_off,
        color: running ? AppTheme.accentGreen : AppTheme.accentYellow,
      ),
      onPressed: _showNetworkDialog,
    );
  }
}
