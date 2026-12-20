# LifeQuest 0.9.2 · Comprobaciones y prueba en el móvil

El paquete de prueba para Android ARM64 tiene su propio identificador es.alesis.lifequest.v09.pruebas092 y se llama **LifeQuest 0.9.2 Pruebas**. La instalación habitual conserva sus datos. Los eventos que envíes a una cuenta Google, incluso desde la app de pruebas, son reales. Para practicar sin sincronizar deja el destino **Este dispositivo**.

## Qué se comprobó

- El análisis de Flutter terminó sin incidencias. Pasaron 73 pruebas de Flutter y 24 del servidor. Se usaron Flutter 3.50.2, Dart 3.14.2 y la zona Europe/Madrid para las pruebas de la aplicación.
- Se comprobaron los umbrales de 2.000 niveles en cada curva, alrededor de cada cambio de nivel, en Dart y Python. La clasificación en línea conserva la validación del servidor y el límite de 1.000 XP válidos al día. Puede diferir de los XP del teléfono. Las temporadas archivadas conservan su resultado.
- Las pruebas usan dobles del canal nativo de Android para simular permisos, bloqueo, lectura de tarjetas, varias cuentas y creación de una cita. También se probaron la edición y eliminación de un evento local, la persistencia tras reiniciar y la búsqueda en el manual.
- La prueba de amigos del servidor usa una base SQLite temporal. Comprueba que se requieran aceptación y visibilidad, el cálculo de ambos niveles y que al eliminar a un amigo se retire el acceso.
- La compilación de pruebas Android ARM64 finalizó con Gradle en modo release y firma de prueba. Se verificaron la firma, la alineación, el manifiesto, la arquitectura y el contenido del APK. No incluye los pesos del modelo de IA.
- Las capturas son de las vistas de Flutter con datos de ejemplo. No se conectó un Pixel físico ni se utilizaron cuentas reales de Firebase o de Google durante las pruebas.

## Recorrido sugerido para el Pixel 9

1. **Perfil y ayuda.** Pulsa el engranaje, abre Manual de usuario y busca «camara galeria» sin tildes. Despliega la guía, gira el móvil y vuelve atrás. Comprueba que sigues en Ajustes.
2. **Datos y foto.** En Editar perfil escribe un nombre, guarda y vuelve al perfil. Toca Cambiar foto, cancela la galería y comprueba que la imagen anterior sigue ahí. Prueba también denegar y conceder el permiso de cámara.
3. **Bloqueo.** Con el bloqueo de pantalla de Android ya activo, establece una contraseña de apertura. Cierra por completo la app y vuelve a entrar. Comprueba el acceso y la recuperación con el bloqueo del teléfono. La app no se bloquea por el mero hecho de pasar a segundo plano.
4. **Tareas.** En Hoy pulsa + y crea una tarea solo con el nombre. Haz otra para mañana y una de lunes a viernes desde Más opciones. Completa la primera y comprueba la experiencia en Perfil. El nivel total se calcula con el historial. El pase solo suma la temporada actual.
5. **Agenda local.** Crea un evento con Este dispositivo, cambia su hora y fecha, cierra la aplicación y vuelve a abrirla. Confirma la marca del día y que la cita se deja editar y eliminar.
6. **Agenda de Google.** Conecta dos calendarios sincronizados por Android. En Nuevo evento revisa Guardar en y elige una cuenta con escritura. Si cancelas el permiso, el texto debe seguir en el formulario. Crea una cita de prueba y comprueba en Google Calendar que aparece en la cuenta elegida. Tócala desde LifeQuest, edita la hora en el calendario del sistema y vuelve a Agenda. Pulsa Actualizar si hace falta y elimina la cita de prueba en Google. Para escribir en una cuenta compartida, comprueba primero quién puede ver la cita.
7. **Amigos.** En dos móviles, comparte Mi tarjeta, copia el texto completo y usa Añadir amigo en el otro. Confirma la vista previa. Repite con una tarjeta más reciente tras subir de nivel y verifica que se actualiza sin duplicarse. El intercambio local es manual. Para solicitudes en línea hacen falta Firebase y la API configurados.
8. **Notas.** Crea una lista, marca dos elementos y vuelve atrás. Comprueba el contador, el guardado y la búsqueda. Cambia la apariencia desde Ajustes y revisa que se mantiene tras abrir la aplicación de nuevo.

## Repetir las pruebas

Desde la raíz del proyecto, con las dependencias disponibles, ejecuta en PowerShell lo siguiente.

~~~powershell
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
~~~

Con el entorno del servidor preparado según backend/requirements.txt, entra en backend y ejecuta lo siguiente.

~~~powershell
python -m unittest discover
~~~

No se han publicado cambios en GitHub ni desplegado cambios del servidor. El actualizador de Windows modifica los archivos del proyecto local y genera una copia de las versiones sustituidas.

