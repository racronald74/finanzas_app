import 'package:flutter/material.dart';

/// Campo de búsqueda reutilizable para los listados de la aplicación.
class SearchFilterField extends StatefulWidget {
  /// Recibe el texto cada vez que cambia la búsqueda.
  final ValueChanged<String> onChanged;

  /// Texto orientativo del campo.
  final String hintText;

  // Informa cuando el buscador obtiene o pierde el foco.
  final ValueChanged<bool>? onFocusChanged;

  // Notifica cada vez que el usuario toca el buscador.
  final VoidCallback? onTap;

  const SearchFilterField({
    super.key,
    required this.onChanged,
    this.hintText = 'Buscar...',
    this.onFocusChanged,
    this.onTap,
  });

  @override
  State<SearchFilterField> createState() => _SearchFilterFieldState();
}

class _SearchFilterFieldState extends State<SearchFilterField> {
  // Controla el texto ingresado en el buscador.
  final TextEditingController _controller = TextEditingController();

  // Controla cuándo el usuario activa o abandona el buscador.
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();

    // Notifica a la pantalla los cambios de foco.
    _focusNode.addListener(() {
      widget.onFocusChanged?.call(_focusNode.hasFocus);
    });
  }

  @override
  void dispose() {
    // Libera los controladores utilizados por el buscador.
    _controller.dispose();
    _focusNode.dispose();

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
      // Campo de búsqueda.
      child: TextField(
        controller: _controller,
        focusNode: _focusNode,
        // Notifica cada toque, incluso si el campo ya tiene el foco.
        onTap: widget.onTap,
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
