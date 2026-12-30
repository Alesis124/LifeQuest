import 'package:material_ui/material_ui.dart';

import 'note_data.dart' show noteKey;
import 'style.dart';
import 'i18n.dart';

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

List<_Guide> get _guides => [
  _Guide(
    'hoy',
    Icons.home_rounded,
    tr('Organiza tu día', 'Organise your day'),
    tr('Hoy', 'Today'),
    tr(
      'inicio panel personalizar concentración temporizador foco',
      'home dashboard customize focus timer concentration',
    ),
    [
      tr(
        'En Hoy puedes ver tu progreso y lo que te queda por hacer. Busca una tarea por su nombre o muestra solo las pendientes.',
        'In Today you can see your progress and what you have left to do. Search for a task by name or show only the pending ones.',
      ),
      tr(
        'Desliza hacia la izquierda para pasar de Hoy a Agenda y después a Notas. Desliza hacia la derecha para volver. También puedes tocar las pestañas.',
        'Swipe left to go from Today to Calendar and then to Notes. Swipe right to go back. You can also tap the tabs.',
      ),
      tr(
        'Abre Personalizar inicio para cambiar el orden y la visibilidad de los bloques. Puedes volver a mostrar un bloque desde ese mismo menú.',
        'Open Customize home to change the order and visibility of the blocks. You can show a block again from the same menu.',
      ),
      tr(
        'En el temporizador, elige 15, 25 o 45 minutos e inicia una sesión de concentración. Al terminar, marca tú la tarea que hayas completado.',
        'In the timer, choose 15, 25 or 45 minutes and start a focus session. When it ends, mark the task you have completed yourself.',
      ),
      tr(
        'Usa las pestañas para cambiar de sección. Al girar el móvil, busca la navegación en el lateral si deja de aparecer abajo.',
        'Use the tabs to change section. When you rotate the phone, look for the navigation at the side if it no longer appears at the bottom.',
      ),
    ],
  ),
  _Guide(
    'tarea',
    Icons.add_task_rounded,
    tr('Crea tu primera tarea', 'Create your first task'),
    tr('Hoy o Agenda › Nueva tarea', 'Today or Calendar › New task'),
    tr(
      'añadir mañana hora editar borrar eliminar posponer',
      'add tomorrow time edit delete remove postpone',
    ),
    [
      tr(
        'Pulsa +, escribe algo concreto como «Regar las plantas» y pulsa Crear tarea. Si la creas en Agenda, comprueba el día que seleccionaste.',
        'Tap +, write something specific such as «Water the plants» and tap Create task. If you create it in Calendar, check the day you selected.',
      ),
      tr(
        'Elige Hoy, Mañana u otra fecha. La hora es opcional. Para recibir un aviso, añade una hora y activa los recordatorios desde Ajustes.',
        'Choose Today, Tomorrow or another date. The time is optional. To get a reminder, add a time and turn reminders on in Settings.',
      ),
      tr(
        'Toca el círculo junto a la tarea para completarla. Si tiene subtareas, termina primero la lista. Vuelve a tocar el círculo para deshacerlo.',
        'Tap the circle next to the task to complete it. If it has subtasks, finish the list first. Tap the circle again to undo it.',
      ),
      tr(
        'Usa el menú de la tarea para editarla, posponerla cuando esté disponible o eliminarla. Al editar una rutina, revisa su repetición antes de guardar.',
        'Use the task menu to edit it, postpone it when available or delete it. When editing a routine, check its repetition before saving.',
      ),
    ],
  ),
  _Guide(
    'habito',
    Icons.repeat_rounded,
    tr('Repite un hábito', 'Repeat a habit'),
    tr('Nueva tarea › Más opciones', 'New task › More options'),
    tr(
      'lunes semana meses fechas diaria medicación subtareas dificultad',
      'monday week months dates daily medication subtasks difficulty',
    ),
    [
      tr(
        'En Repetir elige Personalizar días. Para una rutina de lunes a viernes toca Lunes a viernes y deja vacíos los meses y días del mes.',
        'In Repeat choose Custom days. For a Monday to Friday routine tap Monday to Friday and leave the months and days of the month empty.',
      ),
      tr(
        'Los filtros vacíos admiten todos los valores. Si combinas varios filtros, el día debe cumplirlos todos. Para otra frecuencia elige Cada N días.',
        'Empty filters accept every value. If you combine several filters, the day must meet all of them. For another frequency choose Every N days.',
      ),
      tr(
        'Puedes poner una fecha final, un límite horario y subtareas, una por línea. Ajusta la experiencia y si cuenta para la racha.',
        'You can set an end date, a time limit and subtasks, one per line. Adjust the experience and whether it counts for the streak.',
      ),
      tr(
        'Activa Registro de medicación para distinguir estas tareas. No se pueden posponer desde el menú.',
        'Turn on Medication log to tell these tasks apart. They cannot be postponed from the menu.',
      ),
    ],
  ),
  _Guide(
    'evento',
    Icons.event_outlined,
    tr('Añade un evento', 'Add an event'),
    tr('Agenda › Nuevo evento', 'Calendar › New event'),
    tr(
      'calendario cita reunión ubicación crear google calendar',
      'calendar appointment meeting location create google calendar',
    ),
    [
      tr(
        'Desliza sobre el nombre del mes para cambiar de mes o usa sus flechas. Con la navegación por gestos activa, deslizar sobre los días cambia de pestaña.',
        'Swipe on the month name to change month or use its arrows. With gesture navigation on, swiping on the days changes tab.',
      ),
      tr(
        'Toca el encabezado del calendario. Elige primero el año, después el mes y luego el día. Si cancelas, se conserva la fecha anterior. Los indicadores del calendario te ayudan a localizar los días con actividad.',
        'Tap the calendar heading. Choose the year first, then the month and then the day. If you cancel, the previous date is kept. The calendar markers help you find the days with activity.',
      ),
      tr(
        'En Android pulsa Nuevo evento, escribe el título y elige su destino. En Este dispositivo se queda en LifeQuest. Para verlo en Google, selecciona un calendario de tu cuenta con permiso de escritura.',
        'On Android tap New event, write the title and choose its destination. With This device it stays in LifeQuest. To see it in Google, select a calendar of your account with write permission.',
      ),
      tr(
        'Elige hora de inicio y fin o activa Todo el día. Comprueba el destino antes de guardar, sobre todo si compartes el calendario.',
        'Choose a start and end time or turn on All day. Check the destination before saving, especially if you share the calendar.',
      ),
      tr(
        'Toca una cita local para editarla o eliminarla. Al tocar una cita de Google se abre la aplicación de calendario de Android. Vuelve a Agenda para ver los cambios.',
        'Tap a local appointment to edit or delete it. Tapping a Google appointment opens the Android calendar app. Go back to Calendar to see the changes.',
      ),
      tr(
        'Un evento por sí solo no da XP ni afecta a tu racha. Si quieres completarlo como tarea, pulsa el icono Copiar como tarea junto al evento de Google. Se crea una copia independiente.',
        'An event on its own gives no XP and does not affect your streak. If you want to complete it as a task, tap the Copy as task icon next to the Google event. An independent copy is created.',
      ),
    ],
  ),
  _Guide(
    'agenda',
    Icons.sync_rounded,
    tr('Conecta Google Calendar', 'Connect Google Calendar'),
    tr('Agenda › Conectar calendario', 'Calendar › Connect calendar'),
    tr(
      'android cuenta permisos sincronizar actualizar calendario vacío gmail',
      'android account permissions sync refresh calendar empty gmail',
    ),
    [
      tr(
        'Primero comprueba que la cuenta Google está en Android y tiene activada la sincronización de Calendario.',
        'First check that the Google account is on Android and has Calendar sync turned on.',
      ),
      tr(
        'En Agenda pulsa Conectar calendario y autoriza la lectura. Selecciona los calendarios de una o varias cuentas. Para cambiar la selección, abre Gestionar cuentas.',
        'In Calendar tap Connect calendar and allow reading. Select the calendars of one or more accounts. To change the selection, open Manage accounts.',
      ),
      tr(
        'Si falta un evento, verifica que lo ves en Google Calendar en el móvil, elige su fecha en LifeQuest y pulsa Actualizar. Si el calendario es de solo lectura podrás ver sus citas, pero no añadir otras.',
        'If an event is missing, check that you can see it in Google Calendar on the phone, choose its date in LifeQuest and tap Refresh. If the calendar is read-only you will see its appointments, but cannot add others.',
      ),
      tr(
        'Para compartir una tarea existente, pulsa Vincular una tarea, elige el destino y permite la escritura. Para crear una cita independiente usa Nuevo evento.',
        'To share an existing task, tap Link a task, choose the destination and allow writing. To create an independent appointment use New event.',
      ),
      tr(
        'Los cambios llegan a Google mediante la sincronización de Android. Si estás sin conexión, compruébalos en Google Calendar cuando vuelvas a tener red.',
        'Changes reach Google through Android sync. If you are offline, check them in Google Calendar when you are back on a network.',
      ),
      tr(
        'Con una cuenta, LifeQuest guarda en tu servidor qué calendarios elegiste y los recupera si reinstalas la app.',
        'With an account, LifeQuest saves on your server which calendars you chose and recovers them if you reinstall the app.',
      ),
      tr(
        'Con Felicitar en los cumpleaños activado, los de los próximos siete días aparecen como tareas opcionales. Se reconocen los eventos de todo el día como «Cumpleaños de Ana» o «Cumple Marcos», y todos los de un calendario de cumpleaños. Si borras una, no vuelve.',
        'With Greet on birthdays on, those of the next seven days appear as optional tasks. All-day events such as «Ana\'s birthday», «Cumpleaños de Ana» or «Cumple Marcos» are recognised, as is everything in a birthdays calendar. If you delete one, it does not come back.',
      ),
    ],
  ),
  _Guide(
    'notas',
    Icons.edit_note_rounded,
    tr('Escribe y busca notas', 'Write and search notes'),
    tr('Notas › Nueva nota', 'Notes › New note'),
    tr(
      'autoguardado guardar texto dibujo lista compra marcar completados seleccionados',
      'autosave save text drawing list shopping mark completed selected',
    ),
    [
      tr(
        'Elige Texto, Lista, Audio, Dibujo o Imagen. El título es opcional. Los cambios se guardan automáticamente. Puedes volver atrás sin pulsar Guardar.',
        'Choose Text, List, Audio, Drawing or Image. The title is optional. Changes are saved automatically. You can go back without tapping Save.',
      ),
      tr(
        'En una lista marca lo que ya has hecho. Toca el contador de elementos marcados para desplegarlos y recuperar uno si te equivocaste.',
        'In a list, tick what you have already done. Tap the counter of ticked items to unfold them and recover one if you made a mistake.',
      ),
      tr(
        'Si quitas un elemento de una lista por error, toca Deshacer en el aviso o la flecha de arriba. Puedes recuperar varios, uno a uno, mientras sigas en la nota.',
        'If you remove a list item by mistake, tap Undo in the message or the arrow at the top. You can recover several, one by one, while you stay in the note.',
      ),
      tr(
        'Busca por el título, el texto o los elementos de la lista. Puedes escribir varias palabras y omitir las tildes.',
        'Search by title, text or list items. You can write several words and leave out accent marks.',
      ),
      tr(
        'Pulsa la chincheta para fijar una nota al principio. Vuelve a tocarla para desfijarla. Usa la papelera de la nota si ya no la necesitas.',
        'Tap the pin to keep a note at the top. Tap it again to unpin it. Use the note\'s bin if you no longer need it.',
      ),
      tr(
        'Para un dibujo, traza con el dedo sobre el lienzo. Para adjuntar una foto o un audio, sigue las indicaciones del móvil.',
        'For a drawing, trace with your finger on the canvas. To attach a photo or audio, follow the phone\'s instructions.',
      ),
    ],
  ),
  _Guide(
    'cuenta',
    Icons.photo_camera_outlined,
    tr('Fotos, galería y audio', 'Photos, gallery and audio'),
    tr('Perfil › Ajustes › Editar perfil', 'Profile › Settings › Edit profile'),
    tr(
      'imagen cámara micrófono permiso avatar galeria notas recortar girar marco transparente',
      'image camera microphone permission avatar gallery notes crop rotate frame transparent',
    ),
    [
      tr(
        'En Cambiar foto elige la cámara o una imagen de tu galería. En Android se solicita acceso a la cámara cuando vas a usarla.',
        'In Change photo choose the camera or an image from your gallery. On Android, camera access is requested when you are about to use it.',
      ),
      tr(
        'Al abrir la galería confirma el aviso y elige una foto en el selector del sistema. Solo se necesita la imagen que selecciones. Si cancelas, conservas tu foto.',
        'When opening the gallery, confirm the notice and choose a photo in the system picker. Only the image you select is needed. If you cancel, you keep your photo.',
      ),
      tr(
        'Arrastra la imagen para encuadrar o pulsa Mover foto con flechas en la barra superior. Amplía con dos dedos o con los botones Acercar y Alejar. Pulsa Girar si lo necesitas y confirma con Usar esta foto.',
        'Drag the image to frame it or tap Move photo with arrows in the top bar. Zoom with two fingers or with the Zoom in and Zoom out buttons. Tap Rotate if you need it and confirm with Use this photo.',
      ),
      tr(
        'Toca tu foto en Perfil o entra en Ajustes › Editar perfil › Editar foto de perfil. Se recupera el encuadre de la última edición en este dispositivo. Restablecer centra la imagen completa. Cancelar mantiene el recorte anterior.',
        'Tap your photo in Profile or go to Settings › Edit profile › Edit profile photo. The framing of the last edit on this device is restored. Reset centers the whole image. Cancel keeps the previous crop.',
      ),
      tr(
        'Tu cuenta sincroniza el recorte visible. Si en este dispositivo solo queda el recorte, pulsa Elegir original una vez. Al eliminar la foto también se borra la copia de edición de este dispositivo.',
        'Your account syncs the visible crop. If only the crop is left on this device, tap Choose original once. Deleting the photo also deletes this device\'s editing copy.',
      ),
      tr(
        'Para cambiar el borde, abre Ajustes › Marco de la foto. Elige un color, Del tema o Sin marco.',
        'To change the border, open Settings › Photo frame. Choose a color, From theme or No frame.',
      ),
      tr(
        'Para crear una nota de audio permite el uso del micrófono y detén la grabación cuando termines.',
        'To create an audio note, allow the use of the microphone and stop the recording when you finish.',
      ),
      tr(
        'Si rechazaste un permiso y ya no aparece el aviso, revisa Ajustes de Android › Aplicaciones › LifeQuest › Permisos.',
        'If you declined a permission and the request no longer appears, check Android Settings › Apps › LifeQuest › Permissions.',
      ),
    ],
  ),
  _Guide(
    'perfil',
    Icons.emoji_events_outlined,
    tr('Niveles, rachas y pase', 'Levels, streaks and pass'),
    tr('Perfil y Pase', 'Profile and Pass'),
    tr(
      'XP experiencia bronce plata oro platino diamante maestro recompensa vitrina',
      'XP experience bronze silver gold platinum diamond master reward showcase',
    ),
    [
      tr(
        'El nivel total suma la experiencia de todas las temporadas. El nivel del pase solo cuenta la temporada actual. Una nueva temporada comienza el 1 de marzo, junio, septiembre y diciembre.',
        'The total level adds the experience of all seasons. The pass level only counts the current season. A new season starts on 1 March, June, September and December.',
      ),
      tr(
        'Llegar al nivel 2 cuesta 200 XP en ambos casos. Cada salto posterior cuesta 5 XP más en el nivel total y 1 XP más en el pase. En Perfil puedes consultar cuánto falta para el siguiente nivel.',
        'Reaching level 2 costs 200 XP in both cases. Each later step costs 5 XP more in the total level and 1 XP more in the pass. In Profile you can see how much is left to the next level.',
      ),
      tr(
        'Completa todas las tareas que cuentan para la racha del día para mantener tu racha. Los días sin tareas necesarias son de descanso.',
        'Complete all the tasks that count for the day\'s streak to keep your streak. Days with no required tasks are rest days.',
      ),
      tr(
        'Cada siete días cumplidos ganas un protector, y puedes guardar dos. Si un día no terminas, se gasta uno solo y la racha se mantiene, aunque ese día no suma.',
        'Every seven days completed you earn a shield, and you can keep two. If you do not finish a day, just one is spent and the streak is kept, although that day does not count.',
      ),
      tr(
        'La llama se enciende al cumplir hoy. Cambia de naranja a rojo al pasar de 50 días y a violeta al superar 150. A los 365, 730 y 1000 días gana nuevos tonos y destellos. Si aún no has terminado hoy, sigues viendo el número de ayer.',
        'The flame lights up when you complete today. It changes from orange to red after 50 days and to violet after 150. At 365, 730 and 1000 days it gains new shades and sparkles. If you have not finished today yet, you still see yesterday\'s number.',
      ),
      tr(
        'En Pase, pulsa Reclamar en cada rango que alcances. El pase se activa al comenzar la temporada. Las insignias que consigas aparecen en la vitrina de tu perfil.',
        'In Pass, tap Claim on each rank you reach. The pass is activated when the season starts. The badges you earn appear in your profile showcase.',
      ),
    ],
  ),
  _Guide(
    'hoy',
    Icons.flag_outlined,
    tr('Retos', 'Challenges'),
    tr(
      'Hoy › Retos o Ranking › Retos',
      'Today › Challenges or Ranking › Challenges',
    ),
    tr(
      'reto semanal semana amigos competir duelo hábito experiencia',
      'challenge weekly week friends compete duel habit experience',
    ),
    [
      tr(
        'El reto de la semana es el mismo para todos y cambia cada lunes. Pulsa Apuntarme y marca Hecho hoy los días que lo cumplas. No afecta a tu racha.',
        'The challenge of the week is the same for everyone and changes every Monday. Tap Join and mark Done today on the days you meet it. It does not affect your streak.',
      ),
      tr(
        'Con una cuenta puedes retar a un amigo a ver quién suma más XP o a cumplir un hábito los dos, durante 3, 7 o 14 días. Empieza cuando acepta.',
        'With an account you can challenge a friend to see who earns more XP or for both of you to keep a habit, for 3, 7 or 14 days. It starts when they accept.',
      ),
      tr(
        'Al aceptar, cada uno ve la marca del otro en ese reto. En los retos de hábito se crea una tarea diaria: márcala como las demás.',
        'When you accept, each one sees the other\'s score in that challenge. Habit challenges create a daily task: mark it like the others.',
      ),
    ],
  ),
  _Guide(
    'amigos',
    Icons.group_outlined,
    tr('Añade amigos', 'Add friends'),
    tr('Perfil › Amigos', 'Profile › Friends'),
    tr(
      'amistad tarjeta código QR compartir actualizar nivel ranking clasificación',
      'friendship card code QR share update level ranking',
    ),
    [
      tr(
        'Con sesión iniciada, pulsa Mi código en Perfil o Ranking. Puedes copiar las 12 letras y números o compartir el QR. En Añadir amigo, escribe el @usuario o pega el código con o sin espacios. También puedes leer un QR y revisar el código antes de enviar la solicitud. Se admiten los códigos anteriores de 10 caracteres.',
        'When signed in, tap My code in Profile or Ranking. You can copy the 12 letters and numbers or share the QR code. In Add friend, write the @username or paste the code with or without spaces. You can also read a QR code and check the code before sending the request. Older 10-character codes are accepted.',
      ),
      tr(
        'En Perfil toca Amigos: ahí están tu lista y las solicitudes. Toca a un amigo para ver su foto, biografía, niveles, racha y logros, o para quitarlo. Con Ver un perfil buscas a alguien por su usuario o código exactos. En Ranking compara los XP de hoy, la semana, el mes o la temporada. A igualdad de XP se comparte puesto.',
        'In Profile tap Friends: your list and requests are there. Tap a friend to see their photo, bio, levels, streak and achievements, or to remove them. With View a profile you look someone up by their exact username or code. In Ranking compare the XP of today, the week, the month or the season. With equal XP the position is shared.',
      ),
      tr(
        'Tu cuenta es pública: quien sepa tu usuario o tu código puede ver tu perfil. Para que solo lo vean tus amigos, activa Cuenta privada en Ajustes › Privacidad de la cuenta. Si envías una solicitud, esa persona puede verte para decidir.',
        'Your account is public: anyone who knows your username or code can see your profile. So that only your friends see it, turn on Private account in Settings › Account privacy. If you send a request, that person can see you to decide.',
      ),
      tr(
        'Para bloquear a alguien, abre su perfil y elige Bloquear en el menú. Dejáis de ser amigos, se borran vuestros retos y no podrá encontrarte ni escribirte solicitudes. No se le avisa. Puedes deshacerlo en Ajustes › Privacidad de la cuenta › Personas bloqueadas.',
        'To block someone, open their profile and choose Block in the menu. You stop being friends, your challenges are deleted and they cannot find you or send you requests. They are not told. You can undo it in Settings › Account privacy › Blocked people.',
      ),
      tr(
        'Qué se guarda, quién puede verlo y cómo borrarlo está en Ajustes › Política de privacidad.',
        'What is stored, who can see it and how to delete it is in Settings › Privacy policy.',
      ),
      tr(
        'En Android, LifeQuest mira cada media hora más o menos si tienes solicitudes, amigos nuevos o retos y te manda una notificación. Se apaga en Ajustes › Notificaciones › Avisos de amigos. El ahorro de batería puede retrasarlos.',
        'On Android, LifeQuest checks about every half hour for requests, new friends or challenges and sends you a notification. You can turn it off in Settings › Notifications › Friend alerts. Battery saving can delay them.',
      ),
      tr(
        'En modo local, abre Mi tarjeta. Tu código tiene 12 letras y números. El QR de tu perfil local incluye tu usuario, niveles, temporada, fecha e identificador de amistad del dispositivo.',
        'In local mode, open My card. Your code has 12 letters and numbers. The QR code of your local profile includes your username, levels, season, date and the device\'s friendship identifier.',
      ),
      tr(
        'Si estáis juntos, pulsa Añadir amigo y usa Escanear QR. Si está lejos, pídele que pulse Compartir QR y abre la imagen con Leer QR de una imagen. Comprueba el usuario antes de confirmar.',
        'If you are together, tap Add friend and use Scan QR. If they are far away, ask them to tap Share QR and open the image with Read QR from an image. Check the username before confirming.',
      ),
      tr(
        'Para usar el código local sin cámara, conectaos a la misma Wi-Fi de confianza. Tu amigo debe activar Visible por Wi-Fi y dejar la tarjeta abierta. Tienes dos minutos para introducir el código y pulsar Revisar tarjeta.',
        'To use the local code without a camera, connect to the same trusted Wi-Fi. Your friend must turn on Visible over Wi-Fi and leave the card open. You have two minutes to enter the code and tap Review card.',
      ),
      tr(
        'Si la red aísla los móviles o impide encontrarlos, usa el QR. El código local se asocia a la instalación y cambia si la eliminas.',
        'If the network isolates the phones or stops them from finding each other, use the QR code. The local code is tied to the installation and changes if you delete it.',
      ),
      tr(
        'Cada tarjeta muestra el progreso al compartirla. Para actualizar los niveles, importa una tarjeta más reciente del mismo dispositivo. Para que ambos os veáis, intercambiad las dos tarjetas.',
        'Each card shows the progress at the time it was shared. To update the levels, import a more recent card from the same device. For both of you to see each other, exchange both cards.',
      ),
    ],
  ),
  _Guide(
    'ajustes',
    Icons.manage_accounts_outlined,
    tr('Edita tu cuenta y cierra sesión', 'Edit your account and sign out'),
    tr('Perfil › Ajustes', 'Profile › Settings'),
    tr(
      'nombre usuario contraseña correo electrónico email foto cerrar sesión vincular Google biografía biografia presentación idioma inglés',
      'name username password email mail photo sign out link Google bio biography introduction language english',
    ),
    [
      tr(
        'Pulsa el engranaje de la esquina superior derecha del perfil. En Editar perfil escribe tu nombre personal y un nombre de usuario para tus amigos. Para el usuario elige de 3 a 32 letras sin tildes, números o guiones bajos. Pulsa Guardar perfil.',
        'Tap the gear in the top right corner of the profile. In Edit profile write your personal name and a username for your friends. For the username choose 3 to 32 letters without accent marks, numbers or underscores. Tap Save profile.',
      ),
      tr(
        'La biografía es opcional. En Editar perfil puedes escribir hasta 160 caracteres. En línea la verán tus amigos aceptados. En el perfil local se queda en el dispositivo. Para quitarla, borra el texto y pulsa Guardar perfil.',
        'The bio is optional. In Edit profile you can write up to 160 characters. Online, your accepted friends will see it. In the local profile it stays on the device. To remove it, delete the text and tap Save profile.',
      ),
      tr(
        'En Android puedes proteger la apertura con una contraseña si tienes un bloqueo de pantalla compatible. Si la olvidas, usa el bloqueo del dispositivo. Esta opción no cifra tus datos ni oculta avisos o widgets.',
        'On Android you can protect the app with a password if you have a compatible screen lock. If you forget it, use the device lock. This option does not encrypt your data or hide reminders or widgets.',
      ),
      tr(
        'En la pantalla de inicio elige Iniciar sesión o Crear una cuenta. También puedes usar el perfil local y entrar en línea más tarde desde Ajustes. En una cuenta en línea, los cambios de correo o contraseña pueden requerir verificar tu identidad. Si entras con Google, abre Acceso en otros dispositivos en Android o la web. Crea una contraseña de LifeQuest y confirma con Google. Usa el mismo correo y esta contraseña para entrar en Windows, Linux, macOS, iPhone o iPad.',
        'On the start screen choose Sign in or Create an account. You can also use the local profile and go online later from Settings. In an online account, changing the email or password may require verifying your identity. If you sign in with Google, open Access on other devices on Android or the web. Create a LifeQuest password and confirm with Google. Use the same email and this password to sign in on Windows, Linux, macOS, iPhone or iPad.',
      ),
      tr(
        'En el perfil local, Vincular con Google elige la cuenta preferida para Agenda. En una cuenta en línea puedes añadir Google como método de acceso, si está configurado.',
        'In the local profile, Link with Google chooses the preferred account for Calendar. In an online account you can add Google as a sign-in method, if it is configured.',
      ),
      tr(
        'Si falla el acceso de Google en Android, abre ¿Problemas con Google? o Ver detalles de Google. Allí se muestra la huella de esta instalación. El administrador del proyecto puede comprobarla en Firebase.',
        'If Google sign-in fails on Android, open Problems with Google? or See Google details. The fingerprint of this installation is shown there. The project administrator can check it in Firebase.',
      ),
      tr(
        'En Ajustes › Idioma elige Español o English. La app cambia al momento. El idioma del asistente se elige aparte, en la misma pantalla.',
        'In Settings › Language choose Español or English. The app changes right away. The assistant language is chosen separately on the same screen.',
      ),
      tr(
        'Cuando hay una versión nueva puedes seguir usando la app o minimizarla mientras se descarga. Si la quitas de las apps recientes, la descarga se para y tendrás que repetirla.',
        'When there is a new version you can keep using the app or minimise it while it downloads. If you swipe it away from recent apps, the download stops and you will have to repeat it.',
      ),
      tr(
        'Pulsa Cerrar sesión y confirma. Para volver al perfil local desde la pantalla de acceso pulsa Usar solo este dispositivo e introduce la contraseña si la configuraste.',
        'Tap Sign out and confirm. To go back to the local profile from the sign-in screen tap Use only this device and enter the password if you set one.',
      ),
      tr(
        'Para borrar una cuenta en línea abre Ajustes › Eliminar cuenta. Confirma el aviso y demuestra que eres tú con tu contraseña o con Google. Se borran para siempre tareas, progreso, notas, foto, amigos y retos. Tu Google Calendar no se toca.',
        'To delete an online account open Settings › Delete account. Confirm the warning and prove it is you with your password or with Google. Tasks, progress, notes, photo, friends and challenges are deleted forever. Your Google Calendar is not touched.',
      ),
    ],
  ),
  _Guide(
    'interfaz',
    Icons.palette_outlined,
    tr('Personaliza la interfaz', 'Customize the interface'),
    tr('Perfil › Ajustes › Interfaz', 'Profile › Settings › Interface'),
    tr(
      'apariencia tema colores cristal transparente claro oscuro sistema compacta inicio',
      'appearance theme colors glass transparent light dark system compact start',
    ),
    [
      tr(
        'Elige Claro, Oscuro o Sistema. Toca uno de los ocho colores para aplicarlo a la aplicación. La vista previa muestra el nombre del color elegido.',
        'Choose Light, Dark or System. Tap one of the eight colors to apply it to the app. The preview shows the name of the chosen color.',
      ),
      tr(
        'Al marcar una tarea verás la experiencia que ganas. La última tarea obligatoria de hoy enciende la llama y suma un día de racha. Si desmarcas una de esas tareas, la llama se apaga. Solo se anima al encenderse o apagarse. Activa Reducir movimiento en Interfaz si prefieres las pantallas y la llama sin animación. Allí también puedes elegir Efecto cristal y Diseño compacto.',
        'When you tick a task you will see the experience you earn. The last required task of today lights the flame and adds a streak day. If you untick one of those tasks, the flame goes out. It is only animated when it lights up or goes out. Turn on Reduce motion in Interface if you prefer the screens and the flame without animation. There you can also choose Glass effect and Compact layout.',
      ),
      tr(
        'En Navegación puedes dejar visible solo el nombre de la sección actual. En Página al iniciar elige la sección que abrirá LifeQuest al arrancar.',
        'In Navigation you can leave only the name of the current section visible. In Start page choose the section LifeQuest will open on start.',
      ),
      tr(
        'Pulsa Restablecer interfaz para volver a la apariencia inicial. Las tareas y las notas se conservan.',
        'Tap Reset interface to go back to the initial appearance. Tasks and notes are kept.',
      ),
    ],
  ),
  _Guide(
    'accesibilidad',
    Icons.accessibility_new_rounded,
    tr(
      'Navega con gestos o lector de pantalla',
      'Navigate with gestures or a screen reader',
    ),
    tr(
      'Perfil › Ajustes › Accesibilidad',
      'Profile › Settings › Accessibility',
    ),
    tr(
      'gestos deslizar letra contraste negrita TalkBack VoiceOver teclado accesible',
      'gestures swipe font contrast bold TalkBack VoiceOver keyboard accessible blind',
    ),
    [
      tr(
        'Elige el tamaño de letra o activa Texto en negrita. Contraste alto destaca los bordes y el texto. Al desactivarlo recuperas tu diseño anterior.',
        'Choose the text size or turn on Bold text. High contrast makes borders and text stand out. When you turn it off you get your previous design back.',
      ),
      tr(
        'Activa Reducir movimiento para detener las animaciones de la llama y las transiciones entre pestañas.',
        'Turn on Reduce motion to stop the flame animations and the transitions between tabs.',
      ),
      tr(
        'Puedes desactivar Deslizar entre pestañas. Seguirás teniendo los botones de navegación en la parte inferior o en el lateral.',
        'You can turn off Swipe between tabs. You will still have the navigation buttons at the bottom or at the side.',
      ),
      tr(
        'Con TalkBack o VoiceOver usa los gestos del lector para recorrer los controles. Escucha el nombre y el estado de cada tarea. Toca dos veces para marcarla o desmarcarla.',
        'With TalkBack or VoiceOver use the reader\'s gestures to move through the controls. Listen to the name and state of each task. Double-tap to tick or untick it.',
      ),
      tr(
        'Con TalkBack puedes saltar entre los títulos de cada sección. Las esperas, los errores y las respuestas del asistente se leen solos.',
        'With TalkBack you can jump between the headings of each section. Waits, errors and the assistant\'s replies are read out on their own.',
      ),
      tr(
        'Para ordenar sin arrastrar, coloca el foco en el elemento, abre el menú de acciones de TalkBack y elige moverlo arriba o abajo. Para mover la foto de perfil usa las flechas y la barra de zoom.',
        'To reorder without dragging, focus the item, open the TalkBack actions menu and choose to move it up or down. To move your profile photo use the arrows and the zoom bar.',
      ),
      tr(
        'Con teclado, pulsa Tab para avanzar y Mayús + Tab para retroceder. Para cambiar de pestaña usa Ctrl + Re Pág o Ctrl + Av Pág.',
        'With a keyboard, press Tab to move forward and Shift + Tab to go back. To change tab use Ctrl + Page Up or Ctrl + Page Down.',
      ),
    ],
  ),
  _Guide(
    'avisos',
    Icons.notifications_outlined,
    tr('Configura los recordatorios', 'Set up reminders'),
    tr(
      'Perfil › Ajustes › Notificaciones',
      'Profile › Settings › Notifications',
    ),
    tr(
      'notificaciones permiso alarma android recordatorio hora',
      'notifications permission alarm android reminder time',
    ),
    [
      tr(
        'Activa Recordatorios locales y concede permiso para que LifeQuest pueda avisarte. Añade una hora futura a una tarea pendiente.',
        'Turn on Local reminders and grant permission so LifeQuest can notify you. Add a future time to a pending task.',
      ),
      tr(
        'La revisión de la racha está prevista para las 22:30. Pulsa Hora de revisión para cambiarla. En Android se utiliza la zona horaria del móvil.',
        'The streak review is scheduled for 22:30. Tap Review time to change it. On Android the phone\'s time zone is used.',
      ),
      tr(
        'El aviso cuenta solo las tareas que necesitas para la racha, incluso las que no tienen hora. Si ya las completaste o es día de descanso, se omite la revisión.',
        'The reminder counts only the tasks you need for the streak, including those without a time. If you have already completed them or it is a rest day, the review is skipped.',
      ),
      tr(
        'Si queda una tarea, verás su nombre. Desactiva Nombrar la última tarea para ocultarlo en la revisión. Los avisos de medicación siempre son discretos.',
        'If one task is left, you will see its name. Turn off Name the last task to hide it in the review. Medication reminders are always discreet.',
      ),
      tr(
        'Si solo quieres recordatorios individuales, desactiva la revisión. Si completas tareas en otro dispositivo, abre LifeQuest en el móvil para que sincronice los cambios y actualice los avisos.',
        'If you only want individual reminders, turn off the review. If you complete tasks on another device, open LifeQuest on the phone so it syncs the changes and updates the reminders.',
      ),
      tr(
        'Si los avisos se retrasan, abre Alarmas exactas y concede el acceso en Android. Si no llegan, revisa el permiso de avisos y el canal Recordatorios en Ajustes de Android.',
        'If reminders are late, open Exact alarms and grant access on Android. If they do not arrive, check the notification permission and the Reminders channel in Android Settings.',
      ),
      tr(
        'Comprueba cuántos avisos hay programados. Se conservan hasta los 60 más próximos del siguiente año. Vuelve a abrir LifeQuest para renovar la lista.',
        'Check how many reminders are scheduled. Up to the 60 nearest of the next year are kept. Open LifeQuest again to renew the list.',
      ),
    ],
  ),
  _Guide(
    'widgets',
    Icons.widgets_outlined,
    tr('Añade widgets a tu escritorio', 'Add widgets to your home screen'),
    tr('Perfil › Ajustes › Widgets', 'Profile › Settings › Widgets'),
    tr(
      'pantalla inicio android notas pendientes racha privacidad títulos',
      'home screen android notes pending streak privacy titles',
    ),
    [
      tr(
        'Toca el nombre para ver el diseño con tus datos. Pulsa + junto a Racha, Tareas pendientes, Notas, Racha y pase o Resumen del día. Confirma la colocación si Android lo pide.',
        'Tap the name to see the design with your data. Tap + next to Streak, Pending tasks, Notes, Streak and pass or Summary of the day. Confirm the placement if Android asks.',
      ),
      tr(
        'Si el lanzador no admite este botón, mantén pulsado un hueco de la pantalla de inicio, elige Widgets y busca LifeQuest. Arrastra la opción que prefieras.',
        'If the launcher does not support this button, press and hold an empty spot on the home screen, choose Widgets and look for LifeQuest. Drag the option you prefer.',
      ),
      tr(
        'En Privacidad puedes mostrar hasta tres títulos de tareas o notas. Los títulos se ocultan al principio. Las notas fijadas tienen prioridad.',
        'In Privacy you can show up to three titles of tasks or notes. Titles are hidden at first. Pinned notes take priority.',
      ),
      tr(
        'Toca el widget para abrir su sección. En «Tareas pendientes» y «Resumen del día», con los títulos activados, toca una tarea para completarla sin abrir la app y vuelve a tocarla para desmarcarla. Se guarda del todo al abrir LifeQuest. Si el resumen ya no está actualizado, abre la aplicación. Al cerrar sesión se oculta el contenido.',
        'Tap the widget to open its section. In «Pending tasks» and «Summary of the day», with titles turned on, tap a task to complete it without opening the app and tap it again to untick it. It is fully saved when you open LifeQuest. If the summary is out of date, open the app. Signing out hides the content.',
      ),
    ],
  ),
  _Guide(
    'compartir',
    Icons.ios_share_rounded,
    tr('Comparte una imagen de tu progreso', 'Share an image of your progress'),
    tr('Perfil › Compartir progreso', 'Profile › Share progress'),
    tr(
      'imagen compartir racha avatar usuario niveles pase rango',
      'image share streak avatar username levels pass rank',
    ),
    [
      tr(
        'Revisa la vista previa con tu usuario, tu racha, tus niveles, tus XP y las tareas completadas. Desactiva Incluir foto de perfil si prefieres enseñar solo tu inicial.',
        'Check the preview with your username, your streak, your levels, your XP and your completed tasks. Turn off Include profile photo if you would rather show only your initial.',
      ),
      tr(
        'Pulsa Compartir imagen y elige una aplicación. El PNG no incluye el correo, el código de amistad ni el contenido de tus tareas.',
        'Tap Share image and choose an app. The PNG does not include your email, friend code or the content of your tasks.',
      ),
    ],
  ),
  _Guide(
    'datos',
    Icons.backup_outlined,
    tr('Copia y restaura tus datos', 'Copy and restore your data'),
    tr('Perfil › Ajustes › Tus datos', 'Profile › Settings › Your data'),
    tr(
      'copia seguridad exportar importar portapapeles respaldo compartir progreso',
      'backup copy export import clipboard share progress',
    ),
    [
      tr(
        'Con la misma cuenta, los cambios se envían tras editar y se comprueban al recuperar el foco y cada minuto. Para actualizar antes, pulsa Sincronizar ahora. No se mezclan las cuentas con el perfil local.',
        'With the same account, changes are sent after editing and checked when the app regains focus and every minute. To update sooner, tap Sync now. Accounts are not mixed with the local profile.',
      ),
      tr(
        'Para pasar de la edición anterior a una cuenta nueva, pulsa Copiar datos en el perfil local. Entra en la cuenta vacía, abre Tus datos, elige Importar copia local y revisa el resumen antes de confirmar. La copia local se conserva. Para una copia de seguridad, pulsa Copiar datos y pega el contenido completo del portapapeles en un archivo privado. Compartir progreso es un resumen y no sirve para restaurar.',
        'To move from the previous edition to a new account, tap Copy data in the local profile. Sign in to the empty account, open Your data, choose Import local copy and check the summary before confirming. The local copy is kept. For a backup, tap Copy data and paste the whole clipboard content into a private file. Share progress is a summary and cannot be used to restore.',
      ),
      tr(
        'En Android, Guardar copia completa crea un ZIP con las tareas, el progreso, las notas y sus fotos y audios; para recuperarlo pulsa Restaurar desde un ZIP. El archivo no va cifrado, así que guárdalo en un sitio tuyo. Copiar datos solo lleva el texto, las listas y los dibujos. La foto de perfil, los amigos locales y los eventos locales no van en ninguna de las dos.',
        'On Android, Save full backup creates a ZIP with your tasks, progress, notes and their photos and audio; to get it back tap Restore from a ZIP. The file is not encrypted, so keep it somewhere of your own. Copy data only carries text, lists and drawings. The profile photo, local friends and local events are in neither of them.',
      ),
      tr(
        'Antes de restaurar, guarda una copia de lo que ya tienes. Copia el texto del archivo, pulsa Restaurar desde el portapapeles y comprueba las cantidades antes de confirmar la sustitución.',
        'Before restoring, save a copy of what you already have. Copy the text from the file, tap Restore from the clipboard and check the amounts before confirming the replacement.',
      ),
      tr(
        'Para recuperar las citas de Google en otro móvil, sincroniza la misma cuenta en Android. LifeQuest vuelve a elegir tus calendarios al entrar; si falta alguno, conéctalo desde Agenda.',
        'To recover Google appointments on another phone, sync the same account on Android. LifeQuest chooses your calendars again when you sign in; if one is missing, connect it from Calendar.',
      ),
    ],
  ),
  _Guide(
    'ia',
    Icons.auto_awesome_outlined,
    tr('Usa el asistente opcional', 'Use the optional assistant'),
    tr('Asistente IA', 'AI assistant'),
    tr(
      'descargar instalar modelo local sin conexión borradores inteligencia artificial',
      'download install model local offline drafts artificial intelligence',
    ),
    [
      tr(
        'Abre el asistente para comprobar si está instalado. Si necesita el paquete de datos, revisa el tamaño que se muestra y las opciones de instalación disponibles. Puedes usar el resto de la app sin instalarlo.',
        'Open the assistant to check whether it is installed. If it needs the data pack, check the size shown and the installation options available. You can use the rest of the app without installing it.',
      ),
      tr(
        'Con el paquete local disponible, explica tus tareas indicando días, horas y qué quieres dejar fuera. Por ejemplo, «Los lunes y miércoles quiero repasar inglés a las 18».',
        'With the local pack available, explain your tasks in Spanish, saying days, times and what you want to leave out. For example, «Los lunes y miércoles quiero repasar inglés a las 18».',
      ),
      tr(
        'En los tres puntos › Motor de la IA puedes cambiar entre el motor en Rust y el clásico. Los borradores se conservan.',
        'In the three dots › AI engine you can switch between the Rust engine and the classic one. Your drafts are kept.',
      ),
      tr(
        'La descarga, la instalación y las respuestas lentas siguen aunque salgas de la pantalla o minimices la app, y te avisan al terminar.',
        'The download, the installation and slow replies carry on even if you leave the screen or minimise the app, and they let you know when they finish.',
      ),
      tr(
        'Revisa cada borrador, corrige los datos en el editor y pulsa Crear tarea solo cuando esté listo. Una propuesta del chat no se añade por sí sola.',
        'Check each draft, correct the data in the editor and tap Create task only when it is ready. A proposal from the chat is not added on its own.',
      ),
      tr(
        'En Android hay además un asistente en inglés, mucho más sencillo, que se descarga aparte. Elígelo en Ajustes › Idioma. Escribe una tarea por línea, por ejemplo «Gym every Monday and Friday at 7pm», y revisa las propuestas antes de añadirlas. Si no está seguro de algo, no lo propone.',
        'On Android there is also an English assistant, much simpler, downloaded separately. Choose it in Settings › Language. Write one task per line, for example «Gym every Monday and Friday at 7pm», and check the suggestions before adding them. When it is not sure about something, it does not suggest it.',
      ),
    ],
  ),
];

