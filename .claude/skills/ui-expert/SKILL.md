---
name: ui-expert
description: Guía de interfaz de Pawtners (Godot 4.7, móvil apaisado). Úsala antes de crear o cambiar cualquier pantalla, menú, panel, botón, HUD o icono del juego: paleta y tipografía, componentes de UiKit, iconos por código, disposición para pantallas táctiles, rendimiento (sin tirones) y cómo verificar con capturas y en el teléfono.
---

# UI-EXPERT · Interfaz de Pawtners

Pawtners es un shooter táctico 2v2 para móvil en horizontal. La interfaz debe verse **tierna pero clara**: lila redondeado, iconos dibujados por código y nada de texto innecesario. Si hay que elegir, **la lectura gana a la decoración** (GDD, «Dirección de arte»).

## 1. Antes de tocar nada

1. Lee el componente parecido que ya exista: `ui/ui_kit.gd` (botones, píldoras, paneles), `ui/ui_icons.gd` y `ui/ability_icons.gd` (iconos), `ui/shop_card.gd` (tarjeta con icono), `ui/loading_view.gd`.
2. Reutiliza `UiKit` en vez de crear `StyleBoxFlat` a mano. Si falta un componente, agrégalo a `UiKit`, no a la pantalla.
3. Toda pantalla nueva es un `Control` creado por código (como el resto del proyecto) con comentarios `##` en español explicando qué es y por qué.

## 2. Estilo (tokens en `UiKit`)

| Token | Uso |
| --- | --- |
| `UiKit.BG` `#2a1f4a` | Fondo de pantallas y paneles |
| `UiKit.PRIMARY` / `PRIMARY_DARK` | Botón principal (lila vivo) y su borde inferior |
| `UiKit.SECONDARY` / `SECONDARY_BORDER` | Botones secundarios (lila oscuro, borde más claro) |
| `UiKit.PILL` | Píldoras y bandas (lila muy oscuro, semitransparente) |
| `UiKit.OUTLINE` `#1c1233` | Contornos de texto e iconos |
| `UiKit.ACCENT` | Lila claro para títulos de sección y datos destacados |
| `UiKit.GOLD` | Trofeos, destellos, definitiva |
| `UiKit.TEXT` / `TEXT_SOFT` | Texto principal / secundario |

- **Esquinas muy redondeadas**: botones grandes 28–36 px, tarjetas 16–20 px, píldoras al 50 %.
- **Relieve**: borde inferior más grueso y oscuro (`border_width_bottom`) y una sombra suave; al pulsar, el botón «baja» (menos borde inferior).
- **Texto en negrita** con `UiKit.bold_font()` (FontVariation sobre la fuente base) y contorno oscuro en títulos.
- Colores de juego que no se cambian: equipo propio menta `#8ce0c7`, rival coral `#ff9e8c`, Semilla Lunar lila, ranuras C/Q azul, E verde, X dorado (`AbilityIcons.SLOT_COLORS`).

## 3. Componentes

- `UiKit.primary_button(texto, icono, acción)`: el botón grande de la acción principal (uno por pantalla).
- `UiKit.secondary_button(texto, icono, acción)`: acciones secundarias, con flecha `›`.
- `UiKit.icon_button(icono, acción)`: cuadrado redondeado para esquinas (ajustes, información, pausa).
- `UiKit.pill(texto, icono)`: etiqueta informativa.
- `UiKit.choice_button(texto, acción, tamaño)`: opción de un grupo o interruptor; `set_selected(true)` la pinta lila vivo y `set_label()` cambia el texto sin rehacer estilos.
- `UiKit.title()` y `UiKit.section()`: título de panel y encabezado de sección.
- `UiKit.panel_container()` + `UiKit.shade()`: panel modal con velo oscuro detrás (pausa, ajustes, tienda, sala).
- `UiKit.style_slider(slider)`: riel, relleno lila y perilla blanca.
- En `KitButton`: `font_size` y `chevron = false` para botones angostos o de confirmar.
- Si una pantalla se usa en plena partida, sus tamaños de negrita van en `UiKit.BOLD_FONT_JOBS` (los precarga `Warmup`).
- Iconos: `UiIcons.draw(ci, nombre, centro, tamaño, color)` para menús (engranaje, info, pistola, grupo, controles, mira, trofeo, flecha, destello, pausa, reanudar, casa, cambiar, bolsa, wifi, check) y `AbilityIcons` para habilidades, armas y escudos.

## 4. Disposición en móvil apaisado

- Base de diseño 1280 × 720 con `stretch canvas_items` + `expand`: ancla a los bordes (`PRESET_*`), nunca posiciones absolutas pensadas para una sola pantalla.
- **Objetivos táctiles de al menos 64 × 64 px**; separación mínima de 12 px.
- Deja libres las zonas de los joysticks: **mitad inferior izquierda** (mover) y **mitad inferior derecha** (apuntar y habilidades). Los botones de HUD van arriba.
- HUD: minimapa en la esquina superior izquierda (`Minimap.TOP_LEFT`); pausa y tienda a su derecha (`Minimap.right_x()`); arma, munición y croquetas arriba a la derecha.
- Comprueba que todo quepa en 1280 × 720 y en pantallas más anchas (19,5:9).

## 5. Rendimiento (obligatorio)

- **No crees StyleBox, Font ni materiales en cada cuadro** ni en cada refresco: créalos una vez y cámbialos solo cuando cambie el estado (ver `ShopCard.configure`).
- `queue_redraw()` solo cuando cambia algo; el HUD se redibuja a 30 Hz y el minimapa a 20 Hz.
- No cambies el tamaño de letra para animar: escala con `draw_set_transform` (cada tamaño nuevo rasteriza glifos y da tirones).
- Si usas una combinación nueva de tamaño y contorno de letra en el juego, agrégala a `Warmup.FONT_JOBS` para que se precargue.
- Los paneles que se refrescan con señales deben marcar «pendiente» y rehacerse una vez por cuadro, solo si están visibles.

## 6. Verificar

1. Revisa que no haya errores: `godot --headless --path . --quit-after 600`.
2. Captura con ventana usando un script temporal `tmp_*.gd` (SceneTree que abre la escena y guarda `root.get_texture().get_image()`), mira la imagen y bórralo después.
3. En el teléfono: exporta (`docs/compilar.md`), instala y revisa a mano los toques; la prueba automática (`autoplay`) mide si la interfaz da tirones.
