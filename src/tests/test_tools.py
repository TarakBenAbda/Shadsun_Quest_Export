#!/usr/bin/env python3
# =============================================================================
# Shadsun Quest Export — tests/test_tools.py
# Created by Tarak Ben Abda – décembre 2026
# FR : Tests des outils hors jeu (tools/) : lecture stricte, forme canonique,
#      parité des empreintes avec le moteur Lua, validation, préparation et
#      fragments, conversion v1, profil protégé FICTIF (clé, altération,
#      compression bornée, clé jamais écrite), localisation. Données fictives.
# EN : Offline tools tests (synthetic data only).
# Usage : python3 test_tools.py
# =============================================================================
import copy
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

import sqe_pack as S  # noqa: E402
import build_pack  # noqa: E402
import import_pack  # noqa: E402
import prepare_pack  # noqa: E402
import localize_pack  # noqa: E402

FIXTURE = os.path.join(HERE, "fixtures", "demo_pack.json")
LUA = shutil.which("lua5.1")


def load_fixture():
    with open(FIXTURE, "rb") as handle:
        return S.loads(S.decode_bytes(handle.read()))[0]


def rich_pack():
    """Pack fictif plus riche : conditions, dépendances, boucle, transport."""
    return {
        "schemaVersion": 1, "packId": "test.rich", "revision": "3", "game": "FOREVER", "sourceLocale": "frFR",
        "metadata": {"title": "Pack fictif riche", "author": "Tests", "testOnly": True},
        "texts": {"frFR": {"t": "Guide fictif riche", "a": "Accepter la quête fictive", "b": "Tuer 3 créatures « test »",
                           "c": "Rendre la quête fictive", "n": "Note | avec |cffff0000couleur|r"},
                  "enUS": {"t": "Rich fictional guide", "a": "Accept the fictional quest"}},
        "transport": [{"id": "boat1", "fromMapId": 1001, "toMapId": 1002, "mode": "boat", "verification": "unverified"}],
        "guides": [{
            "guideId": "main", "titleKey": "t", "factions": ["Alliance"], "level": {"min": 10, "max": 12},
            "transitions": [{"to": {"guideId": "next"}}],
            "steps": [
                {"id": "s1", "order": 1, "labels": ["start"], "actions": [{"id": "a1", "type": "acceptQuest", "questId": 900001, "textKey": "a"}]},
                {"id": "s2", "order": 2, "prerequisites": ["s1"], "actions": [
                    {"id": "a2", "type": "questObjective", "questId": 900001, "objectiveIndex": 1, "count": 3, "textKey": "b",
                     "targets": [{"names": {"frFR": "Créature fictive", "enUS": "Fictional creature"}}],
                     "coords": {"kind": "map_percent", "mapId": 1001, "x": 45.2, "y": 60.75, "radius": 20, "radiusUnit": "yards", "verification": "verified"}}],
                 "loop": {"backTo": "s1", "while": {"op": "not", "arg": {"op": "questComplete", "questId": 900001}}, "maxIterations": 3}},
                {"id": "s3", "order": 3, "prerequisites": ["label:start"], "actions": [{"id": "a3", "type": "turnInQuest", "questId": 900001, "textKey": "c"}]},
            ]}, {
            "guideId": "next", "titleKey": "t", "internal": True,
            "steps": [{"id": "n1", "order": 1, "actions": [{"id": "n1a", "type": "note", "textKey": "n"}]}]}],
    }


class StrictJson(unittest.TestCase):
    def test_rejections(self):
        cases = [('{"a":1,"a":2}', "duplicate_key", "$.a"), ('[1,]', "unexpected_character", None),
                 ('{"a":01}', "expected_comma", None), ('"\x01"', "control_character", None),
                 ('[NaN]', "unexpected_character", None), ('{} x', "trailing_data", None),
                 ('"\\ud800"', "lone_surrogate", None), ('[1.]', "bad_number", None),
                 ('{"guides":[{"steps":[{"id":1,"id":2}]}]}', "duplicate_key", "$.guides[0].steps[0].id")]
        for text, code, path in cases:
            with self.assertRaises(S.PackError) as ctx:
                S.loads(text)
            self.assertEqual(ctx.exception.code, code, text)
            if path:
                self.assertEqual(ctx.exception.path, path)
        with self.assertRaises(S.PackError) as ctx:
            S.decode_bytes(b'"\xff"')
        self.assertEqual(ctx.exception.code, "invalid_utf8")
        with self.assertRaises(S.PackError) as ctx:
            S.loads("[" * 70 + "]" * 70)
        self.assertEqual(ctx.exception.code, "too_deep")

    def test_canonical(self):
        value = S.loads('{"b":[1,2.5,-0,1e3,{"x":null}],"a":"é\\u00e9","d":{},"e":[]}')[0]
        self.assertEqual(S.canonical(value), '{"a":"éé","b":[1,2.5,0,1000,{"x":null}],"d":{},"e":[]}')
        self.assertEqual(S.canonical(S.loads("[0.1,45.2,1e-7,123456789.125]")[0]), "[0.1,45.2,1e-07,123456789.125]")
        self.assertEqual(S.canonical(["a\"b\\c\n\t\x01"]), '["a\\"b\\\\c\\n\\t\\u0001"]')


