# LifeQuest 0.9.6 · Android ARM64

La compilación 47 mantiene el identificador de la app completa, es.alesis.lifequest, y el certificado del APK 0.9.5 de esta entrega. Ábrela encima de esa versión desde el instalador de Android. Si tienes el APK de pruebas 0.9.4, una compilación del PC o un aviso de firma incompatible, conserva la instalación y comprueba su certificado antes de cambiar nada. La opción **Copiar datos** guarda los datos principales, pero deja fuera adjuntos, citas y amistades locales. No desinstales una versión que tenga datos que solo están en el teléfono.

**LifeQuest Demo** se instala por separado con el mismo identificador que la demo anterior. Prueba **Caminar** y después **Leer** para ver las animaciones sin entrar en tu cuenta. Sus datos son de ejemplo y se restablecen al reiniciar. La demo incluye Hoy, Ranking y Perfil.

## Qué probar en la app completa

1. Crea dos tareas obligatorias y una opcional para hoy. Al marcar la primera obligatoria debe aparecer la experiencia ganada y un aviso de que solo falta una. El contador de la racha todavía no sube.
2. Marca la última obligatoria. Se enciende la llama, aparece el número de días y se marca el día en la semana. La llama oscila suavemente a intervalos. Si desmarcas la tarea, la racha y la experiencia vuelven a su valor anterior.
3. Completa la opcional o una tarea anterior en Agenda. Comprueba los XP. La app solo celebra el encendido al alcanzar los objetivos obligatorios de hoy. Los días libres mantienen el cálculo anterior.
4. Navega entre Hoy, Agenda, Notas y Pase. El botón Atrás regresa a la sección anterior sin volver a mostrar premios. Cambia de día y de mes en Agenda. En Notas, fija una nota y marca un elemento de una lista. En Pase, reclama una insignia disponible.
5. En **Perfil → Ajustes → Interfaz**, activa **Reducir movimiento**. La app mantiene las confirmaciones y muestra la llama estática. Se respeta también la preferencia del sistema.
6. Si usas tu cuenta, ve a **Perfil → Ajustes → Tus datos → Sincronizar ahora**. La sincronización automática permanece activa sin un botón en la cabecera. Los avisos de error y la opción de reintentar siguen disponibles. Si tienes otro dispositivo, verifica con la misma cuenta que aparecen las tareas y sus fechas.

![Hoy con una racha activa](../assets/help/hoy.png)

## Proyecto de Windows

Consulta LEEME-WINDOWS.txt en la raíz del ZIP. El actualizador guarda los archivos previos en Documents\LifeQuest-copias. No modifica la firma de tu PC ni despliega servicios. La actualización desde 0.9.5 no requiere cambios en el servidor ni migraciones de datos.

Ejecuta la prueba específica desde la carpeta que contiene pubspec.yaml.

~~~powershell
flutter test test/motion096_test.dart
~~~

El APK del PC puede usar otro certificado. Para consultar la huella de esta entrega de pruebas, usa el script incluido.

~~~powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\scripts\Acceso-Google.ps1 -Origen APK096
~~~
