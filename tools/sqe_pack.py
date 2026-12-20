#!/usr/bin/env python3
# =============================================================================
# Shadsun Quest Export — tools/sqe_pack.py
# Created by Tarak Ben Abda – décembre 2026
# FR : Bibliothèque commune des outils hors jeu (Python 3.9+, sans dépendance).
#      Mêmes règles que le moteur Lua (GuideEngine/Json.lua, Schema.lua,
#      Import.lua) : lecture JSON stricte (clés dupliquées, UTF-8, NaN,
#      profondeur), forme canonique, empreintes de topologie et de textes,
#      validation du contrat #SQE-GUIDE-PACK v1 par chemin JSON, enveloppes
#      et fragments. Ne lit ni n'exécute aucun code contenu dans un pack.
# EN : Shared library for offline tools; same rules as the Lua engine
#      (strict JSON, canonical form, hashes, validation, envelopes, parts).
# =============================================================================
import hashlib
import json
import math
import os
import re

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
with open(os.path.join(ROOT, "schemas", "registry-v1.json"), encoding="utf-8") as _handle:
    REGISTRY = json.load(_handle)
LIMITS = REGISTRY["limits"]

HEADERS = {
    "#SQE-GUIDE-PACK v1": "pack", "#SQE-PACK-PART v1": "part", "#SQE-PACK-TEXTS v1": "texts",
    "#SQE-GUIDE-PATCH v1": "patch", "#SQE-EXPORT v2": "export",
}
ID_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._\-]*$")
LOCALE_RE = re.compile(r"^[a-z]{2}[A-Z]{2}$")


class PackError(Exception):
    """Erreur de lecture JSON avec chemin et position. / JSON error with path."""

    def __init__(self, code, message, path="$", position=0):
        super().__init__("%s (%s, position %s)" % (message, path, position))
        self.code, self.message, self.path, self.position = code, message, path, position


class Null:
    """null JSON, distinct d'un champ absent. / JSON null."""
    _instance = None

    def __new__(cls):
        if cls._instance is None:
            cls._instance = super().__new__(cls)
        return cls._instance

    def __repr__(self):
        return "null"


NULL = Null()


def _path(stack):
    out = "$"
    for key in stack:
        out += "[%d]" % key if isinstance(key, int) else "." + str(key)
    return out


# -----------------------------------------------------------------------------
# Lecture stricte / strict reader (même grammaire que Json.lua)
# -----------------------------------------------------------------------------
_NUMBER_RE = re.compile(r"-?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][-+]?[0-9]+)?")
_WS_RE = re.compile(r"[ \t\r\n]*")
_ESC = {'"': '"', "\\": "\\", "/": "/", "b": "\b", "f": "\f", "n": "\n", "r": "\r", "t": "\t"}


class _Decoder:
    def __init__(self, text, max_depth, max_string):
        self.s, self.pos, self.stack = text, 0, []
        self.max_depth, self.max_string = max_depth, max_string

    def fail(self, code, message):
        raise PackError(code, message, _path(self.stack), self.pos + 1)

    def skip(self):
        self.pos = _WS_RE.match(self.s, self.pos).end()

    def string(self):
        s, pos = self.s, self.pos + 1
        out = []
        while True:
            if pos >= len(s):
                self.pos = len(s)
                self.fail("unterminated_string", "chaîne non terminée")
            c = s[pos]
            if c == '"':
                self.pos = pos + 1
                value = "".join(out)
                if len(value.encode("utf-8")) > self.max_string:
                    self.fail("string_too_long", "chaîne trop longue")
                return value
            if c == "\\":
                e = s[pos + 1:pos + 2]
                if e in _ESC:
                    out.append(_ESC[e])
                    pos += 2
                elif e == "u":
                    hexa = s[pos + 2:pos + 6]
                    if not re.fullmatch(r"[0-9a-fA-F]{4}", hexa):
                        self.pos = pos
                        self.fail("bad_escape", "échappement \\u invalide")
                    code = int(hexa, 16)
                    pos += 6
                    if 0xD800 <= code <= 0xDBFF:
                        low = s[pos:pos + 6]
                        if not re.fullmatch(r"\\u[dD][c-fC-F][0-9a-fA-F]{2}", low):
                            self.pos = pos - 6
                            self.fail("lone_surrogate", "demi-paire UTF-16 isolée")
                        code = 0x10000 + (code - 0xD800) * 1024 + (int(low[2:], 16) - 0xDC00)
                        pos += 6
                    elif 0xDC00 <= code <= 0xDFFF:
                        self.pos = pos - 6
                        self.fail("lone_surrogate", "demi-paire UTF-16 isolée")
                    out.append(chr(code))
                else:
                    self.pos = pos
                    self.fail("bad_escape", "échappement invalide")
            elif ord(c) < 32:
                self.pos = pos
                self.fail("control_character", "caractère de contrôle dans une chaîne")
            else:
                start = pos
                while pos < len(s) and s[pos] not in '"\\' and ord(s[pos]) >= 32:
                    pos += 1
                out.append(s[start:pos])

    def number(self):
        m = _NUMBER_RE.match(self.s, self.pos)
        if not m or m.end() == self.pos:
            self.fail("bad_number", "nombre invalide")
        nxt = self.s[m.end():m.end() + 1]
        if nxt in (".", "e", "E"):
            self.fail("bad_number", "nombre invalide")
        value = float(m.group(0))
        if math.isinf(value) or math.isnan(value):
            self.fail("bad_number", "nombre invalide")
        self.pos = m.end()
        return value

    def value(self, depth):
        if depth > self.max_depth:
            self.fail("too_deep", "profondeur maximale dépassée")
        self.skip()
        s, pos = self.s, self.pos
        c = s[pos:pos + 1]
        if c == "{":
            obj = {}
            self.pos = pos + 1
            self.skip()
            if s[self.pos:self.pos + 1] == "}":
                self.pos += 1
                return obj
            while True:
                self.skip()
                if s[self.pos:self.pos + 1] != '"':
                    self.fail("expected_key", "clé attendue")
                key = self.string()
                if key in obj:
                    self.stack.append(key)
                    self.fail("duplicate_key", "clé dupliquée")
                self.skip()
                if s[self.pos:self.pos + 1] != ":":
                    self.fail("expected_colon", "« : » attendu")
                self.pos += 1
                self.stack.append(key)
                obj[key] = self.value(depth + 1)
                self.stack.pop()
                self.skip()
                d = s[self.pos:self.pos + 1]
                self.pos += 1
                if d == "}":
                    return obj
                if d != ",":
                    self.pos -= 1
                    self.fail("expected_comma", "« , » ou « } » attendu")
        if c == "[":
            arr = []
            self.pos = pos + 1
            self.skip()
            if s[self.pos:self.pos + 1] == "]":
                self.pos += 1
                return arr
            index = 0
            while True:
                self.stack.append(index)
                arr.append(self.value(depth + 1))
                self.stack.pop()
                index += 1
                self.skip()
                d = s[self.pos:self.pos + 1]
                self.pos += 1
                if d == "]":
                    return arr
                if d != ",":
                    self.pos -= 1
                    self.fail("expected_comma", "« , » ou « ] » attendu")
        if c == '"':
            return self.string()
        if c == "-" or c.isdigit():
            return self.number()
        if s.startswith("true", pos):
            self.pos = pos + 4
            return True
        if s.startswith("false", pos):
            self.pos = pos + 5
            return False
        if s.startswith("null", pos):
            self.pos = pos + 4
            return NULL
        if c == "":
            self.fail("unexpected_end", "fin du texte inattendue")
        self.fail("unexpected_character", "caractère inattendu")


