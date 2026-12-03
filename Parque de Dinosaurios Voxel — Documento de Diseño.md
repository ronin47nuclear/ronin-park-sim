# Parque de Dinosaurios Voxel — Documento de Diseño

Dec 2, 2026 · @nuclear ronin

## Visión y pitch

**En una frase:** construyes un parque de dinosaurios como una maqueta de juguete y, cuando algo se escapa, haces zoom hasta meterte dentro de una de tus figuritas para resolverlo en persona.

Es un juego de gestión ligera con sensación de RTS, en un mundo voxel totalmente destructible. Desde arriba juegas con tu personal como si fueran soldaditos de escala 1/64: los colocas, les cambias la herramienta y los mandas a trabajar. Los dinosaurios tienen personalidad, rompen vallas y provocan caos de dibujo animado. Ese caos se resuelve bajando sin cortes a tercera o primera persona: conduciendo un jeep, lanzando una red o sacando la foto perfecta.

La promesa al jugador: **arriba juegas con soldaditos; abajo, eres uno de ellos.**

## Público y tono

El público son jugadores de 10 años en adelante que aman los dinosaurios; el tono es aventura con slapstick, nunca violencia.

| Aspecto | Decisión |
| --- | --- |
| Edad | 10+ (apto para jugar en familia) |
| Gestión | Ligera: iconos y estados de ánimo, sin porcentajes ni hojas de cálculo |
| Peligro | Se siente (rugido, sombra, temblor de cámara), pero no hay sangre ni muerte |
| Derrota de personajes | Las figuritas salen volando, quedan tumbadas y se levantan mareadas |
| Humor | Slapstick físico y sonoro: gritos clásicos, sombreros y helados volando |
| Dinosaurios | Personajes con personalidad, no enemigos: el objetivo es devolverlos a casa |
| Estética | Voxel de juguete, maqueta con tilt-shift, figuritas 1/64 y vehículos tipo autito de colección |

## Pilares de diseño (MDA)

Cinco experiencias guían cada decisión; si una mecánica no alimenta al menos una, sobra.

| Estética (lo que siente el jugador) | Dinámica (lo que ocurre) | Mecánicas (las reglas) |
| --- | --- | --- |
| **"¡Yo construí esto!"**: orgullo creativo | Diseñar recintos y ver a los dinos usarlos | Construcción voxel libre, biomas por bloques |
| **"¡Se escapó!"**: caos divertido | Las fugas son aventuras, no castigos | Vallas destructibles, dinos con personalidad, director de caos |
| **"¡Estoy ahí abajo!"**: asombro de escala | Pasar de ver al T-Rex pequeño a tenerlo encima | Zoom continuo maqueta → jeep → a pie → 1ª persona |
| **"¡Es mi equipo!"**: jugar con soldaditos | Organizar, cuidar y defender con las mismas figuritas | Agarrar y soltar, accesorios intercambiables, posturas de escuadra |
| **"¡Lo encontré!"**: descubrimiento y colección | Explorar, fotografiar, desbloquear | Recolección, álbum de fotos, laboratorio de híbridos |

**Regla transversal:** todo daño es físico y visible. La misma integridad voxel produce el caos (el dino rompe la valla), la presencia (el jeep atraviesa un muro) y la táctica (la cobertura desaparece).

## La firma: zoom continuo

Un solo gesto (rueda del ratón o gatillo) baja la cámara sin cortes desde la maqueta hasta los ojos de una figurita; no hay "cambio de modo".

&#91;embedded content: zoom continuo · 5 niveles de cámara\]

Arriba, las figuritas son juguetes en pose fija; al meterte en una, cobra vida, y al subir vuelve a congelarse donde la dejaste.

- **La simulación nunca se detiene:** mientras controlas una figura, el resto del parque y de la escuadra siguen sus órdenes.
- **Ir en persona siempre rinde más** (más rápido, menos daño, bonus de estrellas), pero nunca es obligatorio.
- **Contraste de escala:** las figuras miden un bloque y el T-Rex doce; desde arriba es gracioso, a pie impone.
- **Vehículos tipo autito de colección** se agarran y se sueltan como las figuras, o se conducen.

