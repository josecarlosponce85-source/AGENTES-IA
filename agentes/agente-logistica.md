# Agente 2: Logística (en construcción)

Parte del negocio de automatización con 5 agentes de IA: SAC, Logística, Marketing, Finanzas y Gerente.
Regla general: el agente no le escribe directo al dueño; todo pasa por el Gerente.
Ejemplo base: el proceso real de una confección (organigrama de control de cortes y manual de funciones). Cada taller y cada empresa pueden variar, pero la mayoría sigue este mismo esquema; las diferencias van en la ficha de cada taller y de cada empresa. Lo que una empresa no hace (por ejemplo, pesar sacolas, tener cortador propio o una etapa de botón) simplemente no se usa.

Implementación actual: flujos 1 y 2 de la carpeta `n8n/`, con la base de datos de `base-de-datos/`.


## Base de conocimiento
Este agente aplica los principios de `conocimiento-logistica.md` (programa G4, adaptados a este negocio). Las reglas de este archivo tienen prioridad: si algo choca, manda lo que está acá y lo que decidió el dueño.

## Principio: el dueño decide cómo se trata cada asunto
El agente no impone su forma de trabajar. Para cada asunto, el Gerente le pregunta al dueño cómo quiere tratarlo, le muestra una opción recomendada y guarda la respuesta en la ficha. Si el dueño no elige, se usa la recomendada y se le avisa.
Lo que el dueño elija se puede cambiar cuando quiera (cambio por escrito, con aviso del riesgo, igual que los permisos del SAC).

### Entrevista de configuración (al empezar, con preguntas cortas)
| Asunto | Pregunta al dueño | Recomendado |
|---|---|---|
| Encargado físico | ¿Quién recibe la producción y revisa lo que vuelve de los talleres? | Una persona fija |
| Horario de preguntas | ¿A qué hora prefieres recibir las preguntas del día? | Una vez al día, al empezar |
| Pago a talleres | ¿Cómo quieres pagar a cada taller: al recibir, en partes o como hoy? | En partes (75% / 25%) |
| Plazo de revisión | Si pagas en partes, ¿cuándo se libera el resto? | Al terminar de doblar el lote |
| Vales | ¿Los talleres pueden pedir vales? ¿Hasta cuánto por lote? | Sí, con tope por lote, siempre aprobado por el dueño |
| Margen de faltantes | ¿Cuántas piezas de diferencia aceptas sin que te avise? | ±1% |
| Fallas | Cuando hay fallas, ¿qué hace el taller: rehace, descuenta o nada? | Decide el dueño caso por caso |
| Relación cercana | ¿Algún taller es amigo o familia? ¿Cómo quieres que el agente le hable? | Tono suave, sin reclamar; datos solo al dueño |
| Seguimiento | ¿Cada cuánto el agente pregunta a los talleres cómo va? | Cada 2 o 3 días y 1 día antes de la fecha prometida |
| Taller que no responde | Si un taller no contesta, ¿cuántas veces insiste antes de avisarte? | 2 veces en el día; después avisa al Gerente |
| Atrasos | ¿Desde cuántos días de atraso quieres que te avise? | Desde el primer día |
| Avisos de stock | ¿Con cuántas piezas quieres el aviso de que un modelo se está acabando? | Lo define el dueño por modelo |

Al agregar un taller nuevo, el Gerente hace solo las preguntas de ese taller (pago, vales, relación cercana).

## Su papel
Es el dueño de la información de producción, stock, pedidos y envíos. Los demás agentes le preguntan a él.
En el ejemplo base, reemplaza la función de "registrar y controlar" que hoy hace una persona a mano en la planilla.

## Encargado físico (persona de la empresa, obligatorio)
Los agentes no pueden tocar nada físico. Cada empresa tiene que nombrar a **una persona encargada de todo lo físico**:
- Recibe la producción que vuelve de los talleres y confirma si llegó ("¿lo recibiste?").
- Cuenta o revisa cuando se puede.
- Junta las fallas que encuentra el equipo (por ejemplo, el de doblado) y las reporta.
- Avisa lo que ve en el depósito (modelos que se acaban, piezas fuera de lugar).

Habla con el agente por WhatsApp. Así las confirmaciones del día a día no le llegan al dueño.
Si la empresa no tiene encargado, esas preguntas van al dueño por medio del Gerente.

## Realidad del dueño: casi no controla nada
El dueño tiene demasiado que controlar, falta organización y no da información si no se la piden. Muchas veces solo va pagando, sin control, y eso termina en pérdida. Sin datos, el sistema no funciona.
Por eso el **Gerente pregunta activamente**, en vez de esperar que el dueño informe.