def decode_bytes(data):
    """Octets → texte UTF-8 strict (BOM retiré). / Bytes → strict UTF-8 text."""
    if len(data) > LIMITS["maxTransactionBytes"]:
        raise PackError("too_large", "texte trop volumineux pour une transaction")
    if data.startswith(b"\xef\xbb\xbf"):
        data = data[3:]
    try:
        return data.decode("utf-8", errors="strict")
    except UnicodeDecodeError as exc:
        raise PackError("invalid_utf8", "UTF-8 invalide", "$", exc.start + 1)


def loads(text, start=0, partial=False):
    """JSON strict ; renvoie (valeur, position de fin). / Strict JSON."""
    decoder = _Decoder(text, LIMITS["maxDepth"], LIMITS["maxStringBytes"])
    decoder.pos = start
    value = decoder.value(1)
    decoder.skip()
    if not partial and decoder.pos < len(text):
        decoder.fail("trailing_data", "texte en trop après le JSON")
    return value, decoder.pos


# -----------------------------------------------------------------------------
# Forme canonique / canonical form (identique à Json.lua)
# -----------------------------------------------------------------------------
def format_number(value):
    value = float(value)
    if math.isinf(value) or math.isnan(value):
        raise ValueError("nombre non représentable")
    if value.is_integer() and -9007199254740992 < value < 9007199254740992:
        return "%d" % int(value)
    for precision in range(1, 18):
        text = "%.*g" % (precision, value)
        if float(text) == value:
            return text
    return "%.17g" % value


def _escape(text):
    out = ['"']
    for ch in text:
        code = ord(ch)
        if ch == '"':
            out.append('\\"')
        elif ch == "\\":
            out.append("\\\\")
        elif ch == "\b":
            out.append("\\b")
        elif ch == "\f":
            out.append("\\f")
        elif ch == "\n":
            out.append("\\n")
        elif ch == "\r":
            out.append("\\r")
        elif ch == "\t":
            out.append("\\t")
        elif code < 32:
            out.append("\\u%04x" % code)
        else:
            out.append(ch)
    out.append('"')
    return "".join(out)


def canonical(value, omit=None):
    """Texte canonique ; omit retire des clés du niveau supérieur."""
    if omit and isinstance(value, dict):
        value = {k: v for k, v in value.items() if k not in omit}
    parts = []

    def enc(v):
        if v is NULL or v is None:
            parts.append("null")
        elif v is True:
            parts.append("true")
        elif v is False:
            parts.append("false")
        elif isinstance(v, (int, float)):
            parts.append(format_number(v))
        elif isinstance(v, str):
            parts.append(_escape(v))
        elif isinstance(v, list):
            parts.append("[")
            for i, item in enumerate(v):
                if i:
                    parts.append(",")
                enc(item)
            parts.append("]")
        elif isinstance(v, dict):
            parts.append("{")
            for i, key in enumerate(sorted(v, key=lambda k: k.encode("utf-8"))):
                if i:
                    parts.append(",")
                parts.append(_escape(key))
                parts.append(":")
                enc(v[key])
            parts.append("}")
        else:
            raise TypeError("type non représentable : %r" % type(v))

    enc(value)
    return "".join(parts)


def sha256(text):
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


TOPOLOGY_OMIT = {"texts", "integrity", "localizationRevision"}


def hashes(pack):
    topology = sha256(canonical(pack, TOPOLOGY_OMIT))
    texts = sha256(canonical(pack.get("texts", {})))
    return {"topology": topology, "texts": texts, "content": sha256(topology + texts)}


def to_plain(value):
    """Valeur lue → objets Python (null → None) pour json.dump."""
    if value is NULL:
        return None
    if isinstance(value, dict):
        return {k: to_plain(v) for k, v in value.items()}
    if isinstance(value, list):
        return [to_plain(v) for v in value]
    if isinstance(value, float) and value.is_integer() and abs(value) < 2 ** 53:
        return int(value)
    return value


