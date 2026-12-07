import 'package:flutter/material.dart';

/// Campo de búsqueda reutilizable para los listados de la aplicación.
class SearchFilterField extends StatefulWidget {
  /// Recibe el texto cada vez que cambia la búsqueda.
  final ValueChanged<String> onChanged;

  /// Texto orientativo del campo.
  final String hintText;

  const SearchFilterField({
    super.key,
    required this.onChanged,
    this.hintText = 'Buscar...',
  });

  @override
  State<SearchFilterField> createState() => _SearchFilterFieldState();
}

class _SearchFilterFieldState extends State<SearchFilterField> {
  // Controla el texto ingresado en el buscador.
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    // Libera el controlador al cerrar el widget.
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: TextField(
        controller: _controller,
        onChanged: (value) {
          setState(() {});
          widget.onChanged(value);
        },
        decoration: InputDecoration(
          hintText: widget.hintText,
          hintStyle: TextStyle(color: Colors.grey.shade500),
          prefixIcon: const Icon(Icons.search, size: 30, color: Colors.grey),
          suffixIcon: _controller.text.isNotEmpty
              ? IconButton(
                  onPressed: () {
                    _controller.clear();
                    widget.onChanged('');
                    setState(() {});
                  },
                  icon: const Icon(Icons.close),
                  tooltip: 'Limpiar búsqueda',
                )
              : null,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            vertical: 12,
            horizontal: 12,
          ),
        ),
      ),
    );
  }
}
