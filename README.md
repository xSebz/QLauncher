# qsheLLauncher

Lanzador de aplicaciones hecho en Quickshell (QML), con aspecto de vidrio y animaciones.

## Versiones

| Carpeta | Al abrir una app |
|---|---|
| `normal/` | El icono vuela al centro del buscador y se desvanece. |
| `hyprland/` | **Mejor experiencia en Hyprland:** el icono y un contorno vuelan hasta el mosaico donde aparecerá la ventana. |

Las dos comparten: búsqueda flexible sin distinguir tildes, apps más usadas primero, letras
coincidentes resaltadas, alto según resultados y navegación con teclado o mouse.

## Requisitos

- [Quickshell](https://quickshell.org) 0.3 o superior y Qt 6.
- **Hyprland** (las dos versiones; `normal/` también lo usa para el foco y el cierre al hacer clic fuera).
- `kitty` para las apps de terminal. Fuente Inter (opcional).

## Uso

```bash
./hyprland/toggle.sh   # o ./normal/toggle.sh — abre y, si ya está abierto, cierra
```

Teclas: flechas o Tab para moverse, Enter para abrir, Esc o clic fuera para cerrar.

El namespace de la capa es `wofi`, así que hereda las reglas de blur que ya tengas para wofi.
Sin ellas funciona igual, pero sin desenfoque de fondo.

La predicción del mosaico supone el layout `dwindle`; con otro layout el contorno se corrige
cuando aparece la ventana real.

## Pruebas

```bash
node --test normal/tests/*.test.js hyprland/tests/*.test.js
```

## Licencia

[MIT](LICENSE)
