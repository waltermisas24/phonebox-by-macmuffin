# Instalar esta versión de PhoneBox con Claude

Copia el texto de abajo y pégaselo a Claude (Claude Code o la app de escritorio) en tu PC con Windows.

```text
Necesito que instales en este PC una versión modificada de PhoneBox y la dejes funcionando en un monitor portátil táctil. Todo en español y paso a paso, explicándome qué haces.

CONTEXTO
- Repositorio (público): https://github.com/waltermisas24/phonebox-by-macmuffin (rama master). Es un fork de PhoneBox (licencia MIT) con mejoras. El instalador oficial de Ersin NO sirve: instala su versión.
- PhoneBox es un programa de Windows (agente, escucha solo en 127.0.0.1:8765) que muestra un panel con widgets (música, audio, procesos, sensores...). Aquí el panel NO va en una tablet Android: va en un monitor portátil táctil conectado directo al PC, abierto en la ventana propia del programa, a pantalla completa. Las funciones propias de Android (ahorro de la tablet, modo quiosco, adb) no se usan.

REGLAS
1. No desactives antivirus, Smart App Control, firewall ni nada de seguridad. Si algo lo bloquea, dime qué pasó y qué opciones hay, y espera mi decisión.
2. Pídeme confirmación antes de instalar software de terceros, borrar algo o tocar archivos fuera de las carpetas de PhoneBox.
3. No me pidas ni escribas contraseñas, tokens ni claves. Spotify, fondo de pantalla, ciudad del clima, etc. los configuro yo.
4. No hagas push ni commits a ningún repositorio; solo descargar e instalar.
5. Si estás dentro de la app de escritorio de Claude (instalada como paquete MSIX), tus escrituras en AppData van a una carpeta privada y NO a la real. Por eso, pídeme que ejecute yo el instalador en mi propia ventana de PowerShell (menú Inicio > PowerShell, normal, sin administrador). Después comprueba, con Explorador/Get-Item, que existe %LOCALAPPDATA%\PhoneBox\app\PhoneBoxAgent.exe en mi perfil real, y arranca el programa siempre con "explorer.exe <ruta del exe>" o desde el menú Inicio, nunca con Start-Process desde tu terminal.
6. No cierres PhoneBoxAgent a la fuerza (taskkill): si hay que cerrarlo, dime que use el icono de la bandeja > Salir.

PASOS
1. Comprueba que es Windows 10 (2004+) u 11 de 64 bits y que tiene WebView2 (viene con Edge y con Windows 11).
2. Dame esta línea para que la ejecute yo en PowerShell normal. Responde "sí" a iniciar con Windows y "no" a instalar adb:
   & ([scriptblock]::Create((irm https://raw.githubusercontent.com/waltermisas24/phonebox-by-macmuffin/master/setup.ps1))) -NoPhone
   Si Windows o el antivirus avisan de que el programa no está firmado, explícame que es normal (no está firmado digitalmente) y que el instalador ya comprobó el SHA-256 del archivo contra el Release del repositorio. La decisión de permitirlo es mía.
3. Verifica que PhoneBoxAgent.exe corre desde mi perfil real, que el puerto 8765 responde y que se abre la página de ajustes (http://127.0.0.1:8765/).
4. Descarga a una carpeta mía (por ejemplo Documentos\PhoneBox-monitor) este script y léelo entero antes de ejecutarlo:
   https://raw.githubusercontent.com/waltermisas24/phonebox-by-macmuffin/master/scripts/abrir-panel-monitor.ps1
   Ejecuta ".\abrir-panel-monitor.ps1 -List", que lista los monitores con su número. Pregúntame cuál es el táctil (no adivines) y ábrelo con ".\abrir-panel-monitor.ps1 -Monitor N". El panel queda en pantalla completa en ese monitor, sin barras, y tocarlo no le quita el foco al juego o programa de las otras pantallas. Si responde al toque, ejecuta lo mismo con -Install para que se abra solo al iniciar sesión, y con "-Monitor N -Shortcut" para dejar en el escritorio el acceso "Modo tactil PhoneBox" (un clic enciende el modo táctil y otro lo apaga) (espera a que el monitor esté conectado). Para cerrarlo: -Stop.
5. Táctil: PhoneBox lo comprueba solo. En Ajustes › General › Modo escritorio, si Windows no envía el toque al monitor elegido (el dedo mueve el cursor como una tableta gráfica), aparece un aviso con el botón "Reparar toque". Dile al usuario que lo pulse y que acepte el aviso de administrador de Windows una sola vez; no ejecutes nada tú ni cambies el registro por tu cuenta. Si el monitor cambia de identidad más adelante (nuevo controlador, otro cable o puerto, otro monitor), el aviso vuelve a salir y se repara igual. Como alternativa manual existe scripts/asignar-toque.ps1 (explícame qué hace y espera mi sí antes de ejecutarlo).
6. Páginas de ejemplo (sin datos personales): descarga https://raw.githubusercontent.com/waltermisas24/phonebox-by-macmuffin/master/extras/mi-version-paginas.json y ayúdame a importarlas en Ajustes > Páginas > Importar (puedes guiarme por la interfaz; yo pulso los botones). Luego reviso las páginas y guardo.
7. Comprueba a mano conmigo que funcionan: reloj, estadísticas (CPU/GPU/RAM), mezclador de audio, procesos y música. Si un widget no funciona, mira primero %LOCALAPPDATA%\PhoneBox\agent.log (en mi perfil real) y dime la causa antes de cambiar nada.
8. Al terminar, resúmeme: dónde quedó instalado, cómo abrir y cerrar el panel, cómo actualizar (volver a ejecutar la línea del paso 2 cuando haya un Release nuevo, o el botón de Ajustes > General > Actualizaciones) y qué me queda por hacer yo (Spotify, fondo, ciudad).
```

## Notas para quien mantiene el repositorio

- La línea de instalación necesita el repositorio **público** y un Release `vX.Y.Z` con `PhoneBoxAgent-X.Y.Z-win-x64.zip`, `PhoneBox-X.Y.Z.apk` y `SHA256SUMS-X.Y.Z.txt` (ver `MI-VERSION.md`).
- `scripts/abrir-panel-monitor.ps1` abre `http://127.0.0.1:8765/panel/?device=monitor` en la ventana propia del programa (PhoneBoxAgent.exe --panel, desde la 0.9.33) a pantalla completa en el monitor elegido. El dispositivo `monitor` aparece en Ajustes › Teléfonos y puede tener sus propias páginas.
