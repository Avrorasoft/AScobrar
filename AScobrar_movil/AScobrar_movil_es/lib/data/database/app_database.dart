import 'dart:io';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../../core/constants/app_constants.dart';

class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _initDb();
    return _db!;
  }

  Future<String> getDatabaseFilePath() async {
    final baseDir = await getDatabasesPath();
    return p.join(baseDir, AppConstants.dbFileName);
  }

  Future<Directory> getBackupDirectory() async {
    final baseDir = await getDatabasesPath();
    final backupFolder = Directory(p.join(baseDir, 'backups'));
    if (!await backupFolder.exists()) {
      await backupFolder.create(recursive: true);
    }
    return backupFolder;
  }

  Future<Database> _initDb() async {
    final dbPath = await getDatabaseFilePath();

    return openDatabase(
      dbPath,
      version: AppConstants.dbVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON;');
      },
      onCreate: _onCreate,
      onOpen: _ensureExtraTables,
    );
  }

  Future<void> _ensureExtraTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS solicitudes_autorizacion (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        uuid TEXT NOT NULL UNIQUE,
        tipo_entidad TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        resumen TEXT NOT NULL,
        solicitado_por_id INTEGER,
        solicitado_por_nombre TEXT NOT NULL,
        origen_dispositivo TEXT NOT NULL,
        estado TEXT NOT NULL DEFAULT 'pendiente',
        revisado_por_nombre TEXT,
        nota_admin TEXT,
        creado_en TEXT NOT NULL,
        revisado_en TEXT
      );
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_solicitudes_estado ON solicitudes_autorizacion(estado, id);',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS gastos_operativos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        uuid TEXT NOT NULL UNIQUE,
        concepto TEXT NOT NULL,
        categoria TEXT NOT NULL DEFAULT 'general',
        monto REAL NOT NULL,
        fecha_local TEXT NOT NULL,
        registrado_por TEXT NOT NULL,
        creado_en TEXT NOT NULL
      );
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_gastos_fecha ON gastos_operativos(fecha_local, id);',
    );

    final clientCols = await db.rawQuery('PRAGMA table_info(clientes)');
    final clientColNames = clientCols.map((c) => c['name'] as String).toSet();
    if (!clientColNames.contains('mapa_url')) {
      await db.execute("ALTER TABLE clientes ADD COLUMN mapa_url TEXT NOT NULL DEFAULT ''");
    }

    final loanCols = await db.rawQuery('PRAGMA table_info(prestamos)');
    final loanColNames = loanCols.map((c) => c['name'] as String).toSet();
    if (!loanColNames.contains('cobrador_id')) {
      await db.execute('ALTER TABLE prestamos ADD COLUMN cobrador_id INTEGER');
    }

    final userCols = await db.rawQuery('PRAGMA table_info(usuarios)');
    final userColNames = userCols.map((c) => c['name'] as String).toSet();
    if (!userColNames.contains('debe_cambiar_password')) {
      await db.execute('ALTER TABLE usuarios ADD COLUMN debe_cambiar_password INTEGER NOT NULL DEFAULT 0');
    }

    final adminExists = await db.query(
      'usuarios',
      columns: ['id'],
      where: 'usuario_login = ?',
      whereArgs: ['admin'],
      limit: 1,
    );
    if (adminExists.isEmpty) {
      final ahora = DateTime.now().toUtc().toIso8601String();
      await db.insert(
        'usuarios',
        {
          'uuid': 'clon-admin-movil-default',
          'nombre_completo': 'Administrador General',
          'usuario_login': 'admin',
          'password_hash': '8c6976e5b5410415bde908bd4dee15dfb167a9c873fc4bb8a81f6f2ab448a918',
          'pin_hash': null,
          'rol': AppConstants.roleClonAdmin,
          'activo': 1,
          'debe_cambiar_password': 0,
          'creado_en': ahora,
          'actualizado_en': ahora,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE licencias_asserial (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        ambito TEXT NOT NULL,
        uid_equipo TEXT NOT NULL,
        usuario_licencia TEXT NOT NULL,
        serial_25 TEXT NOT NULL,
        bitmask_modulos INTEGER NOT NULL DEFAULT 0,
        fecha_emision_utc TEXT NOT NULL,
        fecha_vencimiento_utc TEXT,
        es_perpetua INTEGER NOT NULL DEFAULT 0,
        estado TEXT NOT NULL DEFAULT 'pendiente',
        firma_valida INTEGER NOT NULL DEFAULT 0,
        actualizado_en TEXT NOT NULL,
        UNIQUE(ambito, uid_equipo)
      );
    ''');

    await db.execute('''
      CREATE TABLE control_reloj_licencia (
        ambito TEXT PRIMARY KEY,
        ultima_fecha_vista_utc TEXT NOT NULL,
        desvio_detectado INTEGER NOT NULL DEFAULT 0,
        nota_bloqueo TEXT
      );
    ''');

    await db.execute('''
      CREATE TABLE usuarios (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        uuid TEXT NOT NULL UNIQUE,
        nombre_completo TEXT NOT NULL,
        usuario_login TEXT NOT NULL UNIQUE,
        password_hash TEXT NOT NULL,
        pin_hash TEXT,
        rol TEXT NOT NULL,
        activo INTEGER NOT NULL DEFAULT 1,
        debe_cambiar_password INTEGER NOT NULL DEFAULT 0,
        creado_en TEXT NOT NULL,
        actualizado_en TEXT NOT NULL
      );
    ''');

    await db.execute('''
      CREATE TABLE configuracion_negocio (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        nombre_empresa TEXT NOT NULL DEFAULT 'Mi Negocio',
        direccion TEXT NOT NULL DEFAULT '',
        telefono TEXT NOT NULL DEFAULT '',
        correo TEXT NOT NULL DEFAULT '',
        moneda_simbolo TEXT NOT NULL DEFAULT 'Bs.',
        decimales INTEGER NOT NULL DEFAULT 2,
        ticket_encabezado TEXT NOT NULL DEFAULT 'COMPROBANTE DE PAGO',
        ticket_pie_gracias TEXT NOT NULL DEFAULT '¡Gracias por su pago!',
        ticket_pie_reclamo TEXT NOT NULL DEFAULT 'Guarde este comprobante para cualquier reclamo o aclaración.',
        mostrar_logo INTEGER NOT NULL DEFAULT 1,
        papel_mm INTEGER NOT NULL DEFAULT 58,
        impresora_usb_nombre TEXT NOT NULL DEFAULT '',
        impresora_bt_mac TEXT NOT NULL DEFAULT '',
        tema_oscuro_acento TEXT NOT NULL DEFAULT 'cyan',
        tamano_fuente REAL NOT NULL DEFAULT 1.0,
        intranet_host TEXT NOT NULL DEFAULT '192.168.1.10',
        intranet_puerto INTEGER NOT NULL DEFAULT 8085,
        internet_url TEXT NOT NULL DEFAULT '',
        modo_conexion TEXT NOT NULL DEFAULT 'auto'
      );
    ''');

    await db.execute('''
      CREATE TABLE rutas (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        uuid TEXT NOT NULL UNIQUE,
        nombre TEXT NOT NULL,
        descripcion TEXT NOT NULL DEFAULT '',
        cobrador_id INTEGER,
        orden_ruta INTEGER NOT NULL DEFAULT 0,
        activa INTEGER NOT NULL DEFAULT 1,
        origen_dispositivo TEXT NOT NULL DEFAULT 'movil_cobrador',
        sincronizado INTEGER NOT NULL DEFAULT 0,
        actualizado_en TEXT NOT NULL
      );
    ''');

    await db.execute('''
      CREATE TABLE clientes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        uuid TEXT NOT NULL UNIQUE,
        ruta_id INTEGER,
        codigo_cliente TEXT NOT NULL,
        nombre_completo TEXT NOT NULL,
        documento TEXT NOT NULL DEFAULT '',
        telefono TEXT NOT NULL DEFAULT '',
        correo TEXT NOT NULL DEFAULT '',
        direccion TEXT NOT NULL DEFAULT '',
        referencia TEXT NOT NULL DEFAULT '',
        mapa_url TEXT NOT NULL DEFAULT '',
        latitud REAL,
        longitud REAL,
        estado TEXT NOT NULL DEFAULT 'activo',
        origen_dispositivo TEXT NOT NULL DEFAULT 'movil_cobrador',
        sincronizado INTEGER NOT NULL DEFAULT 0,
        actualizado_en TEXT NOT NULL,
        FOREIGN KEY (ruta_id) REFERENCES rutas(id)
      );
    ''');

    await db.execute('''
      CREATE TABLE prestamos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        uuid TEXT NOT NULL UNIQUE,
        codigo_prestamo TEXT NOT NULL,
        cliente_id INTEGER NOT NULL,
        ruta_id INTEGER,
        cobrador_id INTEGER,
        capital REAL NOT NULL,
        tasa_interes REAL NOT NULL DEFAULT 0,
        modalidad_interes TEXT NOT NULL DEFAULT 'fijo',
        frecuencia TEXT NOT NULL DEFAULT 'diario',
        num_cuotas INTEGER NOT NULL,
        monto_cuota REAL NOT NULL,
        total_a_pagar REAL NOT NULL,
        mora_diaria REAL NOT NULL DEFAULT 0,
        fecha_desembolso TEXT NOT NULL,
        fecha_inicio_cobro TEXT NOT NULL,
        estado TEXT NOT NULL DEFAULT 'activo',
        creado_por_id INTEGER,
        origen_dispositivo TEXT NOT NULL DEFAULT 'movil_cobrador',
        sincronizado INTEGER NOT NULL DEFAULT 0,
        actualizado_en TEXT NOT NULL,
        FOREIGN KEY (cliente_id) REFERENCES clientes(id),
        FOREIGN KEY (ruta_id) REFERENCES rutas(id)
      );
    ''');

    await db.execute('''
      CREATE TABLE cuotas (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        uuid TEXT NOT NULL UNIQUE,
        prestamo_id INTEGER NOT NULL,
        numero_cuota INTEGER NOT NULL,
        fecha_vencimiento TEXT NOT NULL,
        monto_programado REAL NOT NULL,
        monto_pagado REAL NOT NULL DEFAULT 0,
        saldo_pendiente REAL NOT NULL,
        mora_acumulada REAL NOT NULL DEFAULT 0,
        estado TEXT NOT NULL DEFAULT 'pendiente',
        actualizado_en TEXT NOT NULL,
        FOREIGN KEY (prestamo_id) REFERENCES prestamos(id)
      );
    ''');

    await db.execute('''
      CREATE TABLE pagos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        payment_uuid TEXT NOT NULL UNIQUE,
        prestamo_id INTEGER NOT NULL,
        cuota_id INTEGER,
        cobrador_id INTEGER,
        cobrador_nombre TEXT NOT NULL,
        monto_pagado REAL NOT NULL,
        medio_pago TEXT NOT NULL DEFAULT 'efectivo',
        fecha_pago_local TEXT NOT NULL,
        hora_pago_local TEXT NOT NULL,
        device_id TEXT NOT NULL DEFAULT '',
        origen_dispositivo TEXT NOT NULL DEFAULT 'movil_cobrador',
        estado TEXT NOT NULL DEFAULT 'valido',
        motivo_anulacion TEXT,
        sincronizado INTEGER NOT NULL DEFAULT 0,
        creado_en TEXT NOT NULL,
        FOREIGN KEY (prestamo_id) REFERENCES prestamos(id),
        FOREIGN KEY (cuota_id) REFERENCES cuotas(id)
      );
    ''');

    await db.execute('''
      CREATE TABLE comprobantes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        pago_id INTEGER NOT NULL,
        payment_uuid TEXT NOT NULL,
        folio_recibo TEXT NOT NULL,
        es_copia INTEGER NOT NULL DEFAULT 0,
        total_pagado_dia REAL NOT NULL,
        total_pagado_general REAL NOT NULL,
        saldo_restante REAL NOT NULL,
        cuotas_pagadas INTEGER NOT NULL,
        cuotas_faltantes INTEGER NOT NULL,
        cobrador_nombre TEXT NOT NULL,
        texto_whatsapp TEXT NOT NULL,
        texto_ticket TEXT NOT NULL,
        enviado_whatsapp INTEGER NOT NULL DEFAULT 0,
        enviado_correo INTEGER NOT NULL DEFAULT 0,
        impreso_usb INTEGER NOT NULL DEFAULT 0,
        impreso_bt INTEGER NOT NULL DEFAULT 0,
        creado_en TEXT NOT NULL,
        FOREIGN KEY (pago_id) REFERENCES pagos(id)
      );
    ''');

    await db.execute('''
      CREATE TABLE cola_sincronizacion (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        evento_uuid TEXT NOT NULL UNIQUE,
        entidad TEXT NOT NULL,
        registro_uuid TEXT NOT NULL,
        operacion TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        canal_objetivo TEXT NOT NULL,
        intentos INTEGER NOT NULL DEFAULT 0,
        ultimo_error TEXT,
        estado TEXT NOT NULL DEFAULT 'pendiente',
        creado_en TEXT NOT NULL,
        procesado_en TEXT
      );
    ''');

    await db.execute('''
      CREATE TABLE asbanco_exportaciones (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        lote_uuid TEXT NOT NULL UNIQUE,
        fecha_corte TEXT NOT NULL,
        total_efectivo REAL NOT NULL DEFAULT 0,
        total_qr REAL NOT NULL DEFAULT 0,
        total_transferencia REAL NOT NULL DEFAULT 0,
        cantidad_pagos INTEGER NOT NULL DEFAULT 0,
        canal_envio TEXT NOT NULL,
        estado_asbanco TEXT NOT NULL DEFAULT 'pendiente',
        respuesta_json TEXT,
        creado_en TEXT NOT NULL
      );
    ''');

    await _ensureExtraTables(db);

    await db.execute('CREATE INDEX idx_cuotas_prestamo ON cuotas(prestamo_id, estado, fecha_vencimiento);');
    await db.execute('CREATE INDEX idx_pagos_prestamo_fecha ON pagos(prestamo_id, fecha_pago_local);');
    await db.execute('CREATE INDEX idx_pagos_cobrador_fecha ON pagos(cobrador_id, fecha_pago_local);');
    await db.execute('CREATE INDEX idx_cola_estado ON cola_sincronizacion(estado, id);');

    final ahora = DateTime.now().toUtc().toIso8601String();
    await db.insert('configuracion_negocio', {'id': 1});
    await db.insert('usuarios', {
      'uuid': 'cobrador-movil-default',
      'nombre_completo': 'Cobrador Principal',
      'usuario_login': 'cobrador',
      'password_hash': '8c6976e5b5410415bde908bd4dee15dfb167a9c873fc4bb8a81f6f2ab448a918',
      'pin_hash': null,
      'rol': AppConstants.roleCobrador,
      'activo': 1,
      'debe_cambiar_password': 0,
      'creado_en': ahora,
      'actualizado_en': ahora,
    });
  }

  Future<void> deleteUserById(int userId) async {
    final db = await database;
    final rows = await db.query(
      'usuarios',
      columns: ['id', 'usuario_login'],
      where: 'id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    if (rows.isEmpty) return;
    final login = (rows.first['usuario_login'] as String? ?? '').trim().toLowerCase();
    if (login == 'admin') {
      throw StateError('El usuario admin nunca puede ser eliminado.');
    }

    await db.transaction((txn) async {
      await txn.update('prestamos', {'cobrador_id': null}, where: 'cobrador_id = ?', whereArgs: [userId]);
      await txn.update('rutas', {'cobrador_id': null}, where: 'cobrador_id = ?', whereArgs: [userId]);
      await txn.delete('usuarios', where: 'id = ?', whereArgs: [userId]);
    });
  }

  Future<void> updateUserPassword({
    required int userId,
    required String newPasswordHash,
    bool clearMustChange = true,
  }) async {
    final db = await database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.update(
      'usuarios',
      {
        'password_hash': newPasswordHash,
        if (clearMustChange) 'debe_cambiar_password': 0,
        'actualizado_en': now,
      },
      where: 'id = ?',
      whereArgs: [userId],
    );
  }

  Future<void> resetFactoryOperationalData({
    bool keepConfig = true,
    bool deleteClients = false,
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('comprobantes');
      await txn.delete('pagos');
      await txn.delete('cuotas');
      await txn.delete('prestamos');
      await txn.delete('solicitudes_autorizacion');
      await txn.delete('gastos_operativos');
      await txn.delete('cola_sincronizacion');
      await txn.delete('asbanco_exportaciones');

      if (deleteClients) {
        await txn.delete('clientes');
        await txn.delete('rutas');
      } else {
        await txn.update('clientes', {'ruta_id': null});
        await txn.delete('rutas');
      }

      // Eliminar todos los usuarios creados; solo permanece admin
      await txn.delete('usuarios', where: "LOWER(usuario_login) != 'admin'");

      final seqTables = <String>[
        'comprobantes',
        'pagos',
        'cuotas',
        'prestamos',
        'solicitudes_autorizacion',
        'gastos_operativos',
        'cola_sincronizacion',
        'asbanco_exportaciones',
        'rutas',
        if (deleteClients) 'clientes',
      ];
      final placeholders = List.filled(seqTables.length, '?').join(',');
      await txn.rawDelete(
        'DELETE FROM sqlite_sequence WHERE name IN ($placeholders)',
        seqTables,
      );

      if (!keepConfig) {
        await txn.delete('configuracion_negocio');
        await txn.insert('configuracion_negocio', {'id': 1});
      }
    });
  }

  Future<File> createDatabaseBackup() async {
    final db = await database;
    await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE);');
    final dbPath = await getDatabaseFilePath();
    final backupDir = await getBackupDirectory();
    final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final destPath = p.join(backupDir.path, 'AScobrar_Movil_backup_$stamp.db');
    return File(dbPath).copy(destPath);
  }

  Future<List<File>> listBackups() async {
    final backupDir = await getBackupDirectory();
    final entities = await backupDir.list().toList();
    final files = entities
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.db'))
        .toList();
    files.sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
    return files;
  }

  Future<void> deleteBackup(String path) async {
    final f = File(path);
    if (await f.exists()) {
      await f.delete();
    }
  }

  Future<void> restoreDatabaseFromFile(String backupPath) async {
    final src = File(backupPath);
    if (!await src.exists()) {
      throw StateError('Archivo de respaldo no encontrado.');
    }
    if (_db != null) {
      await _db!.close();
      _db = null;
    }
    final dbPath = await getDatabaseFilePath();
    for (final suffix in ['-wal', '-shm']) {
      final aux = File('$dbPath$suffix');
      if (await aux.exists()) {
        await aux.delete();
      }
    }
    await src.copy(dbPath);
    _db = await _initDb();
  }
}
