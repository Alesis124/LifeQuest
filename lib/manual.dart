import 'package:material_ui/material_ui.dart';

import 'note_data.dart' show noteKey;
import 'style.dart';

class _Guide {
  final IconData icon;
  final String title, path, tags, image;
  final List<String> steps;
  const _Guide(
    this.image,
    this.icon,
    this.title,
    this.path,
    this.tags,
    this.steps,
  );

  bool matches(String search) {
    final text = noteKey([title, path, tags, ...steps].join(' '));
    return noteKey(search).split(' ').every(text.contains);
  }
}

const _guides = [
  _Guide(
    'hoy',
    Icons.home_rounded,
    'Organiza tu día',
    'Hoy',
    'inicio panel personalizar concentración temporizador foco',
    [
      'En Hoy puedes ver tu progreso y lo que te queda por hacer. Busca una tarea por su nombre o muestra solo las pendientes.',
      'Desliza hacia la izquierda para pasar de Hoy a Agenda y después a Notas. Desliza hacia la derecha para volver. También puedes tocar las pestañas.',
      'Abre Personalizar inicio para cambiar el orden y la visibilidad de los bloques. Puedes volver a mostrar un bloque desde ese mismo menú.',
      'En el temporizador, elige 15, 25 o 45 minutos e inicia una sesión de concentración. Al terminar, marca tú la tarea que hayas completado.',
      'Usa las pestañas para cambiar de sección. Al girar el móvil, busca la navegación en el lateral si deja de aparecer abajo.',
    ],
  ),
  _Guide(
    'tarea',
    Icons.add_task_rounded,
    'Crea tu primera tarea',
    'Hoy o Agenda › Nueva tarea',
    'añadir mañana hora editar borrar eliminar posponer',
    [
      'Pulsa +, escribe algo concreto como «Regar las plantas» y pulsa Crear tarea. Si la creas en Agenda, comprueba el día que seleccionaste.',
      'Elige Hoy, Mañana u otra fecha. La hora es opcional. Para recibir un aviso, añade una hora y activa los recordatorios desde Ajustes.',
      'Toca el círculo junto a la tarea para completarla. Si tiene subtareas, termina primero la lista. Vuelve a tocar el círculo para deshacerlo.',
      'Usa el menú de la tarea para editarla, posponerla cuando esté disponible o eliminarla. Al editar una rutina, revisa su repetición antes de guardar.',
    ],
  ),
  _Guide(
    'habito',
    Icons.repeat_rounded,
    'Repite un hábito',
    'Nueva tarea › Más opciones',
    'lunes semana meses fechas diaria medicación subtareas dificultad',
    [
      'En Repetir elige Personalizar días. Para una rutina de lunes a viernes toca Lunes a viernes y deja vacíos los meses y días del mes.',
      'Los filtros vacíos admiten todos los valores. Si combinas varios filtros, el día debe cumplirlos todos. Para otra frecuencia elige Cada N días.',
      'Puedes poner una fecha final, un límite horario y subtareas, una por línea. Ajusta la experiencia y si cuenta para la racha.',
      'Activa Registro de medicación para distinguir estas tareas. No se pueden posponer desde el menú.',
    ],
  ),
  _Guide(
    'evento',
    Icons.event_outlined,
    'Añade un evento',
    'Agenda › Nuevo evento',
    'calendario cita reunión ubicación crear google calendar',
    [
      'Desliza sobre el nombre del mes para cambiar de mes o usa sus flechas. Con la navegación por gestos activa, deslizar sobre los días cambia de pestaña.',
      'Toca el encabezado del calendario. Elige primero el año, después el mes y luego el día. Si cancelas, se conserva la fecha anterior. Los indicadores del calendario te ayudan a localizar los días con actividad.',
      'En Android pulsa Nuevo evento, escribe el título y elige su destino. En Este dispositivo se queda en LifeQuest. Para verlo en Google, selecciona un calendario de tu cuenta con permiso de escritura.',
      'Elige hora de inicio y fin o activa Todo el día. Comprueba el destino antes de guardar, sobre todo si compartes el calendario.',
      'Toca una cita local para editarla o eliminarla. Al tocar una cita de Google se abre la aplicación de calendario de Android. Vuelve a Agenda para ver los cambios.',
      'Un evento por sí solo no da XP ni afecta a tu racha. Si quieres completarlo como tarea, pulsa el icono Copiar como tarea junto al evento de Google. Se crea una copia independiente.',
    ],
  ),
  _Guide(
    'agenda',
    Icons.sync_rounded,
    'Conecta Google Calendar',
    'Agenda › Conectar calendario',
    'android cuenta permisos sincronizar actualizar calendario vacío gmail',
    [
      'Primero comprueba que la cuenta Google está en Android y tiene activada la sincronización de Calendario.',
      'En Agenda pulsa Conectar calendario y autoriza la lectura. Selecciona los calendarios de una o varias cuentas. Para cambiar la selección, abre Gestionar cuentas.',
      'Si falta un evento, verifica que lo ves en Google Calendar en el móvil, elige su fecha en LifeQuest y pulsa Actualizar. Si el calendario es de solo lectura podrás ver sus citas, pero no añadir otras.',
      'Para compartir una tarea existente, pulsa Vincular una tarea, elige el destino y permite la escritura. Para crear una cita independiente usa Nuevo evento.',
      'Los cambios llegan a Google mediante la sincronización de Android. Si estás sin conexión, compruébalos en Google Calendar cuando vuelvas a tener red.',
      'Con una cuenta, LifeQuest guarda en tu servidor qué calendarios elegiste y los recupera si reinstalas la app.',
      'Con Felicitar en los cumpleaños activado, los de los próximos siete días aparecen como tareas opcionales. Se reconocen los eventos de todo el día como «Cumpleaños de Ana» o «Cumple Marcos», y todos los de un calendario de cumpleaños. Si borras una, no vuelve.',
    ],
  ),
  _Guide(
    'notas',
    Icons.edit_note_rounded,
    'Escribe y busca notas',
    'Notas › Nueva nota',
    'autoguardado guardar texto dibujo lista compra marcar completados seleccionados',
    [
      'Elige Texto, Lista, Audio, Dibujo o Imagen. El título es opcional. Los cambios se guardan automáticamente. Puedes volver atrás sin pulsar Guardar.',
      'En una lista marca lo que ya has hecho. Toca el contador de elementos marcados para desplegarlos y recuperar uno si te equivocaste.',
      'Si quitas un elemento de una lista por error, toca Deshacer en el aviso o la flecha de arriba. Puedes recuperar varios, uno a uno, mientras sigas en la nota.',
      'Busca por el título, el texto o los elementos de la lista. Puedes escribir varias palabras y omitir las tildes.',
      'Pulsa la chincheta para fijar una nota al principio. Vuelve a tocarla para desfijarla. Usa la papelera de la nota si ya no la necesitas.',
      'Para un dibujo, traza con el dedo sobre el lienzo. Para adjuntar una foto o un audio, sigue las indicaciones del móvil.',
    ],
  ),
  _Guide(
    'cuenta',
    Icons.photo_camera_outlined,
    'Fotos, galería y audio',
    'Perfil › Ajustes › Editar perfil',
    'imagen cámara micrófono permiso avatar galeria notas recortar girar marco transparente',
    [
      'En Cambiar foto elige la cámara o una imagen de tu galería. En Android se solicita acceso a la cámara cuando vas a usarla.',
      'Al abrir la galería confirma el aviso y elige una foto en el selector del sistema. Solo se necesita la imagen que selecciones. Si cancelas, conservas tu foto.',
      'Arrastra la imagen para encuadrar o pulsa Mover foto con flechas en la barra superior. Amplía con dos dedos o con los botones Acercar y Alejar. Pulsa Girar si lo necesitas y confirma con Usar esta foto.',
      'Toca tu foto en Perfil o entra en Ajustes › Editar perfil › Editar foto de perfil. Se recupera el encuadre de la última edición en este dispositivo. Restablecer centra la imagen completa. Cancelar mantiene el recorte anterior.',
      'Tu cuenta sincroniza el recorte visible. Si en este dispositivo solo queda el recorte, pulsa Elegir original una vez. Al eliminar la foto también se borra la copia de edición de este dispositivo.',
      'Para cambiar el borde, abre Ajustes › Marco de la foto. Elige un color, Del tema o Sin marco.',
      'Para crear una nota de audio permite el uso del micrófono y detén la grabación cuando termines.',
      'Si rechazaste un permiso y ya no aparece el aviso, revisa Ajustes de Android › Aplicaciones › LifeQuest › Permisos.',
    ],
  ),
  _Guide(
    'perfil',
    Icons.emoji_events_outlined,
    'Niveles, rachas y pase',
    'Perfil y Pase',
    'XP experiencia bronce plata oro platino diamante maestro recompensa vitrina',
    [
      'El nivel total suma la experiencia de todas las temporadas. El nivel del pase solo cuenta la temporada actual. Una nueva temporada comienza el 1 de marzo, junio, septiembre y diciembre.',
      'Llegar al nivel 2 cuesta 200 XP en ambos casos. Cada salto posterior cuesta 5 XP más en el nivel total y 1 XP más en el pase. En Perfil puedes consultar cuánto falta para el siguiente nivel.',
      'Completa todas las tareas que cuentan para la racha del día para mantener tu racha. Los días sin tareas necesarias son de descanso.',
      'Cada siete días cumplidos ganas un protector, y puedes guardar dos. Si un día no terminas, se gasta uno solo y la racha se mantiene, aunque ese día no suma.',
      'La llama se enciende al cumplir hoy. Cambia de naranja a rojo al pasar de 50 días y a violeta al superar 150. A los 365, 730 y 1000 días gana nuevos tonos y destellos. Si aún no has terminado hoy, sigues viendo el número de ayer.',
      'En Pase, pulsa Reclamar en cada rango que alcances. El pase se activa al comenzar la temporada. Las insignias que consigas aparecen en la vitrina de tu perfil.',
    ],
  ),
  _Guide(
    'hoy',
    Icons.flag_outlined,
    'Retos',
    'Hoy › Retos o Ranking › Retos',
    'reto semanal semana amigos competir duelo hábito experiencia',
    [
      'El reto de la semana es el mismo para todos y cambia cada lunes. Pulsa Apuntarme y marca Hecho hoy los días que lo cumplas. No afecta a tu racha.',
      'Con una cuenta puedes retar a un amigo a ver quién suma más XP o a cumplir un hábito los dos, durante 3, 7 o 14 días. Empieza cuando acepta.',
      'Al aceptar, cada uno ve la marca del otro en ese reto, aunque no comparta sus estadísticas. En los retos de hábito se crea una tarea diaria: márcala como las demás.',
    ],
  ),
  _Guide(
    'amigos',
    Icons.group_outlined,
    'Añade amigos',
    'Perfil › Amigos',
    'amistad tarjeta código QR compartir actualizar nivel ranking clasificación',
    [
      'Con sesión iniciada, pulsa Mi código en Perfil o Ranking. Puedes copiar las 12 letras y números o compartir el QR. En Añadir amigo, escribe el @usuario o pega el código con o sin espacios. También puedes leer un QR y revisar el código antes de enviar la solicitud. Se admiten los códigos anteriores de 10 caracteres.',
      'Acepta o rechaza solicitudes en Perfil. En Ranking compara los XP de hoy, la semana, el mes o la temporada. A igualdad de XP se comparte puesto. En Compartir mis estadísticas con amigos decides quién ve tu progreso.',
      'En modo local, abre Mi tarjeta. Tu código tiene 12 letras y números. El QR de tu perfil local incluye tu usuario, niveles, temporada, fecha e identificador de amistad del dispositivo.',
      'Si estáis juntos, pulsa Añadir amigo y usa Escanear QR. Si está lejos, pídele que pulse Compartir QR y abre la imagen con Leer QR de una imagen. Comprueba el usuario antes de confirmar.',
      'Para usar el código local sin cámara, conectaos a la misma Wi-Fi de confianza. Tu amigo debe activar Visible por Wi-Fi y dejar la tarjeta abierta. Tienes dos minutos para introducir el código y pulsar Revisar tarjeta.',
      'Si la red aísla los móviles o impide encontrarlos, usa el QR. El código local se asocia a la instalación y cambia si la eliminas.',
      'Cada tarjeta muestra el progreso al compartirla. Para actualizar los niveles, importa una tarjeta más reciente del mismo dispositivo. Para que ambos os veáis, intercambiad las dos tarjetas.',
    ],
  ),
  _Guide(
    'ajustes',
    Icons.manage_accounts_outlined,
    'Edita tu cuenta y cierra sesión',
    'Perfil › Ajustes',
    'nombre usuario contraseña correo electrónico email foto cerrar sesión vincular Google biografía biografia presentación',
    [
      'Pulsa el engranaje de la esquina superior derecha del perfil. En Editar perfil escribe tu nombre personal y un nombre de usuario para tus amigos. Para el usuario elige de 3 a 32 letras sin tildes, números o guiones bajos. Pulsa Guardar perfil.',
      'La biografía es opcional. En Editar perfil puedes escribir hasta 160 caracteres. En línea la verán tus amigos aceptados. En el perfil local se queda en el dispositivo. Para quitarla, borra el texto y pulsa Guardar perfil.',
      'En Android puedes proteger la apertura con una contraseña si tienes un bloqueo de pantalla compatible. Si la olvidas, usa el bloqueo del dispositivo. Esta opción no cifra tus datos ni oculta avisos o widgets.',
      'En la pantalla de inicio elige Iniciar sesión o Crear una cuenta. También puedes usar el perfil local y entrar en línea más tarde desde Ajustes. En una cuenta en línea, los cambios de correo o contraseña pueden requerir verificar tu identidad. Si entras con Google, abre Acceso en otros dispositivos en Android o la web. Crea una contraseña de LifeQuest y confirma con Google. Usa el mismo correo y esta contraseña para entrar en Windows, Linux, macOS, iPhone o iPad.',
      'En el perfil local, Vincular con Google elige la cuenta preferida para Agenda. En una cuenta en línea puedes añadir Google como método de acceso, si está configurado.',
      'Si falla el acceso de Google en Android, abre ¿Problemas con Google? o Ver detalles de Google. Allí se muestra la huella de esta instalación. El administrador del proyecto puede comprobarla en Firebase.',
      'Pulsa Cerrar sesión y confirma. Para volver al perfil local desde la pantalla de acceso pulsa Usar solo este dispositivo e introduce la contraseña si la configuraste.',
    ],
  ),
  _Guide(
    'interfaz',
    Icons.palette_outlined,
    'Personaliza la interfaz',
    'Perfil › Ajustes › Interfaz',
    'apariencia tema colores cristal transparente claro oscuro sistema compacta inicio',
    [
      'Elige Claro, Oscuro o Sistema. Toca uno de los ocho colores para aplicarlo a la aplicación. La vista previa muestra el nombre del color elegido.',
      'Al marcar una tarea verás la experiencia que ganas. La última tarea obligatoria de hoy enciende la llama y suma un día de racha. Si desmarcas una de esas tareas, la llama se apaga. Solo se anima al encenderse o apagarse. Activa Reducir movimiento en Interfaz si prefieres las pantallas y la llama sin animación. Allí también puedes elegir Efecto cristal y Diseño compacto.',
      'En Navegación puedes dejar visible solo el nombre de la sección actual. En Página al iniciar elige la sección que abrirá LifeQuest al arrancar.',
      'Pulsa Restablecer interfaz para volver a la apariencia inicial. Las tareas y las notas se conservan.',
    ],
  ),
  _Guide(
    'accesibilidad',
    Icons.accessibility_new_rounded,
    'Navega con gestos o lector de pantalla',
    'Perfil › Ajustes › Accesibilidad',
    'gestos deslizar letra contraste negrita TalkBack VoiceOver teclado accesible',
    [
      'Elige el tamaño de letra o activa Texto en negrita. Contraste alto destaca los bordes y el texto. Al desactivarlo recuperas tu diseño anterior.',
      'Activa Reducir movimiento para detener las animaciones de la llama y las transiciones entre pestañas.',
      'Puedes desactivar Deslizar entre pestañas. Seguirás teniendo los botones de navegación en la parte inferior o en el lateral.',
      'Con TalkBack o VoiceOver usa los gestos del lector para recorrer los controles. Escucha el nombre y el estado de cada tarea. Toca dos veces para marcarla o desmarcarla.',
      'Con teclado, pulsa Tab para avanzar y Mayús + Tab para retroceder. Para cambiar de pestaña usa Ctrl + Re Pág o Ctrl + Av Pág.',
    ],
  ),
  _Guide(
    'avisos',
    Icons.notifications_outlined,
    'Configura los recordatorios',
    'Perfil › Ajustes › Notificaciones',
    'notificaciones permiso alarma android recordatorio hora',
    [
      'Activa Recordatorios locales y concede permiso para que LifeQuest pueda avisarte. Añade una hora futura a una tarea pendiente.',
      'La revisión de la racha está prevista para las 22:30. Pulsa Hora de revisión para cambiarla. En Android se utiliza la zona horaria del móvil.',
      'El aviso cuenta solo las tareas que necesitas para la racha, incluso las que no tienen hora. Si ya las completaste o es día de descanso, se omite la revisión.',
      'Si queda una tarea, verás su nombre. Desactiva Nombrar la última tarea para ocultarlo en la revisión. Los avisos de medicación siempre son discretos.',
      'Si solo quieres recordatorios individuales, desactiva la revisión. Si completas tareas en otro dispositivo, abre LifeQuest en el móvil para que sincronice los cambios y actualice los avisos.',
      'Si los avisos se retrasan, abre Alarmas exactas y concede el acceso en Android. Si no llegan, revisa el permiso de avisos y el canal Recordatorios en Ajustes de Android.',
      'Comprueba cuántos avisos hay programados. Se conservan hasta los 60 más próximos del siguiente año. Vuelve a abrir LifeQuest para renovar la lista.',
    ],
  ),
  _Guide(
    'widgets',
    Icons.widgets_outlined,
    'Añade widgets a tu escritorio',
    'Perfil › Ajustes › Widgets',
    'pantalla inicio android notas pendientes racha privacidad títulos',
    [
      'Toca el nombre para ver el diseño con tus datos. Pulsa + junto a Racha, Tareas pendientes, Notas, Racha y pase o Resumen del día. Confirma la colocación si Android lo pide.',
      'Si el lanzador no admite este botón, mantén pulsado un hueco de la pantalla de inicio, elige Widgets y busca LifeQuest. Arrastra la opción que prefieras.',
      'En Privacidad puedes mostrar hasta tres títulos de tareas o notas. Los títulos se ocultan al principio. Las notas fijadas tienen prioridad.',
      'Toca el widget para abrir su sección. En «Tareas pendientes» y «Resumen del día», con los títulos activados, toca una tarea para completarla sin abrir la app y vuelve a tocarla para desmarcarla. Se guarda del todo al abrir LifeQuest. Si el resumen ya no está actualizado, abre la aplicación. Al cerrar sesión se oculta el contenido.',
    ],
  ),
  _Guide(
    'compartir',
    Icons.ios_share_rounded,
    'Comparte una imagen de tu progreso',
    'Perfil › Compartir progreso',
    'imagen compartir racha avatar usuario niveles pase rango',
    [
      'Revisa la vista previa con tu usuario, tu racha, tus niveles, tus XP y las tareas completadas. Desactiva Incluir foto de perfil si prefieres enseñar solo tu inicial.',
      'Pulsa Compartir imagen y elige una aplicación. El PNG no incluye el correo, el código de amistad ni el contenido de tus tareas.',
    ],
  ),
  _Guide(
    'datos',
    Icons.backup_outlined,
    'Copia y restaura tus datos',
    'Perfil › Ajustes › Tus datos',
    'copia seguridad exportar importar portapapeles respaldo compartir progreso',
    [
      'Con la misma cuenta, los cambios se envían tras editar y se comprueban al recuperar el foco y cada minuto. Para actualizar antes, pulsa Sincronizar ahora. No se mezclan las cuentas con el perfil local.',
      'Para pasar de la edición anterior a una cuenta nueva, pulsa Copiar datos en el perfil local. Entra en la cuenta vacía, abre Tus datos, elige Importar copia local y revisa el resumen antes de confirmar. La copia local se conserva. Para una copia de seguridad, pulsa Copiar datos y pega el contenido completo del portapapeles en un archivo privado. Compartir progreso es un resumen y no sirve para restaurar.',
      'La copia incluye tareas, progreso, texto, listas y dibujos. Guarda aparte los originales de fotos y audios. La foto de perfil, los amigos locales y los eventos locales tampoco se trasladan con esta copia.',
      'Antes de restaurar, guarda una copia de lo que ya tienes. Copia el texto del archivo, pulsa Restaurar desde el portapapeles y comprueba las cantidades antes de confirmar la sustitución.',
      'Para recuperar las citas de Google en otro móvil, sincroniza la misma cuenta en Android. LifeQuest vuelve a elegir tus calendarios al entrar; si falta alguno, conéctalo desde Agenda.',
    ],
  ),
  _Guide(
    'ia',
    Icons.auto_awesome_outlined,
    'Usa el asistente opcional',
    'Asistente IA',
    'descargar instalar modelo local sin conexión borradores inteligencia artificial',
    [
      'Abre el asistente para comprobar si está instalado. Si necesita el paquete de datos, revisa el tamaño que se muestra y las opciones de instalación disponibles. Puedes usar el resto de la app sin instalarlo.',
      'Con el paquete local disponible, explica tus tareas indicando días, horas y qué quieres dejar fuera. Por ejemplo, «Los lunes y miércoles quiero repasar inglés a las 18».',
      'Revisa cada borrador, corrige los datos en el editor y pulsa Crear tarea solo cuando esté listo. Una propuesta del chat no se añade por sí sola.',
    ],
  ),
];

