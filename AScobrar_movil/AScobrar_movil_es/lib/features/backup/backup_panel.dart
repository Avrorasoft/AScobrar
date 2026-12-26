import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../data/database/app_database.dart';

class BackupPanel extends StatefulWidget {
  final VoidCallback onDatabaseRestored;

  const BackupPanel({
    super.key,
    required this.onDatabaseRestored,
  });

  @override
  State<BackupPanel> createState() => _BackupPanelState();
}

class _BackupPanelState extends State<BackupPanel> {
  List<File> _backups = [];
  String _folderPath = '';
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadBackups();
  }

  Future<void> _loadBackups() async {
    setState(() => _loading = true);
    final dir = await AppDatabase.instance.getBackupDirectory();
    final files = await AppDatabase.instance.listBackups();
    if (!mounted) return;
    setState(() {
      _folderPath = dir.path;
      _backups = files;
      _loading = false;
    });
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  Future<void> _createBackup() async {
    setState(() => _busy = true);
    try {
      final created = await AppDatabase.instance.createDatabaseBackup();
      await _loadBackups();
      if (!mounted) return;
      final name = created.uri.pathSegments.last;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Respaldo creado: $name')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al crear respaldo: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreBackup(File file) async {
    final name = file.uri.pathSegments.last;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.bgCard,
        title: const Text('Restaurar Base de Datos', style: TextStyle(color: AppTheme.accentYellow)),
        content: Text(
          'Se reemplazará toda la base de datos actual con el respaldo:\n\n$name\n\n¿Deseas continuar?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentGreen, foregroundColor: Colors.black),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sí, restaurar ahora'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _busy = true);
    try {
      await AppDatabase.instance.restoreDatabaseFromFile(file.path);
      widget.onDatabaseRestored();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Base de datos restaurada correctamente desde $name.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al restaurar: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteBackup(File file) async {
    final name = file.uri.pathSegments.last;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.bgCard,
        title: const Text('Eliminar respaldo'),
        content: Text('¿Deseas eliminar el archivo $name?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentFuchsia, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await AppDatabase.instance.deleteBackup(file.path);
    await _loadBackups();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF0E1729),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.accentCyan.withOpacity(0.5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.backup, color: AppTheme.accentCyan, size: 28),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Respaldo y Restauración Completa de Base de Datos',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Guarda una copia íntegra de toda la información de la aplicación (clientes, rutas, préstamos, cuotas, pagos, comprobantes, contabilidad, usuarios y configuración) y restaura en cualquier momento.',
                  style: TextStyle(color: Colors.white70, fontSize: 12.5),
                ),
                const SizedBox(height: 10),
                SelectableText(
                  'Carpeta de respaldos: $_folderPath',
                  style: const TextStyle(color: AppTheme.accentCyan, fontSize: 11.5),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.accentCyan,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                      ),
                      onPressed: _busy ? null : _createBackup,
                      icon: const Icon(Icons.save_alt),
                      label: Text(
                        _busy ? 'Procesando...' : 'Crear Respaldo Completo',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _loadBackups,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Actualizar lista'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Respaldos Guardados (${_backups.length})',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.accentCyan),
          ),
          const SizedBox(height: 10),
          if (_backups.isEmpty)
            const Card(
              color: Color(0xFF0E1729),
              child: ListTile(
                leading: Icon(Icons.info_outline, color: Colors.white54),
                title: Text('Aún no hay respaldos guardados.'),
                subtitle: Text('Pulsa "Crear Respaldo Completo" para generar tu primera copia de seguridad.'),
              ),
            )
          else
            ..._backups.map((f) {
              final stat = f.statSync();
              final name = f.uri.pathSegments.last;
              final dateStr = DateFormat('dd/MM/yyyy HH:mm:ss').format(stat.modified);
              return Card(
                color: const Color(0xFF0E1729),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: AppTheme.accentCyan.withOpacity(0.35)),
                ),
                child: ListTile(
                  leading: const Icon(Icons.storage, color: AppTheme.accentGreen),
                  title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('Fecha: $dateStr · Tamaño: ${_formatBytes(stat.size)}'),
                  trailing: Wrap(
                    spacing: 8,
                    children: [
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.accentGreen,
                          foregroundColor: Colors.black,
                        ),
                        onPressed: _busy ? null : () => _restoreBackup(f),
                        icon: const Icon(Icons.settings_backup_restore, size: 16),
                        label: const Text('Restaurar'),
                      ),
                      IconButton(
                        tooltip: 'Eliminar respaldo',
                        icon: const Icon(Icons.delete_outline, color: AppTheme.accentFuchsia),
                        onPressed: _busy ? null : () => _deleteBackup(f),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
