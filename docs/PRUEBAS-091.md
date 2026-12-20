# Verificación de LifeQuest 0.9.1

Se ejecutaron 60 pruebas de Flutter con zona horaria Europe/Madrid. Pasaron las 60. El análisis de Flutter terminó sin incidencias. Se compiló la variante Android ARM64 para pruebas. La ejecución de las vistas usa Flutter con eventos simulados. Quedan por validar el gesto real del teléfono, sus permisos y el intercambio con Google.

## Comprobaciones en el teléfono

| Prueba | Resultado esperado |
| --- | --- |
| Escribe una nota, bloquea el móvil y vuelve. Añade una palabra y pulsa Atrás enseguida. | La nota contiene la última edición y figura una sola vez. |
| Marca una compra, añade un trazo y sal usando Atrás. | El contador, los elementos y el dibujo se conservan. |
| Elige 2024, 2026, 2027, 2024, 2024, 2026, 2026, 2027, 2024 y 2026. | Cada toque cambia al año exacto. Se conserva el día si existe. El 29 de febrero pasa al 28 en años no bisiestos. |
| Pasa de Hoy a Agenda, Notas y Pase. Vuelve tres veces. | Primero Notas, después Agenda y por último Hoy. |
| Gira el móvil mientras escribes en una nota, al crear una tarea y al escribir varias líneas en el asistente opcional. | Los campos y acciones siguen siendo accesibles. Se conservan las líneas del dictado. |
| Cambia entre Claro, Oscuro y Sistema y reinicia. | Se conserva el modo elegido y Sistema sigue el ajuste de Android. |
| Abre el pase y repasa los nueve rangos. | Cambian forma y detalles desde Bronce hasta Leyenda. Se mantienen los umbrales de XP. |

## Validación de Google Calendar

1. Comprueba en Google Calendar del teléfono que el calendario de cada cuenta es visible y tiene al menos un evento de prueba. Utiliza dos eventos sin invitados y con títulos diferentes.
2. En Agenda elige los dos calendarios y toca el día de esos eventos. Verás la cuenta de origen y los eventos ordenados. En un día vacío comprueba el acceso al siguiente evento disponible.
3. Cambia la hora de uno en Google Calendar. Regresa a Agenda y comprueba la hora. Si fuera necesario, pulsa Actualizar cuando Android haya completado la sincronización.
4. Si quieres probar la escritura, usa una tarea de prueba de una sola vez y elige su calendario de destino. Al vincularla se crea un evento real. Comprueba que aparece en el calendario correcto. Al desvincular, las dos entradas se conservan por separado.
5. Para dejar de ver los eventos de una cuenta, desmarca sus calendarios y pulsa Aplicar selección. Puedes volver a seleccionarlos en cualquier momento.

Se mantuvieron las pruebas de conflictos, de copia independiente de eventos y de edición de notas multimedia. Las nuevas cubren también fallos de escritura, escritura en curso al salir, 3.612 combinaciones de mes y año, eventos que cruzan medianoche, alta de una cuenta al volver de Ajustes, dos cuentas simultáneas y fallo parcial de una de ellas.
