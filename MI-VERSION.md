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
irm https://raw.githubusercontent.com/waltermisas24/phonebox-by-macmuffin/mi-version/setup.ps1 | iex
```

Instala adb si falta, comprueba el SHA-256, instala el programa en `%LOCALAPPDATA%\PhoneBox\app`, deja el arranque con Windows (pregunta) y, con la tablet por USB y la depuración USB activada, instala la app. La configuración empieza en blanco; para partir de unas páginas de ejemplo (sin claves ni datos personales), en Ajustes › Páginas › *Importar* se elige `extras/mi-version-paginas.json` (se descarga desde este repositorio).

**Actualizaciones:** una copia instalada con este instalador consulta los Releases de este repositorio cada 6 horas (comprobando el SHA-256). Si hay uno nuevo, el PC avisa y en Ajustes › General › Actualizaciones aparece *Actualizar ahora*, que instala el programa y la app de la tablet por USB. No se instala nada solo, salvo que se marque la opción automática. Una copia que se ejecuta desde otra carpeta no consulta nada ni muestra avisos.

### Publicar un Release (para quien mantiene el repositorio)

1. Compilar: `dotnet publish agent/PhoneBox.Agent -c Release -f net10.0-windows10.0.19041.0 -r win-x64 --self-contained true -p:PublishSingleFile=true -o <carpeta>` y `android\gradlew assembleRelease`.
2. Archivos con estos nombres exactos (X.Y.Z = versión): `PhoneBoxAgent-X.Y.Z-win-x64.zip` (el `.exe` y sus archivos en la raíz del zip, sin `.pdb`), `PhoneBox-X.Y.Z.apk` y `SHA256SUMS-X.Y.Z.txt` (líneas `hash  nombre`).
3. En GitHub › Releases › *Draft a new release*, etiqueta `vX.Y.Z`, adjuntar los tres archivos y publicar.
4. Firmar siempre el APK con la misma llave; si no, las tablets ya instaladas exigirán desinstalar primero.

## El panel en un monitor portátil táctil (sin tablet)

`scripts/abrir-panel-monitor.ps1` abre el panel (`http://127.0.0.1:8765/panel/?device=monitor`) en Edge, a pantalla completa, en el monitor que elijas (`-List` los numera, `-Monitor N` abre, `-Install` lo deja arrancando solo). Las funciones propias de Android (ahorro de la tablet, quiosco, adb) no aplican. Para que otro PC lo instale todo con Claude: `docs/INSTALAR-CON-CLAUDE.md`.

## Panel en un monitor aparte (sin sacarte del juego)

`scripts/abrir-panel-monitor.ps1 -Monitor 1 -Aislar` abre el panel en un monitor secundario (por ejemplo uno táctil) y lo
aísla: el cursor no puede entrar en él y la ventana no sale en Alt+Tab. El puerto de PhoneBox se detecta solo.
Ctrl+Alt+Mayús libera el ratón.

Un toque en una ventana de Edge le da el foco y minimiza un juego a pantalla completa. Para evitarlo hay un visor propio,
`tools/panel-host` (WebView2), que nunca toma el foco. Instalar: `tools/panel-host/instalar.ps1` (necesita el SDK de .NET);
con `-Quitar` se vuelve a Edge. Si el visor está instalado, el script lo usa solo.

Con una pantalla de 60 Hz junto a otra de más Hz, un juego «sin bordes» puede quedarse en 60 fps: ponlo en pantalla completa.

## Pendiente de arreglar

**Después de tocar el panel, el ratón deja de apuntar en el juego.** Con el visor propio (`tools/panel-host`) un toque ya
no quita el foco ni minimiza el juego (Overwatch en pantalla completa, panel en un monitor de 60 Hz). Pero al volver al
juego tras un toque, se ve el puntero y los clics funcionan; mover el ratón, en cambio, no mueve al personaje ni la
cámara. Mover el ratón sí funciona antes de tocar el panel.

Reproducir: `abrir-panel-monitor.ps1 -Monitor 1 -Aislar` con el visor instalado, abrir un juego en primera persona a
pantalla completa, tocar la pantalla del panel y volver a mover el ratón dentro del juego.

Lo que se sabe y lo que no:

- La ausencia de cambio de foco se probó con un toque inyectado (`InjectTouchInput`). El efecto en el juego solo lo ha
  visto una persona con un toque real; no está medido.
- No se ha separado la causa. Sospechas, de más a menos probable:
  1. Windows pasa a «modo táctil» y muestra el cursor: el juego deja de recibir el movimiento relativo (entrada sin
     procesar) hasta que se vuelve a capturar el cursor. Probar a hacer clic dentro del juego o Alt+Tab para ver si
     se recupera.
  2. El vigilante de `-Aislar` cambia el encierro del cursor (`ClipCursor`) o lo recoloca (`SetCursorPos`) justo cuando
     un toque mueve el cursor, y el juego no vuelve a capturarlo. Para separarlo: lanzar el script **sin** `-Aislar`
     (no hay vigilante) y repetir. Si funciona, el fallo está en el bucle de aislamiento (`abrir-panel-monitor.ps1`,
     bloque `if ($Aislar)`: el salto de cursor y el reencierro cada ~100 ms).
  3. El propio visor: tocar WebView2 puede cambiar el cursor global o el contexto de entrada.
- Ideas: guardar y restaurar el encierro que tenía el juego (`GetClipCursor`) tras un toque; ignorar los saltos de
  cursor causados por toques en lugar de recolocarlos; o suprimir la emulación de ratón del toque con un gancho
  `WH_MOUSE_LL` que descarte los eventos con `MOUSEEVENTF_FROMTOUCH` (el toque seguiría llegando al visor como
  puntero táctil).