@unittest.skipUnless(LUA, "lua5.1 absent")
class LuaParity(unittest.TestCase):
    def lua(self, path):
        out = subprocess.run([LUA, os.path.join(HERE, "lua_hash.lua"), path], capture_output=True, text=True, check=True)
        return out.stdout.strip().split("\t")

    def compare(self, pack_text):
        with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False, encoding="utf-8") as handle:
            handle.write(pack_text)
            path = handle.name
        try:
            lua = self.lua(path)
            pack = S.loads(pack_text)[0]
            report = S.validate(pack)
            digest = S.hashes(pack)
            codes = ",".join(sorted("%s@%s" % (e["code"], e["path"]) for e in report.errors))
            self.assertEqual(lua[0], S.sha256(S.canonical(pack)))
            self.assertEqual(lua[1], digest["topology"])
            self.assertEqual(lua[2], digest["texts"])
            self.assertEqual(lua[3], "ok" if report.ok else "ko")
            self.assertEqual(lua[4] if len(lua) > 4 else "", codes)
        finally:
            os.unlink(path)

    def test_fixture_and_rich(self):
        with open(FIXTURE, encoding="utf-8") as handle:
            self.compare(handle.read())
        self.compare(json.dumps(rich_pack(), ensure_ascii=False, indent=2))

    def test_invalid_reports_match(self):
        bad = rich_pack()
        bad["guides"][0]["steps"][0]["prerequisites"] = ["s3"]
        bad["guides"][0]["steps"][2]["prerequisites"] = ["s1"]
        bad["guides"][0]["steps"][1]["actions"][0]["coords"]["x"] = 140
        self.compare(json.dumps(bad, ensure_ascii=False))


class Validation(unittest.TestCase):
    def codes(self, pack):
        return {e["code"] for e in S.validate(pack).errors}

    def test_valid(self):
        self.assertTrue(S.validate(load_fixture()).ok)
        report = S.validate(rich_pack())
        self.assertTrue(report.ok, report.errors)
        self.assertEqual(report.counts["guides"], 2)
        self.assertEqual(report.coverage["enUS"]["present"], 2)

    def test_errors(self):
        pack = rich_pack()
        pack["guides"] = []
        self.assertIn("empty_pack", self.codes(pack))
        pack = rich_pack()
        pack["guides"][0]["steps"][1]["id"] = "s1"
        self.assertIn("duplicate_id", self.codes(pack))
        pack = rich_pack()
        pack["guides"][0]["steps"][0]["prerequisites"] = ["s3"]
        self.assertIn("dependency_cycle", self.codes(pack))
        pack = rich_pack()
        pack["guides"][0]["steps"][1]["loop"]["maxIterations"] = 0
        self.assertIn("invalid_loop", self.codes(pack))
        pack = rich_pack()
        pack["guides"][0]["steps"][1]["actions"][0]["coords"]["y"] = -1
        self.assertIn("invalid_coordinates", self.codes(pack))
        pack = rich_pack()
        pack["guides"][0]["steps"][2]["prerequisites"] = ["inconnue"]
        self.assertIn("missing_reference", self.codes(pack))
        pack = rich_pack()
        pack["schemaVersion"] = 2
        self.assertIn("unsupported_version", self.codes(pack))

    def test_unknown_kept_as_warning(self):
        pack = rich_pack()
        pack["guides"][0]["steps"][0]["actions"].append({"id": "x1", "type": "teleportMagic", "textKey": "a"})
        report = S.validate(pack)
        self.assertTrue(report.ok)
        self.assertIn("unsupported_action", {w["code"] for w in report.warnings})
        self.assertEqual(report.guides[0]["status"], "partial")

    def test_integrity(self):
        pack = rich_pack()
        digest = S.hashes(pack)
        pack["integrity"] = {"topologyHash": digest["topology"], "textsHash": digest["texts"]}
        report = S.validate(pack)
        self.assertTrue(S.check_integrity(pack, S.hashes(pack), report))
        pack["guides"][0]["steps"][0]["actions"][0]["questId"] = 900002
        report = S.validate(pack)
        self.assertFalse(S.check_integrity(pack, S.hashes(pack), report))
        self.assertIn("checksum_mismatch", {e["code"] for e in report.errors})

    def test_texts_do_not_change_topology(self):
        pack = rich_pack()
        before = S.hashes(pack)
        pack["texts"]["enUS"]["b"] = "Kill 3 « test » creatures"
        after = S.hashes(pack)
        self.assertEqual(before["topology"], after["topology"])
        self.assertNotEqual(before["texts"], after["texts"])


