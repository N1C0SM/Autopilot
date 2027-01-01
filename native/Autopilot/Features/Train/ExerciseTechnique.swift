import SwiftUI

/// Técnica de un ejercicio: cómo se hace, en qué fijarse y qué evitar
/// (el mismo contenido que `exerciseGuide.ts` en la web).
///
/// La biblioteca de ejercicios no guarda siempre texto de técnica, así que la guía
/// se resuelve por nombre (ejercicios habituales), después por patrón de movimiento
/// o grupo muscular, y si nada encaja, con pautas generales. Nunca devuelve vacío.
struct ExerciseGuideContent {
    let steps: [String]
    let cues: [String]
    let mistakes: [String]
    /// Aviso de seguridad para levantamientos pesados.
    var safety: String? = nil
}

enum ExerciseGuide {
    static let heavySafety = "Con cargas altas, usa topes de seguridad o pide a alguien que te asista."

    static let guides: [String: ExerciseGuideContent] = [
        "hipThrust": ExerciseGuideContent(
            steps: [
                "Apoya la parte alta de la espalda en un banco, con la barra sobre la cadera y una almohadilla.",
                "Pies planos a la anchura de la cadera, de forma que arriba las rodillas queden a unos 90°.",
                "Empuja con los talones y sube la cadera hasta alinear hombros, cadera y rodillas. Baja controlado.",
            ],
            cues: [
                "Barbilla recogida y mirada al frente: costillas y pelvis se mueven juntas.",
                "Aprieta los glúteos un segundo arriba.",
                "Las rodillas siguen la línea de los pies.",
            ],
            mistakes: [
                "Arquear la zona lumbar en lugar de extender la cadera.",
                "Colocar los pies demasiado lejos o demasiado cerca del banco.",
            ]),
        "romanianDeadlift": ExerciseGuideContent(
            steps: [
                "De pie con el peso en las manos y las rodillas ligeramente flexionadas.",
                "Lleva la cadera hacia atrás y baja el peso pegado a las piernas con la espalda neutra.",
                "Para al notar un estiramiento fuerte en los isquios y sube empujando la cadera hacia delante.",
            ],
            cues: [
                "El peso roza las piernas durante todo el recorrido.",
                "La flexión de rodilla no cambia: el movimiento es de cadera.",
                "Escápulas ligeramente atrás y cuello alineado.",
            ],
            mistakes: ["Redondear la espalda para bajar más.", "Convertirlo en una sentadilla doblando las rodillas."]),
        "deadlift": ExerciseGuideContent(
            steps: [
                "Pies a la anchura de la cadera y la barra sobre la mitad del pie.",
                "Agarra la barra, baja la cadera hasta que las tibias la toquen y saca el pecho.",
                "Empuja el suelo y extiende la cadera a la vez. Baja por el mismo camino.",
            ],
            cues: [
                "Tensa los dorsales antes de tirar, como si apretaras las axilas.",
                "La barra va pegada al cuerpo todo el recorrido.",
                "Coge aire y bloquea el abdomen antes de cada repetición.",
            ],
            mistakes: ["Tirar con la espalda redondeada.", "Subir la cadera antes que la barra."],
            safety: heavySafety),
        "splitSquat": ExerciseGuideContent(
            steps: [
                "Apoya el empeine del pie trasero en un banco y adelanta el otro pie.",
                "Baja en vertical hasta que la rodilla trasera casi toque el suelo.",
                "Sube empujando con el pie delantero.",
            ],
            cues: [
                "El peso va sobre todo en el pie delantero.",
                "Torso algo inclinado para más glúteo; más vertical para más cuádriceps.",
                "La rodilla delantera sigue la línea del pie.",
            ],
            mistakes: ["Poner el pie delantero tan cerca que se levanta el talón.", "Rebotar abajo sin control."]),
        "lunge": ExerciseGuideContent(
            steps: [
                "De pie, da un paso largo hacia delante o hacia atrás.",
                "Baja hasta que las dos rodillas formen unos 90°.",
                "Empuja con el pie delantero para volver.",
            ],
            cues: ["Torso estable y abdomen firme.", "La rodilla delantera sigue la dirección del pie.", "Controla la bajada."],
            mistakes: ["Dejar que la rodilla delantera se vaya hacia dentro.", "Dar pasos demasiado cortos."]),
        "gobletSquat": ExerciseGuideContent(
            steps: [
                "Sujeta una mancuerna o kettlebell pegada al pecho, con los codos hacia abajo.",
                "Pies algo más abiertos que la cadera y las puntas ligeramente hacia fuera.",
                "Baja entre las piernas con el torso erguido y sube empujando el suelo.",
            ],
            cues: [
                "Los codos bajan por dentro de las rodillas.",
                "Pie entero apoyado: talón y base de los dedos.",
                "Rodillas hacia fuera, en la línea de los pies.",
            ],
            mistakes: ["Separar el peso del pecho.", "Levantar los talones al bajar."]),
        "legPress": ExerciseGuideContent(
            steps: [
                "Siéntate con la espalda y la cadera bien apoyadas.",
                "Pies en la plataforma a la anchura de la cadera.",
                "Baja hasta donde la pelvis no se despegue y empuja sin bloquear las rodillas.",
            ],
            cues: ["La zona lumbar no se separa del respaldo.", "Rodillas alineadas con los pies.", "Empuja con todo el pie."],
            mistakes: ["Bajar tanto que la pelvis se enrolla.", "Bloquear las rodillas de golpe arriba."]),
        "squat": ExerciseGuideContent(
            steps: [
                "Barra sobre la parte alta de la espalda, manos firmes y codos debajo.",
                "Pies a la anchura de los hombros y las puntas algo hacia fuera.",
                "Baja sentándote entre las piernas hasta al menos la paralela y sube empujando el suelo.",
            ],
            cues: [
                "Coge aire y bloquea el abdomen antes de bajar.",
                "Rodillas hacia fuera, siguiendo la línea de los pies.",
                "El peso repartido en todo el pie.",
            ],
            mistakes: ["Que las rodillas se cierren al subir.", "Inclinar el torso de golpe al salir del fondo."],
            safety: heavySafety),
        "benchPress": ExerciseGuideContent(
            steps: [
                "Túmbate con los ojos bajo la barra, escápulas juntas y hacia abajo, y los pies firmes en el suelo.",
                "Agarra algo más ancho que los hombros y saca la barra con los brazos estirados.",
                "Baja controlado hasta la parte baja del pecho y empuja hacia arriba y ligeramente hacia atrás.",
            ],
            cues: [
                "Codos entre 45° y 70° respecto al torso, no abiertos en cruz.",
                "Muñecas rectas, con la barra sobre el antebrazo.",
                "Glúteos apoyados en el banco todo el tiempo.",
            ],
            mistakes: ["Rebotar la barra en el pecho.", "Perder la posición de las escápulas al empujar."],
            safety: heavySafety),
        "overheadPress": ExerciseGuideContent(
            steps: [
                "De pie, barra a la altura de las clavículas y agarre algo más ancho que los hombros.",
                "Aprieta glúteos y abdomen y empuja la barra en vertical, apartando la cabeza.",
                "Termina con la barra sobre la mitad del pie y la cabeza entre los brazos. Baja controlado.",
            ],
            cues: ["Antebrazos verticales vistos de frente.", "Costillas abajo: sin arquear la espalda.", "La barra sube en línea recta."],
            mistakes: ["Arquear la zona lumbar para empujar.", "Empujar la barra hacia delante en lugar de hacia arriba."]),
        "dips": ExerciseGuideContent(
            steps: [
                "Sujétate en las paralelas con los brazos estirados y los hombros abajo.",
                "Baja flexionando los codos, con el torso algo inclinado, hasta que los hombros lleguen a la altura de los codos.",
                "Empuja hasta estirar los brazos.",
            ],
            cues: ["Hombros lejos de las orejas.", "Codos hacia atrás, no abiertos.", "Bajada controlada."],
            mistakes: ["Bajar más de lo que tus hombros toleran.", "Encoger los hombros."]),
        "pushUp": ExerciseGuideContent(
            steps: [
                "Manos algo más anchas que los hombros y el cuerpo en línea de cabeza a talones.",
                "Baja el pecho hacia el suelo con los codos a unos 45°.",
                "Empuja el suelo hasta estirar los brazos.",
            ],
            cues: ["Glúteos y abdomen apretados: el cuerpo es una tabla.", "El pecho llega cerca del suelo.", "Separa las escápulas arriba."],
            mistakes: ["Dejar caer la cadera.", "Abrir los codos en cruz."]),
        "pullUp": ExerciseGuideContent(
            steps: [
                "Cuelga de la barra con agarre algo más ancho que los hombros y los brazos estirados.",
                "Empieza bajando los hombros y lleva el pecho hacia la barra tirando de los codos hacia abajo.",
                "Sube hasta pasar la barbilla y baja controlado hasta estirar los brazos.",
            ],
            cues: ["Piensa en llevar los codos a los bolsillos.", "Cuerpo estable, sin balanceo.", "Recorrido completo en cada repetición."],
            mistakes: ["Hacer medias repeticiones sin estirar abajo.", "Impulsarte con las piernas."]),
        "latPulldown": ExerciseGuideContent(
            steps: [
                "Ajusta el rodillo sobre los muslos y agarra la barra algo más ancho que los hombros.",
                "Baja los hombros y tira de la barra hacia la parte alta del pecho.",
                "Sube controlado hasta estirar los brazos.",
            ],
            cues: ["Codos hacia abajo y atrás.", "Torso ligeramente inclinado y quieto.", "Pecho hacia la barra."],
            mistakes: ["Tirar por detrás de la nuca.", "Balancear el torso para mover el peso."]),
        "row": ExerciseGuideContent(
            steps: [
                "Espalda recta y pecho abierto: sentado, inclinado o apoyado, según el remo.",
                "Tira del peso hacia la parte baja del pecho llevando los codos atrás.",
                "Vuelve controlado hasta estirar los brazos.",
            ],
            cues: ["Junta las escápulas al final del tirón.", "El torso no ayuda a subir el peso.", "Cuello alineado con la espalda."],
            mistakes: ["Redondear la espalda.", "Encoger los hombros al tirar."]),
        "facePull": ExerciseGuideContent(
            steps: [
                "Polea a la altura de la cara con cuerda; agarra con los pulgares hacia ti.",
                "Tira hacia la cara separando las manos, con los codos altos.",
                "Vuelve controlado.",
            ],
            cues: ["Codos a la altura de los hombros o por encima.", "Rota los hombros hacia fuera al final.", "Carga moderada y técnica limpia."],
            mistakes: ["Tirar echando el cuerpo atrás.", "Usar tanto peso que no puedes rotar."]),
        "lateralRaise": ExerciseGuideContent(
            steps: [
                "De pie, mancuernas a los lados y codos algo flexionados.",
                "Sube los brazos hacia los lados hasta la altura de los hombros.",
                "Baja despacio.",
            ],
            cues: ["Sube guiando con los codos, no con las manos.", "Hombros lejos de las orejas.", "Torso quieto."],
            mistakes: ["Balancear el cuerpo.", "Subir por encima de los hombros encogiéndolos."]),
        "legCurl": ExerciseGuideContent(
            steps: [
                "Ajusta la máquina: rodilla alineada con el eje y el rodillo sobre los tobillos.",
                "Flexiona las rodillas llevando los talones hacia los glúteos.",
                "Vuelve despacio hasta casi estirar.",
            ],
            cues: ["Cadera pegada al banco o al asiento.", "Pausa breve en la contracción.", "Controla la bajada."],
            mistakes: ["Levantar la cadera para ayudarte.", "Soltar el peso de golpe."]),
        "legExtension": ExerciseGuideContent(
            steps: [
                "Ajusta el asiento: rodilla alineada con el eje y el rodillo sobre los tobillos.",
                "Extiende las rodillas hasta casi bloquear.",
                "Baja controlado.",
            ],
            cues: ["Agárrate a las asas para no despegarte.", "Pausa de un segundo arriba.", "Recorrido completo."],
            mistakes: ["Dar patadas con impulso.", "Despegar la cadera del asiento."]),
        "triceps": ExerciseGuideContent(
            steps: [
                "Fija los codos cerca de la cabeza o pegados al cuerpo, según la variante.",
                "Extiende los codos hasta estirar los brazos.",
                "Vuelve controlado hasta notar el estiramiento.",
            ],
            cues: ["Solo se mueven los antebrazos.", "Muñecas firmes.", "Bajada lenta."],
            mistakes: ["Abrir los codos.", "Usar el torso para mover el peso."]),
        "bicepsCurl": ExerciseGuideContent(
            steps: [
                "De pie, brazos estirados y codos pegados al cuerpo.",
                "Flexiona los codos y sube el peso hacia los hombros.",
                "Baja despacio hasta estirar.",
            ],
            cues: ["Codos quietos a los lados.", "Palmas hacia arriba al subir.", "Sin balanceo."],
            mistakes: ["Balancear el torso.", "Cortar el recorrido abajo."]),
        "chestFly": ExerciseGuideContent(
            steps: [
                "Brazos extendidos delante del pecho con los codos ligeramente flexionados.",
                "Abre los brazos en arco hasta notar el estiramiento en el pecho.",
                "Vuelve por el mismo arco juntando las manos.",
            ],
            cues: ["El ángulo del codo no cambia.", "Pecho alto y escápulas atrás.", "Movimiento lento."],
            mistakes: ["Convertirlo en un press doblando los codos.", "Bajar más de lo que tu hombro tolera."]),
        "plank": ExerciseGuideContent(
            steps: [
                "Antebrazos en el suelo bajo los hombros y piernas estiradas.",
                "Cuerpo en línea recta de cabeza a talones.",
                "Mantén la posición respirando con normalidad.",
            ],
            cues: ["Aprieta glúteos y abdomen.", "Empuja el suelo con los antebrazos.", "Cuello neutro."],
            mistakes: ["Dejar caer la cadera.", "Aguantar la respiración."]),
        "crunch": ExerciseGuideContent(
            steps: [
                "Túmbate con las rodillas flexionadas, o en el banco declinado con los pies sujetos.",
                "Enrolla el torso acercando las costillas a la pelvis.",
                "Baja controlado sin llegar a descansar.",
            ],
            cues: ["Piensa en enrollar la columna, no en subir recto.", "Si usas peso, sujétalo pegado al pecho.", "Suelta el aire al subir."],
            mistakes: ["Tirar del cuello con las manos.", "Subir con impulso."]),
        "legRaise": ExerciseGuideContent(
            steps: [
                "Cuelga de la barra o túmbate boca arriba con las piernas estiradas.",
                "Sube las piernas enrollando la pelvis hacia arriba.",
                "Baja despacio sin balancearte.",
            ],
            cues: ["El movimiento acaba en la pelvis, no en las piernas.", "Hombros activos si estás colgado.", "Controla la bajada."],
            mistakes: ["Balancearte para subir.", "Arquear la zona lumbar al bajar."]),
        "rollout": ExerciseGuideContent(
            steps: [
                "De rodillas, con las manos en la rueda bajo los hombros.",
                "Rueda hacia delante con el abdomen firme hasta donde llegues sin arquear la espalda.",
                "Vuelve tirando con el abdomen.",
            ],
            cues: ["Glúteos apretados y pelvis hacia dentro.", "Brazos estirados.", "Recorrido corto al principio."],
            mistakes: ["Arquear la zona lumbar.", "Llegar más lejos de lo que controlas."]),
        "calfRaise": ExerciseGuideContent(
            steps: [
                "Apoya la parte delantera del pie en un escalón con los talones libres.",
                "Sube lo más alto que puedas.",
                "Baja despacio hasta notar el estiramiento.",
            ],
            cues: ["Pausa arriba y abajo.", "Recorrido completo.", "Rodillas estiradas, o flexionadas en la variante sentado."],
            mistakes: ["Rebotar abajo.", "Hacer medias repeticiones."]),
        "sidePlank": ExerciseGuideContent(
            steps: [
                "Túmbate de lado con el antebrazo en el suelo, el codo bajo el hombro y los pies juntos.",
                "Sube la cadera hasta que el cuerpo quede recto de la cabeza a los pies.",
                "Mantén la posición respirando y repite con el otro lado.",
            ],
            cues: ["Empuja el suelo con el antebrazo.", "Cadera alta y mirando al frente, sin girarla.", "Con las rodillas apoyadas es más fácil."],
            mistakes: ["Dejar caer la cadera.", "Hundir el hombro de apoyo."]),
        "cableCrunch": ExerciseGuideContent(
            steps: [
                "De rodillas frente a la polea alta, con la cuerda a los lados de la cabeza.",
                "Enrolla el torso llevando los codos hacia los muslos.",
                "Sube despacio hasta notar el abdomen estirado.",
            ],
            cues: ["La cadera no se mueve: solo se enrolla la columna.", "Las manos van quietas, junto a la cabeza.", "Suelta el aire al bajar."],
            mistakes: ["Tirar con los brazos.", "Sentarte sobre los talones para bajar el peso."]),
        "hipAbduction": ExerciseGuideContent(
            steps: [
                "Siéntate con la espalda apoyada y las almohadillas por fuera de las rodillas.",
                "Abre las piernas empujando con las rodillas hasta donde llegues.",
                "Aguanta un momento y cierra despacio, sin que las placas se toquen.",
            ],
            cues: ["La cadera no se despega del asiento.", "Empuja con las rodillas, no con los pies.", "Recorrido completo."],
            mistakes: ["Abrir con impulso.", "Dejar que el peso te cierre las piernas de golpe."]),
        "hipAdduction": ExerciseGuideContent(
            steps: [
                "Siéntate con la espalda apoyada y las almohadillas por dentro de las rodillas.",
                "Junta las piernas apretando la parte interna de los muslos.",
                "Aguanta un momento y abre despacio hasta notar el estiramiento.",
            ],
            cues: ["Empieza con una apertura que no moleste.", "Espalda y cadera quietas.", "Controla la vuelta."],
            mistakes: ["Abrir más de lo que tu cadera tolera.", "Dejar que el peso te abra las piernas de golpe."]),
        "rearDelt": ExerciseGuideContent(
            steps: [
                "Coloca el torso estable y los brazos delante, a la altura de los hombros, con los codos algo flexionados.",
                "Abre los brazos hacia los lados y atrás hasta la línea de los hombros.",
                "Vuelve despacio sin perder la tensión.",
            ],
            cues: ["Piensa en separar las manos, no en juntar la espalda.", "El ángulo del codo no cambia.", "Hombros lejos de las orejas."],
            mistakes: ["Usar demasiado peso y tirar con la espalda.", "Encoger los hombros."]),
        "gluteKick": ExerciseGuideContent(
            steps: [
                "Apoya el torso y las manos, con el abdomen firme.",
                "Empuja la pierna hacia atrás hasta alinearla con el cuerpo, apretando el glúteo.",
                "Vuelve despacio hasta notar el estiramiento y, al terminar, cambia de pierna.",
            ],
            cues: ["Empuja con el talón.", "La cadera mira al frente todo el tiempo.", "Aguanta un segundo atrás."],
            mistakes: ["Arquear la zona lumbar para subir más.", "Balancear la pierna."]),
        "pullover": ExerciseGuideContent(
            steps: [
                "De pie frente a la polea alta, con el torso algo inclinado y los brazos casi estirados.",
                "Baja las manos en arco hasta los muslos, llevando los codos hacia la cadera.",
                "Sube despacio hasta notar el estiramiento en los dorsales.",
            ],
            cues: ["El ángulo del codo no cambia.", "Costillas abajo y abdomen firme.", "Tira con la espalda, no con las manos."],
            mistakes: ["Doblar los codos y convertirlo en un jalón.", "Ayudarte con el torso."]),
        "serratusPunch": ExerciseGuideContent(
            steps: [
                "Coloca los brazos estirados delante del pecho, con el peso o la polea en las manos.",
                "Empuja hacia delante separando las escápulas, sin doblar los codos.",
                "Vuelve despacio juntando las escápulas.",
            ],
            cues: ["El recorrido es corto: solo se mueven las escápulas.", "Codos siempre estirados.", "Hombros lejos de las orejas."],
            mistakes: ["Doblar los codos y convertirlo en un press.", "Encoger los hombros."]),
        "overheadTriceps": ExerciseGuideContent(
            steps: [
                "Lleva las manos por encima o por detrás de la cabeza, con los codos flexionados y mirando al frente.",
                "Estira los brazos del todo moviendo solo los antebrazos.",
                "Vuelve despacio hasta notar el estiramiento en el tríceps.",
            ],
            cues: ["Los codos se quedan quietos y cerca de la cabeza.", "Abdomen firme y costillas abajo.", "Recorrido completo."],
            mistakes: ["Abrir los codos.", "Arquear la zona lumbar."]),
        "dumbbellShoulderPress": ExerciseGuideContent(
            steps: [
                "Con la espalda recta, sube las mancuernas a la altura de los hombros y los codos debajo de las manos.",
                "Empuja hacia arriba hasta estirar los brazos.",
                "Baja despacio hasta que las mancuernas vuelvan a la altura de las orejas.",
            ],
            cues: ["Codos algo por delante del cuerpo.", "Costillas abajo: sin arquear la espalda.", "Muñecas rectas."],
            mistakes: ["Arquear la zona lumbar para empujar.", "Chocar las mancuernas arriba."]),
        "machinePress": ExerciseGuideContent(
            steps: [
                "Ajusta el asiento para que los agarres queden a la altura del pecho, o de los hombros si el press es vertical.",
                "Espalda y cabeza apoyadas, escápulas atrás, y empuja hasta casi estirar los brazos.",
                "Vuelve despacio hasta notar el estiramiento.",
            ],
            cues: ["Muñecas rectas, en línea con los antebrazos.", "Codos algo por debajo de los hombros.", "Los hombros no se despegan del respaldo."],
            mistakes: ["Bloquear los codos de golpe.", "Dejar caer el peso entre repeticiones."]),
        "dumbbellPress": ExerciseGuideContent(
            steps: [
                "Túmbate en el banco, plano o a unos 30° si es inclinado, con las escápulas juntas y los pies firmes.",
                "Con las mancuernas a los lados del pecho, empuja hacia arriba hasta estirar los brazos.",
                "Baja despacio hasta notar el estiramiento en el pecho.",
            ],
            cues: ["Codos a unos 45° del torso, no abiertos en cruz.", "Muñecas rectas sobre los codos.", "Las dos mancuernas suben a la vez."],
            mistakes: ["Chocar las mancuernas arriba.", "Perder la posición de las escápulas al empujar."]),
        "skill": ExerciseGuideContent(
            steps: [
                "Calienta muñecas, hombros y escápulas antes de empezar.",
                "Trabaja la progresión que puedas sostener con buena forma.",
                "Series cortas y descansos largos: es trabajo de fuerza máxima.",
            ],
            cues: ["Para cuando pierdas la forma: calidad antes que tiempo.", "Escápulas activas en todo momento.", "Cuerpo tenso de pies a cabeza."],
            mistakes: ["Saltarte progresiones.", "Entrenarlo cansado al final de la sesión."]),
    ]

