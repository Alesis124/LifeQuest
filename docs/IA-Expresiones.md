# LifeQuest IA 43 · Mis expresiones

El asistente de Android guarda en el teléfono las expresiones que le enseñes. Puedes probarlo en modo avión una vez instalados los [datos v1](IA-Android.md).

## Explora lo que ya entiende

En el chat abre **⋮ → Mis expresiones**. Elige **Incluidas** para consultar las 3.000 formas de pedir una tarea y 417 giros de conversación. Puedes buscar por frase, significado o tema. Por ejemplo, prueba «garbeo», «huerto» o «si escampa». Los resultados se muestran en páginas de 12 entradas. La búsqueda ignora las mayúsculas y las tildes de las vocales y distingue la ñ.

Las 3.000 peticiones corresponden a 842 acciones. Por ejemplo, «hincar los codos con historia» y «empollar historia» significan «estudiar historia». Las variantes cubren estudios, trabajo, hogar, compras, animales, huerto, deporte, ocio, tecnología, recados y citas.

Los 417 giros ayudan a interpretar o consultar el significado de expresiones cotidianas. Hay condiciones, dudas, referencias al tiempo, correcciones y muletillas. Muchas solo sirven como contexto. Puedes preguntar «¿Qué significa me hago un lío que pa qué?». Una consulta de vocabulario conserva tus borradores.

| Ejemplo | Interpretación esperada |
| --- | --- |
| Mañana quiero ponerme las pilas con mates a las 18:00. | Estudiar matemáticas mañana a las 18:00. |
| Solo se me ha pasao por la cabeza ir a por pan. | Comprar pan queda por decidir. |
| Mañana quiero regar las macetas antes de que cante el gallo. | Muy temprano, sin asignar una hora exacta. |
| Si escampa, mañana quiero echar agua a las matas a las 17:00. | Regar las plantas queda condicionado a que pare de llover. |
| Quiero darme un garbeo mañana, eso no es faena ni es na. | Se deja fuera del borrador. |

## Enséñale una frase

1. Abre el chat y escribe «Mañana quiero modo cueva a las 18:00».
2. Si te pregunta por «modo cueva», contesta «Me refiero a estudiar matemáticas».
3. Revisa lo que ha entendido. Pulsa **Recordar** para que lo use en otras conversaciones de este perfil. **Solo esta vez** aplica la explicación al mensaje actual sin añadirla al vocabulario. La conversación puede seguir en el historial.
4. Comprueba el borrador **Estudiar matemáticas** para mañana a las 18:00. Revísalo en el editor antes de crear la tarea.
5. Abre una conversación nueva y escribe «Hoy quiero modo cueva». Si elegiste **Recordar**, reconocerá la actividad sin copiar las 18:00 del ejemplo anterior.

Si prefieres conservar las palabras iniciales, pulsa **Tal cual** en la pregunta. Para descartar la aclaración, pulsa **Cancelar**. Si la expresión ya existe o el asistente no pregunta, puedes enseñársela directamente con «Cuando digo “modo cueva”, quiero decir estudiar matemáticas» y confirmar el significado. También puedes abrir **⋮ → Mis expresiones → Personales** para añadir, corregir o eliminar una equivalencia.

## Cómo usar los borradores

| Situación | Qué puedes escribir | Qué revisar |
| --- | --- | --- |
| Trabajo de clase u otra actividad | «Prefiero el trabajo», después «Mejor mañana a las 16:00» | Solo cambia el borrador elegido. |
| Informe que depende de unos datos | «Ya tengo los datos», después «Mañana a las 10:00» | La condición desaparece y la hora se aplica al informe. |
| Ir al huerto si escampa | «Ya ha escampado» | Sigue pendiente si aún no habías decidido ir. |
| Clase o entrenamiento | «Prefiero entrenar» | Se mantienen los lunes y miércoles a las 18:30. |
| Despertar habitual y excepción de hoy | «Normalmente me levanto a las 8:30, hoy a las 7:40» | Distingue la rutina de la excepción. |
| Paseo y comida a la misma hora | «Sí, la comida a las 14:30» | Se mueve la comida y se conserva la franja del paseo de 14:00 a 14:15. |

## Memoria y límites

- No hay un límite fijo de entradas personales. El espacio y la memoria del dispositivo son los límites prácticos. Se conservan por perfil entre conversaciones. Una equivalencia personal tiene prioridad sobre la misma expresión incluida. Si la eliminas, se recupera el significado original. No se sincronizan con otros dispositivos. Si borras los datos de la aplicación puedes perderlas.
- Usa frases cortas de 3 a 62 caracteres. Escribe la acción sin horas, días, condiciones ni instrucciones de gestión. Indica esos detalles cuando pidas la tarea. Por precaución se rechazan ciertos términos, por ejemplo los relacionados con medicación.
- Si varias expresiones se solapan, tiene prioridad la más larga. Las sustituciones no se encadenan. Es un diccionario personal. No se reentrena el modelo.
- La detección automática es selectiva. Busca hasta cinco aclaraciones por mensaje de hasta 4.000 caracteres cuando reconoce indicios de una petición. Evita interrumpir por cada palabra desconocida. El chat sigue admitiendo 16.000 caracteres y puede utilizar las equivalencias guardadas en los mensajes largos.
- El asistente local puede equivocarse, especialmente con referencias ambiguas o giros nuevos. Comprueba el día, la hora y la repetición antes de guardar cada tarea.

## Pruebas para desarrollo

Con el entorno de pruebas de LifeQuest y los datos v1 disponibles, ejecuta desde la raíz del proyecto los comandos siguientes. Para los casos del motor se usa Python 3.13 con LIFEQUEST_DATA apuntando a los datos descomprimidos. Para probar con ONNX, configura LIFEQUEST_ONNX=1 y las dependencias de inferencia del proyecto.

~~~text
python -m unittest discover -s pruebas40 -p "test_*.py"
python pruebas40/banco41.py
python pruebas40/banco42.py
python pruebas40/banco43.py
python pruebas40/banco43.py --exclusiones
python pruebas40/banco43.py --dudas
python pruebas40/banco43.py --condiciones
flutter test
~~~

El conjunto de pruebas incluye los siete dictados de referencia. Los seis de las capturas tienen pruebas de seguimiento en pruebas40/test_ia42.py. En pruebas40/test_ia43.py se prueban el vocabulario de esos textos, las consultas, el cambio de perfil, el guardado de 4.097 entradas personales, la prioridad de las correcciones y la conservación de las 128 entradas anteriores.

El banco de IA 43 genera cuatro formas de petición por cada una de las 3.000 expresiones. Comprueba el borrador final, la hora, la fecha, la posición de la frase original y el tratamiento de la condición o exclusión. Las combinaciones automáticas miden los casos programados y no estiman la precisión sobre conversaciones nuevas.

## Tamaño y compatibilidad

El texto de las 3.000 equivalencias de tareas ocupa 161.730 bytes en JSON UTF-8 compacto. Los 417 giros con sus explicaciones ocupan 25.626 bytes por separado. Estas medidas de texto no incluyen el código, el formato de empaquetado ni el historial del chat.

El vocabulario va con la actualización de la aplicación. La IA 43 usa el mismo paquete de datos v1 del motor 41 y conserva las expresiones guardadas con IA 42. Solo se consulta el listado incluido desde la interfaz si se abre esa pestaña. Cuando no cambian las expresiones personales, el asistente evita devolver el diccionario completo en cada respuesta al chat.
