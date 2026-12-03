import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:finanzas_app/data/database/database_helper.dart';
import 'package:finanzas_app/data/models/income_model.dart';
import 'package:finanzas_app/data/repositories/fixed_income_repository.dart';

void main() {
  // Inicializa SQLite para ejecutar pruebas locales.
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Database database;
  late FixedIncomeRepository repository;

  late int idUsuario;
  late int idConfiguracion;
  late int idRecepcion;

  setUp(() async {
    // Crea una base de datos temporal en memoria.
    database = await openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        onConfigure: (db) async {
          // Activa las restricciones de claves foráneas.
          await db.execute('PRAGMA foreign_keys = ON');
        },
      ),
    );

    // Configura DatabaseHelper para utilizar la base temporal.
    DatabaseHelper.forTesting(database);
    await DatabaseHelper.instance.initializeForTesting();

    repository = FixedIncomeRepository();

    // Crea un usuario de prueba.
    idUsuario = await database.insert('usuario', {
      'nombre': 'Usuario de prueba',
      'correo': 'prueba@finanzasapp.com',
      'contrasena': '123456',
      'fecha_registro': '2026-01-01',
    });

    // Crea una configuración mensual de ingreso fijo.
    idConfiguracion = await database.insert('ingreso_fijo_configuracion', {
      'id_usuario': idUsuario,
      'monto': 1000000.0,
      'periodicidad': 'MENSUAL',
      'fecha_inicio': '2026-01-01',
      'fecha_referencia': '2026-01-05',
      'dia_pago_1': null,
      'dia_pago_2': null,
      'estado': 'ACTIVA',
    });

    // Crea una recepción pendiente por un millón.
    idRecepcion = await database.insert('ingreso_fijo_recepcion', {
      'id_configuracion': idConfiguracion,
      'fecha_programada_original': '2026-01-05',
      'fecha_programada': '2026-01-05',
      'monto_esperado': 1000000.0,
      'estado': 'PENDIENTE',
    });
  });

  tearDown(() async {
    // Cierra la base temporal después de cada prueba.
    await database.close();
  });

  group('FixedIncomeRepository - Registro de abonos', () {
    test('La base de datos se inicializa correctamente', () async {
      final result = await database.rawQuery(
        "SELECT name FROM sqlite_master "
        "WHERE type = 'table' AND name = 'ingreso_fijo_recepcion'",
      );

      expect(result, isNotEmpty);
    });

    test('Completa la recepción y cambia su estado a RECIBIDO', () async {
      // Prepara el primer abono de cuatrocientos mil.
      final firstIncome = IncomeModel(
        descripcion: 'Primer abono de ingreso fijo',
        monto: 400000.0,
        fecha: '2026-01-05',
        tipo: 'FIJO',
        fuente: 'Ingreso fijo',
        origen: 'Ingreso fijo',
        idCategoria: null,
        idUsuario: idUsuario,
      );

      // Registra el primer abono.
      await repository.registerPayment(
        idUsuario: idUsuario,
        idRecepcion: idRecepcion,
        montoTotalRecibido: 400000.0,
        fechaRecepcion: '2026-01-05',
        fixedIncome: firstIncome,
      );

      // Prepara el segundo abono de seiscientos mil.
      final secondIncome = IncomeModel(
        descripcion: 'Segundo abono de ingreso fijo',
        monto: 600000.0,
        fecha: '2026-01-10',
        tipo: 'FIJO',
        fuente: 'Ingreso fijo',
        origen: 'Ingreso fijo',
        idCategoria: null,
        idUsuario: idUsuario,
      );

      // Registra el segundo abono y completa el monto esperado.
      final result = await repository.registerPayment(
        idUsuario: idUsuario,
        idRecepcion: idRecepcion,
        montoTotalRecibido: 600000.0,
        fechaRecepcion: '2026-01-10',
        fixedIncome: secondIncome,
      );

      // Comprueba que la recepción se haya completado.
      expect(result['monto_aplicado'], 600000.0);
      expect(result['monto_excedente'], 0.0);
      expect(result['estado'], 'RECIBIDO');

      // Verifica el estado almacenado en SQLite.
      final receipt = await database.query(
        'ingreso_fijo_recepcion',
        where: 'id_recepcion = ?',
        whereArgs: [idRecepcion],
      );

      expect(receipt.first['estado'], 'RECIBIDO');

      // Verifica que existan los dos abonos.
      final payments = await repository.getPaymentsByReceipt(idRecepcion);

      expect(payments.length, 2);
      expect(
        payments.fold<double>(
          0,
          (total, payment) => total + payment.montoAplicado,
        ),
        1000000.0,
      );

      // Verifica que se hayan creado dos ingresos fijos.
      final incomes = await database.query(
        'ingreso',
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
      );

      expect(incomes.length, 2);
      expect(incomes.every((income) => income['tipo'] == 'FIJO'), isTrue);
    });

    test('Registra el excedente como ingreso adicional', () async {
      // Prepara el ingreso fijo correspondiente al monto esperado.
      final fixedIncome = IncomeModel(
        descripcion: 'Ingreso fijo recibido',
        monto: 1000000.0,
        fecha: '2026-01-05',
        tipo: 'FIJO',
        fuente: 'Ingreso fijo',
        origen: 'Ingreso fijo',
        idCategoria: null,
        idUsuario: idUsuario,
      );

      // Prepara el ingreso adicional correspondiente al excedente.
      final additionalIncome = IncomeModel(
        descripcion: 'Excedente de recepción de ingreso fijo',
        monto: 200000.0,
        fecha: '2026-01-05',
        tipo: 'ADICIONAL',
        fuente: 'Ingreso adicional',
        origen: 'Ingreso adicional',
        idCategoria: null,
        idUsuario: idUsuario,
      );

      // Registra un pago superior al monto esperado.
      final result = await repository.registerPayment(
        idUsuario: idUsuario,
        idRecepcion: idRecepcion,
        montoTotalRecibido: 1200000.0,
        fechaRecepcion: '2026-01-05',
        fixedIncome: fixedIncome,
        additionalIncome: additionalIncome,
      );

      // Comprueba la distribución del dinero recibido.
      expect(result['monto_aplicado'], 1000000.0);
      expect(result['monto_excedente'], 200000.0);
      expect(result['estado'], 'RECIBIDO');
      expect(result['id_ingreso_adicional'], isNotNull);

      // Verifica los ingresos registrados en SQLite.
      final incomes = await database.query(
        'ingreso',
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
      );

      expect(incomes.length, 2);

      final fixed = incomes.firstWhere((income) => income['tipo'] == 'FIJO');

      final additional = incomes.firstWhere(
        (income) => income['tipo'] == 'ADICIONAL',
      );

      expect(fixed['monto'], 1000000.0);
      expect(additional['monto'], 200000.0);

      // Verifica que el abono conserve ambos valores.
      final payments = await repository.getPaymentsByReceipt(idRecepcion);

      expect(payments.length, 1);
      expect(payments.first.montoTotalRecibido, 1200000.0);
      expect(payments.first.montoAplicado, 1000000.0);
      expect(payments.first.montoExcedente, 200000.0);
    });

    test(
      'Rechaza un excedente si no se proporciona ingreso adicional',
      () async {
        // Prepara el ingreso fijo por el monto esperado.
        final fixedIncome = IncomeModel(
          descripcion: 'Ingreso fijo recibido',
          monto: 1000000.0,
          fecha: '2026-01-05',
          tipo: 'FIJO',
          fuente: 'Ingreso fijo',
          origen: 'Ingreso fijo',
          idCategoria: null,
          idUsuario: idUsuario,
        );

        // Intenta registrar un excedente sin proporcionar ingreso adicional.
        expect(
          () => repository.registerPayment(
            idUsuario: idUsuario,
            idRecepcion: idRecepcion,
            montoTotalRecibido: 1200000.0,
            fechaRecepcion: '2026-01-05',
            fixedIncome: fixedIncome,
          ),
          throwsA(isA<ArgumentError>()),
        );

        // Verifica que la operación no haya registrado ingresos.
        final incomes = await database.query(
          'ingreso',
          where: 'id_usuario = ?',
          whereArgs: [idUsuario],
        );

        expect(incomes, isEmpty);

        // Verifica que no se haya registrado ningún abono.
        final payments = await repository.getPaymentsByReceipt(idRecepcion);

        expect(payments, isEmpty);

        // Comprueba que la recepción siga pendiente.
        final receipt = await database.query(
          'ingreso_fijo_recepcion',
          where: 'id_recepcion = ?',
          whereArgs: [idRecepcion],
        );

        expect(receipt.first['estado'], 'PENDIENTE');
      },
    );

    test('Rechaza abonos en recepciones canceladas', () async {
      // Cambia el estado de la recepción para simular una cancelación.
      await database.update(
        'ingreso_fijo_recepcion',
        {'estado': 'CANCELADA'},
        where: 'id_recepcion = ?',
        whereArgs: [idRecepcion],
      );

      // Prepara un ingreso fijo para intentar registrar el abono.
      final fixedIncome = IncomeModel(
        descripcion: 'Ingreso fijo recibido',
        monto: 500000.0,
        fecha: '2026-01-05',
        tipo: 'FIJO',
        fuente: 'Ingreso fijo',
        origen: 'Ingreso fijo',
        idCategoria: null,
        idUsuario: idUsuario,
      );

      // Comprueba que el repositorio rechace el abono.
      expect(
        () => repository.registerPayment(
          idUsuario: idUsuario,
          idRecepcion: idRecepcion,
          montoTotalRecibido: 500000.0,
          fechaRecepcion: '2026-01-05',
          fixedIncome: fixedIncome,
        ),
        throwsA(anything),
      );

      // Verifica que no se hayan creado ingresos.
      final incomes = await database.query(
        'ingreso',
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
      );

      expect(incomes, isEmpty);

      // Verifica que no se hayan creado abonos.
      final payments = await repository.getPaymentsByReceipt(idRecepcion);

      expect(payments, isEmpty);

      // Comprueba que la recepción siga cancelada.
      final receipt = await database.query(
        'ingreso_fijo_recepcion',
        where: 'id_recepcion = ?',
        whereArgs: [idRecepcion],
      );

      expect(receipt.first['estado'], 'CANCELADA');
    });

    test(
      'Conserva los abonos e ingresos al cancelar una recepción parcial',
      () async {
        // Prepara un abono parcial de cuatrocientos mil.
        final fixedIncome = IncomeModel(
          descripcion: 'Abono parcial de ingreso fijo',
          monto: 400000.0,
          fecha: '2026-01-05',
          tipo: 'FIJO',
          fuente: 'Ingreso fijo',
          origen: 'Ingreso fijo',
          idCategoria: null,
          idUsuario: idUsuario,
        );

        // Registra el abono parcial.
        await repository.registerPayment(
          idUsuario: idUsuario,
          idRecepcion: idRecepcion,
          montoTotalRecibido: 400000.0,
          fechaRecepcion: '2026-01-05',
          fixedIncome: fixedIncome,
        );

        // Cancela la recepción que ya tiene un abono registrado.
        await repository.cancelReceipt(
          idUsuario: idUsuario,
          idRecepcion: idRecepcion,
          fechaCancelacion: '2026-01-10',
        );

        // Verifica que la recepción haya quedado cancelada.
        final receipt = await database.query(
          'ingreso_fijo_recepcion',
          where: 'id_recepcion = ?',
          whereArgs: [idRecepcion],
        );

        expect(receipt.first['estado'], 'CANCELADA');

        // Verifica que el abono parcial se conserve.
        final payments = await repository.getPaymentsByReceipt(idRecepcion);

        expect(payments.length, 1);
        expect(payments.first.montoAplicado, 400000.0);

        // Verifica que el ingreso registrado permanezca en la base de datos.
        final incomes = await database.query(
          'ingreso',
          where: 'id_usuario = ?',
          whereArgs: [idUsuario],
        );

        expect(incomes.length, 1);
        expect(incomes.first['monto'], 400000.0);
        expect(incomes.first['tipo'], 'FIJO');
      },
    );

    test(
      'Conserva los abonos e ingresos al cancelar una recepción parcial',
      () async {
        // Prepara un abono parcial de cuatrocientos mil.
        final fixedIncome = IncomeModel(
          descripcion: 'Abono parcial de ingreso fijo',
          monto: 400000.0,
          fecha: '2026-01-05',
          tipo: 'FIJO',
          fuente: 'Ingreso fijo',
          origen: 'Ingreso fijo',
          idCategoria: null,
          idUsuario: idUsuario,
        );

        // Registra el abono parcial.
        await repository.registerPayment(
          idUsuario: idUsuario,
          idRecepcion: idRecepcion,
          montoTotalRecibido: 400000.0,
          fechaRecepcion: '2026-01-05',
          fixedIncome: fixedIncome,
        );

        // Cancela la recepción que ya tiene un abono registrado.
        await repository.cancelReceipt(
          idUsuario: idUsuario,
          idRecepcion: idRecepcion,
          fechaCancelacion: '2026-01-10',
        );

        // Verifica que la recepción haya quedado cancelada.
        final receipt = await database.query(
          'ingreso_fijo_recepcion',
          where: 'id_recepcion = ?',
          whereArgs: [idRecepcion],
        );

        expect(receipt.first['estado'], 'CANCELADA');

        // Verifica que el abono parcial se conserve.
        final payments = await repository.getPaymentsByReceipt(idRecepcion);

        expect(payments.length, 1);
        expect(payments.first.montoAplicado, 400000.0);

        // Verifica que el ingreso registrado permanezca en la base de datos.
        final incomes = await database.query(
          'ingreso',
          where: 'id_usuario = ?',
          whereArgs: [idUsuario],
        );

        expect(incomes.length, 1);
        expect(incomes.first['monto'], 400000.0);
        expect(incomes.first['tipo'], 'FIJO');
      },
    );

    test('Impide registrar abonos en recepciones de otro usuario', () async {
      // Crea un segundo usuario de prueba.
      final idOtroUsuario = await database.insert('usuario', {
        'nombre': 'Usuario ajeno',
        'correo': 'ajeno@test.com',
        'contrasena': '123456',
        'fecha_registro': '2026-01-01',
      });

      // Prepara un ingreso asociado al segundo usuario.
      final fixedIncome = IncomeModel(
        descripcion: 'Intento de ingreso fijo ajeno',
        monto: 500000.0,
        fecha: '2026-01-05',
        tipo: 'FIJO',
        fuente: 'Ingreso fijo',
        origen: 'Ingreso fijo',
        idCategoria: null,
        idUsuario: idOtroUsuario,
      );

      // Intenta registrar un abono en la recepción del primer usuario.
      expect(
        () => repository.registerPayment(
          idUsuario: idOtroUsuario,
          idRecepcion: idRecepcion,
          montoTotalRecibido: 500000.0,
          fechaRecepcion: '2026-01-05',
          fixedIncome: fixedIncome,
        ),
        throwsA(anything),
      );

      // Verifica que no se hayan creado ingresos para el segundo usuario.
      final incomes = await database.query(
        'ingreso',
        where: 'id_usuario = ?',
        whereArgs: [idOtroUsuario],
      );

      expect(incomes, isEmpty);

      // Verifica que la recepción original continúe pendiente.
      final receipt = await database.query(
        'ingreso_fijo_recepcion',
        where: 'id_recepcion = ?',
        whereArgs: [idRecepcion],
      );

      expect(receipt.first['estado'], 'PENDIENTE');

      // Verifica que no se haya registrado ningún abono.
      final payments = await repository.getPaymentsByReceipt(idRecepcion);

      expect(payments, isEmpty);
    });

    test('Impide cancelar recepciones pertenecientes a otro usuario', () async {
      // Crea un segundo usuario de prueba.
      final idOtroUsuario = await database.insert('usuario', {
        'nombre': 'Usuario ajeno',
        'correo': 'ajeno_cancelacion@test.com',
        'contrasena': '123456',
        'fecha_registro': '2026-01-01',
      });

      // Intenta cancelar la recepción utilizando el identificador del otro usuario.
      final result = await repository.cancelReceipt(
        idUsuario: idOtroUsuario,
        idRecepcion: idRecepcion,
        fechaCancelacion: '2026-01-10',
      );

      // Comprueba que ninguna fila haya sido modificada.
      expect(result, 0);

      // Consulta el estado actual de la recepción.
      final receipt = await database.query(
        'ingreso_fijo_recepcion',
        where: 'id_recepcion = ?',
        whereArgs: [idRecepcion],
      );

      // Comprueba que la recepción continúe pendiente.
      expect(receipt.first['estado'], 'PENDIENTE');
    });

    test('Impide cancelar una recepción completamente recibida', () async {
      // Marca la recepción como completamente recibida.
      await database.update(
        'ingreso_fijo_recepcion',
        {'estado': 'RECIBIDO'},
        where: 'id_recepcion = ?',
        whereArgs: [idRecepcion],
      );

      // Intenta cancelar la recepción.
      final result = await repository.cancelReceipt(
        idUsuario: idUsuario,
        idRecepcion: idRecepcion,
        fechaCancelacion: '2026-01-10',
      );

      // Comprueba que ninguna fila haya sido modificada.
      expect(result, 0);

      // Consulta el estado de la recepción.
      final receipt = await database.query(
        'ingreso_fijo_recepcion',
        where: 'id_recepcion = ?',
        whereArgs: [idRecepcion],
      );

      // Comprueba que conserve el estado RECIBIDO.
      expect(receipt.first['estado'], 'RECIBIDO');
    });

    test('Rechaza abonos con monto cero o negativo', () async {
      // Prepara un ingreso fijo para las pruebas.
      final fixedIncome = IncomeModel(
        descripcion: 'Intento de abono inválido',
        monto: 100000.0,
        fecha: '2026-01-05',
        tipo: 'FIJO',
        fuente: 'Ingreso fijo',
        origen: 'Ingreso fijo',
        idCategoria: null,
        idUsuario: idUsuario,
      );

      // Comprueba que se rechace un abono con monto cero.
      await expectLater(
        repository.registerPayment(
          idUsuario: idUsuario,
          idRecepcion: idRecepcion,
          montoTotalRecibido: 0,
          fechaRecepcion: '2026-01-05',
          fixedIncome: fixedIncome,
        ),
        throwsA(isA<ArgumentError>()),
      );

      // Comprueba que se rechace un abono con monto negativo.
      await expectLater(
        repository.registerPayment(
          idUsuario: idUsuario,
          idRecepcion: idRecepcion,
          montoTotalRecibido: -100000,
          fechaRecepcion: '2026-01-05',
          fixedIncome: fixedIncome,
        ),
        throwsA(isA<ArgumentError>()),
      );

      // Verifica que no se hayan creado ingresos.
      final incomes = await database.query('ingreso');
      expect(incomes, isEmpty);

      // Verifica que no se hayan creado abonos.
      final payments = await repository.getPaymentsByReceipt(idRecepcion);
      expect(payments, isEmpty);

      // Comprueba que la recepción continúe pendiente.
      final receipt = await database.query(
        'ingreso_fijo_recepcion',
        where: 'id_recepcion = ?',
        whereArgs: [idRecepcion],
      );

      expect(receipt.first['estado'], 'PENDIENTE');
    });

    test('Rechaza abonos para una recepción inexistente', () async {
      // Prepara un ingreso fijo para el intento de registro.
      final fixedIncome = IncomeModel(
        descripcion: 'Intento de abono sin recepción',
        monto: 100000.0,
        fecha: '2026-01-05',
        tipo: 'FIJO',
        fuente: 'Ingreso fijo',
        origen: 'Ingreso fijo',
        idCategoria: null,
        idUsuario: idUsuario,
      );

      // Intenta registrar un abono utilizando un identificador inexistente.
      await expectLater(
        repository.registerPayment(
          idUsuario: idUsuario,
          idRecepcion: 999999,
          montoTotalRecibido: 100000.0,
          fechaRecepcion: '2026-01-05',
          fixedIncome: fixedIncome,
        ),
        throwsA(isA<Exception>()),
      );

      // Verifica que no se hayan creado ingresos.
      final incomes = await database.query('ingreso');
      expect(incomes, isEmpty);

      // Verifica que no se hayan registrado abonos.
      final payments = await repository.getPaymentsByReceipt(999999);
      expect(payments, isEmpty);

      // Comprueba que la recepción original siga pendiente.
      final receipt = await database.query(
        'ingreso_fijo_recepcion',
        where: 'id_recepcion = ?',
        whereArgs: [idRecepcion],
      );

      expect(receipt.first['estado'], 'PENDIENTE');
    });

    test('Revierte la transacción si falla el registro del abono', () async {
      // Crea un trigger que provoca un error al insertar un abono.
      await database.execute('''
    CREATE TRIGGER provocar_error_abono
    BEFORE INSERT ON ingreso_fijo_abono
    BEGIN
      SELECT RAISE(ABORT, 'Error simulado al registrar el abono');
    END;
  ''');

      // Prepara el ingreso fijo que se intentará registrar.
      final fixedIncome = IncomeModel(
        descripcion: 'Ingreso fijo de prueba',
        monto: 400000.0,
        fecha: '2026-01-05',
        tipo: 'FIJO',
        fuente: 'Ingreso fijo',
        origen: 'Ingreso fijo',
        idCategoria: null,
        idUsuario: idUsuario,
      );

      // Intenta registrar el abono y comprueba que la operación falle.
      await expectLater(
        repository.registerPayment(
          idUsuario: idUsuario,
          idRecepcion: idRecepcion,
          montoTotalRecibido: 400000.0,
          fechaRecepcion: '2026-01-05',
          fixedIncome: fixedIncome,
        ),
        throwsA(anything),
      );

      // Verifica que el ingreso creado previamente haya sido revertido.
      final incomes = await database.query('ingreso');
      expect(incomes, isEmpty);

      // Verifica que no se haya registrado ningún abono.
      final payments = await repository.getPaymentsByReceipt(idRecepcion);
      expect(payments, isEmpty);

      // Comprueba que la recepción continúe pendiente.
      final receipt = await database.query(
        'ingreso_fijo_recepcion',
        where: 'id_recepcion = ?',
        whereArgs: [idRecepcion],
      );

      expect(receipt.first['estado'], 'PENDIENTE');
    });

    test('Registra un abono parcial correctamente', () async {
      // Prepara el ingreso fijo que se registrará.
      final fixedIncome = IncomeModel(
        descripcion: 'Abono de ingreso fijo',
        monto: 400000.0,
        fecha: '2026-01-05',
        tipo: 'FIJO',
        fuente: 'Ingreso fijo',
        origen: 'Ingreso fijo',
        idCategoria: null,
        idUsuario: idUsuario,
      );

      // Registra un abono de cuatrocientos mil.
      final result = await repository.registerPayment(
        idUsuario: idUsuario,
        idRecepcion: idRecepcion,
        montoTotalRecibido: 400000.0,
        fechaRecepcion: '2026-01-05',
        fixedIncome: fixedIncome,
      );

      // Comprueba el resultado de la operación.
      expect(result['monto_aplicado'], 400000.0);
      expect(result['monto_excedente'], 0.0);
      expect(result['estado'], 'PARCIAL');

      // Comprueba el estado actualizado de la recepción.
      final receipt = await database.query(
        'ingreso_fijo_recepcion',
        where: 'id_recepcion = ?',
        whereArgs: [idRecepcion],
      );

      expect(receipt.first['estado'], 'PARCIAL');

      // Comprueba que se haya registrado un abono.
      final payments = await repository.getPaymentsByReceipt(idRecepcion);

      expect(payments.length, 1);
      expect(payments.first.montoAplicado, 400000.0);
      expect(payments.first.montoExcedente, 0.0);

      // Comprueba que se haya creado el ingreso fijo.
      final incomes = await database.query(
        'ingreso',
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
      );

      expect(incomes.length, 1);
      expect(incomes.first['monto'], 400000.0);
      expect(incomes.first['tipo'], 'FIJO');
    });
  });
}
