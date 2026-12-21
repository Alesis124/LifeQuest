# LifeQuest 0.9.4 · Validación en Android y servidor

## Qué se ha probado

Flutter se ha analizado y probado en Linux. Hay 95 pruebas de Flutter y 29 de Python. La integración usa el emulador de Firebase Authentication, la API FastAPI con su verificador de identidad y una base SQLite temporal. Se ejercitaron dos sesiones de una cuenta, otra cuenta independiente, alta por correo, inicio de sesión, solicitudes de amistad por código, tareas únicas y periódicas, subtareas, completar, deshacer y dos cambios concurrentes. El emulador usa cuentas ficticias. Los ensayos no crean cuentas reales ni modifican la base de producción.

La comprobación en el Pixel, los permisos del lanzador, el inicio con Google y la recepción física de notificaciones requieren una instalación y los proveedores de la cuenta configurados. Ejecuta las pruebas con datos de ejemplo antes de trasladar tus datos.

## Prueba de dos móviles

1. Instala la app con la misma firma si ya existe el paquete. El icono debe llamarse **LifeQuest**. Android muestra la versión **0.9.4**. El código de compilación es **45**.
2. Registra una cuenta de prueba y elige un nombre de usuario. Para probar la migración, hazla antes de crear tareas. **Perfil → Ajustes → Tus datos** ofrece importar solo si la cuenta está vacía y se ha podido consultar el servidor.
3. En el dispositivo A crea una tarea de hoy y un hábito diario con dos subtareas. Marca una casilla. Espera al estado **Sincronizado**. En el dispositivo B entra en la misma cuenta y comprueba los títulos y la casilla.
4. Completa ambas tareas en B. Vuelve a A y comprueba el historial, los puntos y la llama. Desmarca una en A y sincroniza B. Comprueba que se recupera como pendiente y que se descuentan los puntos una sola vez. **Sincronizar ahora** permite solicitar la lectura inmediatamente.
5. Marca distintas subtareas en ambos móviles sin conexión y reconecta uno después del otro. El servidor actualizado combina cambios compatibles y devuelve conflicto si no puede hacerlo de forma segura. Revisa los avisos antes de cerrar sesión. Una tarea editada sin conexión necesita volver a sincronizarse con esa cuenta.
6. Cierra sesión. Los widgets deben dejar de mostrar el contenido. Entra en otra cuenta de prueba y comprueba que no carga las tareas de la primera.

Mientras LifeQuest está abierta la sincronización se solicita al editar, al volver a primer plano y aproximadamente cada minuto. El servidor valida el token de autenticación y obtiene el UID de ese token. La API lee y escribe el estado de cada usuario en /state. Cada revisión incluye tareas y fechas de finalización. Las cuentas guardan los textos de notas y su estructura. Los adjuntos de notas permanecen en la instalación que los creó. Las preferencias de interfaz, avisos y calendarios locales son por dispositivo.

## Pantalla y widgets

- Abre **Perfil → Ajustes → Widgets**. Toca cada nombre para ver la vista previa y el botón de añadir para solicitar su colocación en Android. Comprueba cada vista con títulos ocultos y visibles. El selector de Android también permite añadirlos.
- Racha ocupa 2 × 1 celdas de referencia. Se enciende al cumplir el objetivo de hoy. Si todavía falta una tarea obligatoria la llama queda apagada aunque se conserve el contador anterior. Comprueba el cambio de color en 51, 151, 365, 730 y 1000 días.
- Tareas pendientes usa el círculo con rayo y muestra el número pendiente. Al terminar aparece la marca de verificación y **Estás al día**. Comprueba el escudo del pase y los destinos táctiles en **Racha y pase** y **Resumen del día**. La lista de notas da prioridad a las fijadas.
- La app calcula hoy y los siete días siguientes para el escritorio. El lanzador puede retrasar la actualización de medianoche. Si el período almacenado se agota, se solicita abrir la app. Después de editar o sincronizar se envía la vista nueva al sistema.
- Completa las tareas de Hoy y prueba **Reducir movimiento** en **Interfaz**. En el manual pulsa el botón de cada guía. Entrar en un editor no debe crear nada por sí solo.
- Selecciona año y mes en Agenda. Prueba cancelar en el segundo paso y pasar del 31 de enero a febrero de un año bisiesto. Comprueba que se conserva la fecha si cancelas.
- Prueba los recordatorios desde **Ajustes → Notificaciones**. Permite los avisos, envía una prueba y programa una tarea para dentro de cinco minutos. Verifica los permisos de alarma si usas la hora exacta.

