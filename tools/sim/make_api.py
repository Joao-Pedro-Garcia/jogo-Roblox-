#!/usr/bin/env python3
"""Gera tools/sim/api.json (compacto) a partir do API-Dump.json do roblox-client-tracker.

Uso: python3 tools/sim/make_api.py [caminho/API-Dump.json]

Formato: { version, classes = { Nome = { s = superclasse, f = marcas, p = propriedades, m = métodos, e = eventos, c = callbacks } } }
  f: "N" = NotCreatable, "S" = Service, "D" = obsoleta
  p: "<categoria>:<tipo>|<marcas>"  categoria P primitivo, D tipo de dado, E enum, C classe
     marcas: r só leitura, w escrita protegida, x leitura protegida, n não acessível por script, d obsoleta
  m: "<marcas>|<parâmetro>,<parâmetro>"  marcas: x protegido, y pode suspender a thread; parâmetro = "<categoria>:<tipo>" + "?" se opcional
  e, c: marcas ("x" protegido)
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_DUMP = "/home/user/maximumadhd/roblox-client-tracker/API-Dump.json"
CATEGORY = {"Primitive": "P", "DataType": "D", "Enum": "E", "Class": "C", "Group": "G"}


def type_name(value_type):
    name = value_type["Name"]
    optional = name.endswith("?")
    return f"{CATEGORY[value_type['Category']]}:{name.rstrip('?')}", optional


def protected(security):
    return security not in (None, "None")


def property_entry(member):
    kind, _ = type_name(member["ValueType"])
    tags, security = member.get("Tags", []), member["Security"]
    flags = ""
    flags += "r" if "ReadOnly" in tags else ""
    flags += "w" if protected(security["Write"]) else ""
    flags += "x" if protected(security["Read"]) else ""
    flags += "n" if "NotScriptable" in tags else ""
    flags += "d" if "Deprecated" in tags else ""
    return f"{kind}|{flags}"


def method_entry(member):
    tags = member.get("Tags", [])
    flags = ("x" if protected(member["Security"]) else "") + ("y" if "CanYield" in tags or "Yields" in tags else "")
    if "x" in flags:
        return flags + "|"
    parameters = []
    for parameter in member["Parameters"]:
        kind, optional = type_name(parameter["Type"])
        parameters.append(kind + ("?" if optional or "Default" in parameter else ""))
    return f"{flags}|{','.join(parameters)}"


def main():
    source = sys.argv[1] if len(sys.argv) > 1 else DEFAULT_DUMP
    with open(source, encoding="utf-8") as handle:
        dump = json.load(handle)
    classes = {}
    for entry in dump["Classes"]:
        tags = entry.get("Tags", [])
        out = {
            "s": entry["Superclass"],
            "f": ("N" if "NotCreatable" in tags else "") + ("S" if "Service" in tags else "") + ("D" if "Deprecated" in tags else ""),
            "p": {},
            "m": {},
            "e": {},
            "c": {},
        }
        for member in entry["Members"]:
            kind, name = member["MemberType"], member["Name"]
            if kind == "Property":
                out["p"][name] = property_entry(member)
            elif kind == "Function":
                out["m"][name] = method_entry(member)
            else:
                out["e" if kind == "Event" else "c"][name] = "x" if protected(member["Security"]) else ""
        classes[entry["Name"]] = {key: value for key, value in out.items() if value}
    target = os.path.join(HERE, "api.json")
    with open(target, "w", encoding="utf-8") as handle:
        json.dump({"version": dump["Version"], "classes": classes}, handle, separators=(",", ":"), sort_keys=True)
    print(f"{target}: {len(classes)} classes, {os.path.getsize(target) // 1024} KB")


if __name__ == "__main__":
    main()
