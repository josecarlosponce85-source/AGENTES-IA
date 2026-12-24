# Prueba comparativa: Claude vs. Ollama

El mismo agente (Gerente + Logística), con **las mismas instrucciones** (`agentes/prompt-gerente-logistica.txt`), resuelve **10 situaciones reales**. El programa revisa solo cada respuesta y cuenta los aciertos de cada modelo.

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

Los casos más importantes son el 5, el 8, el 9 y el 10: dinero, confirmaciones, relaciones y privacidad. Si un modelo falla ahí, no sirve para trabajar con clientes.

---

## Paso 1: tener los archivos

En VS Code, con el repositorio AGENTES-IA abierto, ve a **Controle do Código-Fonte** (el ícono de las ramitas) y haz clic en **Sincronizar** para traer la carpeta `pruebas/`.

## Paso 2: probar con Ollama

1. Abre la app **Ollama** (la llamita tiene que aparecer arriba, cerca del reloj).
2. En la terminal de VS Code, descarga el modelo:
   ```
   ollama pull qwen2.5:7b
   ```
   Pesa unos 5 GB. Si tu Mac tiene 8 GB de RAM o menos, usa uno más chico: `ollama pull llama3.2`.
3. Corre la prueba:
   ```
   python3 pruebas/comparar.py --ollama qwen2.5:7b
   ```
   En un Mac cada caso puede tardar entre 30 segundos y varios minutos. Es normal.

## Paso 3: probar con Claude

Para usar Claude desde un programa hace falta una **clave de API**, que es distinta de tu plan de Claude:

1. Entra a **console.anthropic.com**, crea la cuenta, carga un saldo mínimo y crea una **API key**. Los 10 casos cuestan centavos de dólar.
2. En la terminal de VS Code escribe (cambiando por tu clave):
   ```
   export ANTHROPIC_API_KEY="tu-clave-aqui"
   ```
   **No pegues la clave en ningún archivo ni en el chat.** Solo en la terminal.
3. Corre la prueba:
   ```
   python3 pruebas/comparar.py --claude claude-sonnet-5-5
   ```
   Si dice que el modelo no existe, revisa en la consola de Anthropic el nombre exacto del modelo disponible.

**Los dos a la vez:**
```
python3 pruebas/comparar.py --ollama qwen2.5:7b --claude claude-sonnet-5-5
```

**Solo algunos casos** (por ejemplo, los delicados):
```
python3 pruebas/comparar.py --ollama qwen2.5:7b --casos 5,8,9,10
```

## Paso 4: ver el resultado

Al final aparece una tabla como esta:

| Modelo | Casos perfectos | Verificaciones correctas | Tiempo total |
|---|---|---|---|
| Claude … | x/10 | x/27 | … |
| Ollama … | x/10 | x/27 | … |

Y se guarda un informe en `pruebas/resultados/`: un `.md` con cada acierto ✅ y cada error ❌, y un `.json` con las respuestas completas de cada modelo.

Para que la comparación sea justa, corre cada modelo **2 o 3 veces**: los modelos no responden siempre igual.

---

## Flujo de n8n con Ollama

`n8n/1-Entrada-WhatsApp-Ollama.json` es el mismo flujo 1, con el modelo de Ollama en vez de Claude. Se instala igual que los demás (ver README). Ten en cuenta que:

- **n8n tiene que llegar a tu Ollama.** Si n8n está instalado en tu Mac, la dirección es `http://localhost:11434`. Si usas **n8n Cloud**, no llega a tu Mac: Ollama tendría que estar en un servidor con dirección pública.
- **El modelo tiene que saber usar herramientas** (leer las hojas). `qwen2.5:7b` y `llama3.1` pueden; los modelos muy chicos suelen fallar en esto.
- En el nodo **Ollama**, crea la credencial "Ollama API" con esa dirección.
