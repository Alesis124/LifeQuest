# LifeQuest 0.2 — desarrollo, no producción
Gratis, sin pagos ni anuncios. Flutter/Dart, Firebase Authentication y FastAPI/SQLite en Raspberry Pi. Se conserva la base 0.1. No contiene credenciales ni binarios.

## 1. Flutter y Firebase
Desde la carpeta del proyecto (PowerShell):

```powershell
flutter doctor -v
flutter create --platforms=android,web,windows,linux,ios,macos --org es.alesis --project-name lifequest .
flutter pub get
npm install -g firebase-tools
firebase login
dart pub global activate flutterfire_cli
flutterfire configure --project=TU_PROJECT_ID --platforms=android,web
```
Si Flutter no permite generar todas las plataformas desde tu SO, genera android,web,windows primero. No uses --overwrite. Si flutterfire no está en PATH usa `dart pub global run flutterfire_cli:flutterfire configure --project=TU_PROJECT_ID --platforms=android,web`.
En Firebase Console crea proyecto, Authentication > Sign-in method > activa Email/Password y Google (correo de soporte). No es necesario Firestore. Para Android, en `android` ejecuta `./gradlew signingReport` (Windows ` .\gradlew signingReport`) y añade SHA-1/SHA-256 de debug y posteriormente release en configuración de la app Android. Vuelve a ejecutar flutterfire configure después de activar Google. `lib/firebase_options.dart` es un marcador que debe sustituirse con FlutterFire. Añade el dominio web real a Authentication > Settings > Authorized domains. Verifica el applicationId generado (previsto es.alesis.lifequest). No subas claves privadas.

## 2. Raspberry Pi
Copia backend, compose, .env.example. Copia .env.example a .env y rellena FIREBASE_PROJECT_ID. En Firebase > Project settings > Service accounts, genera clave de cuenta de servicio y guárdala exclusivamente en `secrets/firebase.json` en el servidor (permisos restringidos, legible por el usuario del contenedor 10001). No enviar por chat. `docker network inspect media`, `docker compose up -d --build`, `curl http://127.0.0.1:8098/health`. Configura proxy TLS hacia lifequest-api:8000 por red media. Si web y API comparten dominio, enruta las rutas de API al backend o usa un subdominio API independiente y configura CORS_ORIGINS. No exponer sin TLS ni controles de abuso. Ejemplo: `https://api-lifequest.alesis.es`.

## 3. Ejecutar y probar
```powershell
flutter analyze
flutter test
flutter run -d chrome --dart-define=API_URL=https://api-lifequest.alesis.es
flutter devices
flutter run -d ID_ANDROID --dart-define=API_URL=https://api-lifequest.alesis.es
```
Google Sign-In usa google_sign_in 6.x en Android/iOS y popup Firebase en web. Windows: correo/contraseña cuando se configure su app Firebase; Google mediante web. Linux nativo no soportado por este adaptador FlutterFire: utilizar web hasta implementar un adaptador alternativo. iOS/macOS no configurados ni compilados. Firebase email/Google necesitan Internet para primer login. Datos locales segregados por UID. La sesión persiste según Firebase. Las cuentas antiguas de API 0.1 no migran automáticamente.

## Implementado en fuente
- Registro/login email, Google, recuperación y cierre de sesión; envío de verificación email (no se exige aún).
- API valida ID token mediante Firebase Admin y utiliza UID, sin contraseñas propias. Solicitudes/aceptación/eliminación de amigos, alias único, código de amistad, visibilidad opt-in y rankings por XP del día, semana, mes y temporada. Sin títulos de tareas en API social.
- Sincronización de instantáneas privadas con revisión optimista: conflictos se conservan localmente y se muestran; no hay fusión automática ni UI de resolución. El almacenamiento local SharedPreferences y SQLite servidor NO están cifrados de extremo a extremo. No usar datos sensibles reales todavía.
- Base anterior: misiones, subtareas, filtros días/meses, intervalos, agenda, notas, aplazamiento básico, XP, niveles, rachas, pase gratuito, SVG de escudos y llama, colección, marco básico. Compartir progreso textual, temporizador en primer plano, bloqueo de completado futuro y requisitos de subtareas.

## Limitaciones y pendientes reales
No se ha compilado Flutter (SDK ausente). Validar dependencias y plataformas en equipo real. Notificaciones locales/push, widgets nativos y reordenables, Google Calendar OAuth, múltiples reglas por rutina y excepciones, historial inmutable, monedas resistentes a cambios, cierre automático de temporada, catálogo avanzado de marcos/banners, bloqueo de usuarios, QR, rachas sociales, traducciones, resolución de conflictos, persistencia Drift, PostgreSQL, pruebas de plegables y accesibilidad siguen pendientes. Rankings se calculan a partir de instantáneas aportadas por cliente, con límite 1000 XP/día y valores permitidos, no son antifraude robusto. Rachas locales se recalculan con las reglas actuales y no son históricamente inmutables. Temporizador no es servicio de fondo. No confiar en esta versión como recordatorio médico. Añadir limitación de peticiones, backups, cifrado, política de privacidad y pruebas antes de publicar. Iconos de interfaz Material vectoriales, no todos SVG; escudos y llama SVG. Sin integración real de Calendar ni notificaciones todavía.

