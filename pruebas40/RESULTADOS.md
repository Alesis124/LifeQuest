# Validación de LifeQuest IA 40

18 de diciembre de 2026 · Flutter 0.8.0+40 · Android ARM64

## Qué se comprobó

El paquete de prueba se compiló en Linux para Android. Se verificaron la firma v2, la integridad del ZIP, la alineación de 16 KB de sus 94 bibliotecas y extensiones nativas, el punto de entrada y la ausencia del permiso de Internet. Se contrastaron los datos del paquete con los originales. El modelo ONNX está almacenado sin comprimir para leerlo directamente del APK.

El análisis de Flutter no informó de problemas. Pasaron 30 pruebas de Flutter. Las de la pantalla simulan el canal de Android y verifican el envío de 16.000 caracteres, el manejo de errores, las expresiones y la conservación del texto cuando excede el máximo.

Las 14 pruebas de `test_motor.py` pasaron con el código de Python extraído del APK en Linux con CPython 3.13, NumPy y ONNX Runtime 1.23.2. Se usó el mismo archivo ONNX comprobado por huella y un adaptador de prueba equivalente al de Kotlin. Se ensayaron los siete dictados, la corrección oral, las condiciones, la búsqueda, los alias, los límites y la persistencia. El mensaje de 16.000 caracteres conservó la primera y la última tarea con sus horas.

No se ejecutó el APK en un teléfono ni en un emulador Android. La prueba del código extraído utiliza las bibliotecas nativas de Linux. Quedan por medir en el teléfono el primer inicio de Python, la comunicación Flutter/Kotlin/Python, el modelo en ARM64, la latencia, la memoria y el espacio instalado.

## Conversaciones del conjunto anterior

Se conservaron los textos y los criterios de la versión 39. La fecha del banco se fijó en el 17 de diciembre para reproducir sus expectativas. Se volvió a ejecutar el servicio de la versión 40 desde los archivos compilados del APK. La referencia de la 39 son los resultados conservados de esa versión.

| Grupo | IA 39 | IA 40 |
| --- | ---: | ---: |
| Ajuste con plantillas | 2.397 de 2.400 | 2.397 de 2.400 |
| Reserva con plantillas | 599 de 600 | 600 de 600 |
| Control | 299 de 300 | 300 de 300 |
| Redacciones individuales | 39 de 40 | 40 de 40 |
| Total | 3.334 de 3.340 | 3.337 de 3.340 |

Un caso cuenta como acierto solo si todos sus turnos superan las comprobaciones del evaluador. Los casos con plantillas comparten estructuras. El conjunto ya se había usado en desarrollo y las correcciones tuvieron en cuenta sus fallos. El resultado mide regresiones en ejemplos conocidos. No representa 3.340 personas ni predice una tasa de acierto con dictados nuevos. El cambio principal es poder ejecutar el asistente completo en Android.

Quedan tres diferencias en `V02-10-02`, `V02-10-03` y `V02-10-14`. El evaluador interpreta «si es posible» como cortesía. El asistente conserva esa condición y deja la actividad por decidir. «Si es tan amable, anote…» se reconoce como una fórmula dirigida al asistente. Una rectificación como «a las 16:05… perdona, quería decir a las 09:25. Practicar escalas» produce una sola actividad a las 09:25.

## Peso y procedencia

El APK ocupa 224.564.622 bytes. Todos los contenidos de los archivos internos de Python suman 86.365.664 bytes descomprimidos. Sumarlos al APK da 310.930.286 bytes como referencia parcial de empaquetado. Android puede extraer una parte, optimizar código y crear datos adicionales. El valor real de almacenamiento se consulta en Ajustes tras la primera conversación.

El índice local contiene 101.848 claves de diccionario y 410.930 índices de formas verbales. Cada clave puede conservar una sola acepción. Los homónimos y algunas variantes pueden compartir clave. Los datos se han filtrado y normalizado. El glosario de expresiones y las equivalencias de cada usuario se gestionan por separado.

Las licencias y el origen están en `android/app/src/main/assets/licencias`. Las siguientes huellas SHA-256 identifican las fuentes de generación. La descarga de Kaikki puede cambiar con el tiempo.

| Archivo | SHA-256 |
| --- | --- |
| `LifeQuest-40-arm64.apk` | `dbf697a0defacd4774662a563c86475174d7cce18609a58e36a07a3feee74d37` |
| `es-extract.jsonl.gz` | `0a7a02456ecf34dd3419e0d5adf4f18da5531487dde31829d126afe86eade861` |
| `tokenizer.json` | `2c3387be76557bd40970cec13153b3bbf80407865484b209e655e5e4729076b8` |
| `semantica40.onnx` | `783fea82d71a58179b830a4dbd2d58447e640609e98eedf9ffa12622d375a672` |

## Repetir las comprobaciones en Windows

Estos comandos opcionales se ejecutan desde la raíz de cualquiera de los ZIP. Python de escritorio solo hace falta para estas comprobaciones o para compilar desde el código fuente. La instalación del APK ya incluye el entorno de ejecución.

~~~powershell
py -3.13 -m venv .venv40
$py = ".\.venv40\Scripts\python.exe"
& $py -m pip install numpy==2.2.6 onnxruntime==1.23.2
$env:LIFEQUEST_ONNX = "1"
& $py .\pruebas40\test_motor.py
& $py .\pruebas40\corpus\resumir.py
foreach ($grupo in "ajuste","reserva","control","libres") {
    & $py .\pruebas40\corpus\ejecutar.py 40 $grupo --procesos 3
    if ($LASTEXITCODE -ne 0) { throw "Fallo en $grupo" }
}
& $py .\pruebas40\corpus\resumir.py .\pruebas40\corpus\repeticion
~~~

El servicio usa una base temporal independiente por proceso. Las pruebas no modifican tus tareas y no necesitan una cuenta. Puedes abrir una sesión temporal con el comando siguiente.

~~~powershell
& $py .\pruebas40\consola.py --semantica
~~~
