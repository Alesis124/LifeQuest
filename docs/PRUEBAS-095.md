# LifeQuest 0.9.5 · Pruebas y actualización

## Dos APK para Android ARM64

La **demo** se instala como **LifeQuest Demo** con el identificador es.alesis.lifequest.vista095. Funciona con datos de ejemplo en memoria. Puedes completar las dos tareas pendientes, comparar los cuatro periodos, mostrar u ocultar los rivales y abrir el perfil de ejemplo. Las solicitudes se simulan y los cambios se pierden al reiniciar. El QR de ejemplo no representa a una cuenta real. El paquete de demostración se construye sin permiso de Internet. Puede solicitar la cámara al fotografiar un QR.

La **app completa** se instala como **LifeQuest** con el identificador es.alesis.lifequest y la versión Android 0.9.5 (46). Usa tu servidor y Firebase Authentication. La firma de pruebas de esta entrega es distinta de la de la 0.9.4. Android exige una firma compatible para actualizar la misma aplicación. Si tienes instalada la 0.9.4 de pruebas, mantenla mientras revisas las copias y usa la demo para probar el diseño. Puedes instalar la app completa en otro dispositivo ARM64 libre de esa instalación.

1. Abre **Perfil → Ajustes → Tus datos → Sincronizar ahora** en tu cuenta. Verifica **Sincronizado**. Si puedes, confirma las tareas y sus fechas en otro dispositivo.
2. Pulsa **Copiar datos** y guarda el contenido en un archivo privado. Si tienes un perfil local, guarda su copia por separado. La copia de texto no conserva los adjuntos. Las fotos y audios de las notas, la agenda y las amistades locales requieren conservar los originales. Evita desinstalar si dependes de algún dato que solo esté en ese móvil.
3. En [LifeQuest Android en Firebase](https://console.firebase.google.com/project/lifequest-alesis/settings/general/android:es.alesis.lifequest) conserva las huellas existentes y, si usas el nuevo APK completo, añade su SHA-1 si falta.

~~~
8F:A3:33:3F:91:DE:7A:96:E9:4D:FE:4A:B0:C2:97:B5:A1:B3:8C:E3
~~~

4. Si compilas en tu PC, necesitas la huella de tu propio certificado. En el móvil puedes comprobar la firma desde **¿Problemas con Google?** antes de iniciar sesión. La utilidad scripts/Acceso-Google.ps1 también admite los parámetros -Origen PC, -Origen Pixel, -Origen APK094 y -Origen APK095. Para futuras versiones utiliza una firma estable propia. Consulta [las indicaciones de Android sobre firmas](https://developer.android.com/studio/publish/app-signing) y [la configuración de Google en Firebase](https://firebase.google.com/docs/auth/android/google-signin).

## Qué revisar

- Prueba **Reducir movimiento** en Interfaz y completa una tarea. Cambia de mes en Agenda y fija una nota.
- En **Perfil**, verifica que las temporadas y las insignias solo aparezcan si hay datos. Los apartados son independientes. No se crean premios de ejemplo.
- En **Ranking**, cambia rápidamente de periodo. Solo debe quedar el último periodo elegido, incluso si una respuesta anterior tarda más. Dos personas con los mismos XP comparten el puesto. Solo se incluyen amigos aceptados que hayan autorizado compartir. Tu propio resultado está disponible aunque no lo compartas.
- Abre **Mi código** desde Ranking y Perfil. Verifica que QR y portapapeles contengan los mismos 12 caracteres sin separadores. El campo admite los tres grupos de cuatro o la cadena completa. Leer un QR de cuenta requiere revisar y pulsar **Enviar solicitud**. Prueba con otra cuenta, acepta en Perfil, habilita la visibilidad y comprueba la clasificación. Luego desactívala y actualiza desde la otra cuenta.
- La tarjeta local firmada y las amistades de cuenta siguen siendo independientes. En local puedes intercambiar tarjetas por QR o por la misma red Wi-Fi.

## Compatibilidad del servidor

Para las cuentas antiguas con código hexadecimal de diez caracteres, la aplicación añade el prefijo L0, con un cero. El formato de 12 se comparte por QR y se copia sin espacios. Al enviar la invitación, la app convierte ese formato al identificador de 10 que ya reconoce la API anterior. Los códigos de 12 ya asignados por el generador actual permanecen iguales. La app también acepta los diez caracteres históricos. Para compartir con un cliente anterior a 0.9.5 y un servidor antiguo, usa el @usuario o el código antiguo.

El código de backend/main.py incluido registra el alias al migrar, conserva la relación con el usuario y evita reasignar un código ambiguo. Si el servicio está en una versión más antigua, revisa toda la carpeta backend. Para hacer una copia coherente de SQLite y desplegar conservando el volumen sigue la sección **Servidor existente** de [la guía anterior](PRUEBAS-094.md). El actualizador de Windows no modifica el servicio de producción, ni Firebase, ni el móvil.

## Repetir las pruebas

Desde el proyecto Flutter ejecuta los comandos habituales de análisis, pruebas y compilación.

~~~powershell
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --release --target-platform android-arm64
~~~

Si quieres compilar la demo, genera primero el APK completo y guárdalo fuera de build. La demo también escribe app-release.apk en la carpeta de Gradle. Ejecuta el comando con el script de inicialización para separar el identificador y el manifiesto.

~~~powershell
Push-Location .\android
try {
    .\gradlew.bat -I ..\scripts\demo095.gradle "-Ptarget=lib/preview.dart" "-Ptarget-platform=android-arm64" :app:assembleRelease
} finally {
    Pop-Location
}
~~~

En backend, con las dependencias de requirements.txt y httpx instaladas, ejecuta python -m unittest discover. El script check_auth_emulator.py usa Firebase Authentication en 127.0.0.1:9099 y exige FIREBASE_PROJECT_ID=demo-lifequest. Ejecútalo en un emulador nuevo. Se prueban dos sesiones de una cuenta, otra cuenta independiente, códigos heredados, invitaciones, cuatro periodos de la clasificación, privacidad y cambios concurrentes. Usa una base SQLite temporal. Este ensayo no comprueba el proveedor real de Google en el Pixel.
