# Compilar e instalar en Android

Cómo generar el APK de Pawtners e instalarlo en un teléfono, desde cualquier PC.

## Requisitos

- Godot 4.7 con las plantillas de exportación de Android instaladas.
- Android SDK configurado en Godot (Editor → Configuración del editor → Exportar → Android).
- `adb` en el PATH y el teléfono con la depuración USB activada.

## Clave de firma (keystore) compartida

El APK de depuración se firma con la clave del repositorio: `keystore/debug.keystore`.
Si cada PC firmara con su propia clave, Android rechazaría la actualización
(`INSTALL_FAILED_UPDATE_INCOMPATIBLE`) y habría que desinstalar la app, perdiendo sus datos.

Datos de la clave (es la de depuración estándar de Android):

| Campo | Valor |
| --- | --- |
| Archivo | `keystore/debug.keystore` |
| Alias | `androiddebugkey` |
| Contraseña | `android` |
| Huella SHA-256 | `F2:2D:AC:C3:96:4C:FC:D8:53:50:6C:EB:BB:4F:39:39:E0:75:F2:C6:CF:43:50:EB:0F:92:FC:8C:FB:AD:D4:9F` |

Configúrala una vez en cada PC, de una de estas dos formas:

- En Godot: **Editor → Configuración del editor → Exportar → Android**, y en *Debug Keystore*
  elige `keystore/debug.keystore` del proyecto, con usuario `androiddebugkey` y contraseña `android`.
- O copia `keystore/debug.keystore` sobre la clave de depuración de Godot:
  - macOS: `~/Library/Application Support/Godot/keystores/debug.keystore`
  - Windows: `%APPDATA%\Godot\keystores\debug.keystore`
  - Linux: `~/.local/share/godot/keystores/debug.keystore`

Es solo para compilaciones de prueba. Para publicar en una tienda hace falta una clave de
publicación propia, que no debe subirse al repositorio.

## Compilar e instalar

Desde la carpeta del proyecto:

```sh
godot --headless --path . --export-debug "Android" build/shooter1.apk
adb install -r build/shooter1.apk
adb shell monkey -p org.pawtners.shooter1 -c android.intent.category.LAUNCHER 1
```

Para ver por qué se cerró la app: `adb logcat -d -b crash`.

## Iconos del lanzador

Están en `ui/icon/`. Para regenerarlos (con ventana, no headless):

```sh
godot --path . -s "$(pwd)/tools/render_icon.gd"
```