## Servidor existente

El cliente Android usa el proyecto **lifequest-alesis** para autenticarse y https://lifequest.alesis.es para la API. Comprueba en la consola de Firebase los métodos de acceso y la huella de la firma Android de **es.alesis.lifequest**. Revisa que el contenedor use el mismo FIREBASE_PROJECT_ID. La credencial de servicio se monta únicamente en el servidor. No actives el emulador en producción. No hace falta provisionar Firestore ni publicar secretos en GitHub.

La API conserva el contrato de lectura y escritura con revisiones. El campo opcional only_empty protege la importación incluso si se añade una tarea entre la comprobación y el envío. El servidor actualizado comprueba ese campo dentro de la transacción. Si el servidor anterior lo ignora, la comprobación previa del cliente por sí sola no cubre esa carrera. Para la migración deja la cuenta de destino sin actividad en los demás móviles.

El código nuevo para el servicio se encuentra en **backend/main.py** y **backend/merge.py** respecto a la versión 0.9.3. Si el servidor era anterior comprueba también el resto del directorio backend y su Dockerfile. Las notificaciones se programan en Android. La nueva API no envía notificaciones mediante Firebase. Se conserva la retirada de tokens de ediciones anteriores.

Antes de reemplazar el servicio, conserva el proyecto Compose, su directorio y nombre, las variables, los secretos y el volumen que ya contiene la base. Comprueba el nombre del servicio con el primer comando y realiza una copia consistente de SQLite. El ejemplo presupone el Compose incluido y una API ya en ejecución. La copia se crea con la API de respaldo de SQLite y el comando de copia escribe en un directorio nuevo en el equipo del servidor.

~~~bash
set -eu
docker compose config --services
backup=$(mktemp -d "$HOME/lifequest-copia.XXXXXXXX")
docker compose exec -T lifequest-api python - <<'PY'
import os, sqlite3
from pathlib import Path
src = Path(os.environ.get("DB_PATH", "/data/lifequest.db"))
assert src.is_file() and src.stat().st_size
with sqlite3.connect(src.as_uri() + "?mode=ro", uri=True) as db, sqlite3.connect("/tmp/lq-before-094.db") as dst:
    db.backup(dst)
    assert dst.execute("PRAGMA integrity_check").fetchone()[0] == "ok"
    print("Cuentas en la copia", dst.execute("SELECT COUNT(*) FROM profiles").fetchone()[0])
PY
docker compose cp lifequest-api:/tmp/lq-before-094.db "$backup/lifequest.db"
test -s "$backup/lifequest.db"
echo "$backup"
~~~

Después de verificar el respaldo y comparar la versión desplegada con el código nuevo, actualiza los archivos de la API en el proyecto existente y reconstruye su servicio. Los siguientes comandos se ejecutan solo en el servidor que usa ese Compose. Evita crear otro volumen por error. No ejecutes down -v. Conserva el código previo para poder volver a la imagen anterior.

~~~bash
docker compose up -d --no-deps --build lifequest-api
docker compose ps lifequest-api
curl -fsS https://lifequest.alesis.es/health
~~~

Verifica el inicio de sesión y las tareas en dos dispositivos. La respuesta de salud por sí sola no verifica la autenticación.

## Repetir las pruebas aisladas

En la raíz Flutter usa flutter pub get, flutter analyze y flutter test. En una terminal separada, crea un entorno de Python con las dependencias de backend/requirements.txt y httpx. Entra en backend y ejecuta python -m unittest discover. Para el ensayo de la API con la CLI de Firebase instalada, usa un directorio temporal de desarrollo y el emulador de Auth en 127.0.0.1, puerto 9099. Desde backend con el entorno Python activo, en Bash puedes usar lo siguiente.

~~~bash
set -eu
suite="$PWD/check_auth_emulator.py"
base=$(mktemp -d)
cd "$base"
printf '%s\n' '{"emulators":{"auth":{"host":"127.0.0.1","port":9099},"ui":{"enabled":false}}}' > firebase.json
export FIREBASE_PROJECT_ID=demo-lifequest
firebase emulators:exec --project demo-lifequest --only auth "python \"$suite\""
~~~
