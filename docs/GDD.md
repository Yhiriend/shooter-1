# GDD · Shooter táctico animal 2v2

Versión del 26 de noviembre de 2026.

Documentos de referencia: [Pawtners y habilidades](pawtners.md) · [Armas, escudos y precisión](armas.md).

## Índice

1. [Concepto](#concepto)
2. [Análisis de mecánicas de VALORANT](#análisis-de-mecánicas-de-valorant)
3. [Referencia visual y de cámara](#referencia-visual-y-de-cámara)
4. [Nombres: clase de personajes y juego](#nombres-clase-de-personajes-y-juego)
5. [Modo de juego: Semilla Lunar](#modo-de-juego-semilla-lunar)
6. [Reglas de partida 2v2](#reglas-de-partida-2v2)
7. [Roles y roster MVP](#roles-y-roster-mvp)
8. [Bots (IA)](#bots-ia)
9. [Controles, cámara y visión](#controles-cámara-y-visión)
10. [Mapa MVP: Huerto Lunar](#mapa-mvp-huerto-lunar)
11. [Dirección de arte y audio](#dirección-de-arte-y-audio)
12. [Arquitectura técnica en Godot 4](#arquitectura-técnica-en-godot-4)
13. [Plan de trabajo del MVP](#plan-de-trabajo-del-mvp)
14. [Riesgos y preguntas abiertas](#riesgos-y-preguntas-abiertas)

## Concepto

Un shooter táctico por rondas de 2 contra 2, con cámara cenital en 3/4 y animales chibi. Se juega con información, economía y habilidades, no con reflejos de puntería en primera persona.

- **Fantasía:** un dúo de animalitos adorables que, ronda a ronda, planea, compra y ejecuta jugadas con precisión.
- **Pilares:** 1) cada bala cuenta (poca vida, tiempo para matar corto); 2) la información vale más que la puntería (visión por línea de vista, sonido visible); 3) coordinación de dúo (dos roles complementarios); 4) lindo pero serio (estética tierna, decisiones tácticas reales).
- **Partida MVP:** 2v2, al mejor de 9 rondas (gana quien llega a 5), cambio de lado tras la ronda 4, unos 12–15 minutos.
- **Plataforma objetivo del MVP:** móvil (Android primero, luego iOS) con dos joysticks virtuales, en Godot 4. Teclado y ratón quedan solo para probar en PC.
- **Equipo:** un solo desarrollador. Por eso el MVP es offline: 1 jugador + 3 bots (1 aliado y 2 rivales). Ya hay multijugador por Wi‑Fi local (2 a 4 humanos, ver «Multijugador local»); el online por internet llega después.
- **Nombre de trabajo:** *Pawtners*. El nombre final no es prioridad por ahora.

## Análisis de mecánicas de VALORANT

La tensión de VALORANT sale de tres cosas: morir cuesta caro, la economía une una ronda con la siguiente y las habilidades sirven para conseguir o negar información antes de disparar. Esas tres se pueden llevar a vista cenital. La puntería a la cabeza y los ángulos verticales no se pueden y hay que reemplazarlos.

| Mecánica | Cómo funciona en VALORANT | Por qué funciona | Adaptación a vista cenital |
| --- | --- | --- | --- |
| Rondas y lados | 5v5, primero en ganar 13 rondas; cambio de lado a mitad; prórroga en empate | Cada ronda es un mini-partido con su propio plan | 2v2, primero a 5 rondas, cambio de lado tras la 4; muerte súbita en 4–4 |
| Sin respawn | Si mueres, quedas fuera hasta la siguiente ronda | Cada duelo pesa; jugar con cuidado tiene premio | Igual. En 2v2 perder a uno es perder la mitad del equipo, así que agregamos un rescate limitado (ver Reglas) |
| Economía | Créditos por kills, por ganar o perder y por plantar; se compran armas, escudos y habilidades | Une las rondas; aparecen las rondas de ahorro (eco) y las de compra completa | Moneda «croquetas» con la misma lógica, en números más chicos |
| Fase de compra | Unos 30 s antes de cada ronda, con barreras | Momento de planear con el equipo | 15 s, con menú radial |
| Objetivo asimétrico | Atacantes plantan la Spike en un sitio; defensores la desactivan | Obliga a atacar y fija dónde se pelea | Objetivo propio: la Semilla Lunar (ver Modo de juego) |
| Precisión por movimiento | Disparar corriendo es impreciso; hay que frenar para acertar | Premia el posicionamiento sobre el «run and gun» | Se mantiene tal cual: el cono de dispersión se abre al moverse y se cierra quieto o caminando |
| Retroceso y ráfagas | Patrones de retroceso; tiros controlados ganan | Habilidad mecánica que se aprende | El cono se abre con cada disparo seguido; ráfagas cortas son precisas |
| Disparo a la cabeza | Multiplicador de daño en la cabeza | Separa a los jugadores por puntería | No aplica desde arriba. Lo reemplaza el «tiro certero»: el primer disparo estando quieto hace +50 % de daño |
| Sonido como información | Pasos audibles; caminar es silencioso | Saber dónde está el rival sin verlo | El sonido se ve: ondas en pantalla donde suenan pasos y disparos fuera de tu visión; caminar no deja ondas |
| Visión y esquinas | Paredes tapan la vista; se «chequean» ángulos | Información oculta crea tensión | Niebla de guerra por línea de vista: solo ves lo que tu animal y tu compañero ven |
| Roles | Duelista, Iniciador, Controlador, Centinela | Cada uno cubre una necesidad del equipo | 2 roles que fusionan esas 4 funciones (ver Roles) |
| Habilidades | 4 por agente: 2 compradas, 1 gratis por ronda, 1 definitiva por puntos | Crean jugadas sin depender de la puntería | Misma estructura de 4 ranuras |
| Definitiva | Se carga con kills, muertes, orbes y plantar | Momentos decisivos que se planean | Se carga con kills, plantar o arrancar y recogiendo «tréboles» del mapa |
| Humo y control de zona | Humos tapan visión; muros, trampas y molotov niegan zonas | Permiten cruzar zonas abiertas | Funcionan aún mejor en vista cenital, porque la niebla de guerra ya es la base |

*Las cifras de VALORANT son aproximadas, escritas de memoria; sirven para comparar, no como fuente.*

## Referencia visual y de cámara

De la imagen de referencia tomamos el encuadre y la lectura, no los assets ni el estilo de ningún juego en concreto. Todo el arte será propio.

- **Cámara:** fija, en 3/4 cenital (unos 55–60° de inclinación), sin rotación, que sigue al jugador. Se adelanta un poco hacia donde apunta el ratón, para ver más en la dirección de disparo.
- **Arena cerrada:** un rectángulo con valla perimetral que marca el límite del mapa sin tapar el juego.
- **Coberturas en filas:** bloques repetidos (los barriles de la imagen) que forman pasillos, esquinas y líneas de tiro. En nuestro juego habrá dos tipos: *altas* (macetas grandes, cajas de zanahorias: tapan balas y visión) y *bajas* (fardos de heno, cercas cortas: tapan balas pero no visión).
- **Información sobre el personaje:** nombre, barra de vida con número y segmentos de munición flotando sobre la cabeza, legibles sin mirar el HUD. Lo mantenemos, y le sumamos la barra de escudo.
- **Zona de aparición:** una plataforma con color propio (la baldosa azul de arriba en la imagen) para indicar el spawn de cada equipo.
- **Anillo bajo el personaje:** círculo de color de equipo y del rango del arma; ayuda a leer posiciones rápido.
- **Cambio clave frente a la referencia:** en la imagen se ve todo el mapa. Aquí lo que está fuera de la línea de vista de tu dúo queda en niebla y no muestra enemigos; es la base de lo táctico.

## Nombres: clase de personajes y juego

Recomiendo **Pawtners** (*paw* + *partners*) para los personajes: dice «animal» y «compañero de dúo» a la vez, y encaja con el 2v2. Si prefieres un nombre en español, **Huellitas**.

| Nombre para la clase | Idea | A favor | En contra |
| --- | --- | --- | --- |
| **Pawtners** (recomendado) | Pata + compañero | Refuerza el dúo; fácil de recordar | Juego de palabras en inglés |
| **Huellitas** | Huellas de pata | Tierno, en español | Suena menos competitivo |
| **Bigotes** | Rasgo de muchos animales | Corto y con humor | No todos los animales tienen bigotes |
| **Guardianes Peludos** | Protectores del bosque | Encaja con el lore | Largo para la UI |
| **Critters** | Bichitos | Internacional | Muy usado en otros juegos |
| **Pelusas** | Bolitas de pelo | Muy chibi | Poco serio para un shooter |

Propuestas para el nombre del juego (hay que revisar marcas registradas y dominios antes de elegir):

- **Pawtners**: el nombre del juego y de la clase a la vez.
- **Bellota Táctica** / *Tactical Acorn*
- **Fluff & Fire**
- **Semilla Lunar**: por el objetivo del modo principal.
- **Paw Patrol** queda descartado: es una marca existente.

## Modo de juego: Semilla Lunar

Los atacantes siembran una Semilla Lunar en una de las dos macetas mágicas (A o B). Si la planta llega a florecer, ganan la ronda. Los defensores ganan si la arrancan antes o si eliminan a ambos atacantes antes de que siembren.

La base se parece a plantar y desactivar, a propósito, para mantener la tensión de VALORANT. Tres reglas propias la hacen distinta:

1. **La planta crece en 3 etapas visibles** (brote, tallo, flor), una cada 13 s; florece a los 40 s de sembrar. Todos ven en qué etapa va.
2. **Polen revelador:** en la etapa de tallo, la planta suelta polen que revela a cualquier enemigo dentro de 4 m durante 1 s, cada 3 s. Obliga a los defensores a entrar con un plan, no a esperar escondidos junto a la maceta.
3. **El arrancado no se pierde de golpe:** arrancar tarda 6 s. Si te interrumpen, el progreso se queda y baja un 10 % por segundo tras 2 s sin tocarla. Dos defensores pueden arrancar juntos y tardan 4 s.

Detalles:

- Sembrar tarda 3 s y se puede cancelar. Solo un atacante lleva la semilla; corre un 5 % más lento.
- Si el portador muere, la semilla cae al suelo y brilla; su posición la ven ambos equipos.
- Sembrar da +1 punto de definitiva al que siembra; arrancar da +1 al que la arranca.
- La ronda dura 75 s antes de sembrar. Al sembrar, el reloj pasa a los 40 s de crecimiento.

Alternativas descartadas para el MVP, por si las quieres probar después:

- **Robo del picnic:** los defensores cuidan dos cestas; los atacantes las «comen» canalizando 8 s, sin portador. Más simple, pero se parece a capturar una zona.
- **La bellota dorada:** una bellota neutral aparece en el centro y ambos equipos pelean por llevarla al árbol rival. Simétrico, pierde el ataque contra defensa de VALORANT.

## Reglas de partida 2v2

Cada animal tiene 100 de vida, sin regeneración, y un rifle mata en unos 4 impactos. Un error se paga con la ronda. Todos los números son de partida y se ajustan en playtest.

**Estructura**

1. Fase de compra: 15 s. Cada equipo se mueve por su lado del mapa, cerrado por una barrera translúcida, para colocarse y preparar trampas o vigías. No se puede disparar ni interactuar. Los defensores llegan hasta las dos macetas (filas 1–12); los atacantes, hasta la fila 21. Lo de en medio es tierra de nadie. Las barreras desaparecen al empezar la ronda.
2. Ronda: 75 s para sembrar. Al sembrar, 40 s de crecimiento.
3. Fin de ronda: 5 s con repetición de la última eliminación.
4. Partida: gana quien llega a 5 rondas. Cambio de lado tras la ronda 4. Con 4–4 se juega una ronda decisiva y el lado se sortea.

**Rescate de dúo (regla propia del 2v2)**

- Al morir, el animal deja un peluche de sí mismo durante 8 s.
- Su compañero puede abrazarlo 3 s para revivirlo con 30 de vida y sin escudo.
- Una vez por equipo y por ronda. Abrazar no permite disparar y hace ruido visible.
- Motivo: en 2v2 perder a uno deja a su compañero solo en un 1v2 casi perdido. El rescate abre una remontada arriesgada sin quitar el peso de morir.

**Economía en croquetas**

| Concepto | Croquetas |
| --- | --- |
| Inicio de partida y tras cambiar de lado | 800 |
| Ganar ronda | 1.500 |
| Perder ronda (1.ª / 2.ª / 3.ª seguida) | 900 / 1.100 / 1.300 |
| Por eliminación | 100 |
| Sembrar o arrancar (para todo el equipo) | 150 |
| Máximo acumulable | 5.000 |

Las armas sobreviven entre rondas si el animal sobrevive, igual que en VALORANT. Se puede comprar para el compañero.

**Armas del MVP**

El MVP tiene 3 armas con identidades claras. Cada arma tiene su cadencia; la del rifle es la más baja. Todas usan la vida base de 100.

| Arma | Precio | Cargador | Daño | Cadencia (s entre disparos) | Recarga | Alcance | Cómo se usa |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Pistola de burbujas | Gratis | 15 | 10 por bala (1/10 de la vida) | 0,2 (moderada) | 1,5 s | 7,5 m | Arma inicial; dispara mientras se mantiene |
| Escopeta de confeti | 900 | 2 | 6 perdigones de 17 (si impactan todos, mata) | 0,6 | 2,0 s | 4,5 m | Cono amplio; para esquinas y macetas |
| Rifle de semillas | 1.500 | 1 | 50 (2 impactos matan) | 1,1 (la más baja) | 1,1 s tras cada tiro | 11 m | Se apunta arrastrando y **dispara al soltar** |

Notas de diseño de las armas:

- **Rifle:** al pulsar y arrastrar el joystick de disparo solo se apunta; el disparo sale al soltar. Cada tiro vacía el cargador y obliga a recargar: ese es el costo de matar en 2 impactos. No tiene bonus de tiro certero, para que siempre sean 2 tiros.
- **Escopeta:** cono más amplio que el resto; cada disparo suelta 6 perdigones y cada uno hace su parte del daño. Solo mata de un disparo si impactan todos (de cerca). 2 disparos por cargador.
- **Pistola:** cargador de 15 y cadencia moderada; cada bala quita 1/10 de la vida, así que pide constancia y buena puntería.
- La munición es infinita; solo cuenta el cargador.
- Las armas del diseño original que no entran al MVP (tirachinas, lanzaguisantes, ballesta de zanahoria) quedan para después.

**Escudos.** Dan vida extra y reducen el daño recibido mientras les queden puntos; al romperse dejan de reducir.

| Escudo | Precio | Vida extra | Reducción de daño |
| --- | --- | --- | --- |
| Escudo ligero | 300 | +25 | -15 % |
| Escudo pesado | 800 | +50 | -30 % |

Con escudo pesado, el rifle necesita 4 impactos en vez de 2 (35 + 35 rompen el escudo y quitan 20 de vida; luego 50 + 50).

**Tienda.** Dos secciones: Armas y Escudo. Se porta un arma y un escudo (o ninguno). Lo comprado en la ronda queda marcado como «Comprado»; tocarlo lo devuelve, y elegir otra cosa de la misma sección devuelve la compra anterior. La tienda muestra lo gastado en la ronda y el tiempo de compra restante. Lo que se trae de la ronda anterior (por sobrevivir) no se devuelve.

**Precisión:** cada arma tiene un cono de dispersión. Quieto es el mínimo; caminando, ×1,5; corriendo, ×3; cada disparo seguido lo abre más. El primer disparo estando quieto es un tiro certero: +50 % de daño. En las 3 armas del MVP el tiro certero está desactivado, para que los daños sean exactos (2 tiros de rifle, 6 perdigones, 10 balas de pistola).

## Roles y roster MVP

El MVP trae 4 Pawtners, 2 por rol. Los dos roles fusionan las cuatro funciones de VALORANT, para que cualquier dúo tenga ataque, información y control.

| Rol | Función | Funciones de VALORANT que fusiona |
| --- | --- | --- |
| **Zarpa** | Entra primero, saca información y gana duelos | Duelista + Iniciador |
| **Madriguera** | Tapa visión, controla zonas y protege al dúo | Controlador + Centinela |

Se recomienda un dúo de un Zarpa y un Madriguera, pero no es obligatorio.

| Pawtner | Animal | Rol | Personalidad | Silueta clave |
| --- | --- | --- | --- | --- |
| **Mochi** | Gata calicó | Zarpa | Curiosa y presumida; siempre lleva un cascabel | Orejas grandes, cola en espiral |
| **Pip** | Conejo enano | Zarpa | Hiperactivo, habla rápido | Orejas largas, mochila con pala |
| **Tofu** | Panda | Madriguera | Dormilón y tranquilo; abraza su bambú | Cuerpo redondo, bambú a la espalda |
| **Capi** | Capibara | Madriguera | Calma total; lleva una naranja en la cabeza | Hocico ancho, naranja encima |

**Habilidades.** Cada Pawtner tiene 4 ranuras: C y Q se compran (máximo 1–2 cargas), E es gratis una vez por ronda y X es la definitiva, que se carga por puntos.

**Cómo se lanzan.** Cada habilidad tiene uno de tres modos:

| Modo | Cómo se lanza | Habilidades |
| --- | --- | --- |
| Instantánea | Un toque: sale hacia donde te mueves, a tus pies o alrededor tuyo | Mochi E y X; Pip Q y E; Capi C y X |
| Dirección | Mantener y arrastrar el botón: una flecha muestra la dirección; sale al soltar | Mochi C (ovillo); Tofu C (muro, perpendicular a la flecha) |
| Área | Mantener y arrastrar: se ve el círculo de alcance alrededor del Pawtner y la zona de caída con su radio; cae al soltar | Mochi Q; Pip C y X; Tofu Q, E y X; Capi Q y E (el vigía mira en la dirección del lanzamiento) |

Un toque corto sin arrastrar lanza las de dirección y área hacia donde mira el Pawtner (las de área, al 60 % del alcance).

**Definitiva.** Se carga con eliminaciones, sembrar, arrancar y tréboles. Cuesta 5 puntos (Capi, 4) porque la partida dura como mucho 9 rondas. Los puntos se conservan al cambiar de lado; las cargas compradas de C y Q se reinician con la economía.

| Pawtner | Tecla | Habilidad | Coste | Efecto |
| --- | --- | --- | --- | --- |
| Mochi | C | Ovillo rebotón | 200 | Ovillo que rebota en coberturas; al detenerse revela enemigos a 5 m durante 2 s |
| Mochi | Q | Cascabel | 150 | Estalla y deja con 1 m de visión durante 1,5 s a los enemigos a 6 m que vean el estallido con su visión real, sin importar hacia dónde miren (no afecta a tu equipo) |
| Mochi | E | Salto felino | Gratis | Impulso de 4 m; se recupera con cada eliminación |
| Mochi | X | Ojos nocturnos | 5 pts | 8 s viendo las huellas de todo enemigo que corra, en todo el mapa |
| Pip | C | Zanahoria señuelo | 100 | Genera ondas de pasos falsos durante 4 s |
| Pip | Q | Tierra al aire | 200 | Golpe al suelo: enemigos a 3,5 m quedan lentos y con dispersión ×3 durante 2 s |
| Pip | E | Madriguera rápida | Gratis | Viaja bajo tierra hasta 6 m, pasando bajo coberturas; deja un montículo visible |
| Pip | X | Gran salto | 5 pts | Salta a un punto visible a 15 m y aturde al caer en 4 m |
| Tofu | C | Muro de bambú | 200 | Muro de 6 m que dura 10 s; bloquea balas y visión; 300 de vida |
| Tofu | Q | Charco de miel | 150 | Zona de 3 m durante 6 s: frena un 40 % y hace visibles los pasos |
| Tofu | E | Nube de bambú | Gratis (2.ª: 100) | Nube de 3 m durante 14 s, colocada desde un mapa táctico; bloquea visión |
| Tofu | X | Siesta del bosque | 5 pts | Nube de 8 m durante 8 s; los enemigos dentro ven a 1 m |
| Capi | C | Naranja trampa | 150 | Trampa invisible a más de 3 m; al pisarla hace 20 de daño, inmoviliza 1,5 s y revela |
| Capi | Q | Baño termal | 200 | Charco que cura a aliados 8 de vida por segundo, hasta 40 |
| Capi | E | Vigía tranquilo | Gratis | Pajarito sobre una cobertura que da visión en cono de 8 m; cae de 1 impacto; se recoge y se vuelve a poner |
| Capi | X | Calma total | 4 pts | Revive al compañero caído en esta ronda con 100 de vida; si está vivo, da 50 de escudo a ambos |

Roster para después del MVP (solo ideas): zorro ilusionista, búho de reconocimiento aéreo, erizo de trampas de púas, nutria con granadas de agua.

## Bots (IA)

Los bots completan los equipos para que un solo desarrollador pueda probar todas las mecánicas: en el MVP se juega 1 jugador + 1 bot aliado contra 2 bots rivales. Los bots usan el mismo `Pawtner` que el jugador; solo cambia quién controla.

- **Juegan limpio:** solo ven lo que ve su equipo (misma niebla de guerra) y oyen las mismas ondas de sonido. Nunca leen la posición real de un enemigo oculto.
- **Misma precisión:** disparan con el mismo cono que el jugador, así que también deben frenar para acertar.
- **Comportamiento por estados:**
    1. *Compra:* elige arma y habilidades según sus croquetas (reglas simples: eco, compra parcial, compra completa).
    2. *Avance:* los atacantes eligen ruta (65 % por el pasillo de la maceta, 35 % por la rampa central) y se reúnen en un punto antes de entrar; entran juntos cuando el dúo está reunido, cuando uno ya pelea o cuando quedan 50 s. Si atacas tú, tu compañero bot espera en el punto y entra contigo cuando te acercas a una maceta (a menos de 9 m). Los defensores van a su maceta y, antes de la siembra, no persiguen más allá de la fila 15: aguantan el ángulo; si el rival los ve desde más lejos de lo que alcanza su arma (por ejemplo, un rifle contra su escopeta), retroceden hacia la maceta más cercana para romper la línea de vista.
    3. *Combate:* al ver a un enemigo, frena, apunta con un tiempo de reacción y dispara en ráfagas; busca cobertura si pierde vida.
    4. *Investigar:* al ver ondas de sonido, va hacia ellas con cuidado (caminando).
    5. *Objetivo:* siembra si lleva la semilla (en la maceta siembra aunque haya rivales a la vista si su compañero vive y lo cubre; solo, espera a no ver a nadie); arranca la planta si defiende; protege a quien siembra o arranca.
    6. *Rescate:* si su compañero cae y no hay enemigos a la vista, va a abrazar el peluche.
    7. *Habilidades:* cada habilidad trae una regla de uso simple (por ejemplo, la Nube de bambú se lanza entre el bot y el enemigo visto).
- **Dificultad (Ajustes):** Fácil, Normal o Difícil para los bots rivales; tu compañero bot juega siempre en Normal. Cambia el tiempo de reacción (0,75 / 0,4 / 0,22 s), el error de puntería inicial (13° / 7° / 4°) y lo que tarda en afinar, las ráfagas y la pausa mínima entre habilidades (11 / 6 / 4 s). Los valores están en `core/settings.gd` (`BOT_PRESETS`).

## Controles, cámara y visión

La niebla de guerra por línea de vista es el sistema más importante del juego. Sin ella, la vista cenital muestra a todos y desaparecen la información oculta, los humos y los flanqueos.

El control principal es táctil. Teclado y ratón existen para probar en PC.

| Acción | Móvil (principal) | Teclado y ratón (pruebas) |
| --- | --- | --- |
| Moverse | Joystick izquierdo flotante (aparece donde tocas, en la mitad izquierda) | WASD |
| Caminar en silencio | Inclinar el joystick izquierdo menos de la mitad | Shift |
| Apuntar | Joystick derecho flotante; sin tocarlo, el animal mira hacia donde camina | Ratón |
| Disparar | Dos modos en el joystick derecho. **Asistido:** tocar sin arrastrar apunta solo al rival visible más cercano dentro del alcance (una mira amarilla lo marca). **Manual:** arrastrar apunta hacia donde arrastras. Pistola: asistido dispara mientras mantienes; manual dispara al llevar el joystick al borde (más del 85 %). Rifle y escopeta: en ambos modos el tiro sale al soltar | Clic izquierdo |
| Apuntado fino | Botón de mira: cierra el cono y alarga la vista un 20 %, pero frena un 30 % | Clic derecho |
| Habilidades | Botones C, Q y E en arco junto al joystick derecho y la X arriba (con anillo de carga). Según el modo: instantánea (toque) o apuntada (mantener, arrastrar y soltar) | C, Q, E, X: mantener, apuntar con el ratón y soltar |
| Sembrar o arrancar | Botón contextual que aparece en la maceta (mantener) | Mantener F |
| Recargar | Automática al vaciar el cargador, o botón | R |
| Comprar | Botón de tienda durante la fase de compra | B |

**Cámara**

- 3/4 cenital fija, perspectiva con FOV cerrado (unos 35°) para que se parezca a una vista ortográfica sin perder volumen.
- Muestra unos 22 × 13 m alrededor del jugador.
- Se adelanta hasta 3 m hacia el cursor. Con apuntado fino, hasta 5 m.
- Las coberturas altas entre la cámara y el personaje se vuelven semitransparentes.
- Al morir, la cámara sigue a tu compañero vivo. Si no queda ninguno y la semilla está sembrada, sigue a la planta hasta que acabe la ronda.

**Visión**

- Cada animal ve en 360° hasta 12 m, cortado por coberturas altas, muros y humos.
- Los dos miembros del dúo comparten visión.
- Lo que está fuera de visión se ve oscurecido, con el mapa visible pero sin enemigos ni proyectiles.
- Fuera de visión, correr y disparar generan ondas en el suelo durante 1 s, a 15 m (pasos) y 30 m (disparos).
- El servidor solo envía a cada cliente los enemigos que su equipo ve. Esto evita los hacks de visión (*maphack*).

## Mapa MVP: Huerto Lunar

El MVP tiene un solo mapa, Huerto Lunar: dos macetas, un centro que las conecta y dos pasillos. Es la estructura clásica de dos sitios, reducida para 4 jugadores. Los defensores llegan antes a cada maceta; los atacantes eligen por dónde entrar.

Layout de 56 × 36 m (esquema sin escala; el mapa real sale de `tools/map_layout.py`):

```
+----------------------------------------------------------------+
|                    [ SPAWN DEFENSORES ]                        |
|          .- - - - - - -'          '- - - - - - -.              |
|          v                                      v             |
|   +---------------+                     +---------------+      |
|   |   MACETA A    |                     |   MACETA B    |      |
|   | patio de      |    +-----------+    | huerto de     |      |
|   | flores  [#]   |----|  CENTRO   |----| zanahorias[#] |      |
|   |         [:]   |    |invernadero|    |   [:]         |      |
|   +---------------+    | [#]   [#] |    +---------------+      |
|          ^             +-----------+            ^              |
|   [:]    |  Pasillo A        ^      Pasillo B   |    [:]       |
|          |     [#]           | rampa     [#]    |              |
|          |                   | central          |              |
|          '-------- [ SPAWN ATACANTES ] ---------'              |
+----------------------------------------------------------------+

[#] cobertura alta (tapa balas y visión)   [:] cobertura baja (tapa balas)
---> ruta atacante   - - -> rotación defensora
```

```mermaid
flowchart TB
    SD["Spawn defensores"]
    A["Maceta A<br/>patio de flores"]
    M["Centro<br/>invernadero"]
    B["Maceta B<br/>huerto de zanahorias"]
    SA["Spawn atacantes"]
    SD -.->|rotación| A
    SD -.->|rotación| B
    A --- M
    M --- B
    SA -->|Pasillo A| A
    SA -->|rampa central| M
    SA -->|Pasillo B| B
```

Reglas de diseño:

- **Tiempos a pie** (medidos con A* a 5,5 m/s por `tools/map_layout.py`): atacantes a una maceta en ~6 s; defensores en ~4,3 s; rotar de A a B en ~7,2 s (centros de maceta a ~40 m). El primer mapa (40 × 28) daba ~3,5 / 2,5 / 4,5 s: el defensor de la otra maceta llegaba antes de terminar de sembrar.
- Cada maceta tiene 2 entradas y al menos una cobertura alta dentro, para que sembrar sea posible bajo fuego.
- Ninguna línea de tiro abierta de más de 18 m: el rifle domina a distancia, pero no controla un pasillo entero (un bloque en medio de la banda superior corta la línea directa entre macetas).
- El centro es donde se gana el control del mapa: quien lo tiene rota más rápido.
- 2 tréboles (orbes de definitiva), uno en cada pasillo, que reaparecen cada 2 rondas.
- Todo en cuadrícula de 1 m: se edita en `tools/map_layout.py` (regiones), que imprime el LAYOUT para `maps/huerto_lunar.gd` y los tiempos de recorrido. El arte se genera solo encima.

## Dirección de arte y audio

Todo debe verse tierno de lejos y leerse claro en medio de un tiroteo. Si hay que elegir, la lectura gana a la decoración.

- **Proporción chibi:** cabeza de unas 2,5 veces el cuerpo, ojos grandes, patas cortas. Cada animal se reconoce solo por su silueta desde la cámara cenital (orejas, cola, accesorio).
- **Modelado:** low-poly con sombreado toon (2–3 tonos y borde suave). Unos 3–5 mil triángulos por personaje, para el renderer Mobile de Godot.
- **Paleta:** pastel cálido para el escenario (arena, verdes suaves, madera). Colores saturados solo para lo que importa: equipos (menta contra coral), habilidades y la Semilla Lunar (lila brillante).
- **Armas de juguete:** pistolas de agua, tirachinas, ballestas de zanahoria. Proyectiles visibles (burbujas, semillas, confeti) en vez de balas reales.
- **Muerte tierna:** el animal se desinfla en una nube de pelusa y queda su peluche. Nada de sangre.
- **Feedback:** números de daño con rebote, pequeño temblor de cámara, destello blanco al recibir un impacto.
- **Audio:** todos los Pawtners usan el mismo sonido de pasos (decisión: el audio por animal no es prioritario). Música según la fase: tranquila en la compra, con pulso en la acción y tensa con la semilla sembrada, con fundido cruzado entre pistas.
- **Sonido provisional (hoy):** todo se sintetiza al arrancar en `core/sfx.gd`, sin archivos de audio: disparo propio de cada arma, recarga, impactos, caídas, pasos, un sonido por habilidad, trampa, cascabel, avisos de ronda, siembra, arrancado, victoria y derrota, clics de la interfaz y tres pistas de música en bucle (compra, acción y semilla sembrada) que cambian con un fundido cruzado. Los sonidos del mundo se oyen más fuertes cerca y hacia su lado. Se reemplazarán por audio final en la fase de arte.
- **Modelos provisionales (hoy):** los 4 Pawtners salen de un mismo modelo base chibi de bloques («Generic Male» de J-Toastie): cabeza cúbica redondeada, ojos negros, manos y pies flotantes y sus animaciones (Idle, Walk, Sprint). Cada uno cambia colores y suma piezas del mismo estilo: Mochi (orejas de gata, manchas calicó, collar con cascabel, cola en espiral), Pip (orejas largas, dientes, mochila con pala, colita), Tofu (orejas y manchas de panda, barriga blanca, cuerpo más ancho, bambú a la espalda) y Capi (hocico ancho, orejitas, naranja en la cabeza). Se generan con `tools/build_pawtners.py` (Blender) en `pawtners/models/` y se asignan en el campo `model` de cada `CharacterData`.
- **Mapa (hoy):** el arte de Huerto Lunar se genera por código en `maps/huerto_lunar_art.gd` sobre la misma cuadrícula del greybox (solo visual: colisiones, visión y navegación no cambian). Césped con damero suave y caminos de arena por las rutas reales; las dos macetas con tierra arada, borde lila y su letra pintada (A con macetones y jardineras de flores, B con cajas de zanahorias); invernadero con baldosas menta y paredes de jardineras con tomateras; tarimas de madera con alfombra del color del equipo en los spawns. Coberturas altas: setos (tramos largos), macetones, cajas apiladas o pajares; bajas: pacas de heno, jardineras de flores o cajas de zanahorias. Valla de tablas con postes y, fuera, césped con árboles (más lejos del lado de la cámara para no tapar) y arbustos. Todo en dos mallas con color por vértice.
- **Efectos de habilidades (hoy):** módulo común `abilities/fx.gd`; un efecto en la niebla rival no se muestra. Criterio: lo que dura en pantalla va con shader sobre una sola malla (`abilities/shaders/`: nube de humo que se abulta, charco de miel con remolinos y burbujas, poza termal con ondas y piedras, aura que late en el suelo); las partículas (CPUParticles3D) quedan solo para ráfagas de menos de 1 s y estelas breves. Ovillo con hilo y estela rosa; cascabel dorado con brillo; Salto felino con polvo y estela; Ojos nocturnos con onda y un anillo violeta que late bajo el personaje; zanahoria señuelo con hojas; Tierra al aire con terrones y polvo; Madriguera con tierra al entrar, al salir y mientras avanza; Gran salto con polvo y grietas que se desvanecen; muro de bambú con cañas y nudos que brota del suelo y se rompe en hojas; charco de miel con remolinos y burbujas que revientan; nubes que se abultan despacio; baño termal con ondas y piedras; naranja trampa con hoja que estalla en zumo; vigía con forma de pajarito; Calma total con chispas verdes al revivir y burbuja de escudo.
- **Muerte tierna (hoy):** el Pawtner se deshace en una nube de pelusa de su color y queda su peluche: su propio modelo en pequeño, tumbado boca arriba, con un aro del color del equipo, que aparece con un rebote.
- **Animaciones de combate (hoy):** por código en `pawtners/pawtner_animator.gd` (un SkeletonModifier3D que corre después de Idle/Walk/Sprint): al apuntar o disparar las manos suben al frente (las dos con escopeta o rifle), retroceso de mano y cuerpo en cada disparo, manos al centro sacudiendo el arma al recargar, arco de la mano y giro del cuerpo al lanzar una habilidad, cabeza y cuerpo hacia atrás al recibir daño y tambaleo al estar aturdido. Cada Pawtner lleva en la mano un arma de juguete según la equipada (pistola de burbujas, escopeta de confeti o rifle de semillas).
- **UI:** redondeada y con iconos de patitas; nombre, vida, escudo y munición flotan sobre el personaje, como en la referencia.
- **Menú inicial (hoy):** título con patitas, los 4 Pawtners girando sobre una tarima de césped, botones «Probar Pawtner», «Partida» y «Ajustes», la dificultad elegida y la versión. Ajustes (también desde la pausa): dificultad de los rivales, «Mostrar FPS y ping» y volumen de música y de efectos; se guardan en el teléfono (`user://settings.cfg`).
- **Contador de rendimiento:** arriba a la izquierda, junto a la pausa: FPS (verde ≥ 55, amarillo ≥ 30, rojo por debajo), tiempo de cuadro, llamadas de dibujo y ping (muestra «sin conexión» hasta que exista el multijugador; `StatsOverlay.ping_ms`).
- **Icono del lanzador:** la cabeza de Mochi sobre un degradado lila y rosa con patitas, en versión clásica (192 px) y adaptativa de Android (frente y fondo de 432 px), generados con `tools/render_icon.gd` en `ui/icon/`.
- **Botones de habilidad (hoy):** cada habilidad tiene su icono dibujado por código (`ui/ability_icons.gd`): ovillo, cascabel, impulso, ojo nocturno, zanahoria, terrones, madriguera, gran salto, bambú, miel, nubes, naranja, poza termal, pajarito y escudo con corazón. La ranura es redonda con una patita de detalle, la tecla en una insignia, las cargas como puntitos en el borde y la definitiva con un anillo que se llena y late cuando está lista; se apaga si no se puede usar. Recarga e interacción (sembrar, arrancar, rescatar) también llevan icono. En PC, la misma barra aparece abajo al centro en lugar del texto de habilidades.

## Arquitectura técnica en Godot 4

El proyecto ya está en Godot 4.7 con el renderer Mobile y física Jolt. Recomiendo 3D con cámara fija y jugabilidad en el plano XZ.

El MVP es offline: la partida corre entera en el teléfono, con el jugador y 3 bots. Aun así, el código se separa desde el día 1 en *intención* (qué quiere hacer cada Pawtner) y *simulación* (qué pasa en el mundo):

- Un `PlayerController` (táctil o teclado) y un `BotController` escriben la misma intención: moverse, apuntar, disparar, usar habilidad.
- El `Pawtner` solo lee esa intención y se simula igual sin importar quién lo controle.
- Cuando llegue el online, el `MatchManager` pasa a correr en un servidor y la intención viaja por la red. El diagrama de abajo muestra ese destino; en el MVP, «cliente» y «servidor» viven en el mismo dispositivo.

El servidor decide todo; cada cliente solo recibe lo que su dúo ve:

```mermaid
flowchart LR
    subgraph Cliente["Cliente (uno por jugador, 4 en total)"]
        CI["Entrada y predicción<br/>WASD, ratón, habilidades; mueve local"]
        CC["Cámara y niebla de guerra<br/>Camera3D 3/4; niebla con shader"]
        CH["HUD y tienda<br/>vida, munición, croquetas, compra"]
    end
    subgraph Servidor["Servidor autoritativo (headless)"]
        SM["MatchManager<br/>estados: compra, ronda, sembrada, fin"]
        SS["Semilla Lunar<br/>sembrar, crecer en 3 etapas, arrancar"]
        SE["Economía<br/>croquetas, compras, definitivas"]
        SV["Visión y relevancia<br/>línea de vista; solo envía lo visible"]
        SH["Resolución de impactos<br/>rebobina posiciones por latencia"]
    end
    subgraph Pawtner["Pawtner (CharacterBody3D): existe en servidor y clientes"]
        PH["Salud<br/>vida, escudo, rescate"]
        PW["Arma<br/>cono, cadencia, daño"]
        PK["Kit de habilidades<br/>C, Q, E, X como datos"]
        PV["Fuente de visión<br/>radio 12 m, pasos"]
    end
    D[("Datos (.tres)<br/>CharacterData · WeaponData · AbilityData · EffectData")]

    Cliente -->|"entradas (ENet + RPC)"| Servidor
    Servidor -->|estado visible| Cliente
    Cliente -->|controla y predice| Pawtner
    Servidor -->|simula con autoridad| Pawtner
    D -->|lee sus datos| Pawtner
```

- **Red (después del MVP):** `SceneMultiplayer` con `ENetMultiplayerPeer`. Servidor headless; en desarrollo, uno de los jugadores puede ser anfitrión.
- **Bots:** `BotController` con máquina de estados (avanzar, esperar, combatir, investigar) y caminos A* con `AStarGrid2D` sobre la misma cuadrícula de texto del mapa: no hay que hornear nada y es barato en móvil. Los bots consultan el mismo sistema de visión (`Perception`) que el jugador.
- **Móvil:** joysticks virtuales flotantes como `Control` en un `CanvasLayer`; renderer Mobile; objetivo de 60 FPS en un Android de gama media.
- **Movimiento:** el cliente predice su propio movimiento y corrige con el estado del servidor. A los demás jugadores los interpola entre instantáneas.
- **Impactos:** el servidor guarda unas 1 s de posiciones y «rebobina» a la latencia de quien disparó antes de resolver el impacto.
- **Relevancia:** `MultiplayerSynchronizer` con filtros de visibilidad (`add_visibility_filter`), para que cada cliente reciba solo los enemigos que su dúo ve.
- **Habilidades como datos:** cada habilidad es un `AbilityData` (.tres) que combina efectos comunes (proyectil, zona, revelar, ralentizar, curar, bloquear visión). Un personaje nuevo se arma sobre todo con datos, no con código nuevo.
- **Niebla de guerra:** el servidor calcula la visión con raycasts contra la capa de coberturas altas. El cliente la dibuja con una máscara en un `SubViewport` y un shader de oscurecido.

### Multijugador local (hoy)

Primera versión del multijugador: teléfonos en la **misma red Wi‑Fi**, de 2 a 4 humanos, y los puestos libres los juegan bots. Es la misma arquitectura que tendrá el online: uno de los jugadores hace de servidor.

- **Sala:** botón «Multijugador» del menú (`ui/lobby_panel.gd`). Uno toca «Crear sala» (anfitrión) y los demás la ven en la lista: el anfitrión la anuncia por difusión UDP cada segundo (puerto 47801). Si la red bloquea la difusión (algunos routers aíslan a los clientes), se escribe la IP del anfitrión, que aparece en su sala. Hay 4 puestos: 2 en el equipo A y 2 en el B. Cada uno toca el puesto que quiere; el anfitrión elige la dificultad de los bots y toca «Empezar».
- **Conexión:** autoload `Net` (`core/net.gd`) con `ENetMultiplayerPeer` (puerto 47800). Todas las llamadas de red pasan por ese nodo, que existe igual en todos los teléfonos aunque cambie la escena.
- **Autoridad:** el anfitrión simula la partida entera, como sin conexión. A cada jugador remoto lo maneja un `NetController`, que aplica la intención que manda su teléfono 60 veces por segundo (mover, apuntar, disparar, recargar, interactuar). Habilidades, disparos al soltar, compras y pings van por el canal fiable.
- **Clientes:** `NetMatch` (`core/net_match.gd`) recibe una instantánea 30 veces por segundo (fase, reloj, marcador, semilla, planta y, por Pawtner, posición, vida, escudo, arma, munición, cargas y estados) y eventos fiables: inicio y fin de ronda, cambios de fase, daño, bajas, rescates, siembra, habilidades, croquetas y compras, y fin de partida. Tu Pawtner lo mueve tu teléfono y el anfitrión sigue esa posición con sus colisiones (con tope de velocidad). Solo cuando el anfitrión lo recoloca (aparecer, rescate, carrera o salto de habilidad) cambia su «época» y el teléfono toma la posición del anfitrión. Tu arma también dispara al momento en tu teléfono, pero solo como efecto visual: el daño lo decide el anfitrión. A los demás los dibuja 100 ms atrás según la hora del anfitrión (no la de llegada de cada paquete). Instantáneas, intenciones y disparos van cada uno por su canal de ENet, para que un evento fiable atrasado no los frene.
- **Objetos de habilidades:** cada lanzamiento numera los objetos que crea (igual en el anfitrión y en los clientes). Cuando el anfitrión quita uno antes de tiempo (muro roto, vigía recogido, trampa que saltó), los clientes quitan el suyo.
- **Nombre del jugador:** se escribe en la sala («Tu nombre», opcional, hasta 14 letras; se guarda en Ajustes). Es el que se ve sobre tu Pawtner, en el registro de bajas y en los resultados; si no hay, se ve el del personaje.
- **Pantalla de espera:** mientras los demás cargan o eligen, cada uno ve su Pawtner elegido y la lista de jugadores por equipo, con «Listo · Pawtner» o «Eligiendo…».
- **Perspectiva:** cada teléfono ve el juego desde su equipo: HUD, niebla, minimapa y colores (tu equipo siempre se ve con el color de «tu equipo», estés en el A o en el B).
- **Durante la partida:** la pausa no detiene el juego y no se puede cambiar de Pawtner. Si un jugador se va, su Pawtner sigue como bot. Si se va el anfitrión, los demás vuelven al menú con un aviso. Al final, el anfitrión elige «Revancha» o «Volver a la sala».
- **Wi‑Fi del teléfono:** mientras hay una sala se pide a Android el modo Wi‑Fi de baja latencia (`WIFI_MODE_FULL_LOW_LATENCY`, permiso WAKE_LOCK): sin él, la antena se duerme entre paquetes y mete picos de 100–300 ms. Si llegan paquetes atrasados, los demás siguen en su dirección hasta 200 ms en vez de congelarse, y el margen de interpolación sube solo (100–250 ms) cuando la red va irregular. En el anfitrión, el Pawtner de cada jugador remoto también se interpola así (con la hora de su teléfono), para que no avance a tirones con las ráfagas del Wi‑Fi. Medido entre dos POCO: con un teléfono en 2,4 GHz los paquetes llegan a ráfagas cada ~100 ms y se cortan ~300 ms cada ~40 s; conviene que todos estén en 5 GHz.
- **Diagnóstico:** en línea, cada teléfono escribe cada 10 s una línea `NET_DIAG` en el registro (`adb logcat -s godot`): FPS, tirones de cuadro, ping, huecos entre paquetes, veces sin datos, margen de interpolación y recolocaciones del Pawtner propio.
- **Pendiente:** no hay todavía rebobinado de impactos por latencia (en Wi‑Fi local la latencia es baja) ni filtro de lo que ve cada equipo: el cliente recibe a todos y la niebla los oculta.
- **Probar en el PC:** `godot --path .` con una ventana como anfitrión y otra que se une a `127.0.0.1`. `GameMode.net_bot_test = true` hace que la IA juegue tu Pawtner en ambas, para probar sin tocar nada.

### Compartir el juego

Botón «Compartir» arriba a la derecha del menú (solo Android, `core/share_apk.gd`): copia el APK instalado a `user://Pawtners.apk` y abre WhatsApp con el archivo y un mensaje listos para elegir a quién enviarlo. Si WhatsApp no está instalado, abre el menú de compartir de Android. Sin plugins: usa `JavaClassWrapper` y el FileProvider que ya trae la plantilla de Godot (`<paquete>.fileprovider`, cubre `user://`). La copia se hace con Java (`Files.copy` hacia `openFileOutput`) porque el sistema de archivos de Godot no puede leer el APK instalado.

Estructura de carpetas propuesta:

```
res://
  core/        # MatchManager, Economy, Seed, Vision, HitResolver
  pawtners/    # pawtner.tscn + componentes; un subdirectorio por personaje
  weapons/     # WeaponData .tres + escenas de proyectil
  abilities/   # AbilityData .tres + efectos comunes
  maps/        # huerto_lunar.tscn (GridMap para greybox)
  ui/          # HUD, tienda, marcador
  bots/        # BotController, estados y reglas de uso de habilidades
  net/         # (después del MVP) lobby, conexión, sincronización
```

## Plan de trabajo del MVP

El MVP toma unas 12 semanas, en 6 fases, para un solo desarrollador. Es offline (1 jugador + 3 bots) y se prueba en Android desde la primera semana. El arte final llega recién en la semana 8: antes hay que probar que el combate con niebla funciona en greybox.

| Semanas | Fase | Contenido |
| --- | --- | --- |
| 1 | Base del proyecto | Movimiento con intención separada (jugador o bot), joysticks virtuales, cámara 3/4, greybox del mapa, primera build de Android |
| 2–3 | Combate, visión y bots básicos | Armas con cono de precisión, vida y escudo, tiro certero. Niebla de guerra y ondas de sonido. Bots que navegan, ven y disparan |
| ◆ | **Hito 1 · El 1v1 contra un bot con niebla es divertido** | 5 sesiones de prueba en el teléfono; si no engancha, se ajusta la visión antes de seguir |
| 4–5 | Rondas y Semilla Lunar | Estados de ronda, sembrar y arrancar, rescate de dúo. Economía en croquetas y tienda. Bots que siembran, arrancan, rescatan y compran |
| 6–7 | Los 4 Pawtners | Sistema común de efectos; kits de Mochi, Pip, Tofu y Capi; reglas de uso de habilidades para bots. Puntos de definitiva y tréboles |
| ◆ | **Hito 2 · Partida 2v2 completa contra bots en greybox** | Hasta 9 rondas de principio a fin en el teléfono, con los 4 personajes |
| 8–10 | Mapa y arte | Huerto Lunar final, modelos chibi, animaciones y efectos. Audio, UI táctil final e información sobre la cabeza |
| 11–12 | Playtest y pulido | Balance de armas, economía y habilidades; dificultad de bots. Rendimiento en móvil (60 FPS en gama media) |
| ◆ | **Hito 3 · MVP jugable** | Build de Android: 1 jugador + 3 bots; 15 partidas de prueba sin errores graves |

Después del MVP: multijugador online (servidor autoritativo), iOS y más Pawtners.

```mermaid
gantt
    title Plan del MVP (12 semanas)
    dateFormat  YYYY-MM-DD
    axisFormat  Sem %W
    section Fases
    Base del proyecto              :f0, 2026-11-30, 1w
    Combate, visión y bots básicos :f1, after f0, 2w
    Hito 1                         :milestone, m1, after f1, 0d
    Rondas y Semilla Lunar         :f2, after f1, 2w
    Los 4 Pawtners                 :f3, after f2, 2w
    Hito 2                         :milestone, m2, after f3, 0d
    Mapa y arte                    :f4, after f3, 3w
    Playtest y pulido              :f5, after f4, 2w
    Hito 3                         :milestone, m3, after f5, 0d
```

Si el Hito 1 falla, no se avanza a rondas: se itera la visión (radio, ondas de sonido, coberturas) hasta que el 1v1 enganche.

Primeras tareas (semana 1):

- [x] Escena `pawtner.tscn` con `CharacterBody3D`, movimiento y giro hacia donde se apunta
- [x] Rig de cámara 3/4 con adelanto hacia donde se apunta
- [x] Greybox de Huerto Lunar desde una cuadrícula de texto: macetas, centro, pasillos y coberturas
- [x] Intención separada del control: `PlayerController` hoy, `BotController` después
- [x] Joysticks virtuales flotantes (mover y apuntar)
- [x] Primera build de Android y prueba en un teléfono real
- [x] Navegación de bots generada desde la cuadrícula (A*)

Hecho de la fase de semanas 2–3 (combate, visión y bots básicos):

- [x] Armas como datos (`WeaponData`): pistola de burbujas, rifle de semillas y escopeta de confeti
- [x] Cono de precisión por movimiento, ráfaga (*bloom*), tiro certero (+50 %) e indicador del cono en el suelo
- [x] Vida, escudo, muerte y reaparición (partida de prueba con 2 s de protección)
- [x] Niebla de guerra por línea de vista compartida en el dúo; enemigos y proyectiles ocultos fuera de visión
- [x] Ondas de sonido por pasos (correr) y disparos fuera de visión
- [x] Bots que navegan, ven, oyen, investigan y disparan en ráfagas con tiempo de reacción y error de puntería
- [x] Partida de prueba 2v2 (tú + bot aliado contra 2 bots) con marcador
- [ ] Hito 1: 5 sesiones de prueba en el teléfono

Hecho de la fase de semanas 4–5, parte 1 (rondas, Semilla Lunar y rescate):

- [x] `MatchManager`: compra 15 s (movimiento dentro de la zona propia, con barreras), ronda 75 s, fin de ronda 5 s; gana quien llega a 5; cambio de lado tras la ronda 4; ronda decisiva con lado sorteado
- [x] Semilla Lunar: la lleva un atacante (alterna cada ronda), cae al morir y se recoge; sembrar 3 s dentro de una maceta
- [x] Planta en 3 etapas (40 s), polen revelador en la etapa de tallo, arrancado 6 s (4 s entre dos) con progreso que decae
- [x] Rescate de dúo: peluche 8 s, abrazo 3 s, revive con 30 de vida, una vez por equipo y ronda, hace ruido
- [x] Botón táctil contextual (Sembrar / Arrancar / Rescatar) y tecla F en PC
- [x] Bots que llevan y siembran la semilla, recogen la caída, arrancan, rescatan y protegen la planta
- [x] HUD: marcador, ronda, rol, reloj, avisos de fase, estado de la planta y barra de interacción

Hecho de la fase de semanas 4–5, parte 2 (economía y tienda):

- [x] Croquetas: 800 al empezar y al cambiar de lado; ganar 1.500; perder 900/1.100/1.300 por racha; 100 por eliminación; 150 al equipo por sembrar o arrancar; tope 5.000
- [x] Quien sobrevive conserva arma y escudo; quien muere vuelve a la pistola
- [x] Tienda táctil: se abre sola en la fase de compra, botón «Tienda» o tecla B para reabrirla
- [x] Armas rediseñadas (ver «Armas del MVP»): rifle de 2 tiros con disparo al soltar, escopeta de 6 perdigones y 2 disparos, pistola de 15 balas
- [x] Bots que compran: arma + escudo ligero si les alcanza; si no, ahorran (eco)
- [ ] Comprar para el compañero (queda para después)

Hecho de la fase de semanas 6–7, parte 1 (los 4 Pawtners):

- [x] Pantalla para elegir Pawtner; tu compañero es del otro rol y los rivales son los dos restantes
- [x] Datos por personaje (`CharacterData`) y por habilidad (`AbilityData`) en `.tres`, editables desde el inspector
- [x] `AbilityKit`: cargas de C, Q y E (la E se recarga cada ronda), puntos de definitiva y lanzamiento hacia donde se apunta
- [x] Las 16 habilidades con objetos comunes: zonas (nube, miel, aguas termales, nube grande), muro, trampa, señuelo, vigía, ovillo y cascabel
- [x] Estados alterados: lento, cono abierto, cegado, aturdido, inmovilizado y pasos ruidosos
- [x] Nubes y muros cortan la línea de vista y la niebla; el vigía da visión en cono
- [x] Puntos de definitiva por eliminación, sembrar, arrancar y tréboles (uno por pasillo, reaparecen cada 2 rondas)
- [x] Botones táctiles C, Q, E y X (con cargas y anillo de carga de la definitiva) y teclas C, Q, E, X en PC
- [x] Compra de cargas en la tienda (sección Habilidades), devolvibles en la ronda
- [x] Modos de lanzamiento: instantánea, dirección (flecha) y área (círculo de alcance + zona de caída), mantener y soltar
- [x] Parte 2: bots que compran cargas y usan habilidades con reglas por efecto (`BotAbilities`): cascabel y miel en combate, nube o muro al quedar heridos o mientras siembran/arrancan, impulso y madriguera para escapar, trampa y vigía al esperar, baño termal para curar, Calma total para revivir
- [x] Definitiva más alcanzable: 5 puntos (Capi 4) y se conserva al cambiar de lado
- [ ] Hito 2: partida 2v2 completa contra bots en el teléfono

Hecho para el Hito 2 (partida completa):

- [x] Bots atacantes con plan: ruta, punto de reunión y entrada en dúo; el portador siembra bajo la cobertura de su compañero
- [x] Bots defensores que aguantan su zona antes de la siembra en vez de salir a perseguir
- [x] Tu compañero bot sigue tu decisión cuando atacas (entra a la maceta a la que te acercas)
- [x] Registro de bajas arriba a la izquierda (aliados en menta, rivales en coral; se limpia cada ronda)
- [x] Pantalla de resultados: victoria o derrota, marcador y estadísticas por Pawtner (bajas, caídas, siembras, arranques, rescates), con «Revancha» y «Cambiar Pawtner»
- [x] Pausa: botón «II», tecla Esc o botón «atrás» de Android; «Reanudar» o «Abandonar partida» (vuelve a elegir Pawtner)
- [x] Sonido básico sintetizado (efectos de armas, habilidades, partida e interfaz, y música ambiental)
- [x] Simulación de 4 bots: se siembra en cerca de la mitad de las rondas; las rondas terminan por eliminación, floración, arrancado y tiempo

Hecho de feedback y controles:

- [x] Recarga manual: botón táctil «R» (muestra el cargador y el progreso de la recarga) y tecla R en PC; no se puede mientras aturdido, congelado o interactuando. Los bots recargan cuando no ven a nadie
- [x] Dos modos de disparo táctil: asistido (tocar sin arrastrar, apunta al rival visible más cercano y lo marca con una mira) y manual (arrastrar). Rifle y escopeta disparan al soltar en ambos; la pistola, mientras mantienes (asistido) o al llevar el joystick al borde (manual). La bala sale hacia el punto de mira y el Pawtner gira de golpe al disparar
- [x] Menú principal (escena de inicio) con el estilo de la skill `ui-expert` (`UiKit`, `UiIcons`): fondo lila dibujado por código, logo con patita y botones por orden de importancia: «Multijugador» (Wi‑Fi local) como botón principal, y debajo «Partida vs IA» (2v2 contra bots), «Probar Pawtner» (modo práctica) y «Ajustes», banda con la dificultad de los rivales y botones de ajustes e información en las esquinas. Sin Pawtners en 3D (con más personajes no cabrían). La pausa ofrece Reanudar, Cambiar Pawtner y Menú principal; los resultados también llevan al menú
- [x] Configuración de la sala de pruebas (pausa → «Configurar sala»): por separado para rivales y compañero, si se mueven y si disparan/usan habilidades. Sin moverse ni atacar son blancos quietos (por defecto); sin atacar ignoran a los rivales y siguen su recorrido (blancos en movimiento); sin moverse pero atacando son torretas. Se aplica al momento y se guarda en el teléfono
- [x] Minimapa en la esquina superior izquierda (pausa y tienda a su derecha) con la niebla de tu equipo: tu Pawtner (flecha hacia donde mira) y tu compañero siempre; rivales solo si tu equipo los ve; semilla caída, portador de la semilla y planta sembrada; macetas A y B. Respeta la misma visión que el juego (no revela a nadie oculto)
- [x] Selección de Pawtner rediseñada: abajo, un carrete de retratos cuadrados con la cabeza de cada Pawtner (renderizados con `tools/render_portraits.py` en `pawtners/portraits/`); arriba, el elegido en 3D a la izquierda (gira solo o arrastrando) y a la derecha su ficha (animal, rol, personalidad) y sus 4 habilidades con tecla, modo, coste y descripción; botón «Jugar con …» para confirmar
- [x] Modo práctica para probar habilidades y mecánicas: misma partida, pero los bots se quedan quietos, sin disparar ni usar habilidades; quien muere reaparece a los 2 s (los bots donde estaban, tú en tu spawn) y no deja peluche; la ronda no termina por tiempo ni por eliminación (sí al florecer la semilla); compra de 5 s y tienda abierta durante toda la ronda; croquetas, cargas de C/Q/E y definitiva siempre al máximo
- [x] Las balas no atraviesan obstáculos: salen a la altura de las manos (0,45 m), así que las coberturas bajas (0,6 m) también las tapan, y nacen en el centro del Pawtner para no atravesar un muro o una cobertura cuando se dispara pegado a ellos
- [x] Movimiento fluido en pantallas de 90/120 Hz: interpolación de física (la física va a 60 Hz); cámara, etiquetas y semilla siguen la posición interpolada
- [x] Número de vida dentro de la barra sobre la cabeza; con escudo, «+N» en azul claro a su lado
- [x] Munición sobre la cabeza: un segmento por bala del cargador bajo la barra de vida (en todos los Pawtners visibles); mientras recarga, una barra gris se llena con el progreso
- [x] Respuesta al recibir daño: números de daño que saltan y rebotan (amarillos los tuyos, blancos los de tu compañero, azules si solo pegaron al escudo, coral sobre tu equipo; los perdigones de un disparo se suman en un número; respetan la niebla), destello blanco y aplastón del modelo, temblor de cámara proporcional al daño y borde rojo en la pantalla cuando te dan

Primer balance con simulaciones (28 de noviembre de 2026; `tools/balance_sim.gd` y `tools/balance_report.py`, 48 partidas de 4 bots en Normal por tanda):

| | Antes | Después |
| --- | --- | --- |
| Ganan los atacantes | 56 % | 57 % |
| Si se siembra, ganan los atacantes | 72 % | 69 % |
| K/D de la escopeta / del rifle | 1,72 / 0,43 | 1,38 / 1,01 |
| Escopeta contra rifle (bajas en sus duelos) | 74 % / 26 % | 57 % / 43 % |
| Pawtner con menos / más victorias | Pip 42 % / Mochi 58 % | Pip 47 % / Mochi 53 % |

Cambios: rifle a 1.500, 11 m y 1,1 s entre tiros; caída de daño en la escopeta (completo hasta 2 m, 50 % a 4,5 m); Cascabel con 6 m de radio; Tierra al aire a 3,5 m y 2 s; Gran salto aturde 1,5 s; los bots defensores retroceden si el rival los supera en alcance.

Hecho de rendimiento e IA (29 de noviembre de 2026):

- [x] Prueba automática en el teléfono (`autoplay`): partidas solas con registro de FPS, carga de render y CPU por sistema (ver [compilar.md](compilar.md))
- [x] Niebla de guerra por cuadrícula: rayos precalculados sobre `HuertoLunar.vision_grid` (coberturas altas, valla y muros de bambú) en vez de cientos de raycasts de física por actualización; el fundido solo se calcula mientras cambia y a 30 Hz. La visión entre Pawtners sigue con raycast preciso
- [x] Arte del mapa en bloques de 8 m (la cámara descarta lo que no ve) y sombra del sol en una sola pasada hasta 32 m: de 360–490 mil a ~90–150 mil triángulos por cuadro
- [x] HUD a 30 Hz y minimapa a 20 Hz (las etiquetas sobre la cabeza siguen a cada cuadro)
- [x] Resultado en el POCO: 81 → 85,5 FPS de media, mínimo 35 → 68, física 12–18 → 5–9 ms por paso
- [x] IA que no se traba: rodea a los Pawtners que le tapan el paso; si se traba, recalcula tratando sus celdas como bloqueadas (y lo recuerda unos segundos) o da un paso al costado
- [x] IA menos «programática»: trayectos en línea recta cuando hay paso libre (no en escalera), giros en curva, reacción con variación, pasitos laterales entre ráfagas y, al esperar, mira hacia distintos lados y hacia el último ruido
- [x] Estrategia de carga y precalentamiento (ver «Carga y rendimiento por dispositivo» en [compilar.md](compilar.md)): pantalla de carga con la escena cargada en hilos; ensayo tapado por la carga en el que los 4 Pawtners lanzan sus 16 habilidades, disparan, reciben daño y caen, y aparecen planta, semilla y ondas (compila shaders y crea recursos antes de jugar); sonidos sintetizados guardados en el dispositivo (de ~4,5 s a casi nada desde la segunda vez)
- [x] Calidad gráfica Auto/Alta/Media/Baja (Auto mide el dispositivo durante el ensayo) y límite de 60 FPS por defecto en el móvil (menos calor y batería; evita que el teléfono baje la CPU por temperatura)
- [x] Números de daño a tamaño de letra fijo (el rebote escalaba la letra y rasterizaba glifos en cada cuadro)
- [x] Prueba larga en el teléfono (15 partidas) con registro en archivo, conteo de errores del motor, nodos y objetos vivos, y rastreador de tirones (qué pesó en cada cuadro largo)
- [x] Hito 3 (estabilidad): 15 partidas seguidas en el POCO, 110 rondas en 62 min, 0 errores ni avisos del motor, memoria y nodos estables (sin fugas)
- [x] Tienda que solo se rehace cuando está abierta y cambia algo tuyo (se rehacía entera con cada croqueta de cualquier Pawtner: tirones al empezar y terminar cada ronda), proyectiles con malla compartida y glifos de letra rasterizados en la carga
- [x] Resultado (2 partidas en el POCO): tirones de 262 a 25 (los que quedan, solo en el primer minuto de la primera partida; la segunda, ninguno), peor cuadro de 136 a 85 ms, 5 % más bajo de 45 a 57 FPS
- [ ] Cubrir en el ensayo lo que aún aparece por primera vez en el primer minuto (los 25 tirones restantes)
- [x] Huerto Lunar rediseñado (56 × 36 m): macetas a ~40 m, rotar de una a otra lleva ~7 s (antes ~4,5 s, y el defensor de la otra maceta llegaba antes de terminar de sembrar); pasillos laterales, invernadero en el centro y un bloque que corta la línea de visión directa entre macetas. Se edita en `tools/map_layout.py`, que mide los tiempos de recorrido
- [x] Cobertura baja: quien está pegado a ella dispara por encima (las balas la ignoran en su primer 1,4 m); a quien se cubre detrás lo protege de disparos de lejos. Los bots no disparan a un rival tapado: lo esperan apuntando y asoman con pasitos laterales
- [x] IA táctica: los atacantes esperan reunidos 4–12 s antes de entrar, a veces amagan una maceta y entran a la otra, y muchos se acercan caminando (en silencio); los defensores se reparten en una maceta (al azar) y un rotador entre las dos, y recuperan la planta juntos si hay tiempo. Plan de ataque igual para los dos equipos cuando tu Pawtner lo lleva un bot
- [x] Balance medido con `tools/balance_sim.gd` (8 partidas de bots): atacantes 63 % → 57 %; duración media de la acción 13,7 s → 20,2 s; las rondas terminan por eliminación de cualquiera de los dos equipos o por planta arrancada
- [x] ~~Ping del dúo con menú radial~~: se quitó (29-11-2026). En partidas tan rápidas no hacía falta; si vuelve, mejor como algo más simple
- [x] Repetición de la última eliminación en el fin de ronda: cámara lenta con «fantasmas» de los Pawtners siguiendo a quien eliminó, trazos de los disparos y cartel «REPETICIÓN · X eliminó a Y»
- [x] Precarga de letras solo en las combinaciones tamaño/contorno que se usan (menos memoria) y pings y trazos incluidos en el ensayo de carga
- [x] Tienda con iconos en vez de texto: cada arma, escudo y habilidad dibujado en grande; barritas de daño y alcance en las armas, vida extra en los escudos y puntitos de carga en las habilidades; precio con una croqueta; ✓ si está equipado y flecha si se compró en la ronda (tocar devuelve); atenuada si no alcanza. Escudo y habilidades van lado a lado para que la tienda quepa en pantalla

## Riesgos y preguntas abiertas

El riesgo mayor es que el combate cenital con niebla no se sienta táctico. Por eso el primer hito valida eso antes de invertir en arte.

| Riesgo | Impacto | Mitigación |
| --- | --- | --- |
| La niebla de guerra se siente confusa o injusta | Alto: es la base del juego | Prototipo 1v1 en la semana 3; probar radios de 10, 12 y 14 m |
| Bola de nieve económica en 2v2 (con 2 jugadores, una ronda perdida pesa mucho) | Medio | Bonus por derrotas seguidas; tope de 5.000 croquetas |
| Bots poco creíbles o tramposos hacen que las pruebas no sirvan | Alto: son los únicos rivales del MVP | Mismas reglas de visión y precisión que el jugador; dificultad ajustable |
| Rendimiento en móviles de gama media (niebla, sombras, 4 personajes) | Medio | Renderer Mobile; probar en un teléfono real desde la semana 1 |
| Agregar el online después del MVP | Medio | Intención separada de la simulación desde el día 1 |
| Alcance para un solo desarrollador: 4 kits de 4 habilidades son 16 sistemas, más bots que los usen | Alto | Habilidades como recursos de datos sobre un sistema común de efectos |
| Parecerse demasiado a VALORANT o a los brawlers de referencia | Medio (legal y de identidad) | Nombres, personajes, arte, mapa y modo propios; ninguna habilidad copiada 1:1 |
| Que lo tierno reste legibilidad en combate | Medio | Regla: la lectura gana a la decoración; pruebas en escala de grises |

Decisiones tomadas (26 de noviembre de 2026):

- Plataforma: móvil, Android primero.
- Equipo: un solo desarrollador; los equipos se completan con bots.
- El rescate de dúo se mantiene.
- El nombre final del juego no es prioridad por ahora; se usa *Pawtners* como nombre de trabajo.

Preguntas abiertas:

- [ ] ¿Orientación horizontal fija? Se asume horizontal (*landscape*).
- [ ] ¿Qué teléfono Android de referencia se usa para medir rendimiento?