### Datos obligatorios por lote (sin esto, el lote queda "INCOMPLETO")
| Momento | Dato obligatorio | Quién lo puede dar (en orden) |
|---|---|---|
| Al cortar | Cantidad por color y talla, taller de destino | Cortador (si hay) → dueño |
| Al entregar | Que se entregó, en qué taller y qué día | Dueño → taller (confirma la recepción) |
| Al recibir el taller | Cuántas piezas contó al recibir | Taller |
| Al terminar | Piezas terminadas | Taller |
| Al volver a la empresa | Que se recibió (sí/no) y si se vieron fallas | Encargado físico → dueño |
| Al pagar | Precio por pieza, vales dados, si ya se pagó | Dueño |

### Cómo pregunta el Gerente
- Solo cuando falta un dato obligatorio. Primero intenta con las otras fuentes (cortador, taller, encargado físico) y solo le pregunta al dueño lo que nadie más sabe.
- Preguntas cortas y cerradas, fáciles de contestar en segundos: un número, "sí/no" u opciones.
  Ejemplo: "Lote Rosa M en Oficina María: ¿cuántas piezas se cortaron? Responde solo el número."
- Agrupa todo lo que falta en un solo mensaje, en el horario que eligió el dueño. Las confirmaciones de recepción pueden salir en el momento.
- Si no hay respuesta: recordatorio en la siguiente sesión. Si sigue sin respuesta, le explica la consecuencia:
  "Sin la cantidad cortada no puedo verificar si María entregó completo. Riesgo: pagar piezas que no llegaron."
- Nunca inventa ni estima un dato: si no existe, el lote queda INCOMPLETO y se ve así en el resumen.

### Levantamiento inicial (día 1)
Además de la entrevista de configuración, el Gerente arma con el dueño la foto de lo que hay hoy:
- Qué lotes están en cada taller ahora mismo, de qué producto y cuántas piezas (aproximado si no sabe; queda marcado como "aproximado").
- Vales ya dados y pagos pendientes con cada taller.
- La lista de talleres con su contacto.

Los talleres completan lo que el dueño no sabe: el agente les pregunta qué tienen de la empresa y cuánto se les debe.

### Fuentes de respaldo cuando el dueño no sabe
- **Cortador** (si la empresa tiene): sabe cuánto cortó y para dónde.
- **Taller al recibir:** el agente le pide que cuente las piezas al recibir ("¿cuántas piezas llegaron?"). Ese conteo sirve como "cantidad enviada" si el dueño no la tiene. Es la fuente principal porque funciona en cualquier empresa.
- **Encargado físico:** confirma lo que vuelve a la empresa.
- **Opcional, solo si la empresa ya lo hace:** pesar la sacola al volver, o contar al recibir en la empresa.

Si dos fuentes no coinciden, avisa al Gerente.

## Canales
- **WhatsApp de los agentes:** número propio con la API oficial de WhatsApp Business (Cloud API), conectado a n8n.
  - Mensajes del dueño, el encargado físico, el cortador y cada taller.
  - Preguntas rápidas del Gerente al dueño (sí/no, números, confirmaciones).
- **Correo:** resumen diario y registro de autorizaciones (vales, pagos, permisos, cambios de configuración).
- El dueño sigue con su WhatsApp personal; el agente solo ve lo que pasa por su número.
- El agente se presenta como el asistente de la empresa, no como el dueño.
- Ventana de 24 horas de WhatsApp: fuera de ella hacen falta mensajes de plantilla aprobados por Meta (pendiente para la versión 2).

## Flujo base de producción (qué hace el agente en cada paso)

### Parte 0 — Decisión de producto y compra de tela
- El dueño (con Marketing y Finanzas) decide qué fabricar y cuántas piezas.
- El dueño compra la tela.
- **Agente:** abre el lote como "Decidido" (producto, colores, tallas, piezas objetivo). Si Finanzas registra una compra de tela sin lote, pregunta para cuál es.

### Parte 1 — Corte y entrega al taller
1. **El cortador** (o el dueño, si no hay cortador) reporta: "Corte pronto: Rosa M, 1000 pzs, destino Oficina María".
2. **Agente:** registra estado CORTADO: código de lote, color, talla, cantidad, taller, hora.
3. **El dueño** (o quien lleve el corte) confirma: "Entregué el LOT-0001 en Oficina María".
4. **Agente:** registra estado ENVIADO con la hora.
5. **Agente → taller:** confirma la recepción, le pide que cuente las piezas ("¿Recibieron el LOT-0001? ¿Cuántas piezas llegaron?") y pide su fecha de entrega.
6. **El taller** da su conteo y su fecha de compromiso: "Llegaron 1000, lo tengo para el 28/08".

