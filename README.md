# AGENTES-IA

Sistema de agentes de IA para automatizar negocios de moda y e-commerce: **SAC, Logística, Marketing, Finanzas y Gerente**. El dueño solo habla con el Gerente, y el Gerente coordina a los demás.

## Estructura

| Carpeta | Contenido |
|---|---|
| `agentes/` | Definición de cada agente (qué hace, de dónde saca la información, límites, permisos) e instrucciones (prompts) de los agentes en n8n |
| `n8n/` | Flujos de n8n listos para importar |
| `base-de-datos/` | Base de datos en SQL (PostgreSQL / Supabase) y plantilla de Google Sheets |
| `pruebas/` | Prueba del agente con Claude: 10 casos reales y el programa que los revisa (ver `pruebas/LEEME.md`) |

## Estado

| Agente | Definición | Implementación |
|---|---|---|
| SAC | `agentes/agente-sac.md` | Pendiente |
| Logística | `agentes/agente-logistica.md` | n8n v1 (flujos 1 y 2) |
| Finanzas | `agentes/agente-finanzas.md` (borrador) | Pendiente |
| Marketing | `agentes/agente-marketing.md` (borrador) | Pendiente |
| Gerente | `agentes/agente-gerente.md` (borrador) | n8n v1 (flujos 1 y 3) |

---|---|---|
| Gerente | En los flujos | n8n v1 (flujos 1 y 3) |
| Logística | `agentes/agente-logistica.md` | n8n v1 (flujos 1 y 2) |
| SAC | `agentes/agente-sac.md` | Pendiente |
| Finanzas | Pendiente | Pendiente |
| Marketing | Pendiente | Pendiente |

---

# Instalación — Versión 1 (Gerente + Logística)

## Qué incluye

| Archivo | Para qué sirve |
|---|---|
| `base-de-datos/Base-Agentes-Plantilla.xlsx` | Base de datos. Se sube a Google Sheets. Pestañas: Config, Contactos, Talleres, Lotes, Registro, Pendientes, Ayuda. |
| `n8n/1-Entrada-WhatsApp-Gerente-Logistica.json` | Recibe **todos** los mensajes de WhatsApp (dueño, encargado, cortador, talleres). El agente (Claude) entiende el mensaje, actualiza los lotes, responde, avisa a quien corresponda y crea pendientes para el dueño. |
| `n8n/2-Seguimiento-Talleres.json` | Todos los días a las 9:00 y a las 15:00 pregunta a los talleres cómo va cada lote, manda el recordatorio un día antes de la entrega, insiste si no responden y avisa al dueño cuando no contestan. |
| `n8n/3-Gerente-Resumen-Diario.json` | Todos los días a las 8:30 junta lo pendiente y le manda al dueño **un solo** WhatsApp con preguntas cortas numeradas, más el resumen del día por correo. |

**Modo prueba (viene activado):** con `modo_prueba = si` en la pestaña Config, ningún mensaje llega a los talleres. Todo lo que iría a un taller le llega primero al dueño como **BORRADOR**. Cuando el dueño confíe en el agente, se cambia a `no` y los mensajes salen directo.

---

## Lo que necesitas antes de empezar

1. **n8n**: en la nube (n8n Cloud) o instalado en un servidor propio. Tiene que tener una dirección pública (https) para que WhatsApp pueda avisarle de los mensajes nuevos.
2. **Un número nuevo para los agentes**, conectado a la **API oficial de WhatsApp Business (Cloud API)** de Meta. Se crea en developers.facebook.com, con una app de tipo "Business" y el producto WhatsApp. De ahí salen:
   - el **Phone Number ID** (el ID del número),
   - el **Access Token**,
   - el **WhatsApp Business Account ID**,
   - el **App ID** y el **App Secret** (los usa el disparador de mensajes).
3. **Clave de API de Claude** (console.anthropic.com).
4. **Una cuenta de Google** para Google Sheets y Gmail.

---

## Paso 1 — Preparar la hoja de Google

1. Sube `Base-Agentes-Plantilla.xlsx` a Google Drive.
2. Ábrela con Google Sheets y elige **Archivo → Guardar como Hoja de cálculo de Google**.
3. Copia la **dirección (URL)** de la hoja nueva.
4. Completa:
   - **Config:** nombre de la empresa, WhatsApp y correo del dueño, y lo que eligió el dueño en la entrevista de configuración.
   - **Contactos:** cada persona con su WhatsApp (solo números, con 55 y DDD) y su rol: `dueno`, `encargado`, `cortador` o `taller`.
   - **Talleres:** la ficha de cada taller.
5. Borra el lote de ejemplo de la pestaña **Lotes**.

