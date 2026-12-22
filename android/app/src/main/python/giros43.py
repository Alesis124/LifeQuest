"""Vocabulario conversacional. Un matiz no es una orden de crear una tarea."""

import re
from text_features import norm

GIROS = {}
CLASES = {}


def add(tipo, significado, frases):
    for frase in frases.split("|"):
        GIROS[frase] = significado
        CLASES[frase] = tipo


add(
    "duda",
    "No hay una decisión tomada",
    "no sé ni qué decirte|estoy súper indeciso|estoy súper indecisa|no lo tengo nada claro todavía|no lo tengo nada claro|no tengo claro si|no sé si merece la pena|no sé si me voy a poner|no sé si iré|estoy hecho un lío|estoy hecha un lío|no sé si ponerme|ya veré mañana|a ver si me decido|lo dejo en el aire|ni idea de si lo haré",
)
add(
    "duda",
    "Es una posibilidad, aún sin confirmar",
    "en teoría tenía que|había pensao|había pensado|tenía pensado|tenía pensao|ni está confirmado ni nada|no está confirmado ni nada|igual al final|lo mismo al final|no lo des por seguro|no lo des por seguro todavía|no lo des por hecho|tampoco des por hecho|tampoco lo des por hecho|a lo mejor|por si acaso|solo es una idea|es más una idea que una tarea cerrada|solo se me ha pasao por la cabeza|se me ha pasao por la cabeza|se me ha pasado por la cabeza|solo se me ha pasado por la cabeza|se me ha ocurrido que igual|me lo estoy pensando|si acaso me acerco|aún está en el aire|es un decir|no me comprometo|no te lo garantizo|está por confirmar|aún no lo he decidido|ya veré si puedo|ya veré si me da tiempo",
)
add(
    "duda",
    "Posible aplazamiento, sin fijar una fecha nueva",
    "igual lo dejo pa otro día|igual lo dejo para otro día|lo voy a dejar para mañana|lo dejo pa otro día|lo dejo para otro día|a ver si lo dejo para mañana|igual corto antes|igual lo pospongo",
)
add(
    "duda",
    "La actividad depende de otra persona",
    "no sé si estará ella|no sé si estará|no he quedao con ella|no he quedado con ella|no he quedado con él|no hemos quedao|no hemos quedado|no hemos concretado nada",
)
add(
    "exclusión",
    "Dejar esa actividad fuera de las tareas",
    "eso no es ninguna tarea ni nada|eso no es ninguna tarea|eso no es tarea ni nada|eso no es tarea|eso no es faena ni es na|eso no es faena|eso no es faena ni es nada|no es ninguna faena|no me apuntes eso|no me lo metas como tarea|no lo metas como tarea|no me pongas nada ahí|no hace falta que me apuntes eso|eso ni lo apuntes|no lo anotes|no lo tengas en cuenta|eso déjalo fuera|eso no me lo pongas|no me lo apuntes|olvídate de eso|eso no cuenta como tarea",
)
add(
    "excluir lo siguiente",
    "Lo que viene a continuación no se debe proponer como tarea",
    "no me apuntes lo de|no me apuntes|no hace falta que me recuerdes|no hace falta que me apuntes|no necesito que me metas como tarea|lo que sí que no necesito que me metas como tarea es|no me anotes lo de|ni se te ocurra apuntarme|no me pongas lo de",
)
add(
    "condición",
    "Depende de que pare de llover",
    "si escampa|si deja de llover|en cuanto escampe|cuando escampe|si amaina la lluvia|si para de llover|si da una tregua el agua",
)
add(
    "condición",
    "Esperar a disponer de los datos",
    "en cuanto tenga los datos|cuando tenga los datos|hasta que tenga los datos|a ver si me mandan unos datos que faltan|si me mandan los datos|cuando me pasen los datos|cuando me lleguen los datos|en cuanto me lleguen los datos|si llegan los datos",
)
add(
    "condición",
    "Depende de disponer de tiempo",
    "si me sobra mucho tiempo|si me sobra tiempo|si me da la vida|si saco un rato|si saco un hueco|si me da tiempo|si tengo un hueco|en cuanto saque un rato|si me queda un rato|si termino pronto|si puedo|si me queda tiempo",
)
add(
    "condición",
    "La actividad depende del resultado de otra cosa",
    "si veo que no hay nada crítico|cuando veamos cómo avanza el tema|si bajan al casino|si no hay pan|si hace falta|si no hace falta|según me levante|cuando me entre el sueño|hasta que sepa si me pongo en serio o no|si está en casa|si está mi hermana|si se da el caso",
)
add(
    "contexto",
    "La persona no tiene ganas de ponerse con ello",
    "modo cero ganas|estoy en modo cero ganas|me da una pereza increíble|me da una pereza que no veas|me da palo|me da una pereza tremenda|me da pereza|cero ganas",
)
add(
    "contexto",
    "Hay mucha confusión",
    "me hago un lío que pa qué|me hago un lío que para qué|me hago un lío|me estoy liando|me lío yo solo",
)
add(
    "contexto",
    "Hace mucho frío",
    "hace un rasca que corta el cutis|hace una rasca que corta el cutis|hace un rasca|hace una rasca|rasca que corta el cutis|hace un frío que pela",
)
add(
    "contexto",
    "Quedan detalles sin resolver",
    "hay bastantes cabos sueltos|cabos sueltos|pendiente de cómo van cerrándose un par de cosas|está a medias|a medias|que tenemos a medias",
)
add(
    "contexto",
    "El asunto no tiene prioridad inmediata",
    "no es urgente|no corre prisa|no hay nada crítico",
)
add(
    "contexto",
    "Ya se hizo la actividad de hoy",
    "hoy ya la puse|hoy ya lo hice|hoy ya está hecho|hoy ya está hecha|no me la metas para hoy|ya lo he hecho hoy|ya la he puesto hoy",
)
add(
    "contexto",
    "Indica una excepción a la rutina",
    "bueno hoy no|hoy no|hoy me he despertado antes|me he despertado antes|pero en general|normalmente me levanto",
)
add(
    "contexto",
    "Una referencia para organizar el horario",
    "cuenta desde|para que lo tengas en cuenta|ten en cuenta que|a partir de ahí|para poner cosas|cuando mejor me rinde la cabeza|suelo desayunar|me suelo despertar|suelo organizarme",
)
add(
    "contexto",
    "Habla del ocio o de una distracción",
    "me líe viendo vídeos|escuchando música|echar unas partidas|echar la partida|estar en discord|ver la tele un rato|ver series|mirar el teléfono en la cama|quedar con los colegas|nada de ocio|viendo vídeos",
)
add(
    "contexto",
    "Explica que se las arregla con lo que tiene",
    "con eso apaño|con eso me apaño|me apaño con eso",
)
add("contexto", "Una referencia coloquial a la espalda", "espinazo|el espinazo")
add("contexto", "Un trozo o una pequeña cantidad", "un cacho|un cacho duro|un cachillo")
add(
    "contexto",
    "Junto al fuego para calentarse",
    "al calor de la lumbre|junto a la lumbre",
)
add("contexto", "Expresión coloquial equivalente a nada", "ni na|na de na|ni es na")
add(
    "contexto",
    "Referencia a herramientas o dispositivos electrónicos",
    "esto de las máquinas|lo de las máquinas",
)
add(
    "tiempo",
    "Muy temprano, sin indicar una hora exacta",
    "antes de que cante el gallo|antes de que cante el gallo casi|a primera hora|muy de mañana|recién levantado|nada más levantarme|a primera hora de la mañana",
)
add(
    "tiempo",
    "Al final del día o del plazo, sin hora exacta",
    "a última hora|a última hora como siempre|al final del día|a última hora de la tarde|antes de dormir|antes de acostarme",
)
add(
    "tiempo",
    "No se ha fijado un horario",
    "no tengo hora fija|no tengo hora ni día fijo|ni siquiera tengo hora ni día fijo|sin hora fija|sin día fijo|cuando pueda|algún que otro día|otro día|pa otro día",
)
add(
    "tiempo",
    "Franja horaria aproximada",
    "a mediodía|al mediodía|a la hora de comer|por la mañana|por la tarde|por la noche|sobre la noche|mañana por la mañana|toda la mañana posible|de la tarde|de la noche|de la mañana|toda la mañana",
)
add(
    "tiempo",
    "Puede expresar una cantidad o una hora aproximada",
    "más o menos|o así|un poco|sobre las|tipo las|aproximadamente|un momento|un rato|de por medio|un ratillo|un poquillo|un pelín|cosa de|cosas de",
)
add(
    "tiempo",
    "Unos diez minutos",
    "cosas de diez minutos|cosa de diez minutos|cosas de 10 minutos|cosas de 10 minutos aproximadamente|unos diez minutos",
)
add("tiempo", "Dos horas aproximadamente", "un par de horas|un par de horillas")
add(
    "tiempo",
    "Repetición diaria por la mañana",
    "cada mañana|todas las mañanas|por las mañanas",
)
add(
    "tiempo",
    "Repetición diaria",
    "todos los días|cada día|todos los días por la mañana|una vez al día|a diario",
)
add(
    "tiempo",
    "Otra repetición de la actividad anterior",
    "sacarlo otra vez|sacarlo otra vez al día|otra vez al día|saco otra vez al perro|la tercera vez|una vez a la hora de comer|una vez por la mañana|otra vez",
)
add(
    "tiempo",
    "Los días diferentes de los que ya se mencionaron",
    "los otros días|los demás días|el resto de días",
)
add(
    "tiempo",
    "Se refiere al presente",
    "ahora mismo|hoy por hoy|de momento|por ahora|en estos momentos",
)
add(
    "tiempo",
    "Sustituye la fecha anterior por el jueves",
    "déjala para el jueves|déjalo para el jueves|pásala al jueves|pásalo al jueves",
)
add(
    "conversación",
    "Muletilla o introducción a una explicación",
    "bua a ver|a ver hijo que te digo yo|mira a ver si te aclaras|a ver cómo te explico esto|sin liarnos mucho|en plan|digamos|a ver mira|sí mira la cosa es que|cómo es esto|la cosa es que|bueno pues entonces mira|bro|bueno te cuento|y demás|y poco más|qué te digo yo|a mí me interesaría|o sea|literal que|lo que es|vale digamos|la verdad es que|por ejemplo|vale entonces|en resumen|así que|básicamente|de todas formas",
)
add(
    "conversación",
    "El hablante rectifica o añade algo que olvidó",
    "perdón|quería decir|se me había olvidado|se me había olvidado decírtelo|bueno no|ay bueno no claro|mejor dicho|rectifico",
)
add(
    "conversación",
    "Solicita mostrar únicamente actividades relevantes",
    "solo las tareas|solo lo que sea tarea|nada de ocio solo las tareas",
)
add(
    "actividad",
    "Revisar el trabajo de clase sin terminar",
    "mirar un trabajo que tenemos a medias|mirar el trabajo que tenemos a medias",
)
add(
    "actividad",
    "Una actividad escolar todavía por concretar",
    "hacer algo de clase|algo de clase",
)
add(
    "actividad",
    "Empezar o avanzar en el informe",
    "dejar encaminado lo del informe|ponerme con lo del informe",
)
add(
    "actividad",
    "Hablar de los plazos del equipo",
    "hablar con el equipo un momento sobre el calendario de entregas|hablar con el equipo sobre el calendario de entregas",
)
add(
    "actividad",
    "Contestar mensajes de correo pendientes",
    "respondiendo correos atrasados|responder correos atrasados|contestar correos atrasados",
)
add(
    "actividad",
    "Revisar el informe trimestral antes de enviarlo",
    "revisar el informe del trimestre antes de pasarlo",
)
add(
    "actividad",
    "Acercarse al huerto para comprobar los tomates",
    "ir al huerto a dar una vuelta y mirar los tomates|mirar los tomates",
)
add(
    "actividad",
    "Ir a casa de la hermana",
    "pasar por casa de mi hermana|pasarme por casa de mi hermana",
)
add("actividad", "Comprar pan", "ir a por pan|ir a por el pan")
add(
    "actividad",
    "Pasear al perro",
    "sacar también a mi perro|sacar a mi perro|estar sacándolo|sacar otra vez al perro",
)
add("actividad", "Hacer estiramientos", "estiro un poco|me estiro un poco")
add("actividad", "Hacer un lavado de ropa", "poner una lavadora|poner la lavadora")
add(
    "actividad",
    "Cargar el teléfono y los auriculares",
    "poner el cargador al móvil y a los cascos",
)
add(
    "actividad",
    "Entrar al juego y recoger las recompensas",
    "abrir un juegos y reclamar las cosas de ese juegos|abrir un juego y reclamar las cosas de ese juego|reclamar las cosas del juego",
)
add(
    "actividad",
    "Colocar lo necesario para comer",
    "ponga la lo que es la mesa de la comida",
)
add(
    "actividad",
    "Dedicar tiempo a los estudios",
    "me pongo a estudiar|tengo que estudiar por la mañana|repasar apuntes|estudiar por la mañana",
)
add(
    "actividad",
    "Adelantar tareas pendientes sin concretarlas",
    "adelantar cosas|adelantar unas cosas",
)
add(
    "actividad",
    "Una compra todavía sin concretar",
    "comprar algo de tal|comprar algo|comprar alguna cosa",
)
add(
    "actividad",
    "Revisar las novedades de una herramienta",
    "mirar las novedades de la herramienta",
)
add("actividad", "Clasificar las carpetas anteriores", "organizar carpetas antiguas")
add("actividad", "Lavar las sábanas", "hacer la colada de las sábanas")
add(
    "actividad",
    "Salir al balcón con el gato",
    "sacar al gato al balcón un rato|sacar al gato al balcón",
)
add("actividad", "Atender el riego de las plantas", "regar las plantas|regar las matas")
add("actividad", "Organizar la habitación", "ordenar un poco el cuarto")
add("actividad", "Entrenar en un gimnasio", "voy al gimnasio|ir al gimnasio")
add(
    "actividad",
    "Mantener abiertas las dos opciones",
    "voy a clase o a entrenar|ir a clase o entrenar",
)