# -----------------------------------------------------------------------------
# Enveloppes / envelopes (même logique que Import.ParseAll)
# -----------------------------------------------------------------------------
def parse_envelopes(text):
    items, pos = [], 0
    if text.startswith("﻿"):
        pos = 1
    while True:
        m = re.compile(r"\S").search(text, pos)
        if not m:
            break
        start = m.start()
        line_end = text.find("\n", start)
        line_end = len(text) if line_end < 0 else line_end
        header = text[start:line_end].rstrip()
        kind = HEADERS.get(header)
        if kind:
            json_start = line_end + 1
        elif header.startswith("#SQE-ITINERAIRE v1") or header.startswith("#SQE-ROUTE v1"):
            items.append({"kind": "route", "text": text[start:]})
            break
        elif text[start] == "{":
            kind, json_start = "json", start
        else:
            items.append({"kind": "unknown", "error": PackError("unknown_format", "format non reconnu")})
            break
        try:
            value, finish = loads(text, json_start, partial=True)
        except PackError as exc:
            items.append({"kind": kind, "error": exc})
            break
        if kind == "json":
            if isinstance(value, dict) and "patchId" in value:
                kind = "patch"
            elif isinstance(value, dict) and "tx" in value and "part" in value:
                kind = "part"
            elif isinstance(value, dict) and "guides" in value:
                kind = "pack"
            else:
                kind = "unknown"
        items.append({"kind": kind, "value": value})
        m = re.compile(r"\S").search(text, finish)
        if not m:
            break
        after = m.start()
        marker = text[after:after + 4]
        if marker in ("#END", "#FIN"):
            pos = after + 4
            if text[pos:pos + 1].isalnum():
                items[-1]["error"] = PackError("bad_end_marker", "marqueur de fin invalide")
                break
        elif text.startswith("#SQE-", after) or kind == "json":
            pos = after
        else:
            items[-1]["error"] = PackError("trailing_data", "texte en trop après le JSON (#END attendu)")
            break
    return items


def envelope(kind_header, value):
    return kind_header + "\n" + canonical(value) + "\n#END"


def fragments(text, size=200000, tx=None):
    """Découpe en fragments (identique à Import.Fragment). / Split into parts."""
    size = max(1024, min(size, LIMITS["maxFragmentBytes"]))
    raw = text.encode("utf-8")
    digest = hashlib.sha256(raw).hexdigest()
    tx = tx or ("x" + digest[:12])
    pieces, pos = [], 0
    while pos < len(raw):
        finish = min(len(raw), pos + size)
        while finish < len(raw) and finish > pos + 1 and 0x80 <= raw[finish] < 0xC0:
            finish -= 1
        pieces.append(raw[pos:finish])
        pos = finish
    out = []
    for index, data in enumerate(pieces, 1):
        part = {"tx": tx, "part": index, "total": len(pieces), "sha256": digest,
                "partSha256": hashlib.sha256(data).hexdigest(), "encoding": "text", "data": data.decode("utf-8")}
        out.append(envelope("#SQE-PACK-PART v1", part))
    return out


# -----------------------------------------------------------------------------
# Validation (portage de GuideEngine/Schema.lua) / validation port
# -----------------------------------------------------------------------------
class Report:
    def __init__(self):
        self.ok = True
        self.errors, self.warnings, self.guides, self.external_refs = [], [], [], []
        self.counts = {"guides": 0, "steps": 0, "actions": 0, "playable": 0, "partial": 0, "manual": 0,
                       "unsupported": 0, "unverified": 0}
        self.locales, self.coverage, self.missing_texts = [], {}, 0
        self.used_keys = {}

    def error(self, path, code, message):
        self.ok = False
        self.errors.append({"path": path, "code": code, "message": message})

    def warn(self, path, code, message):
        self.warnings.append({"path": path, "code": code, "message": message})

    def as_dict(self):
        return {"ok": self.ok, "errors": self.errors, "warnings": self.warnings, "guides": self.guides,
                "counts": self.counts, "locales": self.locales, "coverage": self.coverage,
                "missingTexts": self.missing_texts, "externalRefs": self.external_refs}


def _is_int(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool) and float(v).is_integer()


def _is_num(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool)


class _Ctx:
    def __init__(self, pack_id, guide_info, guide_index, used_keys):
        self.pack_id, self.guide, self.guide_index = pack_id, guide_info, guide_index
        self.steps, self.labels, self.step_order, self.action_ids, self.step_actions = set(), set(), {}, set(), {}
        self.used_keys = used_keys

    def use_key(self, key, path):
        if isinstance(key, str):
            self.used_keys.setdefault(key, path)


def _check_coords(r, v, path, ctx):
    if not isinstance(v, dict):
        r.error(path, "invalid_coordinates", "objet de coordonnées attendu")
        return
    kind = v.get("kind")
    spec = REGISTRY["coordinateKinds"].get(kind if isinstance(kind, str) else "")
    if not spec:
        r.error(path + ".kind", "invalid_coordinates", "type de coordonnées inconnu : %s" % kind)
        return
    for field in spec["requires"]:
        if field not in v:
            r.error(path + "." + field, "missing_field", "champ obligatoire absent")
    if "range" in spec:
        lo, hi = spec["range"]
        for axis in ("x", "y"):
            n = v.get(axis)
            if not _is_num(n) or n < lo or n > hi:
                r.error(path + "." + axis, "invalid_coordinates", "valeur hors de l'intervalle %s–%s" % (lo, hi))
        if "mapId" in v and not (_is_int(v["mapId"]) and v["mapId"] > 0):
            r.error(path + ".mapId", "invalid_coordinates", "numéro de carte invalide")
    if kind in ("world", "instance"):
        for field in ("system", "unit"):
            if field in v and not isinstance(v[field], str):
                r.error(path + "." + field, "bad_type", "texte attendu")
    if "radius" in v:
        if not _is_num(v["radius"]) or v["radius"] <= 0:
            r.error(path + ".radius", "invalid_coordinates", "rayon invalide")
        if v.get("radiusUnit") not in REGISTRY["radiusUnits"]:
            r.error(path + ".radiusUnit", "invalid_coordinates", "unité de rayon absente ou inconnue")
    if "verification" in v and v["verification"] not in REGISTRY["verification"]:
        r.error(path + ".verification", "bad_value", "statut de vérification inconnu")
    if v.get("verification") != "verified" and kind != "unknown":
        r.counts["unverified"] += 1
        if ctx and ctx.guide is not None:
            ctx.guide["unverified"] += 1
    if "landmarkKey" in v:
        ctx.use_key(v["landmarkKey"], path + ".landmarkKey")