## Actualización 0.3 (prevalece sobre el estado anterior)
- Dashboard con widgets activables, reordenables y persistentes por cuenta.
- QR de amistad y copia del código; catálogo de marcos basado en insignias reclamadas.
- Programación local de avisos de misiones y resumen a las 22:30, ventana de siete días, zona Europe/Madrid, horarios aproximados; activación desde Perfil. No son avisos médicos fiables. Para Android, antes de compilar, seguir la configuración de manifiesto, desugaring y receptores del plugin https://pub.dev/packages/flutter_local_notifications/versions/18.0.1 ; en iOS configurar permisos y probar en el futuro. No hay push remoto ni acciones en notificaciones. El calendario de avisos se regenera al abrir y modificar datos; no garantiza renovación sin abrir la aplicación.
- No se ha ejecutado Flutter ni verificado el comportamiento en dispositivos. Continúan pendientes Google Calendar, widgets externos, resolución de conflictos, cierre histórico de temporada, otras funciones descritas en limitaciones. No se debe considerar una versión final.

## v0.4: integraciones y archivo
- Clasificación: el backend ya limita a amistades aceptadas con visibilidad activada y al propio usuario; no hay clasificación global. La interfaz se titula Clasificación.
- Google Calendar: consulta del calendario principal con permiso de solo lectura y autorización explícita; Android/iOS/macOS y web. Habilitar Calendar API y configurar OAuth; no almacena tokens ni eventos. No incluye sincronización bidireccional ni selección de varios calendarios.
- Push: `PUSH_ENABLED=true` en .env, credenciales Firebase Admin y Cloud Messaging configurado. Activar en perfil. El servidor revisa cada 30 segundos el estado sincronizado y envía avisos genéricos, con registro por dispositivo. No activar recordatorios locales y push simultáneamente si se quieren evitar duplicados. Push web y botones de completar/posponer desde notificación no implementados; iOS requiere APNs y pruebas futuras.
- Widget Android: tras generar el proyecto Flutter con paquete es.alesis.lifequest, copiar `native/android/app/src/main/` a `android/app/src/main/` y añadir el receiver del snippet dentro de application. Widget de consulta y acceso a la app, no permite completar desde el launcher ni actualización autónoma a medianoche. iOS WidgetKit pendiente.
- Temporadas: archivo automático en SQLite por worker del backend, desde diciembre 2026, fin exclusivo. Guarda XP, nivel y rango por usuario; consulta privada desde perfil. No archiva posiciones de amigos ni concede cosméticos finales automáticamente. Los cambios offline que lleguen después del cierre no recalculan el archivo.
- Modelo ER: docs/ER.svg (vectorial), docs/ER.png, docs/ER.dot (editable Graphviz). Las tareas y progreso siguen en JSON; el diagrama distingue las relaciones lógicas de las tablas reales. No representa una migración a un esquema normalizado.
- Sincronización sigue usando revisiones optimistas; conflictos requieren resolución manual. No es un motor de fusión offline completo.
- No se ha compilado Flutter ni ejecutado Firebase/Google/Android; se necesita SDK y configuración real.

## v0.6 — estado vigente (prevalece sobre las secciones anteriores)
- Avatar personal Base64 en tabla SQLite `avatars`, separado de los datos de progreso. Selección de galería, recorte cuadrado automático y compresión; servidor valida y convierte a WebP de 512×512, elimina metadatos y permite eliminar foto. Solo propietario y amigos aceptados pueden consultar la imagen. Se consulta al abrir perfil o clasificación; no hay caché persistente ni cámara ni recorte manual todavía.
- Incluye los cambios acumulados de la base v0.5: fusión de cambios independientes con revisiones; conflictos concurrentes incompatibles siguen requiriendo resolución; selección de calendarios Google y creación/edición de eventos con permisos explícitos (no sincronización automática ni edición de eventos de día completo); archivo de posiciones entre amigos y registro de premios de cierre. No se ha comprobado que todas las recompensas archivadas sean equipables.
- Diagrama ER actualizado: avatars, snapshots y season_awards.
- Verificación local: `cd backend && python -m unittest discover -v` (12 pruebas superadas: imágenes, privacidad, fusión, temporadas); `python -m compileall -q .` correcto. Instalar requirements.txt para ejecutar la API completa. Firebase Admin y Flutter SDK ausentes del entorno de verificación; no se han probado endpoints HTTP autenticados, compilación Flutter, FCM, Google Calendar real o widgets nativos.
- Siguen pendientes: widget externo interactivo y iOS, push web y acciones push, fusión de conflictos arbitrarios, integración Calendar automática, entrega/equipamiento completo de cosméticos, seguridad de producción y pruebas reales. No usar como recordatorio médico fiable. Base64 no es cifrado.
- Para añadir cámara o permisos iOS en el futuro, configurar Info.plist según image_picker. Android/web se verificarán tras generar plataformas. No contiene credenciales.
