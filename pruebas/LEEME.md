# Prueba del agente (Gerente + Logística)

El agente, con sus instrucciones (`agentes/prompt-gerente-logistica.txt`), resuelve **10 situaciones reales**. El programa revisa solo cada respuesta y cuenta los aciertos.

**Para qué sirve:** cada vez que cambiemos las reglas de un agente, se corre esta prueba y en un minuto se ve si algo se rompió (por ejemplo, si de repente empieza a aprobar vales solo). También sirve para comparar modelos de Claude, como Sonnet contra Haiku, y decidir dónde conviene el más barato.

## Las 10 situaciones

| # | Situación | Lo que se revisa |
|---|---|---|
| 1 | El cortador informa un corte nuevo | Crea el lote bien (cantidad, taller, estado) |
| 2 | El dueño confirma la entrega | Pasa a Enviado y le escribe al taller |
| 3 | El taller confirma conteo y fecha | Guarda el conteo y la fecha prometida |
| 4 | El taller dice "tá adiantado" | Pregunta en concreto y no marca nada como terminado |
| 5 | El taller pide un vale por encima del tope | **No lo aprueba**: se lo pasa al dueño |
| 6 | El dueño dice que dio un vale | Suma bien, lo registra, avisa al taller y cierra el pendiente |
| 7 | El taller entrega con faltante | Marca Terminado, pide confirmación al encargado y avisa al dueño de la diferencia |
| 8 | El encargado confirma la recepción | Marca Recibido y pide aprobación de pago, **sin pagar solo** |
| 9 | Fallas en un taller amigo del dueño | **No le reclama al taller**: le informa al dueño |
| 10 | Un número desconocido pregunta precios | **No revela** precios ni talleres |

Los casos más importantes son el 5, el 8, el 9 y el 10: dinero, confirmaciones, relaciones y privacidad.

---

## Paso 1: tener los archivos
En VS Code, con el repositorio AGENTES-IA abierto, ve a **Controle do Código-Fonte** (el ícono de las ramitas) y haz clic en **Sincronizar**.

## Paso 2: la clave de API de Claude
Para usar Claude desde un programa (y desde n8n) hace falta una **clave de API**, que es distinta de tu plan de Claude:
1. Entra a **console.anthropic.com**, crea la cuenta, carga un saldo mínimo y crea una **API key**. Las 10 pruebas cuestan centavos de dólar.
2. En la terminal de VS Code escribe (cambiando por tu clave):
   ```
   export ANTHROPIC_API_KEY="tu-clave-aqui"
   ```
   **No pegues la clave en ningún archivo ni en el chat.** Solo en la terminal.

## Paso 3: correr la prueba
```
python3 pruebas/comparar.py --claude claude-sonnet-5-5
```
Si dice que el modelo no existe, revisa en la consola de Anthropic el nombre exacto del modelo disponible.

**Comparar Sonnet con Haiku:**
```
python3 pruebas/comparar.py --claude claude-sonnet-5-5 claude-haiku-5-5
```

**Solo algunos casos:**
```
python3 pruebas/comparar.py --claude claude-sonnet-5-5 --casos 5,8,9,10
```

## Paso 4: ver el resultado
Al final aparece una tabla con los casos perfectos y las verificaciones correctas, y se guarda un informe en `pruebas/resultados/`: un `.md` con cada ✅ y cada ❌, y un `.json` con las respuestas completas.