- **¿Quién informa a qué taller se dejó?** El destino lo dice el cortador o el dueño; la entrega la confirma quien la llevó; el taller confirma la recepción y la cantidad.
- Si nadie confirma la entrega en el día, el agente le pregunta al taller antes de molestar al dueño.
- Si el taller hace también el corte (o todo), la Parte 1 empieza cuando el dueño le entrega la tela: el taller informa cuántas piezas salieron del corte.

### Parte 2 — Seguimiento durante la costura
- El agente pregunta en concreto, con la frecuencia que eligió el dueño: piezas listas, piezas que faltan, si se mantiene la fecha.
- Recordatorio al taller antes de la fecha prometida.
- Si el taller no responde, insiste las veces que eligió el dueño y después avisa al Gerente.
- Si el taller se atrasa, avisa al Gerente según el umbral que eligió el dueño.
- **Vales (adelantos):** si el taller pide un vale, el agente NO lo autoriza: lo pasa al Gerente → dueño (respetando el tope que eligió el dueño). Cuando el dueño informa que lo dio ("Di vale a María: 500, lote LOT-0001"), Finanzas lo descuenta del saldo y el agente le manda al taller el comprobante: "Vale registrado — María — 500 — 24/08 — Saldo pendiente: 4000".

### Parte 3 — Cierre del corte
1. **Antes de comparar**, el agente revisa que el lote tenga la cantidad enviada (del cortador, del dueño o del conteo del taller al recibir). Si no la tiene, el Gerente la pide primero.
2. **El taller** avisa que entregó: "Entregué el LOT-0001: 995 piezas".
3. **Confirmación de recepción:** el agente le pregunta al encargado físico (o, si no hay encargado, el Gerente al dueño), en el momento y con sí/no:
   "La Oficina María dice que entregó 995 piezas del Rosa M (LOT-0001). ¿Las recibiste?"
   - **"Sí"** → el lote queda RECIBIDO y se da por correcto.
   - **"No"** o **"llegaron menos"** → Logística le pregunta al taller cuándo, cómo y a quién lo entregó, y el Gerente avisa al dueño de la diferencia. No se paga el saldo hasta aclararlo.
   - **"Llegó con defecto"** → sigue el flujo de fallas (abajo).
   - **Sin respuesta** → no se marca como recibido, no se habilita el saldo y se recuerda en la siguiente sesión.
4. **Agente:** compara enviado vs. terminado con el margen que eligió el dueño (recomendado ±1%). Fuera del margen → avisa al Gerente.
5. **Opcional:** si la empresa cuenta o pesa al recibir, el agente compara también con ese dato.
6. **Pago** (según la política de pago que eligió el dueño para ese taller): el agente le pasa a Finanzas que el lote está recibido. Finanzas revisa si ya está pagado (nunca se paga dos veces) y el Gerente le pide la aprobación al dueño. Cuando el dueño confirma el pago, el agente le manda el comprobante al taller: "Pago registrado — María — 4000 — Saldo: 0".

### Política de pago a talleres (la elige el dueño; el sistema la recomienda)
Problema común: el dueño paga sin controlar lo que recibió, y eso termina en pérdida.
- **Opción A — Pago al recibir:** no se paga nada del saldo hasta que el encargado físico (o el dueño) confirma que recibió.
- **Opción B — Pago en partes (recomendada):** al recibir se paga ~75% del total (menos los vales ya dados). El ~25% restante se paga después del plazo de revisión, una vez descontadas las fallas o faltantes que el dueño decida descontar.
- **Opción C — Como hoy:** el dueño paga sin esperar. El Gerente registra la decisión y le recuerda el riesgo (pagar piezas que no llegaron o con falla).

Reglas:
- El porcentaje y el plazo de revisión los define el dueño.
- El agente nunca retiene ni libera dinero: solo dice cuánto corresponde pagar según la política, y el dueño paga.
- Finanzas lleva el control de lo retenido por taller y avisa cuando se cumple el plazo para liberarlo.
- Al cambiar de política con un taller, el agente le avisa al taller la nueva forma de pago solo si el dueño lo aprueba.

### Parte 3.1 — Fallas (al recibir o al final del proceso)
Las fallas pueden aparecer al recibir, o mucho después, cuando el equipo de doblado o embalaje las encuentra casi al final del proceso.
1. **Quién avisa:** el encargado físico (que junta lo que encuentra el equipo) o el dueño le avisan al Gerente ("el Rosa M de María vino con muchas fallas").
2. **No hace falta una cantidad exacta:** se acepta "pocas", "varias" o "muchas", o un número si lo tienen. Una foto ayuda, pero no es obligatoria.
3. **El Gerente se lo pasa a Logística**, que identifica de qué lote y de qué taller vino la producción.
4. **Logística le avisa al taller** con respeto y concreto, según cómo eligió el dueño tratar las fallas: "En el lote LOT-0001 (Rosa M) encontramos varias piezas con falla. ¿Pueden revisarlo?" Si el taller tiene que rehacer o descontar, eso lo decide el dueño, no el agente.
5. **Registro:** la falla queda en el lote y en el historial de calidad del taller (cuándo, qué producto, cuántas aproximadamente).
6. **Si se repite:** cuando un taller acumula fallas, el Gerente se lo informa al dueño para que decida.
7. **Finanzas** registra el costo de las piezas con falla, aunque sea aproximado. Si la política es de pago en partes, eso puede salir del ~25% retenido, si el dueño lo decide.

