"""Tests du module crédits API (sans réseau). Lancer depuis la racine du dépôt :
    cd outils && python -m unittest credits_api.tests.test_credits_api -v
"""
import datetime as dt
import json
import os
import struct
import tempfile
import unittest
import zlib
from pathlib import Path
from unittest import mock

import credits_api
from credits_api import noyau


def png(chemin: Path, l=64, h=64):
    ligne = b"\x00" + b"\x80\x80\x80" * l
    def bloc(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    chemin.write_bytes(b"\x89PNG\r\n\x1a\n" + bloc(b"IHDR", struct.pack(">IIBBBBB", l, h, 8, 2, 0, 0, 0))
                       + bloc(b"IDAT", zlib.compress(ligne * h)) + bloc(b"IEND", b""))
    return chemin


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        d = Path(self.tmp.name)
        self.env = mock.patch.dict(os.environ, {
            "CREDITS_API_DOSSIER": str(d), "CREDITS_API_SIMULATION": "1",
            "ANTHROPIC_API_KEY": "", "CREDITS_API_CLE_FICHIER": str(d / "aucune.txt")})
        self.env.start()
        self.dossier = d

    def tearDown(self):
        self.env.stop()
        self.tmp.cleanup()

    def bareme_test(self, **modifs):
        b = noyau.charger_bareme()
        b.update(modifs)
        chemin = self.dossier / "bareme.json"
        chemin.write_text(json.dumps(b), encoding="utf-8")
        os.environ["CREDITS_API_BAREME"] = str(chemin)
        return b

    def depenser(self, usage, dollars):
        # Sortie Haiku 5.5 : 0,50 $ / Mjetons -> 2 000 000 jetons par dollar.
        noyau.enregistrer(usage, "claude-haiku-5-5", {"output_tokens": int(dollars * 2_000_000)})


class TestBareme(Base):
    def test_bareme_valide_par_jonathan(self):
        b = noyau.charger_bareme()
        self.assertEqual(b["plafond_global"], 195)
        self.assertEqual(b["reserve"], 40)
        total = sum(u["plafond"] for u in b["usages"].values()) + b["reserve"]
        self.assertLessEqual(total, b["plafond_global"])
        self.assertLessEqual(b["plafond_global"], b["credit_mensuel"])
        self.assertEqual({n for n, u in b["usages"].items() if u["prioritaire"]},
                         {"controle_atelier", "verif_captures"})

    def test_chaque_modele_a_un_tarif(self):
        b = noyau.charger_bareme()
        for u in b["usages"].values():
            self.assertIn(u["modele"], b["tarifs"])

    def test_cle_jamais_dans_le_bareme(self):
        texte = (Path(noyau.ICI) / "bareme.json").read_text(encoding="utf-8")
        self.assertNotIn("sk-ant", texte)


class TestCouts(Base):
    def test_cout_par_type_de_jeton(self):
        b = noyau.charger_bareme()
        j = {"input_tokens": 1_000_000, "output_tokens": 1_000_000}
        self.assertAlmostEqual(noyau.cout(b, "claude-sonnet-5-5", j), 12.0)
        self.assertAlmostEqual(noyau.cout(b, "claude-sonnet-5-5", j, lot=True), 6.0)
        self.assertAlmostEqual(noyau.cout(b, "claude-opus-5-5", {"cache_creation_input_tokens": 1_000_000}), 5.0)
        self.assertAlmostEqual(noyau.cout(b, "claude-opus-5-5", {"cache_read_input_tokens": 1_000_000}), 0.2)

    def test_modele_inconnu_pris_au_plus_cher(self):
        b = noyau.charger_bareme()
        self.assertEqual(noyau.tarif(b, "claude-mystere")["sortie"], 25.0)
        self.assertEqual(noyau.tarif(b, "claude-haiku-5-5-20990101")["sortie"], 0.5)


class TestPeriode(unittest.TestCase):
    def test_debut_et_fin(self):
        self.assertEqual(noyau.debut_periode(dt.datetime(2026, 12, 15), 1), dt.date(2026, 12, 1))
        self.assertEqual(noyau.debut_periode(dt.datetime(2026, 12, 5), 20), dt.date(2026, 11, 20))
        self.assertEqual(noyau.debut_periode(dt.datetime(2027, 1, 5), 20), dt.date(2026, 12, 20))
        self.assertEqual(noyau.fin_periode(dt.date(2026, 12, 1)), dt.date(2027, 1, 1))


class TestPlafonds(Base):
    def test_enveloppe_vide_arrete_l_usage(self):
        self.depenser("prompts_atelier", 5.0)
        self.assertEqual(noyau.disponible("prompts_atelier"), 0.0)
        with self.assertRaises(credits_api.PlafondAtteint):
            credits_api.appeler("prompts_atelier", "bonjour")

    def test_un_usage_vide_ne_touche_pas_aux_autres(self):
        self.depenser("textes_jeu", 25.0)
        self.assertEqual(noyau.disponible("textes_jeu"), 0.0)
        self.assertAlmostEqual(noyau.disponible("traduction_jeu"), 25.0, places=3)
        r = credits_api.appeler("traduction_jeu", "bonjour")
        self.assertTrue(r.simulation)

    def test_reserve_seulement_pour_les_prioritaires(self):
        self.depenser("controle_atelier", 50.0)
        self.assertAlmostEqual(noyau.disponible("controle_atelier"), 40.0, places=3)
        self.depenser("analyse_parties", 10.0)
        self.assertEqual(noyau.disponible("analyse_parties"), 0.0)
        self.depenser("controle_atelier", 30.0)
        e = credits_api.rapport()
        self.assertAlmostEqual(e["reserve"]["prise"], 30.0, places=3)
        # La réserve est commune aux deux usages prioritaires.
        self.assertAlmostEqual(noyau.disponible("verif_captures"), 40.0 + 10.0, places=3)

    def test_plafond_global_garde_la_marge(self):
        for u, d in [("controle_atelier", 90), ("verif_captures", 40), ("textes_jeu", 25),
                     ("traduction_jeu", 25), ("analyse_parties", 10), ("prompts_atelier", 4)]:
            self.depenser(u, d)
        e = credits_api.rapport()
        self.assertAlmostEqual(e["depense_totale"], 194.0, places=3)
        self.assertLessEqual(noyau.disponible("prompts_atelier"), 1.0 + 1e-6)
        self.depenser("prompts_atelier", 1.0)
        self.assertEqual(noyau.disponible("prompts_atelier"), 0.0)
        self.assertEqual(noyau.disponible("verif_captures"), 0.0)

    def test_appel_trop_cher_refuse_avant_l_appel(self):
        self.depenser("verif_captures", 40.0)
        self.depenser("controle_atelier", 89.999)
        with self.assertRaises(credits_api.PlafondAtteint):
            credits_api.appeler("verif_captures", "x" * 3000, max_tokens=4000)
        self.assertEqual(credits_api.rapport()["usages"]["verif_captures"]["appels"], 1)

    def test_arret_manuel_et_usage_coupe(self):
        noyau.chemin_arret().write_text("stop")
        self.assertFalse(credits_api.rapport()["actif"])
        with self.assertRaises(credits_api.PlafondAtteint):
            credits_api.appeler("textes_jeu", "bonjour")
        noyau.chemin_arret().unlink()
        b = self.bareme_test()
        b["usages"]["textes_jeu"]["actif"] = False
        (self.dossier / "bareme.json").write_text(json.dumps(b), encoding="utf-8")
        with self.assertRaises(credits_api.PlafondAtteint):
            credits_api.appeler("textes_jeu", "bonjour")
        os.environ.pop("CREDITS_API_BAREME")

    def test_periode_precedente_non_comptee(self):
        chemin = noyau.chemin_journal()
        chemin.write_text(json.dumps({"date": "2000-01-01T00:00:00", "usage": "prompts_atelier",
                                      "cout": 99}) + "\n", encoding="utf-8")
        self.assertAlmostEqual(noyau.disponible("prompts_atelier"), 5.0)


class TestAppels(Base):
    def test_sans_cle_hors_simulation(self):
        with self.assertRaises(credits_api.ApiAbsente):
            credits_api.appeler("prompts_atelier", "bonjour", simulation=False)

    def test_simulation_journal_a_part(self):
        self.assertTrue(str(noyau.chemin_journal()).endswith("journal_simulation.jsonl"))
        credits_api.appeler("prompts_atelier", "bonjour")
        lignes = noyau.lire_journal()
        self.assertEqual(len(lignes), 1)
        self.assertTrue(lignes[0]["simulation"])
        self.assertNotIn("bonjour", json.dumps(lignes[0]))

    def test_corps_de_requete(self):
        envoye = {}

        def faux(cle, corps, beta, delai):
            envoye.update(corps=corps, beta=beta, cle=cle)
            return {"model": corps["model"], "stop_reason": "end_turn",
                    "content": [{"type": "text", "text": "ok"}],
                    "usage": {"input_tokens": 100, "output_tokens": 10}}

        os.environ["ANTHROPIC_API_KEY"] = "cle-de-test"
        with mock.patch("credits_api.appel._requete", faux):
            r = credits_api.appeler("verif_captures", "regarde", images=[png(self.dossier / "a.png")],
                                    simulation=False)
        c = envoye["corps"]
        self.assertEqual(c["model"], "claude-sonnet-5-5")
        self.assertEqual(c["cache_control"], {"type": "ephemeral"})
        self.assertEqual(c["output_config"]["effort"], "medium")
        self.assertNotIn("thinking", c)
        self.assertEqual(c["fallbacks"], "default")
        self.assertIn("server-side-fallback-2026-07-01", envoye["beta"])
        self.assertEqual(c["messages"][0]["content"][0]["type"], "image")
        self.assertEqual(c["messages"][0]["content"][1]["text"], "regarde")
        self.assertAlmostEqual(r.cout, (100 * 2 + 10 * 10) / 1e6)
        self.assertNotIn("cle-de-test", noyau.chemin_journal().read_text())

    def test_haiku_sans_repli(self):
        envoye = {}

        def faux(cle, corps, beta, delai):
            envoye.update(corps=corps, beta=beta)
            return {"model": corps["model"], "content": [], "usage": {}}

        os.environ["ANTHROPIC_API_KEY"] = "cle-de-test"
        with mock.patch("credits_api.appel._requete", faux):
            credits_api.appeler("prompts_atelier", "x", simulation=False)
        self.assertNotIn("fallbacks", envoye["corps"])
        self.assertEqual(envoye["beta"], [])

    def test_cle_lue_dans_un_fichier(self):
        f = self.dossier / "cle.txt"
        f.write_text("  sk-fichier \n")
        os.environ["CREDITS_API_CLE_FICHIER"] = str(f)
        self.assertEqual(noyau.lire_cle(), "sk-fichier")


class TestUsages(Base):
    def test_controle_visuel_simule(self):
        r = credits_api.controle_visuel([png(self.dossier / "face.png"), png(self.dossier / "dos.png")],
                                        "un sanglier")
        self.assertTrue(r["fait"])
        self.assertIn("ok", r)
        self.assertTrue(0 <= r["note"] <= 10)
        self.assertIsInstance(r["defauts"], list)

    def test_controle_visuel_ne_leve_jamais(self):
        self.assertFalse(credits_api.controle_visuel([])["fait"])
        self.assertFalse(credits_api.controle_visuel([self.dossier / "absente.png"])["fait"])
        self.depenser("controle_atelier", 90.0)
        r = credits_api.controle_visuel([png(self.dossier / "a.png")])
        self.assertFalse(r["fait"])
        self.assertIn("Plafond", r["raison"])
        r = credits_api.controle_visuel([png(self.dossier / "b.png")], simulation=False,
                                        usage="verif_captures")
        self.assertFalse(r["fait"])
        self.assertIn("clé", r["raison"])

    def test_traduire_prompt(self):
        r = credits_api.traduire_prompt("un blaireau trapu au pelage gris", "créature")
        self.assertTrue(r["fait"])
        self.assertTrue(r["texte_en"])
        self.assertFalse(credits_api.traduire_prompt("")["fait"])

    def test_rapport_texte(self):
        self.depenser("controle_atelier", 1.25)
        t = credits_api.rapport_texte()
        self.assertIn("Contrôle qualité de l'Atelier IA", t)
        self.assertIn("1.25", t)
        self.assertIn("SIMULATION", t)


if __name__ == "__main__":
    unittest.main()