## Core loop

Cada día de juego dura unos 8–12 minutos reales y se divide por ritmo: calma, clímax, recompensa y balance.

&#91;embedded content: ciclo diario · 4 fases, 8–12 minutos reales\]

El día acumula señales, el evento las convierte en acción a ras de suelo y la noche premia lo recolectado.

### El círculo virtuoso

1. Las fotos espectaculares atraen turistas, que dan monedas y estrellas.
2. Explorar a pie encuentra huevos y ámbar, que alimentan el laboratorio.
3. El laboratorio crea híbridos más espectaculares (mejores fotos) y más difíciles de contener (más eventos).

El último eslabón conserva la tensión entre control y caos en versión amable: el jugador elige cuánto caos invita.

### Loop micro (segundos)

Ver una señal → decidir si delegar o ir en persona → actuar → consecuencia física visible.

### Loop macro (temporada)

Clima estacional, ladrones que aprenden y un gran evento de cierre (ver Eventos y director de caos).

## El personal: figuritas 1/64

Todo el personal del parque son figuritas de juguete que cambian de trabajo al cambiar de accesorio: pocas figuras, muchos sombreros.

### Accesorios y trabajos

| Accesorio | Trabajo | Qué hace |
| --- | --- | --- |
| Balde | Cuidador | Llena comederos y bebederos, da de comer en la mano |
| Canasta | Recolector | Recoge frutas, huevos, plumas, ámbar y fósiles |
| Regadera / pala | Jardinero | Planta árboles, arbustos y pasto; crea y repara biomas |
| Maletín | Veterinario | Cura dinos enfermos, revisa huevos |
| Escoba | Limpieza | Recoge basura de turistas y excrementos de dinos |
| Llave | Mecánico | Repara vallas, generadores y vehículos; levanta barreras |
| Equipo de captura | Seguridad | Dardos, red o bengala (ver Seguridad) |

Cambiar de accesorio = soltar la figura en el cobertizo de herramientas, o un botón rápido. La interfaz es siempre la misma: agarrar y soltar.

### El dilema central

Las mismas manos sirven para cuidar y para defender. Con todos recolectando, el parque brilla, pero una fuga obliga a cambiar accesorios en plena crisis. Con muchos de guardia hay seguridad, pero el parque se ensucia y se recogen menos huevos. Es la única "gestión de recursos" real del juego, y se entiende sin números.

### Rutinas automáticas

- Asignas una figura a una zona o estación y trabaja sola en bucle.
- Las estaciones son objetos inteligentes: un comedero vacío brilla y llama al cuidador más cercano.
- Las rutas se dibujan con el dedo o el ratón sobre la maqueta.
- Un globito sobre la cabeza avisa: cansado, sin tarea o "vi algo raro".
- En automático trabajan al \~70 %; si te metes en una figura, al 100 % con bonus de estrellas.

### Encariñarse con el equipo

- Cada figurita tiene nombre y una pequeña personalidad.
- Los dinos reconocen a su cuidador favorito; ese cuidador calma más rápido a "su" dino durante una fuga.
- Logros de cualquier trabajo dan una base dorada (empleado veterano).
- Al inicio hay 6–8 figuras en el campo, hasta unas 16 al final.

## Seguridad: la batalla de soldaditos

Mantener la seguridad se juega como mover soldaditos sobre una maqueta: agarrar, soltar, formar y cubrirse, sin menús de órdenes.

### Clases de captura

| Figurita | Pose icónica | Qué hace | Mejor contra |
| --- | --- | --- | --- |
| Tirador de dardos | Rodilla en tierra, apuntando | Duerme dinos poco a poco; necesita distancia | Dinos grandes |
| Lanzador de redes | Brazo arriba con la red | Atrapa dinos pequeños y ladrones de huevos | Raptores, compys, ladrones |
| Bengalero | Brazo extendido con bengala | Asusta y desvía a un dino | Cualquier dino que va hacia los turistas |
| Mecánico | Arrodillado con soldadora | Repara vallas y levanta barreras portátiles | Cerrar el paso |

