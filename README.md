# LifeQuest 1.1

## Novedades de la 1.3.0

- **Escáner de QR en directo:** apunta la cámara y se lee solo.
- **Marcar desde el widget:** en «Tareas pendientes» y «Resumen del día», toca una tarea para completarla sin abrir la app. Tócala otra vez para desmarcarla.
- **Botón «Hecho»** en los avisos de una tarea.
- Avisos con textos que van cambiando y tu racha, y uno para volver si pasan tres días.

## Novedades de la 1.2.0

- **Escáner en directo:** apunta la cámara al QR de tu amigo y se lee solo. La primera vez el teléfono puede tardar un momento en descargar el escáner.
- Pruebas y publicación automáticas en GitHub.

## Novedades de la 1.1.2

- Arreglada la lectura de códigos QR, con la cámara y desde una imagen.

## Novedades de la 1.1.1

- El lector de QR lee mejor las fotos de otra pantalla.
- Al abrir por primera vez pide los permisos y activa recordatorios y widgets.
- Busca actualizaciones también al volver a la app.

## Novedades de la 1.1.0

- **Actualizaciones:** la app avisa al abrirla cuando hay una versión nueva.
- **Notas:** casilla al principio de cada fila, tocar el texto ya no la marca, filas reordenables y Enter en mitad de una lista sin cerrar el teclado.
- **Amigos:** enlace y QR que abren LifeQuest o, si no está instalada, ofrecen descargarla.
- **Perfil y pase:** días restantes, nivel general en el perfil y hasta 3 pases anteriores ordenables.
- **Logros:** hasta 5 a la vista en el perfil, con siluetas y logros secretos.
- **Widgets:** muestran más información al ampliarlos.
- **Sonidos** al completar tareas y conseguir logros.
- **Exportar** notas y tareas a JSON o CSV.
- **Asistente:** historial de conversaciones y selección de varios borradores a la vez.
- **Otras apps:** comparte notas con Google Keep y recibe texto desde otras aplicaciones.

El asistente local opcional y sus descargas están disponibles en Android ARM64, incluido el Pixel 9. El identificador de instalación es `es.alesis.lifequest`.

| IA opcional | Notas | Lista de la compra |
| --- | --- | --- |
| ![Instalación](docs/capturas/install.png) | ![Vista de notas](docs/capturas/notas.png) | ![Editor](docs/capturas/lista.png) |

Estas capturas corresponden a vistas de prueba de Flutter con datos de ejemplo. Consulta [las verificaciones de la versión](docs/PRUEBAS-09.md) para ver qué queda por comprobar en un teléfono físico.

## Empezar en el móvil

1. Instala LifeQuest con la misma firma que la versión anterior para conservar los datos. Puedes entrar con tu cuenta o elegir trabajar en el dispositivo.
2. Abre el icono de destellos para instalar la IA cuando quieras. Si ya tenías el modelo, pulsa **⋮ → Gestionar modelo → Buscar actualizaciones → Actualizar IA** para añadir el lenguaje.
3. Puedes probar el asistente sin conexión una vez instalado. El mensaje admite hasta 16.000 caracteres. Revisa cada propuesta antes de crear una tarea.

## Inicio

La aplicación lee los datos locales y restaura la sesión en paralelo. En Android, una cuenta reconocida con datos locales y perfil completo permite mostrar la vista guardada mientras se actualiza el perfil en segundo plano. La primera entrada de una cuenta sin datos aún requiere validación. El asistente local se consulta al abrirlo.

## Notas

Elige **Texto**, **Lista**, **Audio**, **Dibujo** o **Imagen**. El título es opcional. En el editor puedes combinar texto, una lista, una grabación, una imagen y un dibujo. Guarda la nota con **Guardar**. La chincheta coloca una nota al principio.