    static let patternGuides: [String: ExerciseGuideContent] = [
        "push": ExerciseGuideContent(
            steps: [
                "Coloca hombros y escápulas estables antes de empujar.",
                "Baja el peso controlado hasta el recorrido completo.",
                "Empuja con intención manteniendo la postura.",
            ],
            cues: ["Muñecas alineadas con los antebrazos.", "Codos sin abrir del todo.", "Abdomen firme."],
            mistakes: ["Rebotar abajo.", "Encoger los hombros."]),
        "pull": ExerciseGuideContent(
            steps: [
                "Empieza activando las escápulas: hombros abajo y atrás.",
                "Tira llevando los codos hacia el cuerpo.",
                "Vuelve despacio hasta estirar los brazos.",
            ],
            cues: ["Piensa en los codos, no en las manos.", "Torso estable.", "Recorrido completo."],
            mistakes: ["Usar impulso.", "Encoger los hombros."]),
        "squat": ExerciseGuideContent(
            steps: [
                "Pies firmes y el peso repartido en todo el pie.",
                "Baja flexionando cadera y rodillas a la vez con el torso estable.",
                "Sube empujando el suelo.",
            ],
            cues: ["Rodillas en la línea de los pies.", "Abdomen bloqueado.", "Baja hasta donde controles."],
            mistakes: ["Dejar que las rodillas se vayan hacia dentro.", "Levantar los talones."]),
        "hinge": ExerciseGuideContent(
            steps: [
                "Rodillas ligeramente flexionadas y espalda neutra.",
                "Lleva la cadera hacia atrás para bajar el peso.",
                "Sube extendiendo la cadera y apretando los glúteos.",
            ],
            cues: ["El peso cerca del cuerpo.", "El movimiento es de cadera, no de espalda.", "Cuello alineado."],
            mistakes: ["Redondear la espalda.", "Echarte hacia atrás al terminar arriba."]),
        "core": ExerciseGuideContent(
            steps: [
                "Coloca la pelvis en posición neutra.",
                "Haz el movimiento despacio con el abdomen firme.",
                "Respira sin perder la tensión.",
            ],
            cues: ["Costillas abajo.", "Calidad antes que cantidad.", "Controla cada fase."],
            mistakes: ["Arquear la zona lumbar.", "Usar impulso."]),
    ]