class PrepareAndParts(unittest.TestCase):
    def test_prepare_fragments_roundtrip(self):
        pack = rich_pack()
        steps = pack["guides"][0]["steps"]
        for i in range(4, 400):
            pack["texts"]["frFR"]["k%d" % i] = "Étape fictive numéro %d — texte accentué éàç" % i
            steps.append({"id": "s%d" % i, "order": i, "actions": [{"id": "a%d" % i, "type": "note", "textKey": "k%d" % i}]})
        out = tempfile.mkdtemp()
        try:
            report, written = prepare_pack.prepare(pack, out, fragment_size=4096)
            self.assertTrue(report.ok)
            parts_file = [p for p in written if p.endswith(".parts.txt")][0]
            with open(parts_file, encoding="utf-8") as handle:
                items = S.parse_envelopes(handle.read())
            self.assertTrue(len(items) > 3 and all(i["kind"] == "part" for i in items))
            items.reverse()  # ordre inversé / reversed order
            data = "".join(i["value"]["data"] for i in sorted(items, key=lambda i: i["value"]["part"]))
            self.assertEqual(S.sha256(data), items[0]["value"]["sha256"])
            rebuilt = S.read_pack_text(data)
            self.assertEqual(S.hashes(rebuilt)["topology"], S.hashes(pack)["topology"])
            self.assertTrue(S.check_integrity(rebuilt, S.hashes(rebuilt), S.validate(rebuilt)))
        finally:
            shutil.rmtree(out)


class Adapters(unittest.TestCase):
    PLAIN = ("SYNTHETIC-GUIDES 1\nPACK synth.demo|1|frFR|Pack protégé fictif\nGUIDE g1|Guide protégé fictif\n"
             "STEP s1|note|Lire la note de test\nSTEP s2|goto|Aller au point fictif|map=1001;x=40.5;y=22\n"
             "STEP s3|accept|Accepter la quête fictive|q=900001\nSTEP s4|danser|Directive inconnue\nMYSTERE x\n")
    SECRET = "clé-de-test-fictive"

    def test_good_key(self):
        data = import_pack.make_synthetic(self.PLAIN, self.SECRET, iterations=2000).encode()
        pack, report, coverage, name = import_pack.convert(data, self.SECRET)
        self.assertEqual(name, "synthetic-protected-v1")
        self.assertTrue(report.ok, report.errors)
        self.assertEqual(len(pack["guides"][0]["steps"]), 4)
        self.assertEqual(len(coverage["unsupported"]), 2)
        self.assertEqual(pack["guides"][0]["steps"][3]["actions"][0]["type"], "manual")

    def test_wrong_key_and_tamper(self):
        data = import_pack.make_synthetic(self.PLAIN, self.SECRET, iterations=2000)
        with self.assertRaises(import_pack.AdapterError):
            import_pack.convert(data.encode(), "mauvaise-clé")
        lines = data.splitlines()
        body = list(lines[2])
        body[5] = "A" if body[5] != "A" else "B"
        lines[2] = "".join(body)
        with self.assertRaises(import_pack.AdapterError):
            import_pack.convert("\n".join(lines).encode(), self.SECRET)
        with self.assertRaises(import_pack.AdapterError):
            import_pack.convert(data.encode(), None)

    def test_bounded_decompression(self):
        bomb = "SYNTHETIC-GUIDES 1\n" + "A" * 3_000_000
        data = import_pack.make_synthetic(bomb, self.SECRET, iterations=2000).encode()
        with self.assertRaises(import_pack.AdapterError) as ctx:
            import_pack.convert(data, self.SECRET, limits={"maxDecompressedBytes": 1_000_000})
        self.assertIn("décompression", str(ctx.exception))

    def test_key_never_written(self):
        data = import_pack.make_synthetic(self.PLAIN, self.SECRET, iterations=2000).encode()
        pack, report, coverage, name = import_pack.convert(data, self.SECRET)
        out = tempfile.mkdtemp()
        try:
            prepare_pack.prepare(pack, out)
            for fname in os.listdir(out):
                with open(os.path.join(out, fname), encoding="utf-8") as handle:
                    self.assertNotIn(self.SECRET, handle.read())
        finally:
            shutil.rmtree(out)

    def test_unknown_format_and_profile_mismatch(self):
        with self.assertRaises(import_pack.AdapterError):
            import_pack.convert(b"PK\x03\x04 binary")
        with self.assertRaises(import_pack.AdapterError):
            import_pack.convert(b"{}", profile="synthetic-protected-v1")

    def test_route_v1(self):
        text = ("#SQE-ITINERAIRE v1\ntitre: Test v1\n1 | accepter | Rives Claires #2548 | 55 72.8 | Benjy | quete:94614\n"
                "2 | tuer | Rives Claires #2548 | 40 40 | Murlocs | quete:94614 | cible:Oracle, Guerrier\n"
                "3 | vol | Les Paluns #1437 | | Vol\n4 | aller | Hurlevent | 10 10 | Sans carte\n#FIN\n")
        pack, report, coverage, name = import_pack.convert(text.encode(), metadata={"packId": "v1.test"})
        self.assertEqual(name, "sqe-route-v1")
        self.assertTrue(report.ok, report.errors)
        actions = [s["actions"][0] for s in pack["guides"][0]["steps"]]
        self.assertEqual(actions[0]["type"], "acceptQuest")
        self.assertEqual(len(actions[1]["targets"]), 2)
        self.assertEqual(actions[2]["toMapId"], 1437)
        self.assertNotIn("coords", actions[3])  # zone sans numéro : pas de coordonnées devinées