const guideActions = <String, String>{
  'hoy': 'Ir a Hoy',
  'tarea': 'Crear una tarea',
  'habito': 'Crear un hábito',
  'evento': 'Abrir Nuevo evento',
  'agenda': 'Ir al calendario',
  'notas': 'Ir a Notas',
  'cuenta': 'Editar perfil',
  'perfil': 'Ver el pase',
  'amigos': 'Añadir amigo',
  'ajustes': 'Ir a Ajustes',
  'interfaz': 'Ir a Interfaz',
  'accesibilidad': 'Ir a Accesibilidad',
  'avisos': 'Ir a Notificaciones',
  'widgets': 'Ir a Widgets',
  'compartir': 'Ver mi imagen',
  'datos': 'Ir a Tus datos',
  'ia': 'Abrir asistente',
};

class UserManual extends StatefulWidget {
  final bool Function(String)? available;
  const UserManual({super.key, this.available});
  @override
  State<UserManual> createState() => _UserManualState();
}

class _UserManualState extends State<UserManual> {
  final query = TextEditingController();
  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final matches = _guides.where((e) => e.matches(query.text)).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Manual de usuario')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
              children: [
                TextField(
                  controller: query,
                  onChanged: (_) => setState(() {}),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Buscar en el manual',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: query.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Limpiar búsqueda',
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(query.clear),
                          ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(5, 20, 5, 12),
                  child: Text(
                    query.text.isEmpty
                        ? '${matches.length} guías disponibles sin conexión'
                        : matches.length == 1
                        ? '1 resultado'
                        : '${matches.length} resultados',
                    style: TextStyle(
                      color: context.lq.mint,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (matches.isEmpty)
                  const Panel(
                    Text(
                      'Prueba con otras palabras, como «racha», «fotos» o «calendario».',
                    ),
                  ),
                for (final g in matches)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: ExpansionTile(
                        key: ValueKey(g.title),
                        shape: const Border(),
                        collapsedShape: const Border(),
                        expandedCrossAxisAlignment: CrossAxisAlignment.start,
                        leading: Icon(g.icon, color: context.lq.lilac),
                        title: Text(
                          g.title,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          g.path,
                          style: TextStyle(color: context.lq.subtle),
                        ),
                        childrenPadding: const EdgeInsets.fromLTRB(
                          16,
                          6,
                          16,
                          4,
                        ),
                        children: [
                          if (widget.available != null &&
                              widget.available!(g.image))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 14),
                              child: SizedBox(
                                width: double.infinity,
                                child: FilledButton.tonalIcon(
                                  key: ValueKey('guide-${g.image}'),
                                  onPressed: () =>
                                      Navigator.pop(context, g.image),
                                  icon: const Icon(Icons.arrow_forward_rounded),
                                  label: Text(guideActions[g.image]!),
                                ),
                              ),
                            ),
                          _Reference(g),
                          for (final (i, step) in g.steps.indexed)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  CircleAvatar(
                                    radius: 13,
                                    backgroundColor: context.lq.selected,
                                    child: Text(
                                      '${i + 1}',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: context.lq.lilac,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      step,
                                      style: const TextStyle(height: 1.45),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Reference extends StatelessWidget {
  final _Guide guide;
  const _Reference(this.guide);
  @override
  Widget build(BuildContext context) {
    final src = 'assets/help/${guide.image}.png';
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Material(
        color: context.lq.selected,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            FocusScope.of(context).unfocus();
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (ctx) => Scaffold(
                  appBar: AppBar(title: Text(guide.title)),
                  body: SafeArea(
                    child: InteractiveViewer(
                      minScale: 1,
                      maxScale: 5,
                      child: Center(
                        child: Image.asset(
                          src,
                          fit: BoxFit.contain,
                          width: double.infinity,
                          height: double.infinity,
                          semanticLabel: guide.path,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: Image.asset(
                    src,
                    height: 158,
                    width: 73,
                    cacheWidth: 220,
                    fit: BoxFit.cover,
                    semanticLabel: guide.title,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.zoom_in_rounded, color: context.lq.lilac),
                      const SizedBox(height: 8),
                      const Text(
                        'Ampliar captura',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'Ejemplo de uso. Separa dos dedos para acercar la imagen.',
                        style: TextStyle(
                          fontSize: 13,
                          color: context.lq.subtle,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