def _check_npc(r, v, path, ctx):
    if not isinstance(v, dict):
        r.error(path, "bad_type", "objet PNJ attendu")
        return
    if "npcId" not in v and "nameKey" not in v and "names" not in v:
        r.error(path, "missing_field", "npcId, nameKey ou names attendu")
    if "npcId" in v and not (_is_int(v["npcId"]) and v["npcId"] > 0):
        r.error(path + ".npcId", "bad_type", "identifiant de PNJ invalide")
    if "nameKey" in v:
        ctx.use_key(v["nameKey"], path + ".nameKey")
    if "names" in v:
        if not isinstance(v["names"], dict):
            r.error(path + ".names", "bad_type", "objet locale → nom attendu")
        else:
            for loc, name in v["names"].items():
                if not LOCALE_RE.match(loc) or not isinstance(name, str):
                    r.error(path + ".names." + loc, "bad_type", "nom par locale invalide")


def _check_param(r, kind, v, path, ctx):
    if kind in ("string", "textKey"):
        if not isinstance(v, str):
            r.error(path, "bad_type", "texte attendu")
        elif kind == "textKey":
            ctx.use_key(v, path)
    elif kind == "int":
        if not _is_int(v):
            r.error(path, "bad_type", "entier attendu")
    elif kind == "number":
        if not _is_num(v):
            r.error(path, "bad_type", "nombre attendu")
    elif kind == "bool":
        if not isinstance(v, bool):
            r.error(path, "bad_type", "booléen attendu")
    elif kind in ("mapId", "questId", "itemId"):
        if not (_is_int(v) and v > 0):
            r.error(path, "bad_type", "identifiant positif attendu")
    elif kind == "coords":
        _check_coords(r, v, path, ctx)
    elif kind == "coordsList":
        if not isinstance(v, list):
            r.error(path, "bad_type", "liste attendue")
        else:
            for i, item in enumerate(v):
                _check_coords(r, item, "%s[%d]" % (path, i), ctx)
    elif kind == "npc":
        _check_npc(r, v, path, ctx)
    elif kind == "npcList":
        if not isinstance(v, list) or not v:
            r.error(path, "bad_type", "liste de PNJ attendue")
        else:
            if len(v) > LIMITS["maxTargets"]:
                r.warn(path, "too_many_targets", "seules les premières cibles auront un bouton")
            for i, item in enumerate(v):
                _check_npc(r, item, "%s[%d]" % (path, i), ctx)
    elif kind == "condition":
        _check_condition(r, v, path, ctx, 1)
    elif kind == "conditionList":
        if not isinstance(v, list):
            r.error(path, "bad_type", "liste de conditions attendue")
        else:
            for i, item in enumerate(v):
                _check_condition(r, item, "%s[%d]" % (path, i), ctx, 1)
    elif kind == "stringList":
        if not isinstance(v, list):
            r.error(path, "bad_type", "liste de textes attendue")
        else:
            for i, item in enumerate(v):
                if not isinstance(item, str):
                    r.error("%s[%d]" % (path, i), "bad_type", "texte attendu")
    elif kind == "faction":
        if v not in REGISTRY["factions"]:
            r.error(path, "bad_value", "faction inconnue")
    elif kind == "transportMode":
        if v not in REGISTRY["transportModes"]:
            r.error(path, "bad_value", "mode de transport inconnu")
    elif kind == "ref":
        _check_ref(r, v, path, ctx)
    elif kind == "object":
        if not isinstance(v, dict):
            r.error(path, "bad_type", "objet attendu")


def _check_ref(r, ref, path, ctx):
    if isinstance(ref, str):
        if ref.startswith("label:"):
            if ref[6:] not in ctx.labels:
                r.error(path, "missing_reference", "label inconnu : " + ref[6:])
        elif ref not in ctx.steps:
            r.error(path, "missing_reference", "étape inconnue : " + ref)
        return
    if not isinstance(ref, dict) or not isinstance(ref.get("guideId"), str):
        r.error(path, "bad_type", "référence invalide")
        return
    local = ref.get("packId") is None or ref.get("packId") == ctx.pack_id
    guide = ctx.guide_index.get(ref["guideId"]) if local else None
    if guide:
        if "stepId" in ref and ref["stepId"] not in guide["steps"]:
            r.error(path, "missing_reference", "étape inconnue : %s" % ref["stepId"])
        if "label" in ref and ref["label"] not in guide["labels"]:
            r.error(path, "missing_reference", "label inconnu : %s" % ref["label"])
    elif local:
        r.error(path, "missing_reference", "guide inconnu : " + ref["guideId"])
    else:
        r.external_refs.append({"path": path, "packId": ref.get("packId"), "guideId": ref["guideId"],
                                "stepId": ref.get("stepId")})
        r.warn(path, "external_reference", "référence vers un autre pack : résolue en jeu si ce pack est importé")