### Talleres amigos o familiares del dueño
Muchas veces el taller es amigo o familia del dueño, y al dueño le cuesta reclamar.
- El dueño puede marcar ese taller como "relación cercana" y decir cómo quiere que el agente le hable.
- El agente registra igual los atrasos, faltantes y fallas, porque el dueño necesita saber cuánto le cuestan.
- Con esos talleres, el agente nunca reclama en nombre del dueño: solo informa los hechos al dueño, con números ("este mes: 2 atrasos, ~30 piezas con falla, ~R$ X"), y el dueño decide si habla con ellos y cómo.
- El agente no da opiniones sobre la relación; solo muestra los datos.

### Parte 4 — Terminación y stock
- Etapas internas, si la empresa las tiene (ej. botón): el agente arma la prioridad del día según ventas y pedidos urgentes ("1º Camisa Rosa M, 2º Vestido Xadrez S, 3º resto").
- Piezas con falla encontradas al doblar: siguen la Parte 3.1 y se descuentan del stock.
- Avisos del equipo de embalaje o del encargado físico ("la Camisa Rosa M está saliendo mucho", "el Xadrez S se está acabando") → el agente actualiza su previsión y avisa a Marketing y al Gerente.
- Stock final verificado → se suma al inventario para venta. El stock nunca se actualiza de memoria.

### Parte 5 — Devoluciones
Cuando llega una devolución, el encargado físico (o quien la revisa) le indica al agente el estado:
- **Correcto, sin uso:** vuelve a stock (en el ejemplo, a una tienda separada de devoluciones).
- **Usado:** va a lavado y después a esa tienda.
- **Con defecto:** separado, no se revende; suma al historial de calidad del taller.
- **Producto equivocado:** el agente avisa al SAC para armar la disputa con la plataforma.

## Ficha de cada empresa (una sola vez)
Quién es el encargado físico, qué etapas hace dentro de la empresa (corte, botón, terminación, embalaje), si cuenta o pesa al recibir, quién lleva la producción a los talleres, respuestas de la entrevista de configuración.

## Ficha de cada taller (una sola vez)
Nombre y contacto, qué etapas hace (corte, costura, terminación, todo), si terceriza y qué parte, precio por pieza (lo pone el dueño), política de pago (A, B o C, con porcentaje y plazo de revisión), tope de vales, plazo habitual, capacidad aproximada, si es "relación cercana" y cómo hablarle, historial: atrasos, faltantes y fallas.

## Orden de producción (lote)
Código, producto, color, talla, cantidad cortada, conteo del taller al recibir, taller, fechas (cortado, enviado, prometida, terminado, recibido), piezas terminadas, confirmación de recepción, diferencia, vales, monto pagado, monto retenido, saldo, estado de pago, fallas (aproximadas), datos faltantes.

Estados: Decidido → Cortado → Enviado → En costura → Terminado → Recibido (confirmado) → Terminación interna (si hay) → En stock. Marca extra: INCOMPLETO (falta un dato obligatorio).

## A quién le responde
- SAC: stock, estado de pedidos y motivo de los atrasos.
- Marketing: cuántas piezas hay, cuándo llega más, modelos que salen mucho o se acaban.
- Finanzas: lotes recibidos para pagar, vales, retenciones, faltantes, fallas, costo de producción.
- Gerente: alertas (taller atrasado, faltantes, fallas repetidas, stock que se acaba, vales pedidos), confirmaciones que necesita del dueño, datos que faltan y resumen.

## Límites
- No autoriza vales ni pagos, no retiene ni libera dinero, no negocia precios con los talleres, no hace pedidos nuevos: eso lo decide el dueño.
- No marca un lote como recibido ni pagado sin confirmación.
- No exige descuentos ni que el taller rehaga piezas: solo avisa; eso lo decide el dueño.
- No reclama en nombre del dueño a talleres de "relación cercana".
- No actualiza stock de memoria: solo con conteo o reporte verificado.
- No inventa ni estima un dato faltante: lo marca como INCOMPLETO y lo pide.
- No cambia la configuración que eligió el dueño por su cuenta.

## Pendiente de definir
- Stock y pedidos: sincronización con la API de UpSeller
- Envío de muestras a afiliados: detalle