class Localization(unittest.TestCase):
    def test_extract_apply_check(self):
        pack = rich_pack()
        sheet = localize_pack.extract(pack, "enUS")
        entries = {e["key"]: e for e in sheet["entries"]}
        self.assertEqual(entries["a"]["target"], "Accept the fictional quest")
        self.assertEqual(entries["b"]["target"], "")
        self.assertEqual(entries["n"]["tokens"], ["|cffff0000", "|r"])
        entries["b"]["target"] = "Kill 3 « test » creatures"
        entries["n"]["target"] = "Note without colour"  # jetons perdus : refus
        entries["c"]["target"] = "Turn in the fictional quest"
        updated, envelope_value, applied, problems = localize_pack.apply(pack, sheet)
        self.assertEqual(applied, 4)  # 2 existantes + 2 nouvelles
        self.assertEqual(len(problems), 1)
        self.assertEqual(S.hashes(updated)["topology"], S.hashes(pack)["topology"])
        self.assertEqual(updated["texts"]["enUS"]["b"], "Kill 3 « test » creatures")
        self.assertNotIn("n", envelope_value["texts"])
        report = localize_pack.check(updated)
        self.assertIn("enUS : 4/5", report)

    def test_wrong_topology_refused(self):
        pack = rich_pack()
        sheet = localize_pack.extract(pack, "enUS")
        pack["guides"][0]["steps"][0]["actions"][0]["questId"] = 900009
        with self.assertRaises(SystemExit):
            localize_pack.apply(pack, sheet)

    def test_fixture_bilingual(self):
        sheet = localize_pack.extract(load_fixture(), "enUS")
        self.assertTrue(all(e["target"] for e in sheet["entries"]))