def _check_condition(r, cond, path, ctx, depth):
    if depth > 32:
        r.error(path, "too_deep", "condition trop imbriquée")
        return
    if not isinstance(cond, dict) or not isinstance(cond.get("op"), str):
        r.error(path, "bad_type", "condition {op: …} attendue")
        return
    spec = REGISTRY["conditions"].get(cond["op"])
    if not spec:
        r.warn(path, "unsupported_condition", "condition inconnue « %s » : évaluée « inconnue » (bloque)" % cond["op"])
        if ctx.guide is not None:
            ctx.guide["unsupported"] += 1
        return
    for field in spec["required"]:
        if field not in cond:
            r.error(path + "." + field, "missing_field", "champ obligatoire absent")
    for field, value in cond.items():
        if field == "op":
            continue
        kind = spec["params"].get(field)
        fpath = path + "." + field
        if kind == "conditionList":
            if not isinstance(value, list):
                r.error(fpath, "bad_type", "liste de conditions attendue")
            else:
                for i, item in enumerate(value):
                    _check_condition(r, item, "%s[%d]" % (fpath, i), ctx, depth + 1)
        elif kind == "condition":
            _check_condition(r, value, fpath, ctx, depth + 1)
        elif kind:
            _check_param(r, kind, value, fpath, ctx)
        elif not field.startswith("x-"):
            r.warn(fpath, "unknown_field", "champ inconnu conservé")


def _check_action(r, action, path, ctx):
    if not isinstance(action, dict):
        r.error(path, "bad_type", "action attendue")
        return
    aid = action.get("id")
    if not isinstance(aid, str) or not ID_RE.match(aid):
        r.error(path + ".id", "bad_id", "identifiant d'action invalide")
    elif aid in ctx.action_ids:
        r.error(path + ".id", "duplicate_id", "identifiant d'action en double : " + aid)
    else:
        ctx.action_ids.add(aid)
    if not isinstance(action.get("type"), str):
        r.error(path + ".type", "missing_field", "type d'action absent")
        return
    r.counts["actions"] += 1
    spec = REGISTRY["actions"].get(action["type"])
    if not spec:
        r.warn(path + ".type", "unsupported_action",
               "action inconnue « %s » : conservée, bloquée jusqu'à confirmation manuelle" % action["type"])
        ctx.guide["unsupported"] += 1
        r.counts["unsupported"] += 1
        return
    for field in spec["required"]:
        if field not in action:
            r.error(path + "." + field, "missing_field", "paramètre obligatoire absent")
    common = REGISTRY["actionCommon"]
    for field, value in action.items():
        kind = spec["params"].get(field) or common.get(field)
        fpath = path + "." + field
        if field == "completion":
            if isinstance(value, str):
                if value not in REGISTRY["completionModes"]:
                    r.error(fpath, "bad_value", "mode de fin inconnu")
                if value == "observed" and spec["completion"] == "manual":
                    r.warn(fpath, "completion_not_observable", "cette action ne s'observe pas : confirmation manuelle")
            else:
                _check_condition(r, value, fpath, ctx, 1)
        elif field in ("id", "type", "extensions") or field.startswith("x-"):
            pass
        elif kind:
            _check_param(r, kind, value, fpath, ctx)
        else:
            r.warn(fpath, "unknown_field", "paramètre inconnu conservé")
    if "textKey" not in action and "text" not in action:
        r.warn(path, "missing_text", "aucun texte : le type d'action sera affiché")
    mode = action["completion"] if isinstance(action.get("completion"), str) else spec["completion"]
    if mode == "manual":
        r.counts["manual"] += 1


_STEP_KNOWN = {"id", "order", "eligibility", "prerequisites", "labels", "parallel", "optional", "completion", "loop",
               "actions", "textKey", "zoneMapId", "level", "extensions", "text", "detailsKey", "details"}


def _check_step(r, step, path, ctx):
    if not isinstance(step, dict):
        r.error(path, "bad_type", "étape attendue")
        return
    r.counts["steps"] += 1
    actions = step.get("actions")
    if not isinstance(actions, list) or not actions:
        r.error(path + ".actions", "missing_field", "au moins une action attendue")
    else:
        local = set()
        for i, action in enumerate(actions):
            _check_action(r, action, "%s.actions[%d]" % (path, i), ctx)
            if isinstance(action, dict) and isinstance(action.get("id"), str):
                local.add(action["id"])
        ctx.step_actions[step.get("id") or ""] = local
    if "eligibility" in step:
        _check_condition(r, step["eligibility"], path + ".eligibility", ctx, 1)
    if "prerequisites" in step:
        pre = step["prerequisites"]
        if not isinstance(pre, list):
            r.error(path + ".prerequisites", "bad_type", "liste attendue")
        else:
            if len(pre) > LIMITS["maxPrerequisites"]:
                r.error(path + ".prerequisites", "too_many", "trop de prérequis")
            for i, ref in enumerate(pre):
                _check_ref(r, ref, "%s.prerequisites[%d]" % (path, i), ctx)
    if "parallel" in step:
        par = step["parallel"]
        if not isinstance(par, dict) or par.get("kind") not in REGISTRY["parallelKinds"]:
            r.error(path + ".parallel", "bad_value", "parallel.kind attendu : none, persistent ou group")
        else:
            if par["kind"] == "group" and not isinstance(par.get("group"), str):
                r.error(path + ".parallel.group", "missing_field", "nom de groupe attendu")
            if "until" in par:
                _check_condition(r, par["until"], path + ".parallel.until", ctx, 1)
    if "optional" in step and not isinstance(step["optional"], bool):
        r.error(path + ".optional", "bad_type", "booléen attendu")
    if "completion" in step:
        c = step["completion"]
        if not isinstance(c, dict) or c.get("op") not in ("all", "any", "condition"):
            r.error(path + ".completion", "bad_value", "completion.op attendu : all, any ou condition")
        elif c["op"] == "condition":
            _check_condition(r, c.get("condition"), path + ".completion.condition", ctx, 1)
        elif "actionIds" in c:
            if not isinstance(c["actionIds"], list):
                r.error(path + ".completion.actionIds", "bad_type", "liste attendue")
            else:
                for i, aid in enumerate(c["actionIds"]):
                    if aid not in ctx.step_actions.get(step.get("id") or "", set()):
                        r.error("%s.completion.actionIds[%d]" % (path, i), "missing_reference",
                                "action absente de l'étape : %s" % aid)
    if "loop" in step:
        loop = step["loop"]
        if not isinstance(loop, dict):
            r.error(path + ".loop", "bad_type", "objet attendu")
        else:
            target = ctx.step_order.get(loop.get("backTo") if isinstance(loop.get("backTo"), str) else "")
            if target is None:
                r.error(path + ".loop.backTo", "missing_reference", "étape de reprise inconnue")
            elif not _is_int(step.get("order")) or target >= step["order"]:
                r.error(path + ".loop.backTo", "invalid_loop", "la boucle doit revenir à une étape antérieure")
            mi = loop.get("maxIterations")
            if not (_is_int(mi) and 1 <= mi <= LIMITS["maxLoopIterations"]):
                r.error(path + ".loop.maxIterations", "invalid_loop",
                        "boucle non bornée : maxIterations de 1 à %d" % LIMITS["maxLoopIterations"])
            if "while" in loop:
                _check_condition(r, loop["while"], path + ".loop.while", ctx, 1)
    if "textKey" in step:
        _check_param(r, "textKey", step["textKey"], path + ".textKey", ctx)
    if "detailsKey" in step:
        _check_param(r, "textKey", step["detailsKey"], path + ".detailsKey", ctx)
    if "details" in step and not isinstance(step["details"], str):
        r.error(path + ".details", "bad_type", "texte attendu")
    if "zoneMapId" in step:
        _check_param(r, "mapId", step["zoneMapId"], path + ".zoneMapId", ctx)
    if "labels" in step:
        _check_param(r, "stringList", step["labels"], path + ".labels", ctx)
    for field in step:
        if field not in _STEP_KNOWN and not field.startswith("x-"):
            r.warn(path + "." + field, "unknown_field", "champ inconnu conservé")


