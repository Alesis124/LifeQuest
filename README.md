# LifeQuest 0.9 para Android

Esta edición de prueba es para teléfonos ARM64 como el Pixel 9. El identificador es `es.alesis.lifequest.v09`. Android puede conservar LifeQuest 40 y LifeQuest 0.9 una al lado de otra. Cada una tiene sus propios datos.

| IA opcional | Notas | Lista de la compra |
| --- | --- | --- |
| ![Instalación](docs/capturas/install.png) | ![Vista de notas](docs/capturas/notas.png) | ![Editor](docs/capturas/lista.png) |

Estas capturas corresponden a vistas de prueba de Flutter con datos de ejemplo. Consulta [las verificaciones de la versión](docs/PRUEBAS-09.md) para ver qué queda por comprobar en un teléfono físico.

## Empezar en el móvil

1. Instala **LifeQuest-0.9-arm64.apk** y abre **LifeQuest 0.9**. Puedes crear tareas y notas sin configurar nada.
2. Para trasladar las tareas y notas de la versión anterior, usa **Perfil → Copiar datos** en la app anterior y **Perfil → Restaurar desde el portapapeles** en la nueva. Lee la confirmación antes de sustituir datos. Conserva la instalación anterior hasta comprobar la copia.
3. Si quieres el asistente, guarda **LifeQuest-IA40-datos.zip** en Descargas y mantenlo comprimido. Pulsa el icono de destellos de LifeQuest, elige **Instalar desde un ZIP** y selecciona el archivo. Tras verificarlo e instalarlo se abre la conversación. Puedes probarla en modo avión.
4. Si el ZIP estaba en Descargas, puedes borrar esa copia tras comprobar que el asistente se abre. Para recuperar el espacio del modelo usa **⋮ → Gestionar modelo → Quitar modelo**. Se conservan las tareas, notas y conversación.

El ZIP ocupa 98,44 MB (98 442 271 bytes) y los datos instalados ocupan 155,89 MB. Durante la instalación conviene tener otros 263 MB libres en el teléfono además del APK instalado y del ZIP que hayas guardado manualmente. El instalador retira su propia copia temporal tras instalar. Al descargar desde GitHub, la app puede reanudar una descarga parcial si el servidor admite rangos.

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

La app busca la etiqueta `ia40-datos-v1` y el archivo adjunto `LifeQuest-IA40-datos.zip` en [Alesis124/LifeQuest](https://github.com/Alesis124/LifeQuest). El ZIP del proyecto y los archivos automáticos de código fuente de GitHub no sirven como paquete de datos.

Este proyecto no publica archivos durante la compilación. Para crear la publicación privada manualmente, instala GitHub CLI, inicia sesión con una cuenta autorizada y ejecuta desde la raíz en PowerShell lo siguiente. El script comprueba nombre, tamaño, límite y SHA-256 antes de crear la publicación. No reemplaza una etiqueta existente.

~~~powershell
gh auth login
.\scripts\publicar-modelo.ps1 -Archivo "$env:USERPROFILE\Downloads\LifeQuest-IA40-datos.zip"
~~~

Mientras el repositorio sea privado, un colaborador puede usar **Descargar IA → Tengo acceso privado** con un token temporal de solo lectura de contenidos limitado al repositorio. La app solo envía el token a la API de GitHub y lo descarta al terminar. No lo compartas ni lo añadas al código. También puedes iniciar sesión en el navegador, descargar el adjunto e instalar el ZIP localmente.

Para que cualquiera pueda descargar la IA manteniendo privado el proyecto, puedes crear un repositorio público solo para los datos. El ejemplo usa un nombre propuesto. Publica el ZIP allí y compila con ese mismo origen para obtener la descarga directa en un toque.

~~~powershell
$repo = "Alesis124/LifeQuest-Modelos"
.\scripts\publicar-modelo.ps1 -Repositorio $repo
flutter build apk --release --target-platform android-arm64 --dart-define=MODEL_REPO=$repo
~~~

El APK lleva las bibliotecas de ejecución y el código del asistente inactivos. Los pesos, vocabulario, índice de Wikcionario y modelo semántico vienen en el paquete opcional. Android comprueba la huella SHA-256 del archivo y las 20 entradas contra `android/app/src/main/assets/paquete.json`. Solo activa una instalación completa. No se descargan scripts ni ejecutables. Las licencias y atribuciones se incluyen en el ZIP y en `android/app/src/main/assets/licencias`.

Se mantiene la comprensión de IA 40 y el límite de 16 000 caracteres por mensaje. La conversación se procesa en el dispositivo. Para crear una tarea hay que revisar la propuesta y confirmar en el editor. La IA no recibe los eventos del calendario.

## Abrir en Android Studio

Extrae el proyecto en una carpeta nueva y abre **LifeQuest-0.9**, donde están `pubspec.yaml`, `lib` y `android`. El modelo se puede instalar después en el teléfono. Esta edición ha usado Flutter 3.50.2, Java 21, Python 3.13, Android SDK 34 a 36, NDK 28.2.13676358 y CMake 3.22.1. La primera compilación descarga dependencias. El perfil local es el predeterminado en Android.

~~~powershell
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64 --dart-define=LOCAL_MODE=true --dart-define=LOCAL_ASSISTANT=true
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

La primera prueba ejecuta la clase Java del instalador. La segunda verifica la separación y ejecuta los módulos Python empaquetados con el ZIP de IA en el ordenador. Para cambiar el paquete en desarrollo, extrae el ZIP en una carpeta aparte, ejecuta `py -3.13 scripts/pack_model.py CARPETA_DATOS CARPETA_SALIDA`, cambia la etiqueta de la nueva versión y vuelve a compilar. El APK distribuido solo admite el archivo original verificado.

Las novedades se centran en Android. Las carpetas de escritorio, el servidor y la web precompilada se conservan como material de versiones anteriores. El historial está en `docs` y las pruebas anteriores del motor están en `pruebas40`.

