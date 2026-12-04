"""Interface Gradio de l'Atelier (montée sur « / »). Elle ne fait que remplir la file commune (via
api.creer_demande, comme l'API et la CLI) et montrer les résultats ; tout le travail est dans travaux/.

En haut : le projet (sélecteur + « Nouveau projet »), puis la file. Onglets : Tableau de bord, Galerie, Tout-en-un,
Image, Texture de sol, Modèle 3D, Squelette, Musique, Bruitage, Prompts. Chaque onglet propose le choix du modèle
(le recommandé d'abord, avec ses forces, son temps et sa VRAM) et « Comparer » (la même demande sur plusieurs modèles,
en série dans la file, résultats côte à côte)."""
import glob
import json
import os
import random
import threading
import time

import gradio as gr

from noyau import file, projets, registre
from noyau.config import C
from noyau.outils import IMAGES
from travaux import image as t_image, modele3d as t_3d, tout_en_un as t_teu
from . import api

AMBIANCES = ["", "calme, exploration", "mystérieux", "joyeux, village", "tendu, combat", "épique, boss", "triste", "héroïque"]



def _texte_pause(r):
    if r["pause"]:
        return (f"**File en pause.** {len(r['coupes'])} travail(s) coupé(s), rendu(s) à la file : rien ne repart avant "
                "« Reprendre la file », même après un redémarrage.")
    return "**File relancée.**"

def choix_modeles(type_):
    return [(registre.etiquette(k), k) for k in registre.du_type(type_)]


def noms_comparables(type_):
    return [(registre.entree(k)["nom"], k) for k in registre.du_type(type_, True)]


def graine_de(g, garder=True, nouvelle=False):
    chiffres = "".join(ch for ch in str(g or "") if ch.isdigit())
    return int(chiffres) if (chiffres and garder and not nouvelle) else random.randint(0, 2**31 - 1)


def envoyer(d):
    """Ajoute à la file (origine « page ») et rend un message lisible."""
    try:
        r = api.creer_demande(dict(d, origine="page"), "page")
    except (ValueError, KeyError) as e:
        return f"⚠ {e}"
    if "comparaison" in r:
        return (f"Comparaison **{r['comparaison']}** : {len(r['ids'])} demandes ajoutées à la file. "
                f"[Voir côte à côte]({r['page']})")
    return f"Demande **{r['id']}** ajoutée à la file."


def tableau_file():
    noms = {p["id"]: p["nom"] for p in projets.lister()}
    lignes = []
    for t in file.voiler(file.etat_file(limite=25))[:30]:  # un projet privé n'est pas nommé dans la file commune
        if t["etat"] == "en cours":
            ou = " (sur la carte)" if t.get("sur_la_carte") else " (attend la carte)" if t.get("attend_la_carte") else ""
            et = f"▶ en cours{ou}{(' · ' + t['etape']) if t.get('etape') else ''}"
            temps = "plus long que prévu" if t.get("depasse") else f"encore ~{t.get('reste_s', 0)} s"
        elif t["etat"] == "en attente":
            et, temps = f"en attente (n° {t['position']})", f"fini dans ~{t['fin_estimee_s']} s"
        else:
            et = t["etat"]
            temps = (f"{t['fin'] - t['debut']:.0f} s" if t.get("fin") and t.get("debut") else "") + \
                (" — " + t["message"][:80] if t.get("message") else "")
        modele = registre.tous().get(t.get("modele") or "", {}).get("nom", t.get("modele") or "")
        lignes.append([t["id"], noms.get(t["projet"], t["projet"]), t.get("origine", "page"), t["type"], modele,
                       t["titre"], et, temps])
    return lignes or [["", "", "", "", "", "La file est vide.", "", ""]]


def resultat_normal(type_, r):
    """Résultat en dictionnaire (les demandes d'avant les projets rendaient une liste ou un chemin)."""
    if isinstance(r, dict):
        return r
    if isinstance(r, list) and type_ == "sol" and len(r) == 3:
        return {"texture": r[0], "normale": r[1], "apercu_3x3": r[2]}
    if isinstance(r, list):
        return {"images": r}
    if isinstance(r, str):
        return {"son": r}
    return {}


def dernier(type_, projet):
    """Résultat de la dernière demande finie de ce type dans le projet."""
    finis = [t for t in file.etat_file(projet, limite=60) if t["type"] == type_ and t["etat"] == "fini"]
    return resultat_normal(type_, finis[0].get("resultat")) if finis else {}


