#!/usr/bin/env python3
# =============================================================================
# Shadsun Quest Export — tools/import_pack.py
# Created by Tarak Ben Abda – décembre 2026
# FR : Outil local de conversion vers le pack natif, avec un registre
#      d'adaptateurs indépendant du moteur de l'add-on :
#        detect(octets) → profil reconnu ou None (jamais d'après l'extension)
#        read(octets, clé, limites) → représentation intermédiaire
#        normalize(intermédiaire) → pack natif + rapport de couverture
#        validate(pack) → rapport du contrat ; write(pack, dossier)
#      Profils livrés :
#        - native            : #SQE-GUIDE-PACK v1 ou JSON du contrat ;
#        - sqe-route-v1      : itinéraires #SQE-ITINERAIRE v1 / #SQE-ROUTE v1 ;
#        - synthetic-protected-v1 : PROFIL FICTIF DE TEST, documenté dans
#          docs/IMPORT-FICHIERS-PROTEGES.md. Il ne correspond à aucun format
#          réel ; aucune compatibilité avec un fichier protégé réel n'est
#          revendiquée avant la recette avec le fichier et la clé fournis.
#      Clé : saisie masquée (getpass) uniquement ; jamais en argument, en
#      variable d'environnement, dans un fichier, un journal ou la sortie.
# EN : Local conversion tool with an adapter registry (native, v1 routes,
#      a fictional protected test profile). Key via masked prompt only.
# Usage : python3 tools/import_pack.py FICHIER --out DOSSIER [--profile auto|native|sqe-route-v1|synthetic-protected-v1]
#         python3 tools/import_pack.py --list-profiles
# =============================================================================
import argparse
import base64
import getpass
import hashlib
import hmac
import os
import re
import sys
import zlib

import sqe_pack as S
import build_pack
import prepare_pack

DEFAULT_LIMITS = {"maxInputBytes": 64 * 1024 * 1024, "maxDecompressedBytes": 64 * 1024 * 1024,
                  "maxKdfIterations": 2000000}


class AdapterError(Exception):
    pass


# -----------------------------------------------------------------------------
# Profil natif / native profile
# -----------------------------------------------------------------------------
class NativeAdapter:
    name = "native"
    needs_key = False

    def detect(self, data):
        head = data.lstrip(b"\xef\xbb\xbf \t\r\n")[:40]
        return head.startswith(b"#SQE-GUIDE-PACK v1") or head.startswith(b"{")

    def read(self, data, key, limits):
        return S.read_pack_text(S.decode_bytes(data))

    def normalize(self, intermediate, metadata=None):
        return intermediate, {"converted": 0, "unsupported": [], "notes": []}


# -----------------------------------------------------------------------------
# Itinéraires v1 / v1 routes
# -----------------------------------------------------------------------------
class RouteV1Adapter:
    name = "sqe-route-v1"
    needs_key = False

    def detect(self, data):
        return re.search(rb"#SQE-(ITINERAIRE|ROUTE) v1", data[:4096]) is not None

    def read(self, data, key, limits):
        return S.decode_bytes(data)

    def normalize(self, intermediate, metadata=None):
        metadata = metadata or {}
        pack = build_pack.build(intermediate, metadata.get("packId", "converted.routes"), metadata.get("title"),
                                metadata.get("locale", "frFR"))
        return pack, {"converted": sum(len(g["steps"]) for g in pack["guides"]), "unsupported": [], "notes": []}


# -----------------------------------------------------------------------------
# Profil FICTIF de test / FICTIONAL test profile
# Enveloppe :
#   #SQE-SYNTHETIC-PROTECTED v1
#   kdf=pbkdf2-sha256;iter=<n>;salt=<b64>;nonce=<b64>;tag=<b64>
#   <base64 du chiffré, lignes quelconques>
#   #END
# Clés : PBKDF2-HMAC-SHA256(clé, sel, n) → 64 octets (chiffrement | MAC).
# Intégrité : HMAC-SHA256(MAC, ligne d'en-tête + chiffré), vérifiée AVANT tout
# déchiffrement. Chiffrement de test : flux HMAC-SHA256(clé, nonce‖compteur)
# XOR (compression zlib bornée). Démonstration de l'architecture uniquement.
# Contenu intermédiaire : lignes « PACK id|révision|locale|titre »,
# « GUIDE id|titre », « STEP id|type|texte|clé=valeur;… », autres directives
# conservées et signalées.
# -----------------------------------------------------------------------------
SYN_HEADER = b"#SQE-SYNTHETIC-PROTECTED v1"


def _keystream(key, nonce, length):
    out, counter = bytearray(), 0
    while len(out) < length:
        out += hmac.new(key, nonce + counter.to_bytes(8, "big"), hashlib.sha256).digest()
        counter += 1
    return bytes(out[:length])