def _find_cycle(guide, labels):
    edges = {}
    for step in guide.get("steps", []):
        if not isinstance(step, dict) or not isinstance(step.get("id"), str):
            continue
        out = []
        for ref in step.get("prerequisites", []) if isinstance(step.get("prerequisites"), list) else []:
            if isinstance(ref, str):
                if ref.startswith("label:"):
                    out.extend(labels.get(ref[6:], []))
                else:
                    out.append(ref)
            elif isinstance(ref, dict) and ref.get("guideId") == guide.get("guideId") and ref.get("packId") is None:
                if "stepId" in ref:
                    out.append(ref["stepId"])
                if "label" in ref:
                    out.extend(labels.get(ref["label"], []))
        edges[step["id"]] = out
    color, stack = {}, []

    def visit(node):
        color[node] = 1
        stack.append(node)
        for nxt in edges.get(node, []):
            if color.get(nxt) == 1:
                return stack[stack.index(nxt):] + [nxt]
            if nxt not in color and nxt in edges:
                found = visit(nxt)
                if found:
                    return found
        stack.pop()
        color[node] = 2
        return None

    for node in edges:
        if node not in color:
            found = visit(node)
            if found:
                return found
    return None


_TOP_KNOWN = {"schemaVersion", "packId", "revision", "localizationRevision", "game", "sourceLocale", "metadata",
              "texts", "guides", "transport", "integrity", "extensions"}
_GUIDE_KNOWN = {"guideId", "titleKey", "descriptionKey", "categories", "tags", "folder", "factions", "classes",
                "races", "level", "eligibility", "internal", "transitions", "steps", "extensions"}


