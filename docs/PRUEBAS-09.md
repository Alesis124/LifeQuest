# Verificaciones de LifeQuest 0.9 para Android

18 de diciembre de 2026 · ARM64 · compilación 41

| Comprobación | Resultado |
| --- | --- |
| Análisis de Flutter | Sin incidencias |
| Pruebas de Flutter | 45 de 45 superadas |
| Motor extraído del APK con los datos opcionales | 14 de 14 superadas en CPython 3.13 con ONNX Runtime de escritorio |
| Instalador de archivos | Aceptó los 20 archivos esperados y rechazó huella incorrecta, entrada inesperada y tamaño excesivo |
| Contenido del APK | Sin pesos, modelo semántico, índice léxico ni vocabulario del ZIP. Se verificaron también los paquetes internos de Chaquopy |
| Firma y empaquetado | Firma de prueba APK v2 válida, alineación verificada con zipalign y 94 bibliotecas nativas con alineación ELF mínima de 16 KiB |
| Android | Versión 0.9.0, nombre visible LifeQuest 0.9, mínimo API 24, objetivo API 36, arm64-v8a |

## Qué cubren las pruebas

- Notas con y sin título, lectura de notas anteriores, búsquedas sin tildes, listas con marcados ocultos, restauración de filas, dibujo y reproducción de una grabación simulada.
- Calendario de todo el día, hora de fin, protección de subtareas y experiencia, primera conexión, importación, vínculo de tarea, cambios en ambos sentidos, conflicto y desconexión.
- Instalación bajo demanda, acceso privado, comprobación de progreso, cancelación, reanudación, rechazo por falta de espacio e integridad, apertura y retirada del paquete.
- La suite de Flutter incluye combinaciones generadas de horarios y fechas. El motor conserva las siete pruebas de dictado largo de IA 40. Estos resultados no miden mejoras nuevas de comprensión.

## Prueba pendiente en un dispositivo real

La interfaz se ha ejecutado en el entorno de pruebas de Flutter. Las pruebas usan respuestas simuladas de Android para el calendario, micrófono, selector y red. La comprobación de integridad utiliza el archivo real. No se ha publicado una release en GitHub ni se ha probado una cuenta Google, una descarga privada real o los sensores del Pixel.

1. Abre LifeQuest 0.9 sin conexión. Comprueba que se pueden crear notas y tareas antes de instalar el modelo.
2. En Notas, graba unos segundos, reproduce el audio, adjunta una imagen, guarda y vuelve a abrir la aplicación. Marca una fila de la compra, búscala y despliega los marcados.
3. En Agenda, usa un calendario de prueba y una tarea puntual. Vincúlala y comprueba su aparición en Google Calendar. Cambia la hora allí y pulsa Actualizar en LifeQuest. Edita el título desde LifeQuest y revisa Google Calendar cuando Android termine de sincronizar.
4. Instala el ZIP original desde el asistente. Activa el modo avión y prueba una frase larga. Quita el modelo desde el menú y comprueba que las tareas se conservan.

## Archivos de esta compilación

| Archivo | Bytes | SHA-256 |
| --- | ---: | --- |
| LifeQuest-0.9-arm64.apk | 49 800 550 | `eea9b48ca3c3764d7b0e1b1a9bb9a8ea5bac4f21ef52d23092b1c4d91fa3258a` |
| LifeQuest-IA40-datos.zip | 98 442 271 | `6e26e17f50ee845e511b382109eecfe179f96200ecdd90d76b74dfca44d3628b` |

La compilación se realizó con Flutter 3.50.2 y Java 21. Gradle emitió avisos de compatibilidad futura con complementos que aún usan la configuración Kotlin anterior. Se han mantenido las dependencias de esta versión para la prueba.

