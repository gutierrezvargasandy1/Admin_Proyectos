#!/usr/bin/env python3
"""Valida la configuracion de infraestructura y monitoreo antes de aplicarla.

Revisa que los YAML y JSON sean validos y aplica reglas propias del proyecto:
  - cada contenedor declarado en Terraform tiene limite de memoria, reinicio automatico
    y rotacion de registros;
  - solo el cliente web se publica en todas las interfaces; los demas puertos solo en 127.0.0.1;
  - las contrasenas se leen de variables marcadas como sensibles, nunca escritas en el codigo;
  - cada regla de alerta tiene duracion, severidad y resumen.
Codigo de salida 0 si todo cumple, 1 si hay errores.
"""
import json
import pathlib
import re
import sys

import yaml

RAIZ = pathlib.Path(__file__).resolve().parents[2]
TERRAFORM = RAIZ / "infra" / "terraform"
errores = []


def revisar(condicion, mensaje):
    print(("  OK    " if condicion else "  ERROR ") + mensaje)
    if not condicion:
        errores.append(mensaje)


def cargar_yaml(ruta):
    try:
        return yaml.safe_load(ruta.read_text(encoding="utf-8"))
    except yaml.YAMLError as exc:
        revisar(False, f"{ruta.relative_to(RAIZ)}: YAML invalido ({exc})")
        return None


def bloques(texto, encabezado):
    """Devuelve (nombre, cuerpo) de cada bloque `encabezado "nombre" {` respetando llaves anidadas."""
    for coincidencia in re.finditer(encabezado + r'\s+"([\w-]+)"\s*\{', texto):
        nivel, inicio = 1, coincidencia.end()
        for i in range(inicio, len(texto)):
            if texto[i] == "{":
                nivel += 1
            elif texto[i] == "}":
                nivel -= 1
                if nivel == 0:
                    yield coincidencia.group(1), texto[inicio:i]
                    break


print("1. Sintaxis de archivos YAML y JSON")
for ruta in sorted(RAIZ.glob("infra/monitoreo/**/*.yml")):
    revisar(cargar_yaml(ruta) is not None, f"{ruta.relative_to(RAIZ)}")
for ruta in sorted(RAIZ.glob("infra/monitoreo/**/*.json")):
    try:
        json.loads(ruta.read_text(encoding="utf-8"))
        revisar(True, f"{ruta.relative_to(RAIZ)}")
    except ValueError as exc:
        revisar(False, f"{ruta.relative_to(RAIZ)}: JSON invalido ({exc})")

print("2. Reglas de los contenedores declarados en Terraform")
codigo = "\n".join(p.read_text(encoding="utf-8") for p in sorted(TERRAFORM.glob("*.tf")))
contenedores = list(bloques(codigo, r'resource\s+"docker_container"'))
revisar(len(contenedores) >= 8, f"{len(contenedores)} recursos docker_container declarados")
for nombre, cuerpo in contenedores:
    revisar(re.search(r"^\s*memory\s*=", cuerpo, re.M) is not None, f"{nombre}: tiene limite de memoria")
    revisar(re.search(r'^\s*restart\s*=\s*"unless-stopped"', cuerpo, re.M) is not None, f"{nombre}: se reinicia solo (unless-stopped)")
    revisar(re.search(r'^\s*log_driver\s*=\s*"json-file"', cuerpo, re.M) is not None and "log_opts" in cuerpo, f"{nombre}: rota sus registros")
    for puerto in re.findall(r"ports\s*\{([^}]*)\}", cuerpo):
        local = re.search(r'ip\s*=\s*"127\.0\.0\.1"', puerto) is not None
        externo = re.search(r"external\s*=\s*([\w.]+)", puerto)
        etiqueta = externo.group(1) if externo else "?"
        revisar(local or nombre == "cliente", f"{nombre}: puerto {etiqueta} {'solo local' if local else 'publico'}")
    for variable in re.findall(r'"[A-Z_]*PASSWORD[A-Z_]*=([^"]*)"', cuerpo):
        revisar(variable.startswith("${var."), f"{nombre}: contrasena tomada de una variable")

print("3. Variables con contrasenas")
for nombre, cuerpo in bloques(codigo, r"variable"):
    if "password" in nombre:
        revisar(re.search(r"^\s*sensitive\s*=\s*true", cuerpo, re.M) is not None, f"{nombre}: marcada como sensible")
        revisar(re.search(r"^\s*default\s*=", cuerpo, re.M) is None, f"{nombre}: sin valor por defecto en el codigo")

print("4. Reglas de alerta de Prometheus")
alertas = cargar_yaml(RAIZ / "infra/monitoreo/prometheus/alertas.yml") or {}
total = 0
for grupo in alertas.get("groups", []):
    for regla in grupo.get("rules", []):
        total += 1
        nombre = regla.get("alert", "?")
        revisar(bool(regla.get("expr")) and bool(regla.get("for")), f"{grupo['name']}/{nombre}: expresion y duracion")
        revisar(regla.get("labels", {}).get("severidad") in {"critica", "advertencia"}, f"{grupo['name']}/{nombre}: severidad")
        revisar(bool(regla.get("annotations", {}).get("resumen")), f"{grupo['name']}/{nombre}: resumen")
revisar(total > 0, f"{total} reglas de alerta definidas")

print()
if errores:
    print(f"Validacion con {len(errores)} error(es).")
    sys.exit(1)
print("Validacion correcta.")
