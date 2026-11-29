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