def histo(p, dossier, motif="*.png", exclure=("_brut", "_normale", "_3x3")):
    fs = sorted(glob.glob(os.path.join(p["resultats"], dossier, motif)), key=os.path.getmtime, reverse=True)
    fs = [f for f in fs if not any(x in os.path.basename(f) for x in exclure)][:40]
    out = []
    for f in fs:
        j = f[:-4] + ".json"
        desc = json.load(open(j, encoding="utf-8")).get("Description", "") if os.path.exists(j) else ""
        out.append((f, desc[:70]))
    return out


def construire(quitter):
    liste = projets.lister()
    defaut = liste[0]["id"]
    with gr.Blocks(title="Atelier IA") as page:
        projet = gr.State(defaut)
        with gr.Row():
            gr.Markdown("## Atelier IA\n**[Revenir à la nouvelle interface](/accueil)** · Tout se fait sur ta carte graphique, sans connexion : **une seule génération à la "
                        "fois**, pour tous les projets (les demandes de Claude passent par la même file).")
            p_choix = gr.Dropdown([(p["nom"], p["id"]) for p in liste], value=defaut, label="Projet", scale=0, min_width=260)
            with gr.Column(scale=0, min_width=260):
                p_nouveau = gr.Textbox(label="Nouveau projet", placeholder="nom du projet", max_lines=1)
                p_creer = gr.Button("Créer", size="sm")
        with gr.Accordion("File d'attente (tous projets ; en cours, en attente, terminées)", open=True):
            occupe = gr.Markdown("")
            file_t = gr.Dataframe(headers=["N°", "Projet", "Origine", "Type", "Modèle", "Demande", "État", "Temps"],
                                  interactive=False, wrap=True)
            with gr.Row():
                a_annuler = gr.Textbox(label="N° de la demande à annuler (en attente ou en cours)", max_lines=1)
                gr.Button("Annuler").click(lambda i: file.annuler((i or "").strip())[1], a_annuler, occupe)
                b_dossier = gr.Button("Ouvrir le dossier des résultats du projet")
                # Pause immédiate et file vidée (jonathan, 02/12) : « arrêter » laissait finir les sujets commencés.
                gr.Button("⏸ Pause (tout de suite)", variant="stop").click(
                    lambda: _texte_pause(file.mettre_en_pause(True)), outputs=occupe)
                gr.Button("▶ Reprendre la file").click(lambda: _texte_pause(file.mettre_en_pause(False)), outputs=occupe)
                gr.Button("Vider la file (annule tout ce qui attend)").click(
                    lambda: f"{len(file.vider_la_file())} demande(s) en attente annulée(s).", outputs=occupe)
                gr.Button("Quitter (libère la carte graphique)", variant="stop").click(quitter, outputs=occupe)
            with gr.Accordion("Voir et modifier le prompt d'une demande (n° de la file)", open=False):
                with gr.Row():
                    v_id = gr.Textbox(label="N° de la demande", max_lines=1, scale=1)
                    v_voir = gr.Button("Voir", scale=0)
                v_info = gr.Markdown("")
                v_prompt = gr.Textbox(label="Prompt exact envoyé au modèle (modifiable)", lines=4)
                v_relancer = gr.Button("Relancer avec ce prompt", variant="primary")
                v_msg = gr.Markdown("")
                v_details = gr.Code(label="Tous les réglages de la demande", language="json", interactive=False)

                def voir(ident):
                    t = file.trouver((ident or "").strip())
                    if t is None:
                        return "Demande introuvable.", "", ""
                    q, r = t.get("params") or {}, t.get("resultat") if isinstance(t.get("resultat"), dict) else {}
                    if t["type"] == "tout_en_un":
                        pr = (q.get("plan") or {}).get("prompt") or ""
                        if not pr and r.get("resultat"):
                            pr = (json.load(open(r["resultat"], encoding="utf-8"))["etapes"].get("prompt") or {}).get("prompt", "")
                    else:
                        pr = r.get("prompt") or q.get("prompt_brut") or q.get("description", "")
                    modele = registre.tous().get(t.get("modele") or "", {}).get("nom", t.get("modele") or "")
                    info = (f"**{t['type']}** · {t['etat']} · projet {t['projet']} · origine {t.get('origine', 'page')}"
                            f"{(' · modèle ' + modele) if modele else ''}"
                            f"{(' · [page du résultat](' + r['page'] + ')') if r.get('page') else ''}")
                    return info, pr, json.dumps({"params": q, "resultat": t.get("resultat")}, ensure_ascii=False, indent=1)

                def relancer_prompt(ident, prompt):
                    t = file.trouver((ident or "").strip())
                    if t is None or not (prompt or "").strip():
                        return "Indique une demande et un prompt."
                    q = dict(t.get("params") or {})
                    if t["type"] == "tout_en_un":
                        if q.get("reprendre"):
                            return "Pour un Tout-en-un repris, ouvre sa page et modifie le prompt là."
                        plan = dict(q["plan"], prompt=prompt.strip())
                        return envoyer({"type": "tout_en_un", "projet": t["projet"], "plan": plan,
                                        "titre": t["titre"] + " (prompt modifié)"})
                    q["prompt_brut"] = prompt.strip()
                    q["version_de"] = q.get("version_de", "")
                    q.pop("graine", None)
                    return envoyer({"type": t["type"], "projet": t["projet"], "modele": t.get("modele"),
                                    "titre": t["titre"] + " (prompt modifié)", "params": q})
                v_voir.click(voir, v_id, [v_info, v_prompt, v_details])
                v_relancer.click(relancer_prompt, [v_id, v_prompt], v_msg)

        with gr.Tab("Tableau de bord"):
            h_tableau = gr.HTML()
        with gr.Tab("Galerie"):
            h_galerie = gr.HTML()

        # ---------------------------------------------------------- Tout-en-un
        with gr.Tab("Tout-en-un"):
            gr.Markdown("Décris le sujet et coche ses **critères** : l'Atelier propose les étapes (squelette, sons, "
                        "icône, carte). Tu peux tout modifier avant de lancer. Une seule demande dans la file, "
                        "avec l'avancement étape par étape.")
            with gr.Row():
                u_desc = gr.Textbox(label="Description", lines=2, scale=3,
                                    placeholder="Ex. : un renard de braise aux yeux d'ambre")
                u_etage = gr.Dropdown(["", "1", "2", "3", "4", "5", "6", "7"], value="", label="Étage", scale=0, min_width=110)
            with gr.Row():
                u_nature = gr.Radio([(v, k) for k, v in t_teu.NATURES.items()], value="animal", label="Nature")
                u_mouv = gr.Radio([(v, k) for k, v in t_teu.MOUVEMENTS.items()], value="quadrupede", label="Déplacement")
            with gr.Row():
                u_taille = gr.Radio([(v[0], k) for k, v in t_teu.TAILLES.items()], value="moyen", label="Taille")
                u_elem = gr.Dropdown([(v, k) for k, v in t_teu.ELEMENTS.items()], value="", label="Élément")
            u_proposer = gr.Button("Proposer les étapes")
            with gr.Group():
                u_etapes = gr.CheckboxGroup([(v, k) for k, v in t_teu.NOMS_ETAPES.items()], label="Étapes")
                with gr.Row():
                    u_sq = gr.Dropdown([("aucun", "")] + [(k, v) for k, v in t_3d.SQUELETTES.items() if v],
                                       value="", label="Squelette")
                    u_m3d = gr.Dropdown(choix_modeles("modele3d"), value=registre.recommande("modele3d"), label="Modèle 3D")
                u_raison = gr.Markdown("")
                u_sons = gr.Textbox(label="Sons, choisis selon la nature : VOIX pour un humain, CRI (et cri d'attaque) pour un animal ou une créature, BRUITAGE pour un objet, AMBIANCE pour une plante — un par ligne : nom | prompt anglais | durée en s", lines=3)
                u_prompt = gr.Textbox(label="Prompt de l'image de référence (modifiable ; vide = automatique)", lines=2)
                gr.Markdown("*Par parties* : coche l'étape « Parties (yeux, sabots, bois…) » ci-dessus (découpe Blender). "
                            "Ensuite, dans « Travailler le sujet », chaque partie peut être régénérée par PartCrafter.")
                u_estim = gr.Markdown("")
            u_go = gr.Button("Lancer le Tout-en-un", variant="primary")
            u_statut = gr.Markdown("")
            u_suivi = gr.Markdown("")  # avancement du dernier Tout-en-un du projet, puis lien vers le résultat réuni

            def proposer(desc, nat, mouv, taille, elem, etage, p):
                plan = t_teu.choisir({"description": desc, "nature": nat, "mouvement": mouv, "taille": taille,
                                      "element": elem, "etage": etage})
                sons = "\n".join(f"{s['nom']} | {s['prompt']} | {s['duree']}" for s in plan["sons"])
                return (plan["etapes"], plan["squelette"], plan["modele_3d"], f"*{plan['raison_squelette']}*", sons,
                        t_teu.prompt_de(plan, projets.charger(p), traduire=True) if desc else "",
                        f"Temps estimé : **~{plan['estimation_s'] // 60} min**", True)
            entrees_crit = [u_desc, u_nature, u_mouv, u_taille, u_elem, u_etage, projet]
            u_propose = gr.State(False)  # vrai une fois « Proposer les étapes » cliqué : les champs ci-dessus comptent
            u_proposer.click(proposer, entrees_crit, [u_etapes, u_sq, u_m3d, u_raison, u_sons, u_prompt, u_estim, u_propose])
            for champ in entrees_crit:  # un critère changé après « Proposer » : l'ancienne proposition ne vaut plus
                champ.change(lambda: (False, "*Critères modifiés : clique de nouveau sur « Proposer les étapes » pour "
                                             "régler les étapes à la main ; sinon le plan automatique est utilisé.*"),
                             None, [u_propose, u_raison])

            def lancer_teu(desc, nat, mouv, taille, elem, etage, p, etapes, sq, m3d, sons, prompt, propose):
                if not (desc or "").strip():
                    return "Écris d'abord une description."
                plan = t_teu.choisir({"description": desc, "nature": nat, "mouvement": mouv, "taille": taille,
                                      "element": elem, "etage": etage})
                # Sans « Proposer les étapes », les champs sont vides : on garde le plan automatique (squelette et
                # sons compris) au lieu de lancer un Tout-en-un sans squelette ni sons.
                if propose:
                    if etapes:
                        plan["etapes"] = [e for e in t_teu.ETAPES if e in etapes]
                    plan["squelette"] = sq or ""
                    if not plan["squelette"]:
                        plan["etapes"] = [e for e in plan["etapes"] if e != "squelette"]
                    elif "squelette" not in plan["etapes"] and "3d" in plan["etapes"]:
                        plan["etapes"].insert(plan["etapes"].index("3d") + 1, "squelette")
                    plan["modele_3d"] = m3d or plan["modele_3d"]
                    plan["sons"] = []
                    for n, l in enumerate((sons or "").splitlines(), 1):
                        morceaux = [x.strip() for x in l.split("|")]
                        if len(morceaux) >= 2 and morceaux[1]:
                            try:  # « 2,5 » comme « 2.5 »
                                duree = float(morceaux[2].replace(",", ".")) if len(morceaux) > 2 and morceaux[2] else 2.0
                            except ValueError:
                                return (f"Sons, ligne {n} : la durée « {morceaux[2]} » n'est pas un nombre de secondes "
                                        "(exemple : 2.5).")
                            plan["sons"].append({"nom": morceaux[0] or "son", "prompt": morceaux[1], "duree": duree})
                if (prompt or "").strip():
                    plan["prompt"] = prompt.strip()
                plan["estimation_s"] = t_teu.estimer(plan["etapes"], len(plan["sons"]))
                return envoyer({"type": "tout_en_un", "projet": p, "plan": plan})
            u_go.click(lancer_teu, entrees_crit + [u_etapes, u_sq, u_m3d, u_sons, u_prompt, u_propose], u_statut)

        # ---------------------------------------------------------- Image
        with gr.Tab("Image"):
            i_modele = gr.Radio(choix_modeles("image"), value=registre.recommande("image"), label="Modèle")
            i_desc = gr.Textbox(label="Décris ton image", lines=3,
                                placeholder="Ex. : un blaireau roux avec une écharpe bleue assis sur un tonneau, style anime")
            i_eviter = gr.Textbox(label="À éviter (facultatif, Qwen seulement)", max_lines=2)
            i_cat = gr.Dropdown([("aucune (description seule)", ""), ("Créature", "creature"), ("Humain / PNJ", "humain"),
                                 ("Volant", "volant"), ("Nageur", "nageur"), ("Rampant", "rampant"), ("Décor", "decor"),
                                 ("Objet", "objet"), ("Portrait", "portrait"),
                                 ("Concept art", "concept"), ("Icône", "icone")], value="",
                                label="Catégorie (ajoute ses blocs : pose, détails, style, fond — onglet Prompts)")
            i_final = gr.Textbox(label="Prompt final envoyé au modèle (modifiable)", lines=3)
            with gr.Row():
                i_format = gr.Radio(list(t_image.NOMS_FORMATS), value="Carré (1024 × 1024)", label="Format")
                i_nombre = gr.Slider(1, 4, value=1, step=1, label="Nombre d'images")
            with gr.Row():
                i_graine = gr.Textbox(label="Graine (numéro du tirage)", max_lines=1, placeholder="vide = au hasard")
                i_garder = gr.Checkbox(label="Garder la graine")
            i_cmp = gr.CheckboxGroup(noms_comparables("image"), label="Comparer (la même demande sur chaque modèle coché, "
                                                                        "en série ; résultats côte à côte)")
            with gr.Row():
                i_go = gr.Button("Ajouter à la file", variant="primary")
                i_var = gr.Button("Variante (même description, autre tirage)")
            i_statut = gr.Markdown("")
            i_res = gr.Gallery(label="Dernier résultat", columns=2, height="auto")
            with gr.Accordion("Historique du projet", open=False):
                i_histo = gr.Gallery(columns=6, height=380, allow_preview=True)
            def final_image(d, f, cat, p):
                if not (d or "").strip():
                    return ""
                if cat:
                    return t_teu.assembler(projets.charger(p), {"description": d.strip()}, cat)
                return d.strip() + t_image.format_de(f)[2]
            for _c in (i_desc, i_format, i_cat):
                _c.change(final_image, [i_desc, i_format, i_cat, projet], i_final)

            def demande_image(p, modele, desc, eviter, fmt, n, g, garder, final, cmp, nouvelle=False):
                gg = graine_de(g, garder, nouvelle)
                return envoyer({"type": "image", "projet": p, "modele": modele, "comparer": cmp or None,
                                "titre": desc or final, "params": {
                                    "description": (desc or final or "").strip(), "eviter": (eviter or "").strip(),
                                    "format": t_image.NOMS_FORMATS[fmt], "nombre": int(n), "graine": gg,
                                    "prompt_brut": (final or "").strip()}}), str(gg)
            e_i = [projet, i_modele, i_desc, i_eviter, i_format, i_nombre, i_graine, i_garder, i_final, i_cmp]
            i_go.click(demande_image, e_i, [i_statut, i_graine])
            i_var.click(lambda *a: demande_image(*a, nouvelle=True), e_i, [i_statut, i_graine])

        # ---------------------------------------------------------- Texture de sol
        with gr.Tab("Texture de sol"):
            s_modele = gr.Radio(choix_modeles("image"), value="qwen_precis", label="Modèle")
            s_desc = gr.Textbox(label="Décris le sol", lines=2, placeholder="Ex. : herbe claire de clairière avec quelques fleurs jaunes")
            s_palette = gr.Dropdown(list(t_image.PALETTES), value=list(t_image.PALETTES)[0], label="Palette (étage)")
            s_froid = gr.Checkbox(label="Version froide")
            s_graine = gr.Textbox(label="Graine (facultatif)", max_lines=1)
            s_final = gr.Textbox(label="Prompt final envoyé au modèle (modifiable)", lines=3)
            s_cmp = gr.CheckboxGroup(noms_comparables("image"), label="Comparer")
            for _c in (s_desc, s_palette, s_froid):
                _c.change(lambda d, pal, fr, p: t_image.prompt_sol(projets.charger(p), d, pal, fr) if (d or "").strip() else "",
                          [s_desc, s_palette, s_froid, projet], s_final)
            s_go = gr.Button("Ajouter à la file", variant="primary")
            s_statut = gr.Markdown("")
            with gr.Row():
                s_tex = gr.Image(label="Texture répétable (1024²)", height=300)
                s_norm = gr.Image(label="Normale", height=300)
                s_3x3 = gr.Image(label="Aperçu 3×3 (raccords)", height=300)
            s_go.click(lambda p, m, d, pal, fr, g, f, cmp: envoyer({
                "type": "sol", "projet": p, "modele": m, "comparer": cmp or None, "params": {
                    "description": (d or "").strip(), "palette": pal, "froid": bool(fr), "graine": graine_de(g),
                    "prompt_brut": (f or "").strip()}}),
                [projet, s_modele, s_desc, s_palette, s_froid, s_graine, s_final, s_cmp], s_statut)

        # ---------------------------------------------------------- Modèle 3D
        with gr.Tab("Modèle 3D"):
            gr.Markdown("Donne **une description** (l'image de référence est dessinée d'abord) **ou dépose une image** "
                        "(un seul sujet, fond simple).")
            with gr.Row():
                m_desc = gr.Textbox(label="Description", lines=3, placeholder="Ex. : un renard roux à la queue touffue")
                m_img = gr.Image(label="… ou une image", type="filepath", height=220)
            m_modele = gr.Radio(choix_modeles("modele3d"), value=registre.recommande("modele3d"), label="Modèle 3D")
            with gr.Row():
                m_sq = gr.Dropdown(list(t_3d.SQUELETTES), value="Aucun (statique)", label="Animer (squelette)")
                m_msq = gr.Radio(choix_modeles("squelette"), value=registre.recommande("squelette"), label="Outil de squelette")
            with gr.Row():
                m_h = gr.Number(label="Hauteur dans la galerie (mètres)", value=1.0)
                m_graine = gr.Textbox(label="Graine (facultatif)", max_lines=1)
                m_parties = gr.Checkbox(label="Par parties — préparé, pas encore activé", interactive=False)
            m_final = gr.Textbox(label="Prompt final de l'image de référence (modifiable ; ignoré si tu déposes une image)", lines=3)
            m_desc.change(lambda d, p: (d.strip() + ", " + projets.prompts(projets.charger(p)).get("creature", ""))
                          if (d or "").strip() else "", [m_desc, projet], m_final)
            m_cmp = gr.CheckboxGroup(noms_comparables("modele3d"), label="Comparer (même image de référence, chaque modèle "
                                                                           "coché en série ; résultats côte à côte)")
            m_go = gr.Button("Ajouter à la file", variant="primary")
            m_statut = gr.Markdown("")
            with gr.Row():
                m_vue = gr.Model3D(label="Aperçu 3D", height=420, clear_color=(0.85, 0.88, 0.82, 1.0))
                m_mini = gr.Image(label="Face, dos, profil, dessus", height=420)

            def demande_3d(p, modele, desc, img, sq, msq, h, g, final, cmp):
                return envoyer({"type": "modele3d", "projet": p, "modele": modele, "comparer": cmp or None,
                                "titre": (desc or "").strip() or ("image " + os.path.basename(img or "")),
                                "params": {"description": (desc or "").strip(), "image": img,
                                           "squelette": t_3d.SQUELETTES[sq], "modele_squelette": msq,
                                           "hauteur": float(h or 1.0), "graine": graine_de(g),
                                           "prompt_brut": "" if img else (final or "").strip()}})
            m_go.click(demande_3d, [projet, m_modele, m_desc, m_img, m_sq, m_msq, m_h, m_graine, m_final, m_cmp], m_statut)

        # ---------------------------------------------------------- Squelette
        with gr.Tab("Squelette"):
            gr.Markdown("Dépose un modèle **.glb** (sans squelette) : il reçoit un squelette et ses animations.")
            q_modele = gr.Radio(choix_modeles("squelette"), value=registre.recommande("squelette"), label="Outil")
            q_glb = gr.File(label="Modèle .glb", file_types=[".glb"])
            q_sq = gr.Dropdown([k for k in t_3d.SQUELETTES if t_3d.SQUELETTES[k]],
                               value="Renard (petit quadrupède, longue queue)", label="Squelette")
            q_go = gr.Button("Ajouter à la file", variant="primary")
            q_statut = gr.Markdown("")
            with gr.Row():
                q_vue = gr.Model3D(label="Modèle animé", height=420, clear_color=(0.85, 0.88, 0.82, 1.0))
                q_mini = gr.Image(label="Vues", height=420)
            q_go.click(lambda p, m, f, sq: envoyer({"type": "squelette", "projet": p, "modele": m, "titre": os.path.basename(f or ""),
                                                     "params": {"glb": f, "squelette": t_3d.SQUELETTES[sq]}}) if f
                       else "Dépose d'abord un fichier .glb.", [projet, q_modele, q_glb, q_sq], q_statut)

        # ---------------------------------------------------------- Musique / Bruitage
        with gr.Tab("Musique"):
            mu_modele = gr.Radio(choix_modeles("musique"), value=registre.recommande("musique"), label="Modèle")
            mu_desc = gr.Textbox(label="Décris la musique", lines=2,
                                 placeholder="Ex. : forêt souterraine paisible, flûte et harpe, cristaux qui scintillent")
            mu_amb = gr.Dropdown(AMBIANCES, value="calme, exploration", label="Ambiance")
            with gr.Row():
                mu_duree = gr.Slider(15, 180, value=60, step=5, label="Durée (secondes)")
                mu_boucle = gr.Checkbox(value=True, label="Bouclable")
            mu_go = gr.Button("Ajouter à la file", variant="primary")
            mu_statut = gr.Markdown("")
            mu_son = gr.Audio(label="Dernière musique", type="filepath")
            mu_go.click(lambda p, m, d, a, du, b: envoyer({"type": "musique", "projet": p, "modele": m, "params": {
                "description": (d or "").strip(), "ambiance": a, "duree": float(du), "bouclable": bool(b)}}),
                [projet, mu_modele, mu_desc, mu_amb, mu_duree, mu_boucle], mu_statut)
        with gr.Tab("Bruitage"):
            b_modele = gr.Radio(choix_modeles("bruitage"), value=registre.recommande("bruitage"), label="Modèle")
            b_desc = gr.Textbox(label="Décris le bruit", lines=2, placeholder="Ex. : pas sur de l'herbe sèche ; coffre qui s'ouvre")
            b_duree = gr.Slider(0.5, 10, value=2, step=0.5, label="Durée (secondes)")
            b_go = gr.Button("Ajouter à la file", variant="primary")
            b_statut = gr.Markdown("")
            b_son = gr.Audio(label="Dernier bruitage", type="filepath")
            b_go.click(lambda p, m, d, du: envoyer({"type": "bruitage", "projet": p, "modele": m, "params": {
                "description": (d or "").strip(), "duree": float(du)}}), [projet, b_modele, b_desc, b_duree], b_statut)

        # ---------------------------------------------------------- Prompts du projet
        with gr.Tab("Prompts"):
            gr.Markdown("Les **prompts du projet** sont faits de **blocs** (style, pose, fond et lumière, détails, négatif) "
                        "que chaque catégorie reprend avec `{nom_du_bloc}`. On modifie un bloc une fois : toutes les "
                        "catégories qui l'utilisent changent. Le site, l'API et Claude assemblent le prompt de la même "
                        "façon : description + précisions + modèle de la catégorie. En anglais (les modèles le "
                        "comprennent mieux). Chaque projet a les siens (Essais libres : styles neutres).")
            noms_blocs = [("style", "Style"), ("cadrage", "Cadrage (sujet entier, marge blanche)"),
                          ("pose_quadrupede", "Pose (quadrupède)"), ("pose_humain", "Pose (humain, A-pose)"),
                          ("pose_volant", "Pose (volant)"), ("pose_nageur", "Pose (nageur)"), ("pose_rampant", "Pose (rampant)"),
                          ("pose_objet", "Pose (objet, décor)"),
                          ("fond_lumiere", "Fond et lumière"), ("details_creature", "Détails (créature : yeux, museau, pelage…)"),
                          ("details_volant", "Détails (volant : yeux, bec, plumes, serres)"),
                          ("details_corps_libre", "Détails (nageur, rampant : yeux, tête, peau, écailles)"),
                          ("details_humain", "Détails (humain : visage, mains, vêtements)"), ("qualite", "Qualité (Qwen : Ultra HD, 4K)"),
                          ("negatif", "Négatif commun (envoyé à Qwen normal seulement)")]
            noms_p = [("creature", "Créature (quadrupède)"), ("humain", "Humain / PNJ"), ("volant", "Volant"),
                      ("nageur", "Nageur"), ("rampant", "Rampant"), ("eveil", "Éveil ({base} = la pose du mouvement)"),
                      ("legendaire", "Forme légendaire"), ("decor", "Décor"), ("objet", "Objet"),
                      ("sol", "Texture de sol"), ("concept", "Concept art"), ("portrait", "Portrait"), ("icone", "Icône"),
                      ("negatif_3d", "Négatif (images pour la 3D)"), ("negatif_image", "Négatif (images)")]
            with gr.Accordion("Blocs", open=True):
                champs_b = [gr.Textbox(label=lbl, lines=2) for _, lbl in noms_blocs]
            with gr.Accordion("Modèles par catégorie (avec leurs {blocs})", open=False):
                champs_p = [gr.Textbox(label=lbl, lines=2) for _, lbl in noms_p]
            with gr.Accordion("Éléments et alignements (indices visuels ajoutés au sujet)", open=False):
                champ_el = gr.Code(language="json", label="elements et alignements")
            with gr.Row():
                pr_cat = gr.Dropdown([(lbl, k) for k, lbl in noms_p], value="creature", label="Aperçu d'une catégorie")
                pr_desc = gr.Textbox(label="Sujet pour l'aperçu", value="une hermine blanche au bout de queue noir")
            pr_apercu = gr.Textbox(label="Prompt final assemblé (aperçu, rien n'est lancé)", lines=4, interactive=False)
            pr_statut = gr.Markdown("")
            with gr.Row():
                pr_voir = gr.Button("Voir l'aperçu")
                pr_save = gr.Button("Enregistrer", variant="primary")
                pr_reset = gr.Button("Revenir aux valeurs d'origine")

            def lire_p(p):
                d = projets.prompts_bruts(projets.charger(p))
                b = d.get("blocs", {})
                return ([b.get(k, "") for k, _ in noms_blocs] + [d.get(k, "") for k, _ in noms_p]
                        + [json.dumps({"elements": d.get("elements", {}), "alignements": d.get("alignements", {})},
                                      ensure_ascii=False, indent=1)])

            def ecrire_p(p, *vals):
                nb = len(noms_blocs)
                v = {"bloc:" + k: x for (k, _), x in zip(noms_blocs, vals[:nb])}
                v.update({k: x for (k, _), x in zip(noms_p, vals[nb:nb + len(noms_p)])})
                try:
                    v.update(json.loads(vals[-1] or "{}"))
                except ValueError:
                    return "⚠ Éléments et alignements : JSON invalide, rien n'est enregistré."
                projets.ecrire_prompts(projets.charger(p), v)
                return "Prompts du projet enregistrés."

            def apercu_p(p, cat, desc):
                pp = projets.charger(p)
                if cat in ("sol",):
                    return t_image.prompt_sol(pp, desc, "", False)
                pr = t_teu.assembler(pp, {"description": desc}, cat)
                return f"{pr}\n\n({len(pr.split())} mots)"
            tous_p = champs_b + champs_p + [champ_el]
            pr_save.click(ecrire_p, [projet] + tous_p, pr_statut)
            pr_voir.click(apercu_p, [projet, pr_cat, pr_desc], pr_apercu)
            pr_reset.click(lambda p: (projets.prompts_origine(projets.charger(p)), lire_p(p))[1] + ["Valeurs d'origine remises."],
                           projet, tous_p + [pr_statut])
        # ---------------------------------------------------------- projet courant
        def cadres(p):
            q = f"?projet={p}"
            return (f"<iframe src='/tableau{q}' style='width:100%;height:82vh;border:0;border-radius:8px'></iframe>",
                    f"<iframe src='/galerie{q}' style='width:100%;height:82vh;border:0;border-radius:8px'></iframe>")

        def changer(p):
            return [p, *cadres(p), *lire_p(p)]
        sorties_projet = [projet, h_tableau, h_galerie] + tous_p
        p_choix.change(changer, p_choix, sorties_projet)

        def creer(nom):
            if not (nom or "").strip():
                return gr.update(), ""
            p = projets.creer(nom.strip())
            return gr.update(choices=[(x["nom"], x["id"]) for x in projets.lister()], value=p["id"]), ""
        p_creer.click(creer, p_nouveau, [p_choix, p_nouveau])
        b_dossier.click(lambda p: os.startfile(projets.charger(p)["resultats"]), projet)

        # ---------------------------------------------------------- rafraîchissement
        def rafraichir(p):
            api.ACTIVITE["t"] = time.time()
            occ = ("La carte graphique est utilisée par un autre programme : l'Atelier attend."
                   if file.carte_occupee() else "")
            r = {k: dernier(k, p) for k in ("image", "sol", "modele3d", "squelette", "musique", "bruitage")}
            return (tableau_file(), occ, r["image"].get("images"), r["sol"].get("texture"), r["sol"].get("normale"),
                    r["sol"].get("apercu_3x3"), r["modele3d"].get("glb"), r["modele3d"].get("miniature"),
                    r["squelette"].get("glb"), r["squelette"].get("miniature"), r["musique"].get("son"),
                    r["bruitage"].get("son"))
        def suivi_teu(p):
            ts = [t for t in file.etat_file(p, limite=20) if t["type"] == "tout_en_un"]
            if not ts:
                return ""
            lignes = []
            for t in ts[:4]:
                r = t.get("resultat") if isinstance(t.get("resultat"), dict) else {}
                if t["etat"] == "en cours":
                    lignes.append(f"▶ **{t['titre']}** — {t.get('etape') or 'démarrage'} "
                                  f"({int(100 * (t.get('progression') or 0))} %, encore ~{t.get('reste_s', 0) // 60 + 1} min)")
                elif t["etat"] == "en attente":
                    lignes.append(f"… **{t['titre']}** — en attente (n° {t.get('position')})")
                elif t["etat"] == "fini" and r.get("page"):
                    lignes.append(f"✓ **{t['titre']}** — [voir le résultat réuni (3D animée, image, sons, icône, fiche)]"
                                  f"({r['page']})")
                elif t["etat"] == "échec":
                    lignes.append(f"✗ **{t['titre']}** — {t.get('message', '')[:120]}")
            return "#### Derniers Tout-en-un\n" + "\n\n".join(lignes)
        gr.Timer(5.0).tick(suivi_teu, projet, u_suivi)
        sorties = [file_t, occupe, i_res, s_tex, s_norm, s_3x3, m_vue, m_mini, q_vue, q_mini, mu_son, b_son]
        gr.Timer(3.0).tick(rafraichir, projet, sorties)
        gr.Timer(20.0).tick(lambda p: histo(projets.charger(p), "images"), projet, i_histo)
        page.load(changer, p_choix, sorties_projet).then(rafraichir, projet, sorties)
    return page
