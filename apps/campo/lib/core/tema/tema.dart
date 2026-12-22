import 'package:flutter/material.dart';

/// Colores del logo de H&N, los mismos del panel (`apps/panel/src/index.css`)
/// y de la página web (`sitio/estilos.css`).
///
/// El naranja es solo adorno de marca (símbolo, franja, pestaña activa).
/// Nunca para un estado: naranja y ámbar de Material ya dicen "pendiente" o
/// "restringido", y el rojo "no apto" o "no se pudo enviar".
abstract final class ColoresHyn {
  static const marino = Color(0xFF12223A);
  static const marinoClaro = Color(0xFFDCE6F4);
  static const naranja = Color(0xFFE3843A);
}

/// Tema de la app. Fondo claro y textos oscuros: se usa bajo el sol.
ThemeData temaHyn() {
  final colores = ColorScheme.fromSeed(
    seedColor: ColoresHyn.marino,
    primary: ColoresHyn.marino,
    onPrimary: Colors.white,
    secondaryContainer: ColoresHyn.marinoClaro,
    onSecondaryContainer: ColoresHyn.marino,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: colores);
  return base.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: ColoresHyn.marino,
      foregroundColor: Colors.white,
      // Un punto menos que Material: "Preoperacional" cabe junto a Combustible y Salir en 360 dp.
      titleTextStyle: base.textTheme.titleLarge?.copyWith(fontSize: 19, fontWeight: FontWeight.w500, color: Colors.white),
      // Al desplazar la lista, Material tiñe la barra; aquí se queda marino.
      scrolledUnderElevation: 0,
      shape: const Border(bottom: BorderSide(color: ColoresHyn.naranja, width: 3)),
    ),
    // Las pestañas van siempre dentro de la barra marino.
    tabBarTheme: const TabBarThemeData(
      labelColor: Colors.white,
      unselectedLabelColor: Colors.white70,
      indicatorColor: ColoresHyn.naranja,
      dividerColor: Colors.transparent,
    ),
  );
}