Cada figurita muestra un solo indicador: el color de su base (verde, amarillo) o tumbada en el suelo.

### Órdenes

- **Agarrar y soltar** una figura donde la quieres; lazo para mover un grupo.
- **Dibujar rutas** de patrulla sobre la maqueta.
- **Pausa al agarrar:** mientras tienes una figura en la mano, el tiempo va muy lento.

### Formaciones (al soltar un grupo)

- **Línea:** muro de contención.
- **Círculo:** rodear a un dino para cansarlo.
- **Emboscada:** escondidos, salen cuando el dino pasa.

### Posturas de escuadra (autonomía)

| Postura | Comportamiento |
| --- | --- |
| Defensiva | Buscan cobertura sola cuando un dino se acerca y disparan desde ahí |
| Ofensiva | Avanzan, rodean al dino y lanzan redes |
| Evacuar | Guían a los turistas hacia la salida |
| Trabajo | Siguen con sus tareas e ignoran lo que no es emergencia |

### Cobertura en un mundo voxel

Cualquier bloque sirve de cobertura, y los dinos grandes la destruyen.

| Tipo | Ejemplo | Efecto |
| --- | --- | --- |
| Cobertura baja | Rocas, cajas, muros de 1 bloque | La figura se agacha y se asoma para disparar |
| Cobertura alta | Paredes, troncos, vehículos (2+ bloques) | Se pega de lado y se asoma por la esquina |
| Ocultación | Arbustos, pasto alto | No protege, pero el dino no te ve |

Cuando el T-Rex pisa la roca, la escuadra corre a la siguiente; el mecánico puede levantar barreras nuevas en segundos. La batalla cambia de forma todo el tiempo.

### Piezas de defensa y vehículos

- Torres de vigilancia, garitas y focos, colocados como piezas de un set de juego.
- Barreras portátiles que se despliegan como vías de tren de juguete.
- Vehículos tipo autito de colección: jeep de captura, camión jaula y helicóptero (desbloqueable).

### Amenazas humanas

Los únicos humanos hostiles son **ladrones de huevos de una empresa rival**: torpes, de dibujo animado. Se atrapan con redes, cebos o dejando que un dino los persiga.

## Dinosaurios y ecosistema

El ecosistema se reduce a tres reglas visibles, y cada dino comunica con el cuerpo lo que siente y lo que va a hacer.

### Las tres reglas

1. **Los herbívoros necesitan plantas a su altura:** dosel (Brachiosaurus), arbusto (Stegosaurus, Triceratops), pasto (Ankylosaurus, Parasaurolophus).
2. **Los carnívoros necesitan comedero y espacio.** La caza se insinúa fuera de pantalla o con comederos de carne; nunca se muestran cadáveres.
3. **Algunas especies no se llevan bien juntas.** Mezclarlas sube el estrés y provoca fugas.

Los recintos se evalúan leyendo los bloques dentro del perímetro (agua, follaje, bosque, espacio libre), pero el jugador solo ve el resultado como estado de ánimo.

### Estados de ánimo (sin porcentajes)

Feliz, aburrido, hambriento, estresado, enojado. Se leen por color, globito y animación.

### Personalidad

Cada especie, y a veces cada individuo, tiene un rasgo: el raptor travieso que siempre busca la valla débil, el bronto torpe que rompe cosas sin querer, el trike gruñón que no quiere vecinos.

### Poses de aviso (anticipación)

Toda acción peligrosa tiene una pose de aviso legible desde la maqueta.

| Animación | Lo que avisa |
| --- | --- |
| Olfatear la valla, empujarla con la cabeza | Va a intentar escapar |
| Agacharse, cola tensa, rascar el suelo | Va a cargar: medio segundo para cubrirse |
| Rugido | Las figuras cercanas se asustan y retroceden |
| Salto del raptor | Puede saltar vallas bajas |
| Bostezo y tambaleo | El dardo está funcionando |
| Atrapado en la red, pataleando | Hay que llevarlo al camión |
| Correr feliz hacia su cuidador | Se calma: bonus de captura |

### Elenco inicial (según las láminas)

