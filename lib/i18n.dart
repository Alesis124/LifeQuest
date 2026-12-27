/// Idioma de la interfaz: 'es' o 'en'.
///
/// Cada texto visible se escribe en los dos idiomas donde se usa, con [tr].
/// Los valores que se guardan (nombres de panel, el autor de un mensaje) siguen
/// en español para no romper los datos de otros dispositivos: al mostrarlos se
/// pasa por [trData].
library;

String appLanguage = 'es';

bool get english => appLanguage == 'en';

String tr(String es, String en) => english ? en : es;

/// En español los decimales llevan coma.
String decimal(String number) => english ? number : number.replaceAll('.', ',');

String trData(String value) => english ? _stored[value] ?? value : value;

const _stored = {
  'Tú': 'You',
  'Perfil local': 'Local profile',
  'Mi perfil': 'My profile',
  'Nivel y experiencia': 'Level and experience',
  'Misiones de hoy': "Today's quests",
  'Retos': 'Challenges',
  'Racha': 'Streak',
  'Concentración': 'Focus',
  'Agenda': 'Calendar',
  'Temporada': 'Season',
  'Récord personal': 'Personal record',
};
