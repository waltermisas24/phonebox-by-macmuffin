# Mi versión de PhoneBox

Parte de PhoneBox 0.9.32, de Ersin KOÇ (licencia MIT, ver `LICENSE`). El original queda como `upstream`, solo de consulta.

## Modo ahorro

Ajustes › General › Kiosco › *Modo ahorro*. Requiere elegir el dispositivo en *Conexión del teléfono* y conexión USB.

- Con el panel en pantalla: brillo limitado (25 % por defecto), Bluetooth y ubicación apagados, No molestar y, si se deja
  marcado, Wi-Fi apagado.
- Al salir del panel, desactivar la opción o cerrar PhoneBox desde la bandeja, vuelve lo que había.
- Si se desconecta el cable o se apaga el PC, se restaura al reconectar. Los valores originales quedan en
  `%APPDATA%\PhoneBox\powersave-originals.json`.

## Modo quiosco

Ajustes › General › Kiosco › *Modo quiosco*.

Sin más pasos usa el anclaje de pantalla de Android (pregunta una vez; se sale manteniendo Atrás y Recientes).

Para el bloqueo total, la app debe ser propietaria del dispositivo. Requiere un dispositivo **sin ninguna cuenta**:

```powershell
adb shell dpm set-device-owner net.oxog.phonebox.deskpanel/.KioskAdminReceiver
```

Para salir: desmarcar *Modo quiosco* en el PC. Para quitar además la propiedad del dispositivo (**necesario antes de
desinstalar la app**):

```powershell
adb shell am broadcast -n net.oxog.phonebox.deskpanel/.KioskReleaseReceiver
```

No quites la depuración USB: es la vía de salida.

## Instalar esta versión en otro PC

El instalador (`setup.ps1`) descarga **solo** el último *Release* de este repositorio (no el de Ersin). En PowerShell normal (sin administrador):

```powershell
irm https://raw.githubusercontent.com/waltermisas24/phonebox-by-macmuffin/master/setup.ps1 | iex
```

Instala adb si falta, comprueba el SHA-256, instala el programa en `%LOCALAPPDATA%\PhoneBox\app`, deja el arranque con Windows (pregunta) y, con la tablet por USB y la depuración USB activada, instala la app. La configuración empieza en blanco; para partir de unas páginas de ejemplo (sin claves ni datos personales), en Ajustes › Páginas › *Importar* se elige `extras/mi-version-paginas.json` (se descarga desde este repositorio).

**Actualizaciones:** una copia instalada con este instalador consulta los Releases de este repositorio cada 6 horas (comprobando el SHA-256). Si hay uno nuevo, el PC avisa y en Ajustes › General › Actualizaciones aparece *Actualizar ahora*, que instala el programa y la app de la tablet por USB. No se instala nada solo, salvo que se marque la opción automática. Una copia que se ejecuta desde otra carpeta no consulta nada ni muestra avisos.

### Publicar un Release (para quien mantiene el repositorio)

1. Compilar: `dotnet publish agent/PhoneBox.Agent -c Release -f net10.0-windows10.0.19041.0 -r win-x64 --self-contained true -p:PublishSingleFile=true -o <carpeta>` y `android\gradlew assembleRelease`.
2. Archivos con estos nombres exactos (X.Y.Z = versión): `PhoneBoxAgent-X.Y.Z-win-x64.zip` (el `.exe` y sus archivos en la raíz del zip, sin `.pdb`), `PhoneBox-X.Y.Z.apk` y `SHA256SUMS-X.Y.Z.txt` (líneas `hash  nombre`).
3. En GitHub › Releases › *Draft a new release*, etiqueta `vX.Y.Z`, adjuntar los tres archivos y publicar.
4. Firmar siempre el APK con la misma llave; si no, las tablets ya instaladas exigirán desinstalar primero.

## El panel en un monitor portátil táctil (sin tablet)

Desde la 0.9.33 el programa trae su propia ventana del panel (`PhoneBoxAgent.exe --panel --display <monitor>`): ocupa el monitor táctil, recibe el toque ella misma y se lo entrega al panel como toque real (arrastre, inercia y animaciones como en la tablet). No le quita el foco a un juego, no mueve el cursor, no sale en la barra de tareas y el ratón no entra a ese monitor (`--allow-mouse` lo permite). Solo cuenta el primer dedo (`--multitouch` permite el pellizco). Necesita WebView2, que viene con Windows 11 y con Edge.

Se enciende y apaga con **Modo escritorio**: el interruptor y la lista de monitores en Ajustes › General, o la casilla del clic derecho en el icono de PhoneBox. Por defecto elige el monitor táctil según Windows. Además, `scripts/abrir-panel-monitor.ps1` la maneja: `-List` numera los monitores, `-Monitor N -Shortcut` crea en el escritorio el acceso **Modo tactil PhoneBox** (un clic enciende el modo táctil y otro lo apaga), `-Install` lo deja arrancando solo al iniciar sesión, `-Stop` lo cierra. Si el programa instalado es anterior a la 0.9.33, el script usa Edge con una capa táctil propia (`-NoNative` lo fuerza).

Si Windows trata la pantalla como una tableta gráfica del monitor principal (el dedo mueve el cursor), Ajustes › General › Modo escritorio lo detecta y muestra el botón **Reparar toque**: un clic y un aviso de administrador de Windows. Pasa cuando cambia la identidad del monitor (controlador, cable, otro monitor). Por debajo usa `scripts/asignar-toque.ps1` (`-Monitor <nombre>`, `-Restore` para deshacer).

## Visor alternativo con WebView2

`tools/panel-host` es un visor del panel hecho con WebView2 que nunca toma el foco (rama `Quiri`). Desde que el programa trae su
propia ventana del panel (`--panel`, «Modo escritorio») el script ya no lo usa; queda como herramienta suelta:
`tools/panel-host/instalar.ps1` lo compila e instala, y `PhoneBoxPanel.exe --url <dirección> --monitor <número>` lo abre.

Con una pantalla de 60 Hz junto a otra de más Hz, un juego «sin bordes» puede quedarse en 60 fps: ponlo en pantalla completa.

## Ramas

- `MacMuffin`: la rama de trabajo; todos los cambios de esta versión se suben aquí.
- `master`: solo para hacer merge. Es la que usan el instalador y los enlaces de descarga. No se trabaja directamente en ella.
- Cada persona que colabore trabaja en su propia rama (por ejemplo `Quiri`) y se une a `master` con un merge o un pull request.