T-Rex, Velociraptor, Dilophosaurus, Compsognathus, Gallimimus, Triceratops, Stegosaurus, Brachiosaurus, Parasaurolophus, Ankylosaurus y Pteranodon (aviario).

## Recolección, economía ligera y progresión

La economía usa solo monedas, estrellas, energía y lo que se recolecta; cuidar bien el parque genera los materiales para crecer.

### Recursos

| Recurso | De dónde sale | Para qué sirve |
| --- | --- | --- |
| Monedas | Turistas, tiendas, puesto de comida | Construir y comprar |
| Estrellas del parque | Fotos épicas, turistas felices, eventos resueltos | Desbloquear especies, piezas y sobres de figuritas |
| Energía | Generadores | Vallas eléctricas y laboratorio; un apagón inicia un evento |
| Frutas y helechos | Recolectores, biomas bien plantados | Comida de herbívoros (menos compras) |
| Huevos | Dinos felices, exploración | Nuevos dinos y álbum de colección |
| Ámbar y fósiles | Escondidos en el mapa | ADN para el laboratorio de híbridos |
| Plumas y escamas | Dinos bien cuidados | Decoraciones y skins del parque |

### Progresión coleccionable

- **Sobres de figuritas** ganados con estrellas (sin dinero real): nuevas poses, clases, accesorios y vehículos.
- **Pintura y emblemas** para personalizar a las figuritas y a los vehículos.
- **Álbum fotográfico**, con una sección de "fotos desastrosas".
- **Enciclopedia de dinos** que se completa al fotografiar, cuidar y crear especies.
- **Colección de gritos** asignables a cada figurita.

## Laboratorio de híbridos

El laboratorio subterráneo es la recompensa de cada noche: combinas ADN recolectado y creas especies nuevas, más espectaculares y más difíciles de contener.

- **Entrada:** ámbar, fósiles, huevos y muestras encontrados al explorar o fotografiar.
- **Proceso:** combinar dos fuentes de ADN en una interfaz simple y visual; la incubadora muestra el híbrido creciendo.
- **Salida:** un híbrido con rasgos de ambas especies (por ejemplo, un raptor con la gola del Dilophosaurus).
- **Tensión:** los híbridos dan mejores fotos y más estrellas, pero rompen más vallas y provocan más eventos. El jugador decide cuánto caos invita.
- **Estética:** el subsuelo con luz neón verde de la lámina 2, en versión amable y de ciencia ficción juvenil.

**Decisión abierta:** si el laboratorio es un secreto que hay que esconder de una inspectora cómica (minijuego de ocultar accesos, que conserva algo de la doble vida original) o un taller sin secreto, más simple. Ver Preguntas abiertas.

## Eventos y director de caos

Cada día tiene un evento grande, elegido por un director de caos según el estado del parque; nunca hay dos emergencias grandes a la vez.

### Tipos de evento

| Evento | Disparador | Cómo se resuelve |
| --- | --- | --- |
| Fuga | Dino estresado + valla débil | Contener con la escuadra, devolverlo al recinto |
| Tormenta | Pronóstico de clima | Proteger generadores, reparar derrumbes y vallas caídas |
| Apagón | Tormenta o ladrón en un generador | Restaurar la energía antes de que caigan las vallas eléctricas |
| Ladrones de huevos | Muchos huevos sin vigilancia | Atraparlos con redes o con la ayuda de un dino |
| Escape del aviario | Techo de la cúpula dañado | Recuperar a los Pteranodons con cebos y redes |
| Visita de la inspectora | Calendario visible | Que el parque esté limpio y reparado (y, si aplica, el laboratorio oculto) |

### Reglas del director

- **Causal, no aleatorio:** depende del estrés de los dinos, la integridad de las vallas, el clima y cuántos híbridos hay.
- **Telegrafiado:** grietas en bloques, vallas que chispean, dinos inquietos, pronóstico de clima a 1–2 días.
- **Una alerta a la vez:** el siguiente evento grande no empieza hasta resolver el anterior.
- **Sin espiral de castigo:** un mal evento cuesta turistas y estrellas por un día, nunca la partida.
- **Resumen causal:** al final del día, una línea explica la cadena ("la tormenta tumbó el generador, la valla se apagó, el raptor salió").

