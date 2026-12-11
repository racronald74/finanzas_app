import 'package:flutter/material.dart';

import '../data/models/report_model.dart';
import '../data/services/report_service.dart';

/// Provider encargado de administrar el estado
/// y la generación de los reportes financieros.
class ReportProvider extends ChangeNotifier {
  final ReportService _reportService = ReportService();

  // Resultado del reporte generado.
  ReportModel? _report;

  // Estado de carga.
  bool _isLoading = false;

  // Mensaje de error.
  String? _errorMessage;

  // Identificador para controlar las consultas simultáneas.
  int _requestId = 0;

  ReportModel? get report => _report;

  bool get isLoading => _isLoading;

  String? get errorMessage => _errorMessage;

  /// Genera un reporte para el período seleccionado.
  Future<void> generateReport({
    required int idUsuario,
    required DateTime fechaInicio,
    required DateTime fechaFin,
    required double ingresoFijoActual,
  }) async {
    // Identifica esta solicitud para evitar resultados desactualizados.
    final currentRequestId = ++_requestId;

    // Activa la carga sin eliminar el reporte anterior.
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // Solicita los cálculos al servicio.
      final newReport = await _reportService.generateReport(
        idUsuario: idUsuario,
        fechaInicio: fechaInicio,
        fechaFin: fechaFin,
        ingresoFijoActual: ingresoFijoActual,
      );

      // Solo actualiza el reporte si sigue siendo la última solicitud.
      if (currentRequestId == _requestId) {
        _report = newReport;
      }
    } catch (e) {
      // Solo registra errores de la solicitud más reciente.
      if (currentRequestId == _requestId) {
        _errorMessage = 'No fue posible generar el reporte: $e';
      }
    } finally {
      // Solo la última solicitud puede finalizar el estado de carga.
      if (currentRequestId == _requestId) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Limpia el reporte y los mensajes de error.
  void clearReport() {
    // Evita notificar si el estado ya está completamente limpio.
    if (_report == null && _errorMessage == null && !_isLoading) {
      return;
    }

    // Invalida cualquier consulta que todavía esté ejecutándose.
    _requestId++;

    _report = null;
    _errorMessage = null;
    _isLoading = false;

    notifyListeners();
  }
}
