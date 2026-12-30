# LifeQuest

Tus tareas y hábitos, convertidos en un juego. Cada cosa que completas da experiencia, mantiene tu racha y te hace subir de nivel. App para Android hecha con Flutter.

**[Descargar la última versión](https://github.com/Alesis124/LifeQuest/releases/latest)** · [Novedades de cada versión](CHANGELOG.md)

| Hoy | Agenda | Notas | Perfil |
| --- | --- | --- | --- |
| ![Pantalla Hoy](assets/help/hoy.png) | ![Agenda](assets/help/agenda.png) | ![Notas](assets/help/notas.png) | ![Perfil](assets/help/perfil.png) |

Las capturas de esta página son vistas de la app con datos de ejemplo.

## Qué puedes hacer

### Tareas y hábitos

Tareas sueltas o que se repiten (por días de la semana, del mes o cada cierto número de días), con hora, fecha límite, subtareas y registro de medicación.

| Nueva tarea | Repetición |
| --- | --- |
| <img src="assets/help/tarea.png" alt="Nueva tarea" width="240"> | <img src="assets/help/habito.png" alt="Opciones de repetición" width="240"> |

### Progreso y amigos

- Experiencia, nivel total y racha de días.
- Protectores de racha: cada siete días cumplidos ganas uno, y te cubre el día que falles.
- Reto de la semana, el mismo para todos.
- Retos con amigos: quién suma más XP o un hábito entre los dos.
- Un pase por temporada con rangos que reclamar, y logros (algunos secretos).
- Amigos por usuario, código o QR, y clasificación del día, la semana, el mes o la temporada.
- Perfil de cada persona con su foto, biografía, niveles, racha y logros.
- Cuenta pública o privada: en privada, solo tus amigos ven tu perfil.
- Bloqueo de usuarios: a quien bloquees deja de encontrarte y de enviarte solicitudes.
- Imagen de tu progreso para compartir.

<img src="assets/help/compartir.png" alt="Compartir progreso" width="240">

### Agenda y Google Calendar

- Tus eventos de Google junto a tus tareas, de una o varias cuentas.
- Vincula una tarea con un evento para que título y horario cambien juntos.
- Tarea «Felicitar a…» en los cumpleaños de tus calendarios.

### Notas

Texto, listas, audio, dibujo e imágenes, con búsqueda, notas fijadas y deshacer en las listas. Puedes compartirlas con Google Keep y exportar notas y tareas a JSON o CSV.

### Widgets y avisos

Widgets de racha, tareas pendientes, notas, pase y resumen del día. Las tareas se pueden completar desde el widget o desde el aviso, sin abrir la app. Con cuenta, también te avisa de solicitudes de amistad y retos nuevos.

| Widgets | Avisos |
| --- | --- |
| <img src="assets/help/widgets.png" alt="Widgets" width="240"> | <img src="assets/help/avisos.png" alt="Ajustes de avisos" width="240"> |

### Asistente local opcional

Escribe tus planes con tus palabras y el asistente propone tareas que tú revisas antes de crearlas. Se descarga aparte, funciona sin conexión y está disponible en Android ARM64. El cálculo lo hace un motor propio escrito en Rust, con el motor clásico como alternativa.

También hay un asistente en inglés, mucho más sencillo y con su propia descarga de unos pocos KB: saca de cada frase la tarea, la fecha, la hora y la repetición.

### A tu gusto

En español o en inglés, con temas claro y oscuro, colores y efecto cristal.

Pensada también para usarla sin ver la pantalla: con TalkBack cada botón, casilla y foto tiene nombre, se puede saltar entre secciones y los avisos se leen solos. Además, texto grande, alto contraste y menos movimiento.

<img src="assets/help/interfaz.png" alt="Personalización" width="240">

## Primeros pasos

1. Instala el APK de la [última versión](https://github.com/Alesis124/LifeQuest/releases/latest). La app avisa cuando hay una nueva.
2. Entra con Google o correo, o usa LifeQuest solo en el dispositivo. En una cuenta nueva, un asistente te ayuda a elegir usuario, foto y calendario.
3. Crea tu primera tarea. En **Perfil › Ajustes**, el botón de ayuda abre una guía de cada función.

## Google Calendar

En **Agenda** pulsa **Conectar calendario** y elige calendarios visibles y sincronizados en Android. Se pide permiso de lectura al conectar y de escritura al vincular la primera tarea.

- **Copiar como tarea** crea una copia independiente del evento.
- **Vincular una tarea** la publica como evento y mantiene enlazados título, fecha y horario. Se excluyen medicación, repeticiones y aplazamientos.
- Si hay cambios en los dos sitios se conservan las dos versiones y se muestra un aviso.

## Tus datos

Sin cuenta, todo se queda en el dispositivo. Con cuenta, tu progreso se sincroniza con el servidor de LifeQuest, que también guarda qué calendarios elegiste. La cuenta se puede eliminar, con todos sus datos, desde **Ajustes › Eliminar cuenta**; en las copias de seguridad del servidor permanece como mucho 14 días. Las fotos y audios de las notas solo están en el móvil y se pierden al desinstalar la app, así que en **Perfil › Ajustes › Tus datos** puedes guardar antes una copia completa en un ZIP (no va cifrado) y restaurarla después.

Qué se guarda, quién lo ve y cómo borrarlo está en la [política de privacidad](https://lifequest.alesis.es/privacidad).

## Desarrollo

| Carpeta | Contenido |
| --- | --- |
| `lib`, `android` | La app |
| `backend` | Servidor en FastAPI, que se levanta con `docker-compose.yml` |
| `test` | Pruebas de la app |
| `docs` | Documentación y notas de pruebas |
| `scripts` | Utilidades, como la copia diaria de la base de datos (`lifequest-backup.sh`) |

Hace falta Flutter 3.50.2, Java 21 y Python 3.13. La primera compilación descarga dependencias.

~~~powershell
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64
~~~

El APK queda en `build\app\outputs\flutter-apk\app-release.apk`. Si compilas en tu ordenador, la firma será distinta de la de las versiones publicadas.

Los datos del asistente se publican en [LifeQuest-IA](https://github.com/Alesis124/LifeQuest-IA). Consulta la [guía de actualización](docs/IA-Android.md) y [Mis expresiones](docs/IA-Expresiones.md).

### Publicar una versión

1. Sube la versión en `pubspec.yaml`.
2. Añade el apartado `## Novedades de la X` en `CHANGELOG.md`.
3. Haz push a `master`. Si pasan las pruebas, GitHub compila el APK y publica la versión.