- Toca la casilla de una compra para ocultarla. Abre la nota y pulsa el contador de marcados para desplegar esas filas y poder desmarcarlas.
- La búsqueda incluye el título, el texto y todas las filas, incluso las ocultas. Admite diferencias de mayúsculas y tildes. Las fotos y el audio se pueden buscar por el texto que añadas.
- La grabación pide acceso al micrófono al usarlo. Se detiene al salir de la app o tras una hora. El selector de imágenes permite usar cámara o galería. El dibujo permite elegir color, deshacer y rehacer.
- Las imágenes y los audios se guardan en los archivos privados de la app. La copia del portapapeles conserva los textos, listas y trazos. Los archivos multimedia se pierden al desinstalar y requieren conservar esta instalación. El portapapeles tampoco traslada conversaciones ni vínculos de calendario.

## Google Calendar

En **Agenda** baja hasta **Google Calendar → Conectar calendario**. Elige un calendario de Google visible y con la sincronización activada en Android. Si la lista está vacía, revisa la cuenta en los ajustes de Android. Se solicita lectura al conectar y escritura al vincular la primera tarea.

- **Copiar como tarea** crea una copia independiente del evento. En una serie se copia esa aparición. En eventos de varios días se toma el día de inicio.
- **Vincular una tarea** publica la tarea que elijas como evento y mantiene enlazados título, fecha y horario. Las tareas sin hora se exportan como eventos de todo el día. Si solo indicas un inicio se reservan 30 minutos. Se excluyen medicación, repeticiones y aplazamientos. Los puntos, subtareas y notas se quedan en LifeQuest.
- LifeQuest comprueba los vínculos al abrir Agenda, cambiar de fecha, editar en esa vista, regresar a ella o pulsar **Actualizar**. La cuenta de Google configurada en Android se encarga del intercambio con la nube. El teléfono puede tardar en reflejar un cambio de otro dispositivo.
- Si hay cambios simultáneos se conservan las dos versiones y se muestra un aviso. Si desaparece una de las copias, la otra se conserva. **Desvincular** mantiene ambos registros por separado. **Desconectar** pausa la sincronización del calendario elegido.

## Distribuir la IA desde GitHub

[LifeQuest-IA](https://github.com/Alesis124/LifeQuest-IA) publica los datos. Consulta la [guía de actualización](docs/IA-Android.md) y [Mis expresiones](docs/IA-Expresiones.md). Los cambios de lenguaje compatibles y las revisiones de los pesos pueden instalarse por separado desde el teléfono. Esta aplicación contiene el motor, la interfaz y el instalador.

## Abrir en Android Studio

Abre la carpeta **LifeQuest**, donde están `pubspec.yaml`, `lib` y `android`. El modelo se puede instalar después en el teléfono. Esta edición ha usado Flutter 3.50.2, Java 21, Python 3.13, Android SDK 34 a 36, NDK 28.2.13676358 y CMake 3.22.1. La primera compilación descarga dependencias.

~~~powershell
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64
~~~

El APK queda en `build\app\outputs\flutter-apk\app-release.apk`. Esta edición usa firma de prueba. Si recompilas en otro ordenador, su firma puede ser distinta. Conserva tus datos y utiliza tu propia firma estable para distribuir actualizaciones.

## Verificaciones opcionales

Con Java y Python 3.13 disponibles, y el ZIP original en Descargas, las pruebas adicionales se ejecutan así.

~~~powershell
$zip = "$env:USERPROFILE\Downloads\LifeQuest-IA40-datos.zip"
py -3.13 .\scripts\test_install.py $zip
py -3.13 -m venv .venv
& .\.venv\Scripts\python.exe -m pip install numpy==2.2.6 onnxruntime==1.23.2
& .\.venv\Scripts\python.exe .\scripts\test_apk.py .\build\app\outputs\flutter-apk\app-release.apk $zip
~~~

La primera prueba ejecuta la clase Java del instalador. La segunda verifica la separación y ejecuta los módulos Python empaquetados con el ZIP de IA en el ordenador. Para preparar datos nuevos usa las herramientas de LifeQuest-IA.

Las novedades se centran en Android. Las carpetas de escritorio, el servidor y la web precompilada se conservan como material de versiones anteriores. El historial está en `docs` y las pruebas anteriores del motor están en `pruebas40`.

