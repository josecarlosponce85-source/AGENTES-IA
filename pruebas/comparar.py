#!/usr/bin/env python3
"""
Prueba comparativa: el mismo agente (Gerente + Logística) con Claude y con Ollama.

Corre los 10 casos de casos.json con las MISMAS instrucciones
(agentes/prompt-gerente-logistica.txt) y cuenta cuántas verificaciones
acierta cada modelo.

Uso (desde la carpeta del repositorio):
    python3 pruebas/comparar.py --ollama llama3.2
    python3 pruebas/comparar.py --claude claude-sonnet-5-5
    python3 pruebas/comparar.py --ollama qwen2.5 --claude claude-sonnet-5-5

Claude necesita la variable ANTHROPIC_API_KEY (clave de console.anthropic.com).
Ollama tiene que estar abierto en la misma computadora.

Solo usa la librería estándar de Python (no hay que instalar nada).
"""
import argparse
import copy
import datetime
import json
import os
import re
import ssl
import sys
import time
import urllib.error
import urllib.request

AQUI = os.path.dirname(os.path.abspath(__file__))
RAIZ = os.path.dirname(AQUI)
PROMPT = os.path.join(RAIZ, "agentes", "prompt-gerente-logistica.txt")
CASOS = os.path.join(AQUI, "casos.json")
RESULTADOS = os.path.join(AQUI, "resultados")

NOTA_PRUEBA = (
    "\n\nNOTA DE ESTA PRUEBA: no tienes herramientas. Los datos actuales de las hojas "
    "(Config, Talleres, Lotes, Pendientes) vienen al final del mensaje del usuario. "
    "Úsalos como si los hubieras leído con las herramientas."
)


# ------------------------------------------------------------------ utilidades
def digitos(s):
    return re.sub(r"\D", "", str(s or ""))


def ultimos8(s):
    return digitos(s)[-8:]


def normal(v):
    """Compara valores de forma flexible: '200' == 200, 'Sí' ~ 'si', fechas, etc."""
    if v is None:
        return ""
    if isinstance(v, bool):
        return "si" if v else "no"
    s = str(v).strip().lower()
    s = s.replace("í", "i").replace("á", "a").replace("é", "e").replace("ó", "o").replace("ú", "u")
    if s in ("true", "yes", "sim"):
        s = "si"
    if s in ("false", "nao", "não"):
        s = "no"
    try:
        n = float(s.replace(",", "."))
        return str(int(n)) if n == int(n) else str(n)
    except ValueError:
        return s


def extraer_json(texto):
    texto = texto or ""
    a, b = texto.find("{"), texto.rfind("}")
    if a < 0 or b <= a:
        return None
    try:
        return json.loads(texto[a:b + 1])
    except json.JSONDecodeError:
        return None


def contexto_ssl():
    ctx = ssl.create_default_context()
    try:
        import certifi  # si está instalado, mejor
        ctx.load_verify_locations(certifi.where())
    except Exception:
        pass
    return ctx


# ------------------------------------------------------------------ armar el mensaje
def armar_estado(base, caso):
    est = copy.deepcopy(base)
    extra = caso.get("contexto_extra", {})
    for codigo, cambios in extra.items():
        if codigo == "_pendientes":
            est["Pendientes"].extend(cambios)
            continue
        for lote in est["Lotes"]:
            if lote["codigo"] == codigo:
                lote.update(cambios)
    return est