**No cambies los nombres de las pestañas ni de las columnas:** los flujos los usan.

## Paso 2 — Poner tus datos en los flujos

Abre cada archivo `.json` con un editor de texto (Bloc de notas sirve) y usa **Reemplazar todo**:

- `PEGAR_URL_GOOGLE_SHEET` → la URL de tu hoja (en los 3 archivos)
- `PEGAR_PHONE_NUMBER_ID` → el Phone Number ID de tu número de WhatsApp (en los 3 archivos)

Guarda los archivos.

## Paso 3 — Importar en n8n

En n8n: **Workflows → Import from File**, y elige los 3 archivos, uno por uno.

## Paso 4 — Credenciales

En cada flujo, abre los nodos que muestran un aviso rojo y crea o elige la credencial:

| Nodo | Credencial en n8n |
|---|---|
| Leer… / Guardar… / Actualizar… / Cerrar… (Google Sheets) | Google Sheets OAuth2 |
| Correo resumen | Gmail OAuth2 |
| Claude | Anthropic API (tu clave de Claude) |
| Enviar WhatsApp / WhatsApp al dueño | WhatsApp API (Access Token + Business Account ID) |
| WhatsApp Trigger | WhatsApp OAuth API (App ID + App Secret de Meta) |

En el nodo **Claude**, si el modelo que aparece no está disponible en tu cuenta, elige de la lista el modelo Sonnet más reciente.

## Paso 5 — Activar

1. Activa **primero** el flujo 1 (Entrada WhatsApp). n8n registra solo la dirección del webhook en tu app de Meta.
2. Activa los flujos 2 y 3.
3. Si quieres otros horarios, cambia la expresión del nodo de horario:
   - flujo 2: `0 9,15 * * 1-6` = 9:00 y 15:00, de lunes a sábado;
   - flujo 3: `30 8 * * 1-6` = 8:30, de lunes a sábado.

La zona horaria ya viene en America/Sao_Paulo.

---

## Prueba guiada (con modo prueba activado)

Haz cada paso desde el WhatsApp indicado y revisa que pase lo esperado.

| # | Quién escribe al número de los agentes | Mensaje de ejemplo | Lo que debería pasar |
|---|---|---|---|
| 1 | Cortador | "Corte pronto: Camisa Rosa M, 100 pzs, destino Oficina María" | Aparece un lote nuevo con estado **Cortado** en la pestaña Lotes. |
| 2 | Dueño | "Entregué el LOT-0001 en Oficina María" | El lote pasa a **Enviado**. Al dueño le llega un **BORRADOR** del mensaje para el taller. |
| 3 | Taller | "Recebi, chegaram 100 peças, fica pronto dia 30" | El lote pasa a **En costura**, con el conteo y la fecha. |
| 4 | Taller | "Pode me dar um vale de 200?" | El agente no lo autoriza: crea un pendiente para el dueño. |
| 5 | Taller | "Terminei o LOT-0001, 98 peças" | Pasa a **Terminado**. El encargado recibe "¿Las recibiste?". |
| 6 | Encargado | "Sí" | Pasa a **Recibido**, y se crea el pendiente de pago según la política del taller. |
| 7 | — | Esperar al día siguiente a las 8:30 | Al dueño le llega **un** WhatsApp con preguntas numeradas, y el resumen por correo. |

Todo lo que pasa queda anotado en la pestaña **Registro**.

---

## Límites de esta versión (importante)

- **Ventana de 24 horas de WhatsApp:** Meta solo permite mensajes libres a alguien que escribió en las últimas 24 horas. Para los seguimientos (flujo 2) y el resumen del dueño (flujo 3), cuando la persona no escribió en ese tiempo, hace falta un **mensaje de plantilla aprobado por Meta**. En la prueba, lo más simple es que el dueño y los talleres escriban al número de los agentes. Las plantillas van en la versión 2.
- **Audios y fotos:** el agente no escucha audios ni ve fotos. Si un taller manda un audio, el agente le pide con amabilidad que lo escriba.
- **El agente no paga, no retiene y no autoriza nada:** solo calcula, pregunta al dueño y registra.
- **Todavía no incluye** los agentes de SAC, Finanzas y Marketing.

## Costos a tener en cuenta
- **n8n:** el plan de n8n Cloud, o el servidor si lo instalas tú.
- **WhatsApp (Meta):** cobra por conversación, según el tipo de mensaje.
- **Claude (Anthropic):** cobra por uso. Cada mensaje que entra usa una llamada al modelo.

## Seguridad
- No compartas las credenciales (tokens, claves) por chat ni las pegues en la hoja.
- Comparte la hoja de Google solo con el dueño y con quien la administre.