add("actividad", "Hacer deporte o ir a una clase, por decidir", "clase o entrenamiento")
add(
    "actividad",
    "Entregar unos documentos o fruta a otra persona",
    "llevarle unos papeles o unos membrillos",
)
add(
    "actividad",
    "Localizar objetos pendientes de encontrar",
    "buscar unas cosas que necesito",
)
add("actividad", "Preparar algo de comer", "preparar la comida|cocino algo y como")
add(
    "actividad",
    "Rutina de aseo personal",
    "me lavo la cara|me ducho|ducharme por la noche",
)
add(
    "actividad",
    "Un recordatorio que requiere los datos que indique la persona",
    "me tomo una pastilla|ponme las pastillas",
)
add("tiempo", "Lunes y miércoles de cada semana", "los lunes y miércoles")
add(
    "tiempo",
    "Lunes, miércoles y viernes de cada semana",
    "los lunes miércoles y viernes",
)
add("tiempo", "Una duración de cinco minutos", "cinco minutos")
add(
    "tiempo",
    "Aproximadamente las siete y media, con la franja por determinar",
    "sobre las siete y media o así",
)
add(
    "contexto",
    "Sin un compromiso firme",
    "a ver si tengo que|en principio|en teoría|igual me pongo a|igual me quedo un rato|tampoco des por hecho lo del trabajo",
)
add(
    "contexto",
    "No se ha acordado un plan",
    "no he quedao con ella ni na|igual al final cada uno se queda en su casa",
)
add(
    "tiempo",
    "Un intervalo de descanso dentro de una actividad",
    "con algún descanso de por medio|me tomo un descanso",
)
add(
    "conversación",
    "Rectifica lo que se acaba de decir",
    "bueno no tanto|bueno no claro|no no|mejor dicho",
)
add(
    "conversación",
    "Solicita tener en cuenta el contexto",
    "tenga en cuenta|una consideración|una consideración más o menos",
)


def pattern(kind):
    options = sorted(
        set(norm(p) for p in GIROS if CLASES[p] == kind), key=len, reverse=True
    )
    return re.compile(
        r"\b(?:"
        + "|".join(re.escape(o).replace(r"\ ", r"[ \t]+") for o in options)
        + r")\b"
    )


DUDA = pattern("duda")
OMITIR = pattern("exclusión")
NEGACION = pattern("excluir lo siguiente")
CONDICION = pattern("condición")