Map<String, String> get guideActions => <String, String>{
  'hoy': tr('Ir a Hoy', 'Go to Today'),
  'tarea': tr('Crear una tarea', 'Create a task'),
  'habito': tr('Crear un hábito', 'Create a habit'),
  'evento': tr('Abrir Nuevo evento', 'Open New event'),
  'agenda': tr('Ir al calendario', 'Go to the calendar'),
  'notas': tr('Ir a Notas', 'Go to Notes'),
  'cuenta': tr('Editar perfil', 'Edit profile'),
  'perfil': tr('Ver el pase', 'See the pass'),
  'amigos': tr('Añadir amigo', 'Add friend'),
  'ajustes': tr('Ir a Ajustes', 'Go to Settings'),
  'interfaz': tr('Ir a Interfaz', 'Go to Interface'),
  'accesibilidad': tr('Ir a Accesibilidad', 'Go to Accessibility'),
  'avisos': tr('Ir a Notificaciones', 'Go to Notifications'),
  'widgets': tr('Ir a Widgets', 'Go to Widgets'),
  'compartir': tr('Ver mi imagen', 'See my image'),
  'datos': tr('Ir a Tus datos', 'Go to Your data'),
  'ia': tr('Abrir asistente', 'Open assistant'),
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
      appBar: AppBar(title: Text(tr('Manual de usuario', 'User manual'))),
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
                    hintText: tr('Buscar en el manual', 'Search the manual'),
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: query.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: tr('Limpiar búsqueda', 'Clear search'),
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(query.clear),
                          ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(5, 20, 5, 12),
                  child: Text(
                    query.text.isEmpty
                        ? tr(
                            '${matches.length} guías disponibles sin conexión',
                            '${matches.length} guides available offline',
                          )
                        : matches.length == 1
                        ? tr('1 resultado', '1 result')
                        : tr(
                            '${matches.length} resultados',
                            '${matches.length} results',
                          ),
                    style: TextStyle(
                      color: context.lq.mint,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (matches.isEmpty)
                  Panel(
                    Text(
                      tr(
                        'Prueba con otras palabras, como «racha», «fotos» o «calendario».',
                        'Try other words, such as «streak», «photos» or «calendar».',
                      ),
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
        child: MergeSemantics(
          child: Semantics(
            button: true,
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
                          Text(
                            tr('Ampliar captura', 'Enlarge screenshot'),
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            tr(
                              'Ejemplo de uso. Separa dos dedos para acercar la imagen.',
                              'Example of use. Spread two fingers to zoom into the image.',
                            ),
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
        ),
      ),
    );
  }
}
