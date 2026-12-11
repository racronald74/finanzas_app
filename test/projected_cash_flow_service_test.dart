import 'package:flutter_test/flutter_test.dart';

import 'package:finanzas_app/data/models/expense_model.dart';
import 'package:finanzas_app/data/models/fixed_income_config_model.dart';
import 'package:finanzas_app/data/models/fixed_income_payment_model.dart';
import 'package:finanzas_app/data/models/fixed_income_receipt_model.dart';
import 'package:finanzas_app/data/models/income_model.dart';
import 'package:finanzas_app/data/models/obligation_model.dart';
import 'package:finanzas_app/data/repositories/expense_repository.dart';
import 'package:finanzas_app/data/repositories/fixed_income_repository.dart';
import 'package:finanzas_app/data/repositories/income_repository.dart';
import 'package:finanzas_app/data/repositories/obligation_repository.dart';
import 'package:finanzas_app/data/services/projected_cash_flow_service.dart';

import 'package:finanzas_app/data/models/amortization_installment_model.dart';
import 'package:finanzas_app/data/repositories/amortization_schedule_repository.dart';
import 'package:finanzas_app/data/models/debt_model.dart';
import 'package:finanzas_app/data/repositories/debt_repository.dart';

/// Repositorio simulado para las pruebas de ingresos fijos.
class FakeFixedIncomeRepository extends FixedIncomeRepository {
  FixedIncomeConfigModel? config;
  List<FixedIncomeReceiptModel> receipts = [];
  List<FixedIncomePaymentModel> payments = [];

  @override
  Future<FixedIncomeConfigModel?> getActiveConfig(int idUsuario) async {
    return config;
  }

  @override
  Future<List<FixedIncomeReceiptModel>> getReceiptsByConfig(
    int idConfiguracion,
  ) async {
    return receipts;
  }

  @override
  Future<List<FixedIncomePaymentModel>> getPaymentsByReceipt(
    int idRecepcion,
  ) async {
    return payments
        .where((payment) => payment.idRecepcion == idRecepcion)
        .toList();
  }
}

/// Repositorio simulado para consultar ingresos.
class FakeIncomeRepository extends IncomeRepository {
  List<IncomeModel> incomes = [];

  @override
  Future<List<IncomeModel>> getIncomesByUser(int idUsuario) async {
    return incomes.where((income) => income.idUsuario == idUsuario).toList();
  }
}

/// Repositorio simulado para consultar gastos.
class FakeExpenseRepository extends ExpenseRepository {
  List<ExpenseModel> expenses = [];

  @override
  Future<List<ExpenseModel>> getExpensesByUser(int idUsuario) async {
    return expenses.where((expense) => expense.idUsuario == idUsuario).toList();
  }
}

/// Repositorio simulado para consultar obligaciones.
class FakeObligationRepository extends ObligationRepository {
  List<ObligationModel> obligations = [];

  @override
  Future<List<ObligationModel>> getObligationsByUser(int idUsuario) async {
    return obligations
        .where((obligation) => obligation.idUsuario == idUsuario)
        .toList();
  }
}

/// Repositorio simulado para consultar cuotas de amortización.
class FakeAmortizationScheduleRepository
    extends AmortizationScheduleRepository {
  List<AmortizationInstallmentModel> installments = [];

  @override
  Future<List<AmortizationInstallmentModel>> getOutstandingByUser(
    int idUsuario,
  ) async {
    // Simula el comportamiento del repositorio real.
    return installments
        .where((installment) => installment.estado != 'PAGADA')
        .toList();
  }
}

// Repositorio falso para simular la consulta de deudas durante las pruebas.
class FakeDebtRepository extends DebtRepository {
  List<DebtModel> debts = [];

  @override
  Future<List<DebtModel>> getDebtsByUser(int idUsuario) async {
    return debts;
  }
}