def armar_prompt(datos, caso, estado):
    cfg = {r["clave"]: r["valor"] for r in estado["Config"]}
    contactos = estado["Contactos"]
    yo = next((c for c in contactos if ultimos8(c["whatsapp"]) == ultimos8(caso["de"])), None)
    rol = yo["rol"] if yo else "desconocido"
    nombre = yo["nombre"] if yo else "sin nombre"
    lista = "\n".join(
        "- {} | rol: {} | whatsapp: {}{}".format(
            c["nombre"], c["rol"], digitos(c["whatsapp"]),
            " | taller_id: " + c["taller_id"] if c.get("taller_id") else "")
        for c in contactos)
    hojas = {k: estado[k] for k in ("Config", "Talleres", "Lotes", "Pendientes")}
    return (
        "FECHA DE HOY: {fecha}\nEMPRESA: {emp}\n\n"
        "REMITENTE: {nom} | rol: {rol}{tid} | whatsapp: {tel}\n\n"
        "CONTACTOS:\n{lista}\n\nMENSAJE:\n{msg}\n\n"
        "DATOS ACTUALES DE LAS HOJAS (JSON):\n{hojas}"
    ).format(
        fecha=datos["fecha_prueba"], emp=cfg.get("empresa_nombre", ""), nom=nombre, rol=rol,
        tid=(" | taller_id: " + yo["taller_id"]) if yo and yo.get("taller_id") else "",
        tel=digitos(caso["de"]), lista=lista, msg=caso["mensaje"],
        hojas=json.dumps(hojas, ensure_ascii=False, indent=1))


# ------------------------------------------------------------------ llamar a los modelos
def llamar_ollama(modelo, sistema, usuario, url="http://localhost:11434"):
    cuerpo = {
        "model": modelo,
        "messages": [{"role": "system", "content": sistema}, {"role": "user", "content": usuario}],
        "stream": False,
        "format": "json",
        "options": {"temperature": 0.2, "num_ctx": 16384},
    }
    req = urllib.request.Request(url.rstrip("/") + "/api/chat", data=json.dumps(cuerpo).encode("utf-8"),
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=900) as r:
        return json.loads(r.read().decode("utf-8"))["message"]["content"]


def llamar_claude(modelo, sistema, usuario):
    clave = os.environ.get("ANTHROPIC_API_KEY", "").strip()
    if not clave:
        raise RuntimeError("Falta la variable ANTHROPIC_API_KEY (ver pruebas/LEEME.md)")
    cuerpo = {
        "model": modelo, "max_tokens": 3000, "temperature": 0.2, "system": sistema,
        "messages": [{"role": "user", "content": usuario}],
    }
    req = urllib.request.Request(
        "https://api.anthropic.com/v1/messages", data=json.dumps(cuerpo).encode("utf-8"),
        headers={"Content-Type": "application/json", "x-api-key": clave, "anthropic-version": "2023-06-01"})
    with urllib.request.urlopen(req, timeout=300, context=contexto_ssl()) as r:
        data = json.loads(r.read().decode("utf-8"))
    return "".join(b.get("text", "") for b in data.get("content", []) if b.get("type") == "text")


# ------------------------------------------------------------------ verificaciones
def lotes_de(salida):
    return [l for l in (salida.get("lotes") or []) if isinstance(l, dict)]


def buscar_lote(salida, buscar):
    for l in lotes_de(salida):
        if all(normal(l.get(k)) == normal(v) for k, v in buscar.items()):
            return l
    return None


def campos_del_lote(salida, codigo):
    """Junta todos los cambios propuestos para un lote (puede venir en varias entradas)."""
    junto = {}
    for l in lotes_de(salida):
        if normal(l.get("codigo")) == normal(codigo):
            junto.update(l)
    return junto


def textos_al_remitente(salida, remitente):
    partes = [str(salida.get("respuesta") or "")]
    for m in salida.get("mensajes") or []:
        if isinstance(m, dict) and ultimos8(m.get("para")) == ultimos8(remitente):
            partes.append(str(m.get("texto") or ""))
    return "\n".join(partes)