### Loop de temporada

- Clima estacional: temporada seca (pone a prueba la comida y el agua) y temporada de tormentas (pone a prueba las estructuras).
- Los ladrones rivales aprenden: atacan donde la defensa es predecible.
- Un gran evento de cierre de temporada, como un T-Rex híbrido suelto durante una tormenta, inspirado en la lámina 9.

## Humor slapstick y diseño sonoro

El peligro es un chiste: cada desastre responde con comedia física y sonora, en la tradición de los gritos clásicos del cine (Wilhelm, Howie), para que el jugador quiera provocar el caos en vez de temerlo.

### Vocabulario del caos

- **Sonoro:** gritos clásicos cuando alguien sale volando, alaridos exagerados de turistas, efectos de dibujo animado (boing, tink, silbido de caída, splash), dinos expresivos (eructo del bronto, estornudo del trike que tumba a tres figuras).
- **Visual:** sombreros, lentes, helados y baldes de pollo frito por los aires; estampidas con los brazos en alto; estrellitas sobre la cabeza; voxels saltando como confeti; la mascota del puesto de comida huyendo.
- **Física de juguete:** las figuras rebotan como plástico y aterrizan en poses absurdas (de cabeza, clavadas en un arbusto, sobre un techo); hay reacciones en cadena tipo dominó.

### Director de caos sonoro (anticansancio)

| Regla | Por qué |
| --- | --- |
| El grito legendario es raro (1 de cada \~15–20 vuelos) | Al ser escaso, se celebra |
| Decenas de variaciones de grito por tipo de personaje | Nunca suena dos veces igual seguido |
| Enfriamiento por sonido | Evita la cacofonía |
| Máximo 3–4 gritos simultáneos | El caos se lee, no satura |
| Prioridad por cercanía a la cámara | Suena lo que estás mirando |
| Murmullo desde la maqueta, gritos individuales a pie | El zoom también cambia el sonido |

### Timing cómico

- Medio segundo de cámara lenta cuando una figura sale volando.
- Zoom rápido hacia el accidente más gracioso si estás en la maqueta.
- Pausa cómica: el dino mira a cámara después de destruir algo.

### El caos como recompensa

- Cámara automática de momentos épicos y repetición "Momento del día".
- Foto de alguien en pleno vuelo = estrellas extra.
- Logros cómicos ("Aterrizaje perfecto en el bote de basura").
- Gritos desbloqueables y asignables a cada figurita.

**Licencias:** los gritos clásicos vienen de bibliotecas de sonido profesionales; hay que licenciarlos o grabar un grito propio de la casa como homenaje y firma sonora del juego.

## Animación

Las figuritas se animan en stop-motion (pocos cuadros, poses marcadas) en la vista maqueta y con animación fluida cuando te metes en una; ese cambio es la sensación de que el juguete cobra vida.

### Vocabulario de las figuritas

| Categoría | Animaciones |
| --- | --- |
| Movimiento | Quieto (respira, mira, se rasca), caminar, correr, sprint, saltar huecos de 1 bloque, trepar escaleras y paredes de 2 bloques, saltar vallas, agacharse, gatear, nadar, subir y bajar del jeep |
| Trabajo | Cavar, plantar, regar, cargar canasta, cargar un huevo gigante con los brazos temblando, barrer, soldar con chispas, curar, llenar comederos, dar de comer en la mano |
| Captura | Apuntar (de rodilla o de pie), disparar dardo, lanzar red, lanzar bengala, recargar, tomar cobertura, asomarse, señas de mano, retirada mirando al dino, chocar los cinco |
| Reacciones | Sobresalto, pánico con los brazos en alto, señalar ("¡allá!"), quedarse congelado, tropezar al huir, volar por los aires, levantarse mareado |

### Dinosaurios

Comer según su altura, beber, rugir, olfatear y empujar vallas, cargar, romper vallas, dormir, tambalearse por el dardo, patalear en la red, correr feliz hacia su cuidador. Las poses de aviso están en Dinosaurios y ecosistema.

### Turistas

