# LifeQuest 0.9.3 · Comprobaciones en Android

El APK para pruebas tiene otro identificador y datos independientes. Conserva la instalación habitual. Las capturas del manual contienen datos de muestra.

## Perfil e interfaz

1. Abre Perfil y pulsa el engranaje. Busca «cristal», entra en Interfaz y prueba los colores en claro y oscuro. Cambia la página inicial, cierra la aplicación por completo y vuelve a entrar.
2. En Editar perfil, guarda un nombre privado y un usuario diferente. Revisa la imagen de progreso con y sin foto. Solo debe aparecer el usuario. En la hoja de compartir puedes volver atrás sin enviar nada.
3. En el manual, busca «hábito», abre la guía, pulsa Ampliar captura y utiliza dos dedos. Comprueba también el modo horizontal.
4. Si tienes bloqueo de pantalla, crea una contraseña de apertura. Cierra sesión, vuelve a entrar y comprueba que la contraseña y las tareas se mantienen. El cierre sin contraseña permite volver a abrir el perfil con un toque.

## Amigos

1. En dos instalaciones locales distintas, abre Mi tarjeta en una. Desde la otra, usa Añadir amigo y fotografía el QR. Revisa el usuario y el nivel antes de aceptar. Repite el proceso a la inversa si ambos queréis veros.
2. Guarda o comparte el PNG del QR y selecciona Leer QR de una imagen en el otro móvil. Una tarjeta repetida no debe duplicar al amigo. La tarjeta del propio móvil debe rechazarse.
3. Con ambos en la misma Wi-Fi de confianza, activa la visibilidad en la tarjeta de origen y deja la pantalla abierta. Introduce los doce caracteres en el segundo móvil. Se aceptan espacios y guiones. Al salir de la tarjeta, poner la app en segundo plano o transcurrir dos minutos, debe cesar la visibilidad. Algunas redes bloquean la difusión local UDP en el puerto 43563. Utiliza el QR en ese caso.
4. En la edición en línea, comprueba los códigos con dos cuentas de prueba. El servidor actualizado asigna códigos nuevos al consultar el perfil y mantiene los anteriores como alias. La solicitud debe aceptarse desde la otra cuenta.

## Notificaciones y escritorio

1. Abre Notificaciones. Comprueba que solo se pide permiso al activar Recordatorios locales. Si deniegas el permiso, comprueba que el botón de Ajustes de Android te permite recuperarlo.
2. Activa los recordatorios y concede el permiso de alarmas exactas si lo deseas. Programa dos tareas para dentro de tres y seis minutos y marca como completada la segunda. Vuelve al escritorio y comprueba que solo recibes el primer aviso. Si no autorizas las alarmas exactas, el sistema puede aplazarlas.
3. Programa otra tarea con hora futura, reinicia el móvil y desbloquéalo. Comprueba si llega el aviso. La revisión de las 22:30 se puede activar y desactivar por separado.
4. Añade los tres widgets. Revisa que muestran recuentos hasta que permitas los títulos. Fija una nota y completa una tarea. Toca cada widget y comprueba el destino. Cierra sesión y comprueba que se han ocultado los datos.

## Google

En modo local, elige una cuenta en Perfil y abre Agenda. Activa los calendarios que quieras consultar. Al retirar la cuenta preferida, comprueba que se conservan las citas. Una cita que guardes en un calendario de Google puede sincronizarse de verdad. Escoge Este dispositivo para una prueba privada.

Para el acceso de LifeQuest con Google se necesita el proyecto de Firebase configurado, el proveedor habilitado y el servidor propio. En esa edición puedes vincular una cuenta de Google a un perfil existente sin cambiar su identificador de Firebase. Comprueba también que un Google ya asociado a otro perfil no reasigna el acceso.

## Pruebas automáticas

Las pruebas de Flutter comprueban la interfaz y la lógica, con servicios simulados para las operaciones de Android. La prueba de códigos genera 3000 identificadores de muestra. Las pruebas del servidor trabajan sobre bases de datos temporales. Las comprobaciones de entrega real, cámara, permisos, red entre móviles e inicio de sesión requieren dispositivos o servicios configurados.