class PublishedSchemas(unittest.TestCase):
    """Schémas publiés à jour et cohérents avec les outils. / Published schemas."""

    @classmethod
    def setUpClass(cls):
        try:
            import jsonschema  # noqa: F401
            from referencing import Registry, Resource
        except ImportError:
            raise unittest.SkipTest("jsonschema absent")
        import glob
        import jsonschema
        cls.schemas = {os.path.basename(p): json.load(open(p, encoding="utf-8")) for p in glob.glob(os.path.join(ROOT, "schemas", "*.schema.json"))}
        resources = [(s["$id"], Resource.from_contents(s)) for s in cls.schemas.values()]
        resources += [(n, Resource.from_contents(s)) for n, s in cls.schemas.items()]
        cls.registry = Registry().with_resources(resources)
        cls.jsonschema = jsonschema

    def errors(self, name, value):
        validator = self.jsonschema.Draft202012Validator(self.schemas[name], registry=self.registry)
        return [e.message for e in validator.iter_errors(value)]

    def test_up_to_date(self):
        out = subprocess.run([sys.executable, os.path.join(ROOT, "tools", "gen_schemas.py"), "--check"], capture_output=True, text=True)
        self.assertEqual(out.returncode, 0, out.stdout)

    def test_meta_valid(self):
        for schema in self.schemas.values():
            self.jsonschema.Draft202012Validator.check_schema(schema)

    def test_packs(self):
        self.assertEqual(self.errors("guide-pack-v1.schema.json", load_fixture()), [])
        self.assertEqual(self.errors("guide-pack-v1.schema.json", S.to_plain(rich_pack()) if hasattr(S, "to_plain") else rich_pack()), [])
        bad = copy.deepcopy(load_fixture())
        bad["guides"][0]["steps"][0]["actions"][0] = {"id": "z", "type": "navigate",
                                                      "coords": {"kind": "map_percent", "mapId": 1, "x": 150, "y": 2}}
        self.assertNotEqual(self.errors("guide-pack-v1.schema.json", bad), [])

    def test_patch(self):
        good = {"schemaVersion": 1, "patchId": "p1", "base": {"packId": "a", "guideId": "g", "revision": "1"},
                "operations": [{"op": "NOTE", "id": "n1", "anchorStepId": "s1", "text": "x"},
                               {"op": "RESUME", "guideId": "g", "stepId": "s1"}]}
        self.assertEqual(self.errors("guide-patch-v1.schema.json", good), [])
        unknown = copy.deepcopy(good)
        unknown["operations"].append({"op": "TELEPORT", "stepId": "s1"})
        self.assertNotEqual(self.errors("guide-patch-v1.schema.json", unknown), [])
        extra = copy.deepcopy(good)
        extra["operations"][0]["lua"] = "x"
        self.assertNotEqual(self.errors("guide-patch-v1.schema.json", extra), [])

    def test_parts_and_texts(self):
        out = tempfile.mkdtemp()
        try:
            report, written = prepare_pack.prepare(rich_pack(), out, fragment_size=512)
            parts_file = [p for p in written if p.endswith(".parts.txt")][0]
            with open(parts_file, encoding="utf-8") as handle:
                for item in S.parse_envelopes(handle.read()):
                    self.assertEqual(self.errors("pack-part-v1.schema.json", S.to_plain(item["value"]) if hasattr(S, "to_plain") else item["value"]), [])
        finally:
            shutil.rmtree(out)
        sheet = localize_pack.extract(load_fixture(), "enUS")
        _, envelope_value, _, _ = localize_pack.apply(load_fixture(), sheet)
        self.assertEqual(self.errors("pack-texts-v1.schema.json", envelope_value), [])


class Distribution(unittest.TestCase):
    """Le zip installable contient le moteur seul. / Engine-only zip."""

    def _zip(self, extra):
        import zipfile
        folder = tempfile.mkdtemp()
        path = os.path.join(folder, "t.zip")
        addon = os.path.join(ROOT, "ShadsunQuestExport")
        with zipfile.ZipFile(path, "w") as archive:
            for base, _, files in os.walk(addon):
                for name in files:
                    full = os.path.join(base, name)
                    archive.write(full, os.path.relpath(full, ROOT))
            for name, data in extra.items():
                archive.writestr(name, data)
        out = subprocess.run([sys.executable, os.path.join(ROOT, "tools", "check_zip.py"), path], capture_output=True, text=True)
        shutil.rmtree(folder)
        return out

    def test_engine_only(self):
        self.assertEqual(self._zip({}).returncode, 0)

    def test_rejects_packs_fixtures_secrets(self):
        for name, data in {"ShadsunQuestExport/demo_pack.json": "{}",
                           "ShadsunQuestExport/Packs/x.sqe.json": "{}",
                           "ShadsunQuestExport/fixtures/a.json": "{}",
                           "ShadsunQuestExport/secret.json": '{"passphrase": "x"}'}.items():
            self.assertNotEqual(self._zip({name: data}).returncode, 0, name)


if __name__ == "__main__":
    result = unittest.main(exit=False, verbosity=1).result
    print("Résultat : %d réussis, %d échoués (outils hors jeu)" % (
        result.testsRun - len(result.failures) - len(result.errors), len(result.failures) + len(result.errors)))
    sys.exit(0 if result.wasSuccessful() else 1)