    static let generic = ExerciseGuideContent(
        steps: [
            "Calienta con una o dos series ligeras.",
            "Haz cada repetición con el recorrido completo que controles.",
            "Baja en 2 o 3 segundos y sube con intención.",
        ],
        cues: [
            "Postura estable antes de mover el peso.",
            "Suelta el aire en el esfuerzo.",
            "Deja una o dos repeticiones en reserva salvo que tu plan diga otra cosa.",
        ],
        mistakes: ["Sacrificar la técnica por más peso.", "Acortar el recorrido."])

    /// Misma resolución que la web (nombre → patrón → grupo muscular → generales) y que la figura
    /// 3D en la app (`ExerciseFigure`), así los dos lados eligen la misma guía para el mismo ejercicio.
    static func content(name: String?, pattern: String? = nil, muscleGroup: String? = nil) -> ExerciseGuideContent {
        if let key = ExerciseFigure.key(name: name), let guide = guides[key] { return guide }
        if let key = ExerciseFigure.key(name: nil, pattern: pattern), let guide = patternGuides[key] { return guide }
        if let key = ExerciseFigure.key(name: nil, muscleGroup: muscleGroup), let guide = patternGuides[key] { return guide }
        return generic
    }
}

/// Técnica del ejercicio (ExerciseTechnique en la web): cómo se hace con los pasos numerados
/// 1., 2., …; en qué fijarte; qué evitar; y el aviso de seguridad. Nunca vacía: la guía
/// siempre resuelve algo.
struct ExerciseTechniqueView: View {
    let name: String?
    var muscleGroup: String? = nil
    var pattern: String? = nil