Caminar mirando a todos lados, sacar fotos, señalar emocionados, comer helado y, en una fuga, estampida cómica con sombreros y helados volando.

### Reglas de legibilidad a escala 1/64

- Siluetas exageradas: el accesorio define la silueta y se reconoce desde arriba.
- Poses extremas y claras, sin sutilezas que se pierdan a distancia.
- Color de escuadra en el casco o el chaleco.
- Animaciones cortas: el "clic" al cambiar de pose refuerza la sensación de juguete.

## Interfaz y legibilidad

La interfaz muestra estados con iconos, colores y globitos, nunca con barras de porcentaje; el mundo mismo es la interfaz.

- **HUD mínimo (vista maqueta):** monedas, estrellas, reloj del día y una sola alarma de evento. Barra inferior con Construir, Terraformar, Personal, Vehículos y Laboratorio (según la lámina 10, sin los medidores de sospecha).
- **Estados en el mundo:** globitos sobre dinos y figuritas, color de base de cada figura, bloques agrietados y vallas que chispean.
- **Agarrar y soltar** como único verbo de mando; el tiempo va muy lento mientras sostienes una figura.
- **Pausa táctica** disponible siempre en la maqueta.
- **Subir es instantáneo:** un botón devuelve al jugador a la maqueta desde cualquier vista.
- **Visor de cámara (1ª persona):** encuadre, zoom y estrellas de la foto, como en la lámina 8.
- **Resumen del día:** estrellas, fotos del día, momento del día, empleado del día y una línea causal si hubo desastre.
- **Marca propia:** el HUD y los logos de la lámina 10 usan marcas de terceros (el logo del parque de la franquicia de cine y el nombre del puesto de pollo de otro juego); hay que reemplazarlos por una marca original del parque y de la cadena de comida.

## Cambios, riesgos y preguntas abiertas

El concepto original (parque oscuro con doble vida criminal) se simplificó para 10+; la destrucción voxel y el salto RTS → primera persona se conservaron como núcleo.

### Cambios respecto al concepto original

| Original | Versión actual |
| --- | --- |
| Lavado de dinero y mercado negro | Eliminado |
| Laboratorio de clonación ilegal | Laboratorio de híbridos (secreto o no: pregunta abierta) |
| Medidor de sospecha e inspectores | Inspectora cómica que quita estrellas |
| Mercenarios armados | Ladrones de huevos de una empresa rival, de dibujo animado |
| Muertes, cadáveres, demandas | Eliminado: los turistas huyen gritando y se van |
| Barras y porcentajes | Iconos y estados de ánimo |
| Cadenas tróficas complejas | Tres reglas visibles |
| Redes de agua, energía y logística | Solo energía |
| Economía doble | Monedas + estrellas + recolección |
| Destrucción voxel total | Se mantiene, con reparación rápida ("restaurar plano") |
| Safari fotográfico | Se potencia: es el corazón del modo a pie |

### Riesgos de diseño

| Riesgo | Mitigación |
| --- | --- |
| Sobrecarga entre maqueta, conducción y a pie | Una alerta a la vez, automatización al \~70 %, bajar nunca es obligatorio, subir es instantáneo |
| Caos injusto | Poses de aviso, telegrafía física, pronóstico, línea causal en el resumen |
| Humor repetitivo | Director de caos sonoro con rareza, variaciones y enfriamiento |
| Reconstruir resulta tedioso | Restaurar al plano con un botón o con el mecánico en segundos |
| Alcance (gestión + conducción + acción) | Verbos de campo cortos y arcade; ningún sistema profundo de combate o conducción |
| Microgestión de figuritas | Rutinas, posturas de escuadra y máximo 6–16 figuras |

### Preguntas abiertas

- [ ] ¿El laboratorio es un secreto que se esconde de la inspectora o un taller sin secreto?
- [ ] Nombre y marca propios del parque y del puesto de comida.
- [ ] ¿Modo campaña con mapas por temporada, modo libre (sandbox) o ambos?
- [ ] ¿Se ve la "mano" del jugador al agarrar figuritas o solo un cursor?
- [ ] ¿Gritos clásicos licenciados o un grito propio de la casa?
