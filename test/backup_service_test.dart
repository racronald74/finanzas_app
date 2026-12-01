import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:finanzas_app/data/services/backup_service.dart';

void main() {
  group('BackupService - cifrado y descifrado', () {
    // Arrange: datos de ejemplo para las pruebas.
    final testData = <String, dynamic>{
      'metadata': {'format_version': 1},
      'incomes': [
        {'monto': 1500000, 'descripcion': 'Ingreso de prueba'},
      ],
      'expenses': [
        {'monto': 250000, 'nombre': 'Gasto de prueba'},
      ],
    };

    const password = 'ClaveSegura123';

    late BackupService service;

    setUp(() {
      // Crea una instancia del servicio para cada prueba.
      service = BackupService();
    });

    test('debe recuperar los datos con la contraseña correcta', () async {
      // Arrange: cifra los datos de prueba.
      final encryptedBackup = await service.encryptBackupData(
        data: testData,
        password: password,
      );

      // Act: descifra el respaldo con la contraseña correcta.
      final restoredData = await service.decryptBackup(
        backupContent: encryptedBackup,
        password: password,
      );

      // Assert: comprueba que los datos sean iguales.
      expect(restoredData, equals(testData));
    });

    test('debe rechazar una contraseña incorrecta', () async {
      // Arrange: genera un respaldo con la contraseña original.
      final encryptedBackup = await service.encryptBackupData(
        data: testData,
        password: password,
      );

      // Act + Assert: espera que el descifrado falle.
      expect(
        () => service.decryptBackup(
          backupContent: encryptedBackup,
          password: 'ClaveIncorrecta456',
        ),
        throwsA(anything),
      );
    });

    test('debe rechazar un respaldo cuyo contenido fue alterado', () async {
      // Arrange: genera un respaldo válido.
      final encryptedBackup = await service.encryptBackupData(
        data: testData,
        password: password,
      );

      // Modifica el documento cifrado.
      final document = jsonDecode(encryptedBackup) as Map<String, dynamic>;

      // Alterar el código de autenticación invalida el respaldo.
      final originalMac = document['mac'] as String;

      document['mac'] =
          '${originalMac[0] == 'A' ? 'B' : 'A'}${originalMac.substring(1)}';

      final alteredBackup = jsonEncode(document);

      // Act + Assert: espera que falle la verificación.
      expect(
        () => service.decryptBackup(
          backupContent: alteredBackup,
          password: password,
        ),
        throwsA(anything),
      );
    });
  });
}
