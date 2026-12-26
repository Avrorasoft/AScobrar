import 'dart:io';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';
import '../../data/database/app_database.dart';
import '../../data/repositories/operations_repository.dart';

class DemoSeedService {
  DemoSeedService._();
  static final DemoSeedService instance = DemoSeedService._();

  final Uuid _uuid = const Uuid();

  Future<bool> hasDemoData() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.rawQuery(
      "SELECT COUNT(*) AS cnt FROM clientes WHERE codigo_cliente LIKE 'DEMO-CLI-%'",
    );
    return (((rows.first['cnt'] as num?) ?? 0).toInt()) > 0;
  }

  Future<void> checkInstallerDemoFlag({required String origenDispositivo}) async {
    if (!Platform.isWindows) return;
    try {
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      final flagFile = File(p.join(exeDir, 'install_demo_db.flag'));
      if (await flagFile.exists()) {
        final already = await hasDemoData();
        if (!already) {
          await installDemoDatabase(origenDispositivo: origenDispositivo);
        }
        await flagFile.delete();
      }
    } catch (_) {}
  }

  Future<int> installDemoDatabase({required String origenDispositivo}) async {
    if (await hasDemoData()) {
      await clearDemoDatabase();
    }

    final db = await AppDatabase.instance.database;
    final collectors = await OperationsRepository.instance.getCollectors();
    final nowLocal = DateTime.now();
    final nowUtc = nowLocal.toUtc().toIso8601String();
    final dateFmt = DateFormat('yyyy-MM-dd');

    final demoClients = [
      {'code': 'DEMO-CLI-01', 'name': 'Carlos Mendoza Rojas', 'ci': '5612041 BE', 'tel': '59171120001', 'mail': 'carlos.mendoza@ejemplo.bo', 'dir': 'Av. Chuquisaca #120, Zona Central', 'map': 'https://www.google.com/maps/search/?api=1&query=-11.0065,-66.0631', 'cap': 1500.0, 'rate': 20.0, 'freq': 'diario', 'cuotas': 24, 'pagadas': 8, 'medio': 'efectivo', 'moraDias': 5},
      {'code': 'DEMO-CLI-02', 'name': 'Lucía Fernández Vargas', 'ci': '6245190 BE', 'tel': '59171120002', 'mail': 'lucia.fernandez@ejemplo.bo', 'dir': 'Calle Nicanor Salvatierra #45', 'map': 'https://www.google.com/maps/search/?api=1&query=-11.0082,-66.0612', 'cap': 2000.0, 'rate': 18.0, 'freq': 'diario', 'cuotas': 30, 'pagadas': 10, 'medio': 'qr', 'moraDias': 0},
      {'code': 'DEMO-CLI-03', 'name': 'Jorge Luis Justiniano', 'ci': '4890312 BE', 'tel': '59171120003', 'mail': 'jorge.justiniano@ejemplo.bo', 'dir': 'Barrio San José, Calle 3 #88', 'map': 'https://www.google.com/maps/search/?api=1&query=-11.0110,-66.0585', 'cap': 1000.0, 'rate': 20.0, 'freq': 'diario', 'cuotas': 20, 'pagadas': 6, 'medio': 'efectivo', 'moraDias': 3},
      {'code': 'DEMO-CLI-04', 'name': 'María Elena Suárez', 'ci': '7031456 BE', 'tel': '59171120004', 'mail': 'maria.suarez@ejemplo.bo', 'dir': 'Av. Beni Marmoré #310', 'map': 'https://www.google.com/maps/search/?api=1&query=-11.0034,-66.0674', 'cap': 3000.0, 'rate': 15.0, 'freq': 'semanal', 'cuotas': 12, 'pagadas': 4, 'medio': 'transferencia', 'moraDias': 0},
      {'code': 'DEMO-CLI-05', 'name': 'Roberto Carlos Peña', 'ci': '5129874 BE', 'tel': '59171120005', 'mail': 'roberto.pena@ejemplo.bo', 'dir': 'Mercado Central, Puesto 14', 'map': 'https://www.google.com/maps/search/?api=1&query=-11.0058,-66.0649', 'cap': 1200.0, 'rate': 20.0, 'freq': 'diario', 'cuotas': 24, 'pagadas': 9, 'medio': 'efectivo', 'moraDias': 0},
      {'code': 'DEMO-CLI-06', 'name': 'Ana Patricia Cuéllar', 'ci': '6894123 BE', 'tel': '59171120006', 'mail': 'ana.cuellar@ejemplo.bo', 'dir': 'Barrio La Chonta, Av. Principal #19', 'map': 'https://www.google.com/maps/search/?api=1&query=-11.0155,-66.0540', 'cap': 2500.0, 'rate': 20.0, 'freq': 'semanal', 'cuotas': 10, 'pagadas': 3, 'medio': 'qr', 'moraDias': 7},
      {'code': 'DEMO-CLI-07', 'name': 'Miguel Ángel Torrico', 'ci': '5432198 BE', 'tel': '59171120007', 'mail': 'miguel.torrico@ejemplo.bo', 'dir': 'Calle 6 de Agosto #215', 'map': 'https://www.google.com/maps/search/?api=1&query=-11.0042,-66.0601', 'cap': 1800.0, 'rate': 18.0, 'freq': 'diario', 'cuotas': 25, 'pagadas': 7, 'medio': 'efectivo', 'moraDias': 0},
      {'code': 'DEMO-CLI-08', 'name': 'Rosaura Melgar Ortiz', 'ci': '6123987 BE', 'tel': '59171120008', 'mail': 'rosaura.melgar@ejemplo.bo', 'dir': 'Barrio Petrolero, Calle B #72', 'map': 'https://www.google.com/maps/search/?api=1&query=-11.0128,-66.0695', 'cap': 4000.0, 'rate': 15.0, 'freq': 'quincenal', 'cuotas': 8, 'pagadas': 2, 'medio': 'transferencia', 'moraDias': 0},
      {'code': 'DEMO-CLI-09', 'name': 'Fernando Salvatierra', 'ci': '4987651 BE', 'tel': '59171120009', 'mail': 'fernando.salvatierra@ejemplo.bo', 'dir': 'Av. Máximo Henicke #504', 'map': 'https://www.google.com/maps/search/?api=1&query=-11.0019,-66.0620', 'cap': 900.0, 'rate': 20.0, 'freq': 'diario', 'cuotas': 18, 'pagadas': 5, 'medio': 'efectivo', 'moraDias': 0},
      {'code': 'DEMO-CLI-10', 'name': 'Silvia Lorena Chávez', 'ci': '7456120 BE', 'tel': '59171120010', 'mail': 'silvia.chavez@ejemplo.bo', 'dir': 'Barrio Integración, Distrito 5', 'map': 'https://www.google.com/maps/search/?api=1&query=-11.0184,-66.0618', 'cap': 2200.0, 'rate': 20.0, 'freq': 'semanal', 'cuotas': 12, 'pagadas': 5, 'medio': 'qr', 'moraDias': 4},
      {'code': 'DEMO-CLI-11', 'name': 'Héctor Hugo Ribera', 'ci': '5314789 BE', 'tel': '59171120011', 'mail': 'hector.ribera@ejemplo.bo', 'dir': 'Calle Nicolás Suárez #99', 'map': 'https://www.google.com/maps/search/?api=1&query=-11.0073,-66.0663', 'cap': 1600.0, 'rate': 20.0, 'freq': 'diario', 'cuotas': 20, 'pagadas': 11, 'medio': 'efectivo', 'moraDias': 0},
      {'code': 'DEMO-CLI-12', 'name': 'Paola Andrea Roca', 'ci': '6789012 BE', 'tel': '59171120012', 'mail': 'paola.roca@ejemplo.bo', 'dir': 'Av. Héroes del Chaco #412', 'map': 'https://www.google.com/maps/search/?api=1&query=-11.0096,-66.0567', 'cap': 3500.0, 'rate': 16.0, 'freq': 'mensual', 'cuotas': 6, 'pagadas': 2, 'medio': 'transferencia', 'moraDias': 0},
      {'code': 'DEMO-CLI-13', 'name': 'Diego Armando Vaca', 'ci': '5901234 BE', 'tel': '59171120013', 'mail': 'diego.vaca@ejemplo.bo', 'dir': 'Barrio Villa Británica, Calle 5 #33', 'map': 'https://www.google.com/maps/search/?api=1&query=-11.0141,-66.0642', 'cap': 1400.0, 'rate': 20.0, 'freq': 'diario', 'cuotas': 24, 'pagadas': 6, 'medio': 'efectivo', 'moraDias': 0},
      {'code': 'DEMO-CLI-14', 'name': 'Verónica Guzmán Paz', 'ci': '6345678 BE', 'tel': '59171120014', 'mail': 'veronica.guzman@ejemplo.bo', 'dir': 'Calle Plácido Molina #160', 'map': 'https://www.google.com/maps/search/?api=1&query=-11.0051,-66.0589', 'cap': 2800.0, 'rate': 18.0, 'freq': 'semanal', 'cuotas': 10, 'pagadas': 4, 'medio': 'qr', 'moraDias': 0},
      {'code': 'DEMO-CLI-15', 'name': 'Esteban Morales Pinto', 'ci': '5019283 BE', 'tel': '59171120015', 'mail': 'esteban.morales@ejemplo.bo', 'dir': 'Av. Antenor Vásquez #280', 'map': 'https://www.google.com/maps/search/?api=1&query=-11.0104,-66.0681', 'cap': 1100.0, 'rate': 20.0, 'freq': 'diario', 'cuotas': 22, 'pagadas': 7, 'medio': 'efectivo', 'moraDias': 0},
    ];

    for (var idx = 0; idx < demoClients.length; idx++) {
      final item = demoClients[idx];
      final collector = collectors.isNotEmpty ? collectors[idx % collectors.length] : null;
      final collectorId = collector != null ? (collector['id'] as int) : null;
      final collectorName = collector != null
          ? (collector['nombre_completo'] as String? ?? 'Administrador General')
          : 'Administrador General';

      final clientId = await db.insert('clientes', {
        'uuid': _uuid.v4(),
        'ruta_id': null,
        'codigo_cliente': item['code'],
        'nombre_completo': item['name'],
        'documento': item['ci'],
        'telefono': item['tel'],
        'correo': item['mail'],
        'direccion': item['dir'],
        'referencia': 'Cliente de demostración',
        'mapa_url': item['map'],
        'latitud': null,
        'longitud': null,
        'estado': 'activo',
        'origen_dispositivo': origenDispositivo,
        'sincronizado': 0,
        'actualizado_en': nowUtc,
      });

      final cap = item['cap'] as double;
      final rate = item['rate'] as double;
      final freq = item['freq'] as String;
      final cuotas = item['cuotas'] as int;
      final pagadas = item['pagadas'] as int;
      final medio = item['medio'] as String;
      final moraDias = item['moraDias'] as int;

      final loanId = await OperationsRepository.instance.createLoanWithInstallments(
        clienteId: clientId,
        rutaId: null,
        cobradorId: collectorId,
        capital: cap,
        tasaInteres: rate,
        frecuencia: freq,
        numCuotas: cuotas,
        creadoPorId: collectorId,
        origenDispositivo: origenDispositivo,
      );

      final loanCode = 'DEMO-PR-${(idx + 1).toString().padLeft(2, '0')}';
      await db.update(
        'prestamos',
        {'codigo_prestamo': loanCode},
        where: 'id = ?',
        whereArgs: [loanId],
      );

      final totalAPagar = double.parse((cap * (1 + (rate / 100.0))).toStringAsFixed(2));
      final montoCuota = double.parse((totalAPagar / cuotas).toStringAsFixed(2));
      final abonoAcumulado = double.parse((montoCuota * pagadas).toStringAsFixed(2));

      await OperationsRepository.instance.registerPayment(
        prestamoId: loanId,
        cobradorId: collectorId,
        cobradorNombre: collectorName,
        montoPagado: abonoAcumulado,
        medioPago: medio,
        deviceId: 'DEMO-SEED',
        origenDispositivo: origenDispositivo,
      );

      if (moraDias > 0) {
        final vencidaDate = dateFmt.format(nowLocal.subtract(Duration(days: moraDias)));
        await db.rawUpdate(
          "UPDATE cuotas SET fecha_vencimiento = ? WHERE prestamo_id = ? AND numero_cuota IN (?, ?)",
          [vencidaDate, loanId, pagadas + 1, pagadas + 2],
        );
      }
    }

    final today = dateFmt.format(nowLocal);
    await db.insert('gastos_operativos', {
      'uuid': 'demo-gasto-combustible',
      'concepto': 'Combustible motos cobradores (Ejemplo)',
      'categoria': 'operativo',
      'monto': 180.0,
      'fecha_local': today,
      'registrado_por': 'Administrador General',
      'creado_en': nowUtc,
    });
    await db.insert('gastos_operativos', {
      'uuid': 'demo-gasto-papel',
      'concepto': 'Rollos térmicos 58mm (Ejemplo)',
      'categoria': 'servicios',
      'monto': 75.0,
      'fecha_local': today,
      'registrado_por': 'Administrador General',
      'creado_en': nowUtc,
    });

    return demoClients.length;
  }

  Future<void> clearDemoDatabase() async {
    final db = await AppDatabase.instance.database;
    await db.transaction((txn) async {
      await txn.rawDelete('''
        DELETE FROM comprobantes
        WHERE pago_id IN (
          SELECT pg.id FROM pagos pg
          INNER JOIN prestamos p ON p.id = pg.prestamo_id
          INNER JOIN clientes c ON c.id = p.cliente_id
          WHERE c.codigo_cliente LIKE 'DEMO-CLI-%'
        )
      ''');
      await txn.rawDelete('''
        DELETE FROM pagos
        WHERE prestamo_id IN (
          SELECT p.id FROM prestamos p
          INNER JOIN clientes c ON c.id = p.cliente_id
          WHERE c.codigo_cliente LIKE 'DEMO-CLI-%'
        )
      ''');
      await txn.rawDelete('''
        DELETE FROM cuotas
        WHERE prestamo_id IN (
          SELECT p.id FROM prestamos p
          INNER JOIN clientes c ON c.id = p.cliente_id
          WHERE c.codigo_cliente LIKE 'DEMO-CLI-%'
        )
      ''');
      await txn.rawDelete('''
        DELETE FROM prestamos
        WHERE cliente_id IN (
          SELECT id FROM clientes WHERE codigo_cliente LIKE 'DEMO-CLI-%'
        )
      ''');
      await txn.delete(
        'clientes',
        where: "codigo_cliente LIKE 'DEMO-CLI-%'",
      );
      await txn.delete(
        'gastos_operativos',
        where: "uuid LIKE 'demo-gasto-%'",
      );
    });
  }
}
