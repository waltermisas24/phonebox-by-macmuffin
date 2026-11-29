# Revisión de los widgets de PhoneBox (29 de noviembre de 2026)

Alcance: lectura de los puntos donde el panel inserta contenido y de las órdenes que acepta el PC, búsqueda de conexiones
y una prueba en la demo con texto malicioso. No es una auditoría línea por línea ni una garantía.

- **Probado con texto**: "Sí" = mostró el texto malicioso como texto normal; "—" = se dibujó, pero la prueba no le llevó texto.
- En la prueba no se ejecutó ningún script en ningún widget.

| Widget | Identificador | Conexión externa | Cuidado | Probado con texto |
|---|---|---|---|---|
| AI quotas | `quotas` | El servicio de IA, con tu sesión | Bajo | Sí |
| AI sessions | `sessions` | No encontrada | Bajo | Sí |
| CodexBar | `codexbar` | El servicio de IA, con tu sesión | Bajo | Sí |
| GitHub | `github` | GitHub, con tu sesión | Bajo | Sí |
| Quota ring | `quotaring` | El servicio de IA, con tu sesión | Bajo | Sí |
| All apps | `apps` | No encontrada | Bajo | Sí |
| App console | `app-console` | No encontrada | Medio: escribe, pulsa teclas o mueve el cursor en el PC | — |
| Battery care | `chargecare` | No encontrada | Bajo | — |
| Big button | `button` | No encontrada | Medio: abre o ejecuta lo configurado | Sí |
| Chart | `chart` | No encontrada | Bajo | Sí |
| Command | `command` | No encontrada | ALTO: ejecuta órdenes que configures | Sí |
| Device batteries | `batteries` | No encontrada | Bajo | Sí |
| Dictation | `dictate` | No encontrada | Medio: escribe, pulsa teclas o mueve el cursor en el PC | — |
| Discord | `discord` | Discord, con tu aplicación | Bajo | Sí |
| Discord current channel | `discord-bar` | Discord, con tu aplicación | Bajo | Sí |
| Docker | `docker` | No encontrada | Medio: puede iniciar o detener contenedores si lo permites | Sí |
| GPU details | `gpu` | No encontrada | Bajo | Sí |
| Gauge | `gauge` | No encontrada | Bajo | — |
| Memory & disks | `meters` | No encontrada | Bajo | Sí |
| Metric tile | `stat` | No encontrada | Bajo | — |
| Now playing | `media` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| OBS Studio | `obs` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| On air | `onair` | No encontrada | Bajo | Sí |
| Processes | `processes` | No encontrada | ALTO: muestra títulos de ventana y argumentos de programas; "Processes" puede cerrarlos | Sí |
| Rules | `rules` | No encontrada | Bajo | Sí |
| Shortcut grid | `shortcuts` | No encontrada | Medio: abre o ejecuta lo configurado | Sí |
| Spectrum bars | `spectrum` | No encontrada | Bajo | Sí |
| Steam friend activity | `steam-activity` | Steam, con tu clave | Bajo | Sí |
| Steam friends | `steam` | Steam, con tu clave | Bajo | Sí |
| Steam library | `steam-library` | Opcional: portadas desde Steam | Bajo | Sí |
| Synced lyrics | `lyrics` | LRCLIB, solo si activas la búsqueda: canción y artista | Bajo | Sí |
| Top processes | `topprocs` | No encontrada | ALTO: muestra títulos de ventana y argumentos de programas; "Processes" puede cerrarlos | Sí |
| Trackpad | `trackpad` | No encontrada | Medio: escribe, pulsa teclas o mueve el cursor en el PC | Sí |
| Volume | `volume` | No encontrada | Bajo: controla audio, video o pantallas del PC | — |
| Application dock | `app-dock` | No encontrada | Medio: abre o ejecuta lo configurado | Sí |
| Application mixer | `audio-mixer` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Application routing | `audio-routing` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Application volume | `app-volume` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Audio ducking | `audio-ducking` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Audio levels | `audio-meter` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Audio profiles | `audio-profiles` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Build and test | `task-runner` | No encontrada | ALTO: ejecuta órdenes que configures | Sí |
| Channel balance | `audio-balance` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Computer services | `services` | No encontrada | ALTO: ejecuta órdenes que configures | Sí |
| Development servers | `dev-servers` | No encontrada | ALTO: ejecuta órdenes que configures | Sí |
| Device volume | `device-volume` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Discord controls | `discord-controls` | No encontrada | Medio: escribe, pulsa teclas o mueve el cursor en el PC | Sí |
| Display brightness | `brightness` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Display profiles | `display-profiles` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Emergency mute | `panic-mute` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| External mixer | `external-mixer` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Focus profiles | `focus-profile` | No encontrada | Medio: abre o ejecuta lo configurado | Sí |
| GitHub workflows | `workflow-runner` | GitHub, con tu sesión | Medio: lanza procesos en GitHub | Sí |
| Internet radio | `radio` | Directorios de radio y la emisora | Bajo | Sí |
| Keyboard shortcuts | `hotkeys` | No encontrada | Medio: escribe, pulsa teclas o mueve el cursor en el PC | Sí |
| Listen to PC audio | `pc-listen` | No encontrada | Medio: envía el audio del PC a la tablet, solo si lo activas | Sí |
| Lock and displays | `system-keys` | No encontrada | Medio: bloquea, apaga pantallas o el equipo (el apagado requiere activarlo) | Sí |
| MIDI pad | `midi-pad` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Macro pad | `macro-pad` | No encontrada | Medio: abre o ejecuta lo configurado | Sí |
| Media remote | `media-remote` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Media sources | `media-sources` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Meeting controls | `meeting-controls` | No encontrada | Medio: escribe, pulsa teclas o mueve el cursor en el PC | Sí |
| Meeting profiles | `meeting-profile` | No encontrada | Medio: abre o ejecuta lo configurado | Sí |
| Meeting status | `meeting-status` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Meeting timer | `meeting-timer` | No encontrada | Bajo | Sí |
| Microphone | `microphone` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Microphone selection | `audio-inputs` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Mics off, camera off | `mics-camera-off` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Music sleep timer | `media-sleep` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| OBS mixer | `obs-mixer` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| OBS recording and stream | `obs-recording` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| OBS replay buffer | `obs-replay` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| OBS scenes | `obs-scenes` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| OBS sources | `obs-sources` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| OBS transition | `obs-transition` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| OBS virtual camera | `obs-camera` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| OSC pad | `osc-pad` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Output selection | `audio-outputs` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Playback position | `media-seek` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Playlists | `playlists` | Spotify | Bajo | Sí |
| Plex playlists | `plex-playlists` | Tu servidor Plex | Bajo | Sí |
| Plex queue | `plex-queue` | Tu servidor Plex | Bajo | Sí |
| Power controls | `power-controls` | No encontrada | Medio: bloquea, apaga pantallas o el equipo (el apagado requiere activarlo) | Sí |
| Power plans | `power-plans` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Presentation remote | `presentation` | No encontrada | Medio: escribe, pulsa teclas o mueve el cursor en el PC | Sí |
| Project launcher | `project-launcher` | No encontrada | Medio: abre o ejecuta lo configurado | Sí |
| Push to talk | `push-to-talk` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Script pad | `script-pad` | No encontrada | ALTO: ejecuta órdenes que configures | Sí |
| Shuffle and repeat | `media-modes` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Soundboard | `soundboard` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Spotify favorites | `media-favorites` | Spotify | Bajo | Sí |
| Spotify queue | `media-queue` | Spotify | Bajo | Sí |
| Text snippets | `snippets` | No encontrada | Medio: escribe, pulsa teclas o mueve el cursor en el PC | Sí |
| Virtual desktops | `desktops` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Window layouts | `window-layouts` | No encontrada | Bajo: controla audio, video o pantallas del PC | Sí |
| Page buttons | `pagebuttons` | No encontrada | Bajo | Sí |
| Smart Stack | `stack` | No encontrada | Bajo | Sí |
| Agenda | `agenda` | Los calendarios que agregues | Bajo | Sí |
| Breathe | `breathe` | No encontrada | Bajo | — |
| Checklist | `checklist` | No encontrada | Bajo | Sí |
| Computers | `pcswitch` | No encontrada | Bajo | Sí |
| Counter | `counter` | No encontrada | Bajo | Sí |
| Note | `note` | No encontrada | Bajo | Sí |
| Phone battery | `battery` | No encontrada | Bajo | — |
| Photo frame | `photos` | Solo con Immich: tu servidor | Bajo | Sí |
| Quote | `quote` | No encontrada | Bajo | — |
| Title | `label` | No encontrada | Bajo | Sí |
| Analog clock | `analog` | No encontrada | Bajo | Sí |
| Calendar | `calendar` | No encontrada | Bajo | — |
| Clock | `clock` | Open-Meteo (coordenadas de tu ciudad) | Bajo | Sí |
| Countdown | `countdown` | No encontrada | Bajo | Sí |
| Focus history | `focushistory` | No encontrada | Bajo | — |
| Next up | `nextup` | Los calendarios que agregues | Bajo | Sí |
| Pomodoro | `pomodoro` | No encontrada | Bajo | — |
| Quick timer | `timer` | No encontrada | Bajo | Sí |
| Stopwatch | `stopwatch` | No encontrada | Bajo | — |
| Time progress | `progress` | No encontrada | Bajo | — |
| Water intake | `water-intake` | No encontrada | Bajo | — |
| Word clock | `wordclock` | No encontrada | Bajo | — |
| World clocks | `worldclock` | No encontrada | Bajo | — |
| Air quality | `air` | Open-Meteo, calidad del aire | Bajo | — |
| Forecast | `forecast` | Open-Meteo (coordenadas de tu ciudad) | Bajo | — |
| Moon | `moon` | No encontrada | Bajo | — |
| Sun & moon | `sun` | Open-Meteo (coordenadas de tu ciudad) | Bajo | — |
| Weather | `weather` | Open-Meteo (coordenadas de tu ciudad) | Bajo | — |
| Camera | `camera` | La cámara que agregues | Medio: muestra video de tus cámaras | Sí |
| Crypto prices | `crypto` | CoinGecko | Bajo | — |
| Custom HTML | `html` | Cualquier sitio que su código o dirección indique | ALTO: código ajeno puede enviar datos y ejecutar tus accesos directos | — |
| Exchange rates | `exchange` | Frankfurter (tasas) | Bajo | — |
| Hacker News | `hackernews` | Hacker News | Bajo | — |
| Home Assistant | `ha` | Tu servidor Home Assistant | Medio: puede controlar tu casa | Sí |
| Home Assistant dashboard | `hadash` | Tu servidor Home Assistant | Medio: puede controlar tu casa | — |
| Image | `image` | La dirección que pongas | Bajo a medio: el sitio ve tu conexión | — |
| News feeds | `feeds` | Las fuentes que agregues | Bajo | Sí |
| Notifications | `inbox` | No encontrada | Bajo | — |
| Pushed value | `push` | No encontrada | Bajo | Sí |
| Stock forum | `guba` | East Money (China) | Bajo | Sí |
| Stocks | `stocks` | Tencent (China): tu lista de acciones | Bajo | Sí |