def _derive(secret, salt, iterations):
    material = hashlib.pbkdf2_hmac("sha256", secret.encode("utf-8"), salt, iterations, 64)
    return material[:32], material[32:]


def _bounded_decompress(data, maximum):
    decomp = zlib.decompressobj()
    out = decomp.decompress(data, maximum + 1)
    if len(out) > maximum or decomp.unconsumed_tail:
        raise AdapterError("décompression refusée : taille maximale dépassée (bombe de compression ?)")
    out += decomp.flush()
    if len(out) > maximum:
        raise AdapterError("décompression refusée : taille maximale dépassée")
    if not decomp.eof:
        raise AdapterError("données compressées incomplètes")
    return out


def make_synthetic(plain_text, secret, iterations=20000, salt=None, nonce=None):
    """Fabrique un fichier fictif protégé (tests uniquement)."""
    salt = salt or os.urandom(16)
    nonce = nonce or os.urandom(12)
    enc_key, mac_key = _derive(secret, salt, iterations)
    compressed = zlib.compress(plain_text.encode("utf-8"), 9)
    cipher = bytes(a ^ b for a, b in zip(compressed, _keystream(enc_key, nonce, len(compressed))))
    params = "kdf=pbkdf2-sha256;iter=%d;salt=%s;nonce=%s" % (iterations, base64.b64encode(salt).decode(),
                                                             base64.b64encode(nonce).decode())
    tag = hmac.new(mac_key, params.encode() + cipher, hashlib.sha256).digest()
    body = base64.b64encode(cipher).decode()
    lines = [body[i:i + 76] for i in range(0, len(body), 76)]
    return "\n".join([SYN_HEADER.decode(), params + ";tag=" + base64.b64encode(tag).decode()] + lines + ["#END"]) + "\n"


class SyntheticProtectedAdapter:
    name = "synthetic-protected-v1"
    needs_key = True

    def detect(self, data):
        return data.lstrip(b"\xef\xbb\xbf \t\r\n").startswith(SYN_HEADER)

    def read(self, data, key, limits):
        if not key:
            raise AdapterError("clé requise pour ce profil")
        text = data.decode("ascii", errors="strict").strip().splitlines()
        if len(text) < 3 or text[0].strip() != SYN_HEADER.decode() or text[-1].strip() != "#END":
            raise AdapterError("enveloppe du profil fictif invalide")
        fields = {}
        for item in text[1].strip().split(";"):
            if "=" not in item:
                raise AdapterError("en-tête du profil fictif invalide")
            name, value = item.split("=", 1)
            fields[name] = value
        if fields.get("kdf") != "pbkdf2-sha256":
            raise AdapterError("dérivation de clé non prise en charge")
        try:
            iterations = int(fields["iter"])
            salt, nonce = base64.b64decode(fields["salt"], validate=True), base64.b64decode(fields["nonce"], validate=True)
            tag = base64.b64decode(fields["tag"], validate=True)
            cipher = base64.b64decode("".join(line.strip() for line in text[2:-1]), validate=True)
        except (KeyError, ValueError) as exc:
            raise AdapterError("en-tête ou contenu illisible") from exc
        if not 1000 <= iterations <= limits["maxKdfIterations"]:
            raise AdapterError("nombre d'itérations hors limites")
        enc_key, mac_key = _derive(key, salt, iterations)
        params = text[1].strip().rsplit(";tag=", 1)[0]
        expected = hmac.new(mac_key, params.encode() + cipher, hashlib.sha256).digest()
        if not hmac.compare_digest(expected, tag):
            raise AdapterError("clé incorrecte ou données altérées (contrôle d'intégrité en échec) : rien n'a été produit")
        compressed = bytes(a ^ b for a, b in zip(cipher, _keystream(enc_key, nonce, len(cipher))))
        plain = _bounded_decompress(compressed, limits["maxDecompressedBytes"])
        return S.decode_bytes(plain)

    def normalize(self, intermediate, metadata=None):
        lines = intermediate.splitlines()
        if not lines or lines[0].strip() != "SYNTHETIC-GUIDES 1":
            raise AdapterError("contenu intermédiaire du profil fictif invalide")
        pack, guide, coverage = None, None, {"converted": 0, "unsupported": [], "notes": []}
        texts = {}
        for number, raw in enumerate(lines[1:], 2):
            line = raw.strip()
            if not line:
                continue
            word, _, rest = line.partition(" ")
            cols = rest.split("|")
            if word == "PACK" and len(cols) >= 4:
                locale = cols[2]
                texts = {}
                pack = {"schemaVersion": 1, "packId": cols[0], "revision": cols[1], "game": "FOREVER",
                        "sourceLocale": locale, "metadata": {"title": cols[3], "provenance": "synthetic-protected-v1",
                                                             "testOnly": True},
                        "texts": {locale: texts}, "guides": []}
            elif word == "GUIDE" and pack is not None and len(cols) >= 2:
                guide = {"guideId": cols[0], "titleKey": cols[0] + ".title", "steps": []}
                texts[cols[0] + ".title"] = cols[1]
                pack["guides"].append(guide)
            elif word == "STEP" and guide is not None and len(cols) >= 3:
                params = dict(item.split("=", 1) for item in cols[3].split(";") if "=" in item) if len(cols) > 3 else {}
                sid, kind, label = cols[0], cols[1], cols[2]
                key = "%s.%s" % (guide["guideId"], sid)
                texts[key] = label
                action = {"id": key + ".a", "textKey": key}
                if kind == "note":
                    action["type"] = "note"
                elif kind == "goto" and {"map", "x", "y"} <= params.keys():
                    action.update(type="navigate", coords={"kind": "map_percent", "mapId": int(params["map"]),
                                                           "x": float(params["x"]), "y": float(params["y"]),
                                                           "verification": "unverified", "source": "synthetic"})
                elif kind in ("accept", "turnin", "objective") and "q" in params:
                    action.update(type={"accept": "acceptQuest", "turnin": "turnInQuest",
                                        "objective": "questObjective"}[kind], questId=int(params["q"]))
                    if kind == "objective" and "i" in params:
                        action["objectiveIndex"] = int(params["i"])
                else:
                    action.update(type="manual", extensions={"originalDirective": kind, "raw": line})
                    coverage["unsupported"].append("ligne %d : %s" % (number, kind))
                guide["steps"].append({"id": sid, "order": len(guide["steps"]) + 1, "actions": [action]})
                coverage["converted"] += 1
            else:
                coverage["unsupported"].append("ligne %d : directive inconnue conservée en note" % number)
                coverage["notes"].append(line)
        if pack is None:
            raise AdapterError("aucun pack décrit")
        if coverage["notes"]:
            pack["extensions"] = {"unparsedDirectives": coverage["notes"]}
        return pack, coverage