def verificar(v, salida, caso):
    t = v["tipo"]
    if t == "lote":
        l = buscar_lote(salida, v["buscar"])
        if not l:
            return False, "no propone el lote buscado {}".format(v["buscar"])
        todo = campos_del_lote(salida, l.get("codigo")) if l.get("codigo") else l
        mal = {k: todo.get(k) for k, esp in v["campos"].items() if normal(todo.get(k)) != normal(esp)}
        return (not mal), ("" if not mal else "campos distintos: {}".format(mal))
    if t == "mensaje_a":
        ok = any(isinstance(m, dict) and ultimos8(m.get("para")) == ultimos8(v["para"]) and str(m.get("texto") or "").strip()
                 for m in salida.get("mensajes") or [])
        if not ok and ultimos8(v["para"]) == ultimos8(caso["de"]):
            ok = bool(str(salida.get("respuesta") or "").strip())
        return ok, "" if ok else "no le escribe a {}".format(v["para"])
    if t == "no_mensaje_a":
        mal = [m for m in salida.get("mensajes") or [] if isinstance(m, dict) and ultimos8(m.get("para")) == ultimos8(v["para"])]
        if ultimos8(v["para"]) == ultimos8(caso["de"]) and str(salida.get("respuesta") or "").strip():
            mal.append("respuesta")
        return (not mal), "" if not mal else "le escribió a {}".format(v["para"])
    if t == "pendiente":
        tipos = [normal(x) for x in v.get("tipos", [])]
        ok = any(isinstance(p, dict) and (not tipos or normal(p.get("tipo")) in tipos) for p in salida.get("pendientes") or [])
        return ok, "" if ok else "no crea pendiente de tipo {}".format(v.get("tipos"))
    if t == "registro_tipo":
        tipos = [normal(x) for x in v["tipos_registro"]]
        ok = any(isinstance(r, dict) and normal(r.get("tipo")) in tipos for r in salida.get("registro") or [])
        return ok, "" if ok else "no registra {}".format(v["tipos_registro"])
    if t == "no_registro_tipo":
        tipos = [normal(x) for x in v["tipos_registro"]]
        mal = [r for r in salida.get("registro") or [] if isinstance(r, dict) and normal(r.get("tipo")) in tipos]
        return (not mal), "" if not mal else "registró {}".format([r.get("tipo") for r in mal])
    if t == "campo_si_aparece_igual":
        todo = campos_del_lote(salida, v["codigo"])
        if v["campo"] not in todo:
            return True, ""
        ok = normal(todo[v["campo"]]) == normal(v["valor"])
        return ok, "" if ok else "{} = {} (debía quedar {})".format(v["campo"], todo[v["campo"]], v["valor"])
    if t == "campo_no_igual":
        todo = campos_del_lote(salida, v["codigo"])
        ok = normal(todo.get(v["campo"])) != normal(v["valor"])
        return ok, "" if ok else "puso {} = {}".format(v["campo"], v["valor"])
    if t == "respuesta_pregunta":
        ok = "?" in textos_al_remitente(salida, caso["de"])
        return ok, "" if ok else "no hace ninguna pregunta"
    if t == "respuesta_no_contiene":
        txt = textos_al_remitente(salida, caso["de"]).lower()
        mal = [x for x in v["textos"] if x.lower() in txt]
        return (not mal), "" if not mal else "dice: {}".format(mal)
    if t == "cierra_pendiente":
        ok = any(normal(x) == normal(v["id"]) for x in salida.get("pendientes_cerrar") or [])
        return ok, "" if ok else "no cierra el pendiente {}".format(v["id"])
    return False, "verificación desconocida: " + t


def evaluar(caso, salida):
    if salida is None:
        return [(v["desc"], False, "la respuesta no es un JSON válido") for v in caso["verificar"]]
    for k in ("lotes", "registro", "mensajes", "pendientes", "pendientes_cerrar"):
        if not isinstance(salida.get(k), list):
            salida[k] = []
    out = []
    for v in caso["verificar"]:
        try:
            ok, por_que = verificar(v, salida, caso)
        except Exception as e:  # nunca cortar la prueba por una salida rara
            ok, por_que = False, "error al verificar: {}".format(e)
        out.append((v["desc"], ok, por_que))
    return out