def validate(pack):
    """Valide un pack lu par loads(). / Validates a pack read by loads()."""
    r = Report()
    if not isinstance(pack, dict):
        r.error("$", "bad_type", "objet JSON attendu")
        return r
    if pack.get("schemaVersion") != 1:
        r.error("$.schemaVersion", "unsupported_version", "schemaVersion 1 attendu")
    pid = pack.get("packId")
    if not isinstance(pid, str) or not ID_RE.match(pid) or len(pid) > 128:
        r.error("$.packId", "bad_id", "packId invalide")
    rev = pack.get("revision")
    if not isinstance(rev, str) or not rev or len(rev) > 64:
        r.error("$.revision", "bad_value", "revision (texte) attendue")
    if not isinstance(pack.get("game"), str):
        r.error("$.game", "missing_field", "game attendu")
    elif pack["game"] != "FOREVER":
        r.warn("$.game", "game_mismatch", "jeu déclaré « %s » : ce moteur vise WoW Forever" % pack["game"])
    if not isinstance(pack.get("sourceLocale"), str) or not LOCALE_RE.match(pack["sourceLocale"]):
        r.error("$.sourceLocale", "bad_value", "sourceLocale attendue (ex. frFR)")
    if "localizationRevision" in pack and not isinstance(pack["localizationRevision"], str):
        r.error("$.localizationRevision", "bad_type", "texte attendu")
    if "metadata" in pack and not isinstance(pack["metadata"], dict):
        r.error("$.metadata", "bad_type", "objet attendu")
    texts = pack.get("texts")
    if not isinstance(texts, dict):
        r.error("$.texts", "missing_field", "texts attendu (objet locale → clé → texte)")
        texts = {}
    else:
        for loc, mapping in texts.items():
            if not LOCALE_RE.match(loc):
                r.error("$.texts." + loc, "bad_value", "locale invalide")
            elif not isinstance(mapping, dict):
                r.error("$.texts." + loc, "bad_type", "objet clé → texte attendu")
            else:
                r.locales.append(loc)
                for key, text in mapping.items():
                    if not isinstance(text, str):
                        r.error("$.texts.%s.%s" % (loc, key), "bad_type", "texte attendu")
        r.locales.sort(key=lambda s: s.encode())
    if "integrity" in pack and not isinstance(pack["integrity"], dict):
        r.error("$.integrity", "bad_type", "objet attendu")
    for field in pack:
        if field not in _TOP_KNOWN and not field.startswith("x-"):
            r.warn("$." + field, "unknown_field", "champ inconnu conservé")
    guides = pack.get("guides")
    if not isinstance(guides, list):
        r.error("$.guides", "missing_field", "liste de guides attendue")
        return r
    if not guides:
        r.error("$.guides", "empty_pack", "pack vide : aucun guide à importer")
        return r
    guide_index = {}
    for guide in guides:
        if isinstance(guide, dict) and isinstance(guide.get("guideId"), str) and guide["guideId"] not in guide_index:
            steps, labels = set(), set()
            for step in guide.get("steps", []) if isinstance(guide.get("steps"), list) else []:
                if isinstance(step, dict) and isinstance(step.get("id"), str):
                    steps.add(step["id"])
                    for label in step.get("labels", []) if isinstance(step.get("labels"), list) else []:
                        labels.add(label)
            guide_index[guide["guideId"]] = {"steps": steps, "labels": labels, "internal": guide.get("internal") is True}
    used_keys, referenced, seen = {}, set(), set()
    for g, guide in enumerate(guides):
        gpath = "$.guides[%d]" % g
        if not isinstance(guide, dict):
            r.error(gpath, "bad_type", "guide attendu")
            continue
        info = {"guideId": guide.get("guideId"), "steps": 0, "actions": 0, "unsupported": 0, "unverified": 0,
                "status": "playable"}
        gid = guide.get("guideId")
        if not isinstance(gid, str) or not ID_RE.match(gid):
            r.error(gpath + ".guideId", "bad_id", "guideId invalide")
        elif gid in seen:
            r.error(gpath + ".guideId", "duplicate_id", "guideId en double : " + gid)
        else:
            seen.add(gid)
        ctx = _Ctx(pid, info, guide_index, used_keys)
        if "titleKey" not in guide:
            r.error(gpath + ".titleKey", "missing_field", "titleKey attendu")
        else:
            _check_param(r, "textKey", guide["titleKey"], gpath + ".titleKey", ctx)
        for field in ("categories", "tags", "folder", "classes", "races"):
            if field in guide:
                _check_param(r, "stringList", guide[field], gpath + "." + field, ctx)
        if "factions" in guide:
            if not isinstance(guide["factions"], list):
                r.error(gpath + ".factions", "bad_type", "liste attendue")
            else:
                for i, f in enumerate(guide["factions"]):
                    _check_param(r, "faction", f, "%s.factions[%d]" % (gpath, i), ctx)
        if "level" in guide:
            level = guide["level"]
            if not isinstance(level, dict):
                r.error(gpath + ".level", "bad_type", "objet attendu")
            else:
                for f in ("min", "max", "recommended"):
                    if f in level and not (_is_int(level[f]) and 1 <= level[f] <= 200):
                        r.error(gpath + ".level." + f, "bad_value", "niveau invalide")
                if _is_int(level.get("min")) and _is_int(level.get("max")) and level["min"] > level["max"]:
                    r.error(gpath + ".level", "bad_value", "min supérieur à max")
        if "eligibility" in guide:
            _check_condition(r, guide["eligibility"], gpath + ".eligibility", ctx, 1)
        if "internal" in guide and not isinstance(guide["internal"], bool):
            r.error(gpath + ".internal", "bad_type", "booléen attendu")
        if "descriptionKey" in guide:
            _check_param(r, "textKey", guide["descriptionKey"], gpath + ".descriptionKey", ctx)
        steps = guide.get("steps")
        if not isinstance(steps, list) or not steps:
            r.error(gpath + ".steps", "missing_field", "au moins une étape attendue")
        else:
            orders, labels_to_steps = set(), {}
            for s, step in enumerate(steps):
                spath = "%s.steps[%d]" % (gpath, s)
                if not isinstance(step, dict):
                    continue
                sid = step.get("id")
                if not isinstance(sid, str) or not ID_RE.match(sid):
                    r.error(spath + ".id", "bad_id", "identifiant d'étape invalide")
                elif sid in ctx.steps:
                    r.error(spath + ".id", "duplicate_id", "identifiant d'étape en double : " + sid)
                else:
                    ctx.steps.add(sid)
                order = step.get("order")
                if not (_is_int(order) and order >= 1):
                    r.error(spath + ".order", "bad_value", "order entier ≥ 1 attendu")
                elif order in orders:
                    r.error(spath + ".order", "duplicate_order", "order en double : %d" % order)
                else:
                    orders.add(order)
                    if isinstance(sid, str):
                        ctx.step_order[sid] = order
                for label in step.get("labels", []) if isinstance(step.get("labels"), list) else []:
                    if isinstance(label, str):
                        ctx.labels.add(label)
                        labels_to_steps.setdefault(label, []).append(sid)
            for s, step in enumerate(steps):
                _check_step(r, step, "%s.steps[%d]" % (gpath, s), ctx)
            info["steps"] = len(steps)
            cycle = _find_cycle(guide, labels_to_steps)
            if cycle:
                r.error(gpath + ".steps", "dependency_cycle", "cycle de dépendances : " + " > ".join(cycle))
        if "transitions" in guide:
            trans = guide["transitions"]
            if not isinstance(trans, list):
                r.error(gpath + ".transitions", "bad_type", "liste attendue")
            else:
                for t, tr in enumerate(trans):
                    tpath = "%s.transitions[%d]" % (gpath, t)
                    if not isinstance(tr, dict) or not isinstance(tr.get("to"), dict):
                        r.error(tpath, "bad_type", "{to: {guideId, stepId?}} attendu")
                        continue
                    _check_ref(r, tr["to"], tpath + ".to", ctx)
                    if tr["to"].get("packId") in (None, pid):
                        referenced.add(tr["to"].get("guideId") or "")
                    if "when" in tr:
                        _check_condition(r, tr["when"], tpath + ".when", ctx, 1)
                    if "labelKey" in tr:
                        _check_param(r, "textKey", tr["labelKey"], tpath + ".labelKey", ctx)
        for field in guide:
            if field not in _GUIDE_KNOWN and not field.startswith("x-"):
                r.warn(gpath + "." + field, "unknown_field", "champ inconnu conservé")
        info["actions"] = len(ctx.action_ids)
        if info["unsupported"] > 0 or info["unverified"] > 0:
            info["status"] = "partial"
        info["internal"] = guide.get("internal") is True
        r.guides.append(info)
        r.counts["guides"] += 1
        r.counts["playable" if info["status"] == "playable" else "partial"] += 1
    for info in r.guides:
        if info["internal"] and (info["guideId"] or "") not in referenced:
            r.warn("$.guides", "unreferenced_internal", "guide interne jamais référencé : %s" % info["guideId"])
    if "transport" in pack:
        links = pack["transport"]
        if not isinstance(links, list):
            r.error("$.transport", "bad_type", "liste attendue")
        else:
            ctx = _Ctx(pid, {"unverified": 0, "unsupported": 0}, {}, {})
            for i, link in enumerate(links):
                p = "$.transport[%d]" % i
                if not isinstance(link, dict) or not isinstance(link.get("id"), str):
                    r.error(p, "bad_type", "liaison {id, fromMapId, toMapId, mode} attendue")
                    continue
                for f in ("fromMapId", "toMapId"):
                    _check_param(r, "mapId", link.get(f), p + "." + f, ctx)
                if link.get("mode") not in REGISTRY["transportModes"] and link.get("mode") not in ("walk", "flight"):
                    r.error(p + ".mode", "bad_value", "mode inconnu")
                if "verification" in link and link["verification"] not in REGISTRY["verification"]:
                    r.error(p + ".verification", "bad_value", "statut inconnu")
                if "faction" in link:
                    _check_param(r, "faction", link["faction"], p + ".faction", ctx)
                if "durationSeconds" in link and not (_is_int(link["durationSeconds"]) and link["durationSeconds"] >= 0):
                    r.error(p + ".durationSeconds", "bad_value", "durée invalide")
    total = len(used_keys)
    for loc in r.locales:
        mapping = texts[loc]
        r.coverage[loc] = {"present": sum(1 for k in used_keys if k in mapping), "total": total}
    source = texts.get(pack.get("sourceLocale")) if isinstance(pack.get("sourceLocale"), str) else None
    missing = 0
    for key, path in used_keys.items():
        found = any(key in texts[loc] for loc in r.locales)
        if not found:
            missing += 1
            if missing <= 50:
                r.warn(path, "missing_text", "clé de texte absente de toutes les langues : " + key)
        elif isinstance(source, dict) and key not in source:
            r.warn(path, "missing_source_text", "clé absente de la langue source : " + key)
    r.missing_texts = missing
    r.used_keys = used_keys
    return r


