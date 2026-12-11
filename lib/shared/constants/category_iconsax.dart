import 'package:flutter/material.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';

/// Catálogo de iconos Iconsax para las tarjetas de los historiales.
class CategoryIconsax {
  CategoryIconsax._();

  /// Devuelve el icono correspondiente a la clave de la categoría.
  static IconData getIcon(String? key) {
    switch (key) {
      // Categorías de ingresos.
      case 'payments':
        return Iconsax.money_recive;
      case 'store':
        return Iconsax.shop;
      case 'work':
        return Iconsax.briefcase;

      // Categorías de alimentación y transporte.
      case 'restaurant':
        return Iconsax.coffee;
      case 'directions_car':
        return Iconsax.car;

      // Categorías de salud y educación.
      case 'health':
        return Iconsax.health;
      case 'school':
        return Iconsax.book;

      // Categorías de vivienda y servicios.
      case 'home':
      case 'home_work':
        return Iconsax.home;
      case 'apartment':
        return Iconsax.buildings;
      case 'business':
        return Iconsax.building;
      case 'electrical_services':
        return Iconsax.flash;
      case 'wifi':
        return Iconsax.wifi;
      case 'smartphone':
        return Iconsax.mobile;

      // Otras categorías.
      case 'movie':
      case 'subscriptions':
        return Iconsax.video;
      case 'credit_card':
        return Iconsax.card;
      case 'savings':
        return Iconsax.wallet;
      case 'flight':
        return Iconsax.airplane;
      case 'devices':
        return Iconsax.monitor;

      // Icono predeterminado.
      case 'category':
      default:
        return Iconsax.category;
    }
  }
}