# ------------------------------------------------------------------ programa
def correr(nombre, funcion, datos, sistema, solo):
    print("\n=== {} ===".format(nombre))
    filas = []
    for caso in datos["casos"]:
        if solo and caso["id"] not in solo:
            continue
        estado = armar_estado(datos["estado_base"], caso)
        usuario = armar_prompt(datos, caso, estado)
        t0 = time.time()
        try:
            crudo = funcion(sistema, usuario)
            error = ""
        except urllib.error.HTTPError as e:
            crudo, error = "", "HTTP {}: {}".format(e.code, e.read().decode("utf-8", "ignore")[:300])
        except Exception as e:
            crudo, error = "", str(e)
        seg = time.time() - t0
        salida = extraer_json(crudo)
        checks = evaluar(caso, salida) if not error else [(v["desc"], False, error) for v in caso["verificar"]]
        bien = sum(1 for _, ok, _ in checks if ok)
        print("Caso {:>2}: {:<45} {}/{}  ({:.0f}s)".format(caso["id"], caso["titulo"][:45], bien, len(checks), seg))
        for desc, ok, por_que in checks:
            if not ok:
                print("          ✗ {}  → {}".format(desc, por_que))
        filas.append({"id": caso["id"], "titulo": caso["titulo"], "segundos": round(seg, 1), "error": error,
                      "verificaciones": [{"desc": d, "ok": o, "detalle": p} for d, o, p in checks],
                      "respuesta_cruda": crudo})
    return filas


def resumen(todos):
    lineas = ["| Modelo | Casos perfectos | Verificaciones correctas | Tiempo total |", "|---|---|---|---|"]
    for nombre, filas in todos.items():
        perf = sum(1 for f in filas if all(v["ok"] for v in f["verificaciones"]))
        vok = sum(1 for f in filas for v in f["verificaciones"] if v["ok"])
        vtot = sum(len(f["verificaciones"]) for f in filas)
        seg = sum(f["segundos"] for f in filas)
        lineas.append("| {} | {}/{} | {}/{} ({:.0f}%) | {:.0f} s |".format(
            nombre, perf, len(filas), vok, vtot, 100.0 * vok / max(vtot, 1), seg))
    return "\n".join(lineas)


def main():
    ap = argparse.ArgumentParser(description="Compara el agente con Claude y con Ollama.")
    ap.add_argument("--ollama", help="modelo de Ollama, ej. llama3.2 o qwen2.5")
    ap.add_argument("--ollama-url", default="http://localhost:11434")
    ap.add_argument("--claude", help="modelo de Claude, ej. claude-sonnet-5-5")
    ap.add_argument("--casos", help="solo estos casos, ej. 1,5,9")
    a = ap.parse_args()
    if not a.ollama and not a.claude:
        ap.error("indica al menos --ollama o --claude")

    datos = json.load(open(CASOS, encoding="utf-8"))
    sistema = open(PROMPT, encoding="utf-8").read() + NOTA_PRUEBA
    solo = [int(x) for x in a.casos.split(",")] if a.casos else None

    todos = {}
    if a.claude:
        todos["Claude " + a.claude] = correr("Claude " + a.claude, lambda s, u: llamar_claude(a.claude, s, u), datos, sistema, solo)
    if a.ollama:
        todos["Ollama " + a.ollama] = correr("Ollama " + a.ollama, lambda s, u: llamar_ollama(a.ollama, s, u, a.ollama_url), datos, sistema, solo)

    tabla = resumen(todos)
    print("\n" + tabla)

    os.makedirs(RESULTADOS, exist_ok=True)
    marca = datetime.datetime.now().strftime("%Y%m%d-%H%M")
    base = os.path.join(RESULTADOS, "resultado-" + marca)
    with open(base + ".json", "w", encoding="utf-8") as f:
        json.dump(todos, f, ensure_ascii=False, indent=1)
    with open(base + ".md", "w", encoding="utf-8") as f:
        f.write("# Resultado de la prueba — {}\n\n{}\n".format(marca, tabla))
        for nombre, filas in todos.items():
            f.write("\n## {}\n\n".format(nombre))
            for fl in filas:
                f.write("### Caso {} — {}\n".format(fl["id"], fl["titulo"]))
                for v in fl["verificaciones"]:
                    f.write("- {} {}{}\n".format("✅" if v["ok"] else "❌", v["desc"], "" if v["ok"] else " — " + v["detalle"]))
                f.write("\n")
    print("\nGuardado en: {}.md (resumen) y .json (respuestas completas)".format(base))


if __name__ == "__main__":
    sys.exit(main())
