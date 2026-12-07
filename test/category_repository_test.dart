import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:finanzas_app/data/database/database_helper.dart';
import 'package:finanzas_app/data/models/category_model.dart';
import 'package:finanzas_app/data/repositories/category_repository.dart';

void main() {
  // Inicializa SQLite para ejecutarse en el entorno de pruebas.
  sqfliteFfiInit();

  // Configura el motor SQLite para las pruebas.
  databaseFactory = databaseFactoryFfi;

  late DatabaseHelper databaseHelper;
  late CategoryRepository repository;

  const int idUsuario = 1;

  setUp(() async {
    // Crea una base de datos temporal en memoria.
    final database = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
    );

    // Prepara el helper con la base de datos temporal.
    databaseHelper = DatabaseHelper.forTesting(database);

    // Crea las tablas y categorías predeterminadas.
    await databaseHelper.initializeForTesting();

    // Crea el repositorio que se probará.
    repository = CategoryRepository();

    // Registra un usuario de prueba.
    await database.insert('usuario', {
      'nombre': 'Usuario de prueba',
      'correo': 'prueba@finanzasapp.com',
      'contrasena': '123456',
      'fecha_registro': '2026-12-01',
    });
  });

  tearDown(() async {
    // Cierra la base de datos al terminar cada prueba.
    await databaseHelper.close();
  });

  // ---------------------------------------------------------------------------
  // MÉTODOS AUXILIARES
  // ---------------------------------------------------------------------------

  /// Crea una categoría personalizada para las pruebas.
  Future<int> crearCategoria({
    String nombre = 'Categoría de prueba',
    String tipo = 'GASTO',
    int usuarioId = idUsuario,
  }) async {
    return repository.insertCategory(
      CategoryModel(
        nombre: nombre,
        tipo: tipo,
        esSistema: 0,
        idUsuario: usuarioId,
      ),
    );
  }

  /// Crea un ingreso asociado a una categoría.
  Future<void> crearIngreso(int idCategoria) async {
    final db = await databaseHelper.database;

    await db.insert('ingreso', {
      'monto': 50000,
      'fecha': '2026-12-01',
      'fuente': 'Ingreso de prueba',
      'tipo': 'ADICIONAL',
      'id_categoria': idCategoria,
      'id_usuario': idUsuario,
    });
  }

  /// Crea un gasto asociado a una categoría.
  Future<void> crearGasto(int idCategoria) async {
    final db = await databaseHelper.database;

    await db.insert('gasto', {
      'nombre': 'Gasto de prueba',
      'monto': 25000,
      'fecha': '2026-12-01',
      'origen': 'MANUAL',
      'id_usuario': idUsuario,
      'id_categoria': idCategoria,
    });
  }

  /// Crea una obligación asociada a una categoría.
  Future<void> crearObligacion(int idCategoria) async {
    final db = await databaseHelper.database;

    await db.insert('obligacion', {
      'nombre': 'Obligación de prueba',
      'monto': 100000,
      'fecha_vencimiento': '2026-12-15',
      'estado': 'Pendiente',
      'id_usuario': idUsuario,
      'categoria': 'Categoría de prueba',
      'id_categoria': idCategoria,
    });
  }

  /// Crea una meta asociada por nombre a una categoría.
  Future<void> crearMeta(String nombreCategoria) async {
    final db = await databaseHelper.database;

    await db.insert('meta', {
      'nombre': 'Meta de prueba',
      'monto_objetivo': 500000,
      'monto_acumulado': 0,
      'fecha_limite': '2027-12-31',
      'estado': 'Activa',
      'id_usuario': idUsuario,
      'categoria': nombreCategoria,
    });
  }

  /// Crea un presupuesto asociado a una categoría.
  Future<void> crearPresupuesto(int idCategoria) async {
    final db = await databaseHelper.database;

    await db.insert('presupuesto', {
      'monto_limite': 300000,
      'fecha_inicio': '2026-12-01',
      'fecha_fin': '2026-12-31',
      'id_usuario': idUsuario,
      'id_categoria': idCategoria,
    });
  }

  // ---------------------------------------------------------------------------
  // PRUEBAS DE INICIALIZACIÓN Y CONSULTA
  // ---------------------------------------------------------------------------

  group('CategoryRepository - pruebas de integración', () {
    test('debe inicializar correctamente la tabla de categorías', () async {
      // Consulta las tablas existentes.
      final db = await databaseHelper.database;

      final result = await db.rawQuery(
        "SELECT name FROM sqlite_master "
        "WHERE type = 'table' AND name = 'categoria'",
      );

      // Verifica que exista la tabla.
      expect(result, isNotEmpty);
    });

    test('debe consultar las categorías por tipo', () async {
      // Consulta las categorías de gastos.
      final categorias = await repository.getCategoriesByType('GASTO');

      // Verifica que existan categorías predeterminadas.
      expect(categorias, isNotEmpty);

      // Todas deben corresponder al tipo solicitado.
      expect(
        categorias.every((categoria) => categoria.tipo == 'GASTO'),
        isTrue,
      );
    });

    test('debe registrar una categoría personalizada', () async {
      // Registra una categoría.
      final idCategoria = await crearCategoria();

      // Recupera las categorías del usuario.
      final categorias = await repository.getCategories();

      // Busca la categoría registrada.
      final categoria = categorias.firstWhere(
        (element) => element.idCategoria == idCategoria,
      );

      // Verifica sus datos.
      expect(categoria.nombre, 'Categoría de prueba');
      expect(categoria.tipo, 'GASTO');
      expect(categoria.esSistema, 0);
      expect(categoria.idUsuario, idUsuario);
    });

    // -------------------------------------------------------------------------
    // PRUEBAS DE EDICIÓN
    // -------------------------------------------------------------------------

    test('debe actualizar una categoría personalizada', () async {
      // Registra una categoría.
      final idCategoria = await crearCategoria();

      // Actualiza su nombre.
      final resultado = await repository.updateCategory(
        idCategoria: idCategoria,
        nombre: 'Nueva categoría',
        idUsuario: idUsuario,
      );

      // Consulta la categoría actualizada.
      final categorias = await repository.getCategories();
      final categoria = categorias.firstWhere(
        (element) => element.idCategoria == idCategoria,
      );

      // Verifica la actualización.
      expect(resultado, 1);
      expect(categoria.nombre, 'Nueva categoría');
    });

    test('no debe permitir editar una categoría del sistema', () async {
      // Obtiene una categoría predeterminada.
      final categorias = await repository.getCategories();

      final categoriaSistema = categorias.firstWhere(
        (element) => element.esSistema == 1,
      );

      // Intenta modificarla.
      final resultado = await repository.updateCategory(
        idCategoria: categoriaSistema.idCategoria!,
        nombre: 'Nombre modificado',
        idUsuario: idUsuario,
      );

      // Verifica que no se haya modificado.
      expect(resultado, 0);
    });

    test('no debe permitir editar una categoría de otro usuario', () async {
      // Registra una categoría perteneciente al usuario de prueba.
      final idCategoria = await crearCategoria();

      // Intenta modificarla utilizando otro usuario.
      final resultado = await repository.updateCategory(
        idCategoria: idCategoria,
        nombre: 'Nombre modificado',
        idUsuario: 999,
      );

      // Verifica que no se haya actualizado.
      expect(resultado, 0);
    });

    // -------------------------------------------------------------------------
    // PRUEBAS DE ELIMINACIÓN
    // -------------------------------------------------------------------------

    test('debe eliminar una categoría sin registros asociados', () async {
      // Registra una categoría personalizada.
      final idCategoria = await crearCategoria();

      // Elimina la categoría.
      final resultado = await repository.deleteCategory(
        idCategoria: idCategoria,
        idUsuario: idUsuario,
      );

      // Consulta la categoría después de eliminarla.
      final categorias = await repository.getCategories();

      final existe = categorias.any(
        (element) => element.idCategoria == idCategoria,
      );

      // Verifica que se haya eliminado.
      expect(resultado, 1);
      expect(existe, isFalse);
    });

    test('no debe eliminar una categoría del sistema', () async {
      // Obtiene una categoría predeterminada.
      final categorias = await repository.getCategories();

      final categoriaSistema = categorias.firstWhere(
        (element) => element.esSistema == 1,
      );

      // Intenta eliminarla.
      final resultado = await repository.deleteCategory(
        idCategoria: categoriaSistema.idCategoria!,
        idUsuario: idUsuario,
      );

      // Verifica que no se haya eliminado.
      expect(resultado, 0);
    });

    test('no debe eliminar una categoría de otro usuario', () async {
      // Registra una categoría personalizada.
      final idCategoria = await crearCategoria();

      // Intenta eliminarla utilizando otro usuario.
      final resultado = await repository.deleteCategory(
        idCategoria: idCategoria,
        idUsuario: 999,
      );

      // Verifica que continúe existiendo.
      expect(resultado, 0);
    });

    test(
      'debe bloquear la eliminación si existen ingresos asociados',
      () async {
        // Registra una categoría y un ingreso.
        final idCategoria = await crearCategoria();
        await crearIngreso(idCategoria);

        // Verifica que la eliminación sea rechazada.
        expect(
          () => repository.deleteCategory(
            idCategoria: idCategoria,
            idUsuario: idUsuario,
          ),
          throwsA(isA<StateError>()),
        );
      },
    );

    test('debe bloquear la eliminación si existen gastos asociados', () async {
      // Registra una categoría y un gasto.
      final idCategoria = await crearCategoria();
      await crearGasto(idCategoria);

      // Verifica que la eliminación sea rechazada.
      expect(
        () => repository.deleteCategory(
          idCategoria: idCategoria,
          idUsuario: idUsuario,
        ),
        throwsA(isA<StateError>()),
      );
    });

    test(
      'debe bloquear la eliminación si existen obligaciones asociadas',
      () async {
        // Registra una categoría y una obligación.
        final idCategoria = await crearCategoria();
        await crearObligacion(idCategoria);

        // Verifica que la eliminación sea rechazada.
        expect(
          () => repository.deleteCategory(
            idCategoria: idCategoria,
            idUsuario: idUsuario,
          ),
          throwsA(isA<StateError>()),
        );
      },
    );

    test('debe bloquear la eliminación si existen metas asociadas', () async {
      // Registra una categoría de tipo META.
      final idCategoria = await crearCategoria(
        nombre: 'Meta personalizada',
        tipo: 'META',
      );

      // Registra una meta que utiliza su nombre.
      await crearMeta('Meta personalizada');

      // Verifica que la eliminación sea rechazada.
      expect(
        () => repository.deleteCategory(
          idCategoria: idCategoria,
          idUsuario: idUsuario,
        ),
        throwsA(isA<StateError>()),
      );
    });

    test(
      'debe bloquear la eliminación si existen presupuestos asociados',
      () async {
        // Registra una categoría y un presupuesto.
        final idCategoria = await crearCategoria();
        await crearPresupuesto(idCategoria);

        // Verifica que la eliminación sea rechazada.
        expect(
          () => repository.deleteCategory(
            idCategoria: idCategoria,
            idUsuario: idUsuario,
          ),
          throwsA(isA<StateError>()),
        );
      },
    );

    test('debe conservar la categoría si falla la eliminación', () async {
      // Registra una categoría y un gasto asociado.
      final idCategoria = await crearCategoria();
      await crearGasto(idCategoria);

      // Intenta eliminar la categoría.
      try {
        await repository.deleteCategory(
          idCategoria: idCategoria,
          idUsuario: idUsuario,
        );
      } on StateError {
        // El error es esperado porque existe un gasto asociado.
      }

      // Consulta la categoría después del intento.
      final categorias = await repository.getCategories();

      final existe = categorias.any(
        (element) => element.idCategoria == idCategoria,
      );

      // Verifica que la categoría siga existiendo.
      expect(existe, isTrue);
    });
  });
}
