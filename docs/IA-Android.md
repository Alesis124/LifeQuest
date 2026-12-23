# Actualizar la IA en Android

## Primer uso de LifeQuest 1.0

Para recibir paquetes de lenguaje, instala esta versión de la app sobre la que tienes con la misma firma. No hace falta desinstalar. La IA 41 del teléfono solo conocía las revisiones del modelo. Subir código a la rama de la aplicación nunca instaló una versión nueva del motor en el móvil.

1. Abre el icono de destellos. Si tienes el modelo, entra en **⋮ → Gestionar modelo**. También se busca una actualización al abrir el asistente con conexión.
2. Pulsa **Buscar actualizaciones**. Comprueba el tamaño y el número de la versión antes de elegir **Descargar IA** o **Actualizar IA**.
3. En **⋮ → Mis expresiones → Incluidas**, busca «ponerme las pilas con mates». Prueba a pedir «Mañana quiero ponerme las pilas con mates a las 18:00». Revisa el borrador antes de guardar. Puedes repetir la prueba en modo avión.

| Situación | Descarga inicial de la IA 44 |
| --- | ---: |
| Ya se instaló el modelo v1 | 194.450 bytes |
| Instalación sin modelo ni lenguaje | 98.636.721 bytes |

El APK lleva el motor y la interfaz. El modelo, el diccionario y el catálogo de expresiones son opcionales. Se conservan en el almacenamiento privado de la app. El modelo base funciona por sí solo con menos expresiones. El lenguaje se comparte entre los perfiles del dispositivo. El historial y el diccionario personal pertenecen a cada perfil.

## Sin conexión o al cambiar de móvil

En el gestor puedes importar el ZIP v1 original y después **Importar IA 44 desde un JSON** con el archivo compacto `LifeQuest-IA44.json` del parche. Se comprueba su huella exacta. Los archivos de código fuente, el ZIP del parche y el archivo de edición `ia/lenguaje.json` no sirven para la importación. Para recibir versiones siguientes utiliza el gestor con conexión. Si falla la descarga del lenguaje, se conserva la última versión instalada válida. Si quitas el modelo, también se elimina el paquete de lenguaje. Las expresiones personales y los mensajes se conservan.

## Cómo publicar

El catálogo público de [LifeQuest-IA](https://github.com/Alesis124/LifeQuest-IA) distribuye dos familias de datos compatibles.

- **Lenguaje**. Al subir cambios a `ia/lenguaje.json` en la rama `master` de LifeQuest-IA, el flujo valida el archivo y publica un JSON compacto con una etiqueta `ia-lenguaje-vN`. La revisión inicial es 44. Para una revisión nueva basta con cambiar el contenido y esperar a que finalice el flujo.
- **Modelo**. El ZIP de referencia conserva la etiqueta `ia40-datos-v1` y la huella de la descarga original. Si cambia el contenido compatible con el motor 41, sigue las instrucciones de LifeQuest-IA para publicar `ia41-datos-vN` con su índice. No cambies la v1. La app comprueba tamaño, SHA-256 y lista de archivos. Restringe los permisos de publicación a los responsables de los datos.

Si el repositorio nuevo aún está vacío, el instalador público puede recuperar el ZIP v1 de la publicación antigua en [LifeQuest](https://github.com/Alesis124/LifeQuest/releases/tag/ia40-datos-v1). Conserva esa publicación para las instalaciones anteriores. El teléfono no descarga código para ejecutar. Los cambios de algoritmo, interfaz o formato incompatible requieren actualizar la aplicación.

## Comprobar el instalador de Android

Desde LifeQuest 0.9.14 el archivo `DataInstaller.java` se compila desde `android/app/src/main/java/es/alesis/lifequest/`. Si se coloca junto a los archivos Kotlin, la compilación puede terminar aunque falten las clases Java en el APK. El síntoma es un error al consultar el estado local y un cierre al buscar actualizaciones.

Después de generar un APK puedes comprobarlo sin instalarlo. Desde la raíz del proyecto, ajusta la ruta al archivo que quieras revisar.

~~~powershell
py -3 .\scripts\check_installer_dex.py .\build\app\outputs\flutter-apk\app-debug.apk
~~~

El comprobador verifica las definiciones de clase del instalador en los DEX. También se ejecuta en `scripts/test_apk.py`. Si falta una clase, detén la ejecución y vuelve a generar la aplicación con el código corregido. Una recarga en caliente de Flutter conserva el código Android anterior.
