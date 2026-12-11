import 'package:flutter/material.dart';

/// Catálogo centralizado de iconos para las categorías.
///
/// Las claves deben coincidir con los valores almacenados
/// en la columna "icono" de la tabla categoria.
class CategoryIcons {
  CategoryIcons._();

  /// Icono predeterminado para categorías sin icono específico.
  static const String defaultIcon = 'category';

  /// Obtiene el icono correspondiente a una clave.
  static IconData getIcon(String? key) {
    switch (key) {
      // Ingresos.
      case 'payments':
        return Icons.payments;
      case 'store':
        return Icons.store;
      case 'work':
        return Icons.work;

      // Gastos y obligaciones.
      case 'restaurant':
        return Icons.restaurant;
      case 'directions_car':
        return Icons.directions_car;
      case 'health':
        return Icons.health_and_safety;
      case 'school':
        return Icons.school;
      case 'home':
        return Icons.home;
      case 'movie':
        return Icons.movie;
      case 'electrical_services':
        return Icons.electrical_services;
      case 'wifi':
        return Icons.wifi;
      case 'smartphone':
        return Icons.smartphone;
      case 'apartment':
        return Icons.apartment;
      case 'business':
        return Icons.business;
      case 'credit_card':
        return Icons.credit_card;
      case 'home_work':
        return Icons.home_work;
      case 'subscriptions':
        return Icons.subscriptions;

      // Metas.
      case 'savings':
        return Icons.savings;
      case 'flight':
        return Icons.flight;
      case 'devices':
        return Icons.devices;

      // Icono predeterminado.
      case 'category':
      default:
        return Icons.category;
    }
  }
}