void main() {
  late FakeFixedIncomeRepository fixedRepository;
  late FakeIncomeRepository incomeRepository;
  late FakeExpenseRepository expenseRepository;
  late FakeObligationRepository obligationRepository;
  late ProjectedCashFlowService service;
  late FakeAmortizationScheduleRepository amortizationRepository;
  // Repositorio falso para simular las consultas de deudas.
  late FakeDebtRepository debtRepository;

  const idUsuario = 1;

  // Configuración semanal utilizada en las pruebas.
  FixedIncomeConfigModel createConfig({
    double monto = 1000000,
    String periodicidad = 'SEMANAL',
    String fechaInicio = '2026-01-01',
    String fechaReferencia = '2026-01-05',
  }) {
    return FixedIncomeConfigModel(
      idConfiguracion: 1,
      idUsuario: idUsuario,
      monto: monto,
      periodicidad: periodicidad,
      fechaInicio: fechaInicio,
      fechaReferencia: fechaReferencia,
    );
  }

  // Construye un ingreso real para las pruebas.
  IncomeModel createIncome({required double monto, required String fecha}) {
    return IncomeModel(
      descripcion: 'Ingreso de prueba',
      monto: monto,
      fecha: fecha,
      tipo: 'ADICIONAL',
      idCategoria: null,
      idUsuario: idUsuario,
    );
  }

  // Construye un gasto real para las pruebas.
  ExpenseModel createExpense({required double monto, required String fecha}) {
    return ExpenseModel(
      nombre: 'Gasto de prueba',
      monto: monto,
      fecha: fecha,
      descripcion: '',
      idCategoria: 1,
      idUsuario: idUsuario,
      origen: 'MANUAL',
      fechaRegistro: '2026-01-01',
    );
  }

  // Construye una obligación para las pruebas.
  ObligationModel createObligation({
    required String nombre,
    required double monto,
    required String fechaVencimiento,
    String estado = 'Pendiente',
    bool esRecurrente = false,
    bool recurrenciaActiva = true,
    String? frecuencia,
    int? diaVencimiento,
    int? idGrupoRecurrencia,
    int? idObligacion,
  }) {
    return ObligationModel(
      idObligacion: idObligacion,
      idGrupoRecurrencia: idGrupoRecurrencia,
      recurrenciaActiva: recurrenciaActiva,
      nombre: nombre,
      monto: monto,
      idCategoria: 1,
      fechaVencimiento: fechaVencimiento,
      recordatorio: false,
      estado: estado,
      esRecurrente: esRecurrente,
      diaVencimiento: diaVencimiento,
      idUsuario: idUsuario,
      idGastoGenerado: null,
      fechaRegistro: '2026-01-01',
      frecuencia: frecuencia,
    );
  }

  // Construye una cuota de amortización para las pruebas.
  AmortizationInstallmentModel createInstallment({
    required int idCuota,
    required int numeroCuota,
    required String fechaVencimiento,
    required double valorCuota,
    double montoPagado = 0,
    String estado = 'PENDIENTE',
  }) {
    return AmortizationInstallmentModel(
      idCuotaAmortizacion: idCuota,
      idDeuda: 1,
      numeroCuota: numeroCuota,
      fechaVencimiento: fechaVencimiento,
      capitalInicial: 1000000,
      interesProgramado: 50000,
      abonoCapitalProgramado: valorCuota - 50000,
      valorCuota: valorCuota,
      saldoCapitalFinal: 500000,
      montoPagado: montoPagado,
      interesesPagados: 0,
      abonoCapitalPagado: 0,
      estado: estado,
      fechaPago: null,
    );
  }

  // Construye una deuda para las pruebas.
  DebtModel createDebt({required int idDeuda, required String acreedor}) {
    return DebtModel(
      idDeuda: idDeuda,
      acreedor: acreedor,
      montoTotal: 12000000,
      saldoPendiente: 12000000,
      saldoCapital: 12000000,
      tasaInteresEA: 18,
      cuotaMensual: 1097000,
      plazo: 12,
      fechaInicio: '2026-01-01',
      recordatorio: false,
      estado: 'Activa',
      idUsuario: idUsuario,
      fechaRegistro: '2026-01-01',
    );
  }

  setUp(() {
    fixedRepository = FakeFixedIncomeRepository();
    incomeRepository = FakeIncomeRepository();
    expenseRepository = FakeExpenseRepository();
    obligationRepository = FakeObligationRepository();
    amortizationRepository = FakeAmortizationScheduleRepository();
    debtRepository = FakeDebtRepository();

    fixedRepository.config = createConfig();

    // Inicializa el servicio con repositorios simulados.
    service = ProjectedCashFlowService(
      fixedIncomeRepository: fixedRepository,
      incomeRepository: incomeRepository,
      expenseRepository: expenseRepository,
      obligationRepository: obligationRepository,
      amortizationRepository: amortizationRepository,
      debtRepository: debtRepository,
    );
  });

  group('ProjectedCashFlowService', () {
    test('Genera seis ciclos de pago', () async {
      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
      );

      expect(cycles.length, 6);
    });

    test('Calcula correctamente las fechas de los ciclos', () async {
      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
      );

      expect(cycles.first.startDate, DateTime(2026, 1, 5));
      expect(cycles.first.endDate, DateTime(2026, 1, 11));

      expect(cycles[1].startDate, DateTime(2026, 1, 12));
      expect(cycles[1].endDate, DateTime(2026, 1, 18));
    });

    test('Genera un ciclo previo cuando el primer ingreso es futuro', () async {
      // Configura el primer ingreso fijo para una fecha futura.
      fixedRepository.config = createConfig(
        periodicidad: 'SEMANAL',
        fechaInicio: '2026-01-08',
        fechaReferencia: '2026-01-08',
      );

      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
      );

      // El ciclo previo comienza en la fecha de referencia.
      expect(cycles.first.startDate, DateTime(2026, 1, 6));

      // Termina el día anterior al primer ingreso fijo.
      expect(cycles.first.endDate, DateTime(2026, 1, 7));

      // El siguiente ciclo comienza con la recepción del ingreso.
      expect(cycles[1].startDate, DateTime(2026, 1, 8));
    });

    test('Calcula el saldo real con ingresos y gastos registrados', () async {
      incomeRepository.incomes = [
        createIncome(monto: 2000000, fecha: '2026-01-05'),
        createIncome(monto: 500000, fecha: '2026-01-06'),
        createIncome(monto: 300000, fecha: '2026-01-07'),
      ];

      expenseRepository.expenses = [
        createExpense(monto: 400000, fecha: '2026-01-05'),
        createExpense(monto: 100000, fecha: '2026-01-06'),
        createExpense(monto: 200000, fecha: '2026-01-07'),
      ];

      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
      );

      expect(cycles.first.realBalance, 2000000);
    });

    test('Incluye el ingreso fijo pendiente de recibir', () async {
      fixedRepository.receipts = [
        FixedIncomeReceiptModel(
          idRecepcion: 1,
          idConfiguracion: 1,
          fechaProgramadaOriginal: '2026-01-05',
          fechaProgramada: '2026-01-05',
          montoEsperado: 1000000,
          estado: 'PENDIENTE',
        ),
      ];

      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
      );

      expect(cycles.first.expectedIncome, 1000000);
    });

    test('Descuenta los abonos de una recepción parcial', () async {
      fixedRepository.receipts = [
        FixedIncomeReceiptModel(
          idRecepcion: 1,
          idConfiguracion: 1,
          fechaProgramadaOriginal: '2026-01-05',
          fechaProgramada: '2026-01-05',
          montoEsperado: 1000000,
          estado: 'PARCIAL',
        ),
      ];

      fixedRepository.payments = [
        FixedIncomePaymentModel(
          idRecepcion: 1,
          montoTotalRecibido: 400000,
          montoAplicado: 400000,
          fechaRecepcion: '2026-01-05',
          idIngresoFijo: 1,
        ),
      ];

      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
      );

      expect(cycles.first.expectedIncome, 600000);
    });

    test('No proyecta ingresos de recepciones canceladas', () async {
      fixedRepository.receipts = [
        FixedIncomeReceiptModel(
          idRecepcion: 1,
          idConfiguracion: 1,
          fechaProgramadaOriginal: '2026-01-05',
          fechaProgramada: '2026-01-05',
          montoEsperado: 1000000,
          estado: 'CANCELADA',
        ),
      ];

      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
      );

      expect(cycles.first.expectedIncome, 0);
    });

    test('No genera ciclos si no existe configuración activa', () async {
      fixedRepository.config = null;

      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
      );

      expect(cycles, isEmpty);
    });

    test('Devuelve una lista vacía si se solicitan cero ciclos', () async {
      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
        numberOfCycles: 0,
      );

      expect(cycles, isEmpty);
    });

    test(
      'Incluye obligaciones pendientes en su ciclo correspondiente',
      () async {
        obligationRepository.obligations = [
          createObligation(
            nombre: 'Servicio de internet',
            monto: 120000,
            fechaVencimiento: '2026-01-08',
          ),
          createObligation(
            nombre: 'Arriendo',
            monto: 800000,
            fechaVencimiento: '2026-01-15',
          ),
        ];

        final cycles = await service.getProjectedCycles(
          idUsuario: idUsuario,
          referenceDate: DateTime(2026, 1, 6),
        );

        expect(cycles[0].pendingCommitments, 120000);
        expect(cycles[1].pendingCommitments, 800000);
      },
    );

    test('No descuenta obligaciones que ya están pagadas', () async {
      obligationRepository.obligations = [
        createObligation(
          nombre: 'Servicio pagado',
          monto: 150000,
          fechaVencimiento: '2026-01-08',
          estado: 'Pagada',
        ),
      ];

      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
      );

      expect(cycles.first.pendingCommitments, 0);
    });

    test('Asigna obligaciones vencidas al ciclo actual', () async {
      obligationRepository.obligations = [
        createObligation(
          nombre: 'Obligación vencida',
          monto: 250000,
          fechaVencimiento: '2026-01-03',
        ),
      ];

      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
      );

      expect(cycles.first.pendingCommitments, 250000);
    });

    test('Incluye virtualmente las recurrencias futuras', () async {
      obligationRepository.obligations = [
        createObligation(
          nombre: 'Servicio mensual',
          monto: 100000,
          fechaVencimiento: '2026-01-05',
          esRecurrente: true,
          frecuencia: 'Mensual',
          diaVencimiento: 5,
          idGrupoRecurrencia: 10,
          idObligacion: 10,
        ),
      ];

      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
      );

      // La obligación original pertenece al primer ciclo.
      expect(cycles[0].pendingCommitments, 100000);

      // La ocurrencia de febrero se calcula virtualmente.
      expect(cycles[4].pendingCommitments, 100000);
    });

    test('No genera recurrencias cuando están desactivadas', () async {
      obligationRepository.obligations = [
        createObligation(
          nombre: 'Servicio mensual',
          monto: 100000,
          fechaVencimiento: '2026-01-05',
          esRecurrente: true,
          recurrenciaActiva: false,
          frecuencia: 'Mensual',
          diaVencimiento: 5,
          idGrupoRecurrencia: 10,
          idObligacion: 10,
        ),
      ];

      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
      );

      expect(cycles[0].pendingCommitments, 100000);
      expect(cycles[4].pendingCommitments, 0);
    });

    test('Conserva el detalle de las obligaciones en cada ciclo', () async {
      obligationRepository.obligations = [
        createObligation(
          nombre: 'Servicio de internet',
          monto: 120000,
          fechaVencimiento: '2026-01-08',
          idObligacion: 1,
        ),
        createObligation(
          nombre: 'Arriendo',
          monto: 800000,
          fechaVencimiento: '2026-01-15',
          idObligacion: 2,
        ),
      ];

      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
      );

      expect(cycles[0].commitments.length, 1);
      expect(cycles[0].commitments.first.description, 'Servicio de internet');
      expect(cycles[0].commitments.first.amount, 120000);
      expect(cycles[0].commitments.first.dueDate, DateTime(2026, 1, 8));
      expect(cycles[0].commitments.first.sourceId, 1);
      expect(cycles[0].commitments.first.sourceType, 'OBLIGACION');

      expect(cycles[1].commitments.length, 1);
      expect(cycles[1].commitments.first.description, 'Arriendo');
      expect(cycles[1].commitments.first.amount, 800000);
    });

    test('Asigna el identificador correcto a cada ciclo', () async {
      obligationRepository.obligations = [
        createObligation(
          nombre: 'Internet',
          monto: 120000,
          fechaVencimiento: '2026-01-08',
          idObligacion: 1,
        ),
      ];

      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
      );

      expect(cycles[0].commitments.first.cycleId, '2026-01-05');
    });

    test('Conserva las recurrencias futuras en el detalle', () async {
      obligationRepository.obligations = [
        createObligation(
          nombre: 'Servicio mensual',
          monto: 100000,
          fechaVencimiento: '2026-01-05',
          esRecurrente: true,
          frecuencia: 'Mensual',
          diaVencimiento: 5,
          idGrupoRecurrencia: 10,
          idObligacion: 10,
        ),
      ];

      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
      );

      expect(cycles[0].commitments.length, 1);
      expect(cycles[0].commitments.first.dueDate, DateTime(2026, 1, 5));

      expect(cycles[4].commitments.length, 1);
      expect(cycles[4].commitments.first.description, 'Servicio mensual');
      expect(cycles[4].commitments.first.dueDate, DateTime(2026, 2, 5));
    });

    test('El total comprometido coincide con la suma del detalle', () async {
      obligationRepository.obligations = [
        createObligation(
          nombre: 'Internet',
          monto: 120000,
          fechaVencimiento: '2026-01-08',
          idObligacion: 1,
        ),
        createObligation(
          nombre: 'Arriendo',
          monto: 800000,
          fechaVencimiento: '2026-01-09',
          idObligacion: 2,
        ),
      ];

      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
      );

      final cycle = cycles.first;

      final totalDetalle = cycle.commitments.fold<double>(
        0,
        (total, commitment) => total + commitment.amount,
      );

      expect(cycle.pendingCommitments, totalDetalle);
      expect(cycle.pendingCommitments, 920000);
    });

    test('Incluye cuotas pendientes en su ciclo correspondiente', () async {
      // Prepara dos cuotas pendientes con vencimientos diferentes.
      amortizationRepository.installments = [
        createInstallment(
          idCuota: 1,
          numeroCuota: 1,
          fechaVencimiento: '2026-01-08',
          valorCuota: 500000,
        ),
        createInstallment(
          idCuota: 2,
          numeroCuota: 2,
          fechaVencimiento: '2026-01-15',
          valorCuota: 600000,
        ),
      ];

      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
      );

      // La primera cuota pertenece al primer ciclo.
      expect(cycles[0].pendingCommitments, 500000);

      // La segunda cuota pertenece al segundo ciclo.
      expect(cycles[1].pendingCommitments, 600000);

      // Verifica que se identifiquen como cuotas de deuda.
      expect(cycles[0].commitments.first.sourceType, 'CUOTA_DEUDA');
      expect(cycles[0].commitments.first.sourceId, 1);
    });

    test('Muestra el nombre del acreedor en las cuotas de deuda', () async {
      // Registra una deuda con su respectivo acreedor.
      debtRepository.debts = [createDebt(idDeuda: 1, acreedor: 'Banco Bogota')];

      // Registra una cuota pendiente asociada a esa deuda.
      amortizationRepository.installments = [
        createInstallment(
          idCuota: 20,
          numeroCuota: 1,
          fechaVencimiento: '2026-01-08',
          valorCuota: 500000,
        ),
      ];

      // Genera los ciclos proyectados.
      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
      );

      // Verifica que se muestre el nombre del acreedor.
      expect(cycles[0].commitments.first.description, 'Cuota 1 - Banco Bogota');
    });

    test(
      'Descuenta los pagos parciales de las cuotas de amortización',
      () async {
        amortizationRepository.installments = [
          createInstallment(
            idCuota: 3,
            numeroCuota: 1,
            fechaVencimiento: '2026-01-08',
            valorCuota: 500000,
            montoPagado: 200000,
            estado: 'PARCIAL',
          ),
        ];

        final cycles = await service.getProjectedCycles(
          idUsuario: idUsuario,
          referenceDate: DateTime(2026, 1, 6),
        );

        // Solo debe proyectar los 300.000 que faltan por pagar.
        expect(cycles[0].pendingCommitments, 300000);

        expect(cycles[0].commitments.length, 1);
        expect(cycles[0].commitments.first.amount, 300000);
        expect(cycles[0].commitments.first.sourceType, 'CUOTA_DEUDA');
        expect(cycles[0].commitments.first.sourceId, 3);
      },
    );

    test('No incluye cuotas de amortización pagadas', () async {
      amortizationRepository.installments = [
        createInstallment(
          idCuota: 4,
          numeroCuota: 1,
          fechaVencimiento: '2026-01-08',
          valorCuota: 500000,
          montoPagado: 500000,
          estado: 'PAGADA',
        ),
      ];

      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
      );

      expect(cycles[0].pendingCommitments, 0);
      expect(cycles[0].commitments, isEmpty);
    });

    test('Asigna cuotas vencidas al primer ciclo disponible', () async {
      amortizationRepository.installments = [
        createInstallment(
          idCuota: 5,
          numeroCuota: 1,
          fechaVencimiento: '2026-01-03',
          valorCuota: 450000,
        ),
      ];

      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
      );

      // La cuota vencida debe asignarse al primer ciclo.
      expect(cycles[0].pendingCommitments, 450000);
      expect(cycles[0].commitments.length, 1);
      expect(cycles[0].commitments.first.sourceId, 5);
      expect(cycles[0].commitments.first.sourceType, 'CUOTA_DEUDA');
    });

    test('No duplica cuotas de amortización en los compromisos', () async {
      amortizationRepository.installments = [
        createInstallment(
          idCuota: 6,
          numeroCuota: 1,
          fechaVencimiento: '2026-01-08',
          valorCuota: 400000,
        ),
      ];

      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
      );

      final commitments = cycles[0].commitments
          .where((commitment) => commitment.sourceType == 'CUOTA_DEUDA')
          .toList();

      expect(commitments.length, 1);
      expect(commitments.first.amount, 400000);
      expect(cycles[0].pendingCommitments, 400000);
    });

    test('Descuenta las cuotas de deuda del disponible proyectado', () async {
      // Configura un ingreso fijo semanal de un millón.
      fixedRepository.config = createConfig();

      // Registra una cuota pendiente de 300.000.
      amortizationRepository.installments = [
        createInstallment(
          idCuota: 7,
          numeroCuota: 1,
          fechaVencimiento: '2026-01-08',
          valorCuota: 300000,
        ),
      ];

      // Calcula los ciclos proyectados.
      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
      );

      // El primer ciclo debe descontar la cuota.
      expect(cycles[0].pendingCommitments, 300000);
      expect(cycles[0].projectedAvailable, 700000);

      // El siguiente ciclo debe conservar el disponible anterior.
      expect(cycles[1].realBalance, 700000);
    });

    test('No proyecta cuotas que ya no tienen saldo pendiente', () async {
      // Registra una cuota cuyo importe ya fue cubierto.
      amortizationRepository.installments = [
        createInstallment(
          idCuota: 8,
          numeroCuota: 1,
          fechaVencimiento: '2026-01-08',
          valorCuota: 500000,
          montoPagado: 500000,
          estado: 'PARCIAL',
        ),
      ];

      // Calcula los ciclos proyectados.
      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
      );

      // No debe existir ningún compromiso por esa cuota.
      expect(cycles[0].pendingCommitments, 0);
      expect(cycles[0].commitments, isEmpty);
    });

    test('Traslada el disponible proyectado al siguiente ciclo', () async {
      // Configura un ingreso fijo semanal de un millón.
      fixedRepository.config = createConfig();

      // Registra una obligación en el primer ciclo.
      obligationRepository.obligations = [
        createObligation(
          nombre: 'Servicio de internet',
          monto: 200000,
          fechaVencimiento: '2026-01-08',
          idObligacion: 1,
        ),
      ];

      final cycles = await service.getProjectedCycles(
        idUsuario: idUsuario,
        referenceDate: DateTime(2026, 1, 6),
      );

      // Comprueba el saldo y el ingreso previsto del primer ciclo.
      expect(cycles[0].realBalance, 0);
      expect(cycles[0].expectedIncome, 1000000);

      // Comprueba el compromiso pendiente.
      expect(cycles[0].pendingCommitments, 200000);

      // El disponible del primer ciclo debe ser 800.000.
      expect(cycles[0].projectedAvailable, 800000);

      // El saldo inicial del segundo ciclo debe conservar ese disponible.
      expect(cycles[1].realBalance, 800000);
    });
  });
}