def check_integrity(pack, digest, report):
    integrity = pack.get("integrity")
    if not isinstance(integrity, dict):
        return True
    ok = True
    if "topologyHash" in integrity and integrity["topologyHash"] != digest["topology"]:
        report.error("$.integrity.topologyHash", "checksum_mismatch", "empreinte de topologie incorrecte (données modifiées ?)")
        ok = False
    if "textsHash" in integrity and integrity["textsHash"] != digest["texts"]:
        report.error("$.integrity.textsHash", "checksum_mismatch", "empreinte des textes incorrecte")
        ok = False
    return ok


def read_pack_text(text):
    """Texte (avec ou sans enveloppe) → pack. Lève PackError. / Text → pack."""
    items = parse_envelopes(text)
    if not items:
        raise PackError("empty", "rien à lire")
    first = items[0]
    if first.get("error"):
        raise first["error"]
    if first["kind"] != "pack":
        raise PackError("not_a_pack", "le texte n'est pas un pack (%s)" % first["kind"])
    return first["value"]


def report_text(report, lang="fr"):
    """Rapport lisible. / Human-readable report."""
    fr = lang != "en"
    lines = []
    c = report.counts
    lines.append(("Guides : %d (jouables : %d, partiels : %d) · étapes : %d · actions : %d"
                  if fr else "Guides: %d (playable: %d, partial: %d) · steps: %d · actions: %d")
                 % (c["guides"], c["playable"], c["partial"], c["steps"], c["actions"]))
    lines.append(("Actions manuelles : %d · inconnues : %d · coordonnées non vérifiées : %d"
                  if fr else "Manual actions: %d · unknown: %d · unverified coordinates: %d")
                 % (c["manual"], c["unsupported"], c["unverified"]))
    for loc in report.locales:
        cov = report.coverage.get(loc, {"present": 0, "total": 0})
        lines.append(("Textes %s : %d/%d" if fr else "Texts %s: %d/%d") % (loc, cov["present"], cov["total"]))
    for err in report.errors:
        lines.append(("ERREUR %s : %s (%s)" if fr else "ERROR %s: %s (%s)") % (err["path"], err["message"], err["code"]))
    for warn in report.warnings[:200]:
        lines.append(("Avertissement %s : %s (%s)" if fr else "Warning %s: %s (%s)") % (warn["path"], warn["message"], warn["code"]))
    if len(report.warnings) > 200:
        lines.append("… %d" % (len(report.warnings) - 200))
    lines.append(("Résultat : valide (données conformes au contrat ; jouabilité réelle à vérifier en jeu)."
                  if fr else "Result: valid (contract-conformant data; actual playability to be checked in game).")
                 if report.ok else ("Résultat : INVALIDE, rien ne doit être importé." if fr else "Result: INVALID, nothing must be imported."))
    return "\n".join(lines)
