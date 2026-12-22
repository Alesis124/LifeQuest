# Instalación y actualizaciones de la IA en Android

## Qué verá quien use LifeQuest

El botón de destellos consulta el móvil y las publicaciones estables del repositorio de manera independiente. El chat se abre en cuanto hay una instalación local, incluso en modo avión. La consulta a GitHub solo pide información de publicaciones y archivos. Las conversaciones se procesan en el dispositivo.

- **Descargar IA** aparece cuando falta la IA y se encuentra una publicación compatible. El móvil indica el tamaño antes de descargar.
- **Actualizar IA** aparece en el chat cuando existe una revisión superior de los datos. Pulsa el aviso para revisar la nueva versión y confirma la descarga en el gestor.
- **⋮ → Gestionar modelo → Buscar actualizaciones** repite la búsqueda. Si hay una edición que requiere otro motor, el gestor lo indica.
- **Instalar desde un ZIP** permite elegir el paquete original desde el selector de archivos de Android. No hace falta descomprimirlo. Para importar una revisión posterior primero hay que consultar su índice en GitHub. Si ya hay otra oferta disponible, puedes elegir **Importar el paquete inicial v1** antes de la primera instalación.
- Si se corta una descarga, vuelve al gestor y pulsa **Reanudar descarga**. Si GitHub devuelve el contenido completo, se reinicia la transferencia. La instalación anterior sigue disponible si la descarga falla.
- **Quitar modelo** elimina los datos del asistente de este dispositivo. Las tareas, las notas y el historial de la conversación se conservan.

El asistente IA 43 se actualiza junto con la aplicación. Mantiene el formato de datos del motor 41 y aprovecha la descarga anterior. Consulta [Mis expresiones](IA-Expresiones.md) para enseñarle tu vocabulario. La primera revisión de datos conserva el nombre histórico **LifeQuest-IA40-datos.zip**. Pesa 98.442.271 bytes y tras instalarse ocupa 155.894.140 bytes. Reserva 263 MB libres para hacer la instalación, aparte del archivo que hayas guardado manualmente en Descargas. Las revisiones siguientes pueden tener otros tamaños.

## Publicar una vez el paquete inicial

La actualización del proyecto ocurre en tu ordenador. Publicar en GitHub es una operación independiente que deja disponible el paquete a las personas con acceso al repositorio.

1. Descarga el archivo original **LifeQuest-IA40-datos.zip** en Descargas de Windows. Conserva el nombre y la compresión.
2. En la raíz del proyecto actualizado, con GitHub CLI y una cuenta con permisos para publicar, ejecuta las líneas siguientes. Si ya tienes la sesión iniciada puedes omitir la primera.

~~~powershell
gh auth login
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\scripts\publicar-modelo.ps1
~~~

El script comprueba la huella del ZIP y las de sus 20 entradas. Puedes añadir el parámetro `-WhatIf` para verificar sin publicar. La etiqueta de la primera publicación es `ia40-datos-v1`. No se reemplaza ninguna publicación existente.

También puedes usar [Nueva publicación de GitHub](https://github.com/Alesis124/LifeQuest/releases/new). Crea la etiqueta `ia40-datos-v1`, utiliza el título **LifeQuest IA 41 · Datos v1**, adjunta el archivo original **LifeQuest-IA40-datos.zip** y publica como versión estable. No marques la opción de versión preliminar. Comprueba en el móvil con **Buscar actualizaciones**.

El origen predeterminado es `Alesis124/LifeQuest`. Si el proyecto es privado, un colaborador puede usar **Acceso privado** con un token de lectura temporal. Para distribuir a todos sin compartir credenciales, publica los datos en un repositorio público y configura ese mismo destino al compilar con `--dart-define=MODEL_REPO=propietario/repositorio`.

## Publicar una actualización de datos

La IA 43 puede recibir pesos, vocabulario, diccionario e índices compatibles mediante GitHub Releases. Los cambios en el código Python, Kotlin o Dart y los cambios de formato requieren una nueva aplicación. Los archivos automáticos de código fuente de GitHub no contienen el modelo.

Para la primera actualización real prepara en una carpeta los 20 archivos de datos con los mismos nombres que la v1, las dimensiones y los formatos compatibles y las licencias correspondientes. Prueba los nuevos datos con el motor 41 antes de publicarlos. Desde la raíz del proyecto, con Python 3 y GitHub CLI, puedes usar lo siguiente. Elige otra carpeta de salida y sustituye el 2 por el número siguiente en cada nueva revisión.

~~~powershell
$origen = "$env:USERPROFILE\Downloads\datos-ia"
$salida = "$env:USERPROFILE\Downloads\ia-v2"
py -3 .\scripts\pack_model.py $origen $salida --revision 2
if ($LASTEXITCODE -ne 0) { throw "No se pudo crear el paquete." }
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\scripts\publicar-modelo.ps1 -Revision 2 -Archivo "$salida\LifeQuest-IA41-datos-v2.zip"
~~~

Esto crea la publicación `ia41-datos-v2` con dos adjuntos, **LifeQuest-IA41-datos-v2.zip** y **paquete.json**. El ZIP debe ocupar menos de 100.000.000 bytes. El índice contiene el número de revisión, el motor, el formato, los tamaños y las huellas SHA-256. Conserva el paquete base y su índice originales sin modificarlos.

LifeQuest confía en las publicaciones del repositorio seleccionado a través de HTTPS. Restringe los permisos para publicar a quienes mantengan el modelo. La app solo acepta los 20 nombres de datos permitidos. Valida el ZIP y cada archivo antes de intercambiar las carpetas. El mecanismo comprueba la integridad de los datos. La calidad y la compatibilidad de los pesos con el motor deben probarse antes de publicar.

## Comprobar el instalador de Android

Desde LifeQuest 0.9.14 el archivo `DataInstaller.java` se compila desde `android/app/src/main/java/es/alesis/lifequest/`. Si se coloca junto a los archivos Kotlin, la compilación puede terminar aunque falten las clases Java en el APK. El síntoma es un error al consultar el estado local y un cierre al buscar actualizaciones.

Después de generar un APK puedes comprobarlo sin instalarlo. Desde la raíz del proyecto, ajusta la ruta al archivo que quieras revisar.

~~~powershell
py -3 .\scripts\check_installer_dex.py .\build\app\outputs\flutter-apk\app-debug.apk
~~~

El comprobador verifica las definiciones de clase del instalador en los DEX. También se ejecuta en `scripts/test_apk.py`. Si falta una clase, detén la ejecución y vuelve a generar la aplicación con el código corregido. Una recarga en caliente de Flutter conserva el código Android anterior.