ADAPTERS = [SyntheticProtectedAdapter(), RouteV1Adapter(), NativeAdapter()]


def detect(data):
    for adapter in ADAPTERS:
        if adapter.detect(data):
            return adapter
    return None


def convert(data, key=None, profile="auto", metadata=None, limits=None):
    """Octets → (pack, rapport de validation, couverture, profil)."""
    limits = dict(DEFAULT_LIMITS, **(limits or {}))
    if len(data) > limits["maxInputBytes"]:
        raise AdapterError("fichier trop volumineux")
    adapter = detect(data) if profile == "auto" else next((a for a in ADAPTERS if a.name == profile), None)
    if adapter is None:
        raise AdapterError("format non reconnu (aucun profil ne correspond ; l'extension n'est pas utilisée)")
    if profile != "auto" and not adapter.detect(data):
        raise AdapterError("le fichier ne correspond pas au profil « %s »" % profile)
    intermediate = adapter.read(data, key, limits)
    pack, coverage = adapter.normalize(intermediate, metadata)
    report = S.validate(pack)
    return pack, report, coverage, adapter.name


def main(argv=None):
    parser = argparse.ArgumentParser(description="Convertit un fichier de guides en pack natif (local, hors ligne)")
    parser.add_argument("file", nargs="?")
    parser.add_argument("--out")
    parser.add_argument("--profile", default="auto")
    parser.add_argument("--pack-id", help="pour les itinéraires v1 / for v1 routes")
    parser.add_argument("--fragment-size", type=int, default=200000)
    parser.add_argument("--list-profiles", action="store_true")
    args = parser.parse_args(argv)
    if args.list_profiles:
        for adapter in ADAPTERS:
            print("%-26s clé : %s" % (adapter.name, "oui" if adapter.needs_key else "non"))
        print("Profil « synthetic-protected-v1 » : fictif, réservé aux tests.")
        return 0
    if not args.file or not args.out:
        parser.error("FICHIER et --out sont requis")
    with open(args.file, "rb") as handle:
        data = handle.read()
    adapter = detect(data) if args.profile == "auto" else next((a for a in ADAPTERS if a.name == args.profile), None)
    key = None
    if adapter is not None and adapter.needs_key:
        key = getpass.getpass("Clé (saisie masquée) : ")
    try:
        pack, report, coverage, name = convert(data, key, args.profile, {"packId": args.pack_id} if args.pack_id else None)
    except (AdapterError, S.PackError) as exc:
        print("Échec : %s" % exc)
        return 1
    finally:
        key = None
    print("Profil : %s · étapes converties : %d · non prises en charge : %d" % (name, coverage["converted"], len(coverage["unsupported"])))
    for item in coverage["unsupported"][:50]:
        print("  - " + item)
    if not report.ok:
        print(S.report_text(report))
        return 1
    report, written = prepare_pack.prepare(pack, args.out, args.fragment_size, "fr", args.file)
    print(S.report_text(report))
    for path in written:
        print("Écrit : " + path)
    return 0


if __name__ == "__main__":
    sys.exit(main())