    private var guide: ExerciseGuideContent {
        ExerciseGuide.content(name: name, pattern: pattern, muscleGroup: muscleGroup)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            block("Cómo se hace", guide.steps, numbered: true)
            block("En qué fijarte", guide.cues)
            block("Evita", guide.mistakes, muted: true)
            // El aviso de seguridad y cuándo parar, como la nota de la web.
            Text([guide.safety, "Si notas dolor, para y consúltalo con un profesional."].compactMap { $0 }.joined(separator: " "))
                .font(.apFootnote)
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func block(_ title: String, _ items: [String], numbered: Bool = false, muted: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).sectionKicker().accessibilityAddTraits(.isHeader)
            ForEach(Array(items.enumerated()), id: \.offset) { i, t in
                HStack(alignment: .top, spacing: 12) {
                    if numbered {
                        StepNumber(i + 1)
                    } else {
                        Rectangle().fill(Palette.foreground.opacity(0.3)).frame(width: 10, height: 2).padding(.top, 9).accessibilityHidden(true)
                    }
                    Text(t).font(.apSubhead)
                        .foregroundStyle(muted ? Palette.muted : Palette.foreground)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// Paso numerado de la técnica (ref. 04): la cifra dentro de un círculo dorado.
struct StepNumber: View {
    let value: Int
    init(_ value: Int) { self.value = value }
    var body: some View {
        Text("\(value)").font(.apFootnote.weight(.bold)).monospacedDigit()
            .foregroundStyle(Palette.onGold)
            .frame(width: 26, height: 26)
            .background(Circle().fill(Palette.brandGold))
            .accessibilityHidden(true)
    }
}
