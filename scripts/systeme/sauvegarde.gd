extends RefCounted
## Fichiers de sauvegarde (audit du 03/12, G-2) : tout ce qui touche au disque, sorti de partie.gd. Écriture sûre
## (.tmp, copies de secours espacées, remplacement), écriture hors du fil principal, numéro d'écriture, journal
## des sauvegardes, lecture du fichier le plus récent d'un emplacement, résumés gardés pour le menu, types
## vérifiés et conversion des anciens formats. Ne connaît pas l'état de la partie : partie.gd lui donne un
## chemin et un texte (sauver) et reçoit un dictionnaire (charger, menu).

## Format du fichier de sauvegarde. À augmenter quand il change, avec une
## conversion dans migrer() pour que les anciennes sauvegardes restent lisibles.
const VERSION_FORMAT := 5
const Plateforme := preload("res://scripts/plateforme/plateforme.gd")


## Oublie ce qui est gardé pour un emplacement effacé (numéro d'écriture, résumé du menu).
static func oublier(chemin: String) -> void:
	_numeros.erase(chemin)
	_resumes.erase(chemin)


## S-7 : résumés des emplacements déjà lus par le menu, gardés tant que leurs fichiers ne changent pas.
static var _resumes := {}
## S-5 : type attendu de chaque champ d'une sauvegarde. Un champ d'un autre type (fichier retouché à la main ou
## par un mod) reprend cette valeur par défaut au lieu d'arrêter le chargement en erreur. Les nombres entiers et
## à virgule se valent (le JSON ne les distingue pas).
const TYPES_SAUVEGARDE := {
	"version_format": 1, "numero_ecriture": 0, "date": "", "version_jeu": "", "zone": "", "lieu": "",
	"position": [], "ennemis_vaincus": [], "retours": {}, "argent": 0, "inventaire": {}, "equipe": [],
	"nb_joueurs": 1, "mode_solo": "recrutement", "modifs_combattants": {}, "drapeaux": {},
	"joueurs": {"local": {"nom": "Joueur"}}, "reserve": [], "portees": [], "artisanat": {}, "exigeant": false,
	"contraintes": [], "destin": 0, "pacte_rompu": false, "bestiaire": {}, "heros": {}, "temps_jeu": 0.0,
	"temps_sections": {}, "pv_manquants": {}, "triche_active": false,
}

## Résumé d'un fichier d'emplacement : {} s'il n'y a rien, {"illisible": true} si rien ne se lit,
## {"plus_recente": true, "date", "version_jeu"} si la partie vient d'une version plus récente du jeu (S-6),
## sinon la partie convertie au format actuel, chaque champ au bon type (S-5). S-7 : le résumé est gardé tant
## que les fichiers de l'emplacement ne changent pas (le menu ne relit plus 5 fichiers à chaque affichage), et
## la lecture pour le menu n'écrit rien au journal : c'est le chargement qui note une reprise de copie.
static func resume_fichier(chemin: String) -> Dictionary:
	attendre_ecritures()  # S-2 : une écriture en cours finit avant qu'on prenne l'empreinte des fichiers.
	var signature := _signature(chemin)
	if signature == "":
		_resumes.erase(chemin)
		return {}
	var garde: Dictionary = _resumes.get(chemin, {})
	if str(garde.get("signature", "")) == signature:
		return garde.resume
	var d = lire(chemin, false)
	var r: Dictionary
	if not d is Dictionary:
		r = {"illisible": true}
	elif est_trop_recente(d):
		r = {"plus_recente": true, "date": str(d.get("date", "")), "version_jeu": str(d.get("version_jeu", "?"))}
	else:
		r = migrer(normaliser(d))
	_resumes[chemin] = {"signature": signature, "resume": r}
	return r


## Empreinte des fichiers d'un emplacement (nom, date de modification, taille) : "" s'il n'y en a aucun.
static func _signature(chemin: String) -> String:
	var t := ""
	for c in fichiers_emplacement(chemin):
		var f := FileAccess.open(c, FileAccess.READ) if FileAccess.file_exists(c) else null
		if f:
			t += "%s:%d:%d;" % [c.get_file(), FileAccess.get_modified_time(c), f.get_length()]
	return t


## S-6 : la sauvegarde a-t-elle un format plus récent que celui que ce jeu sait lire ?
static func est_trop_recente(d: Dictionary) -> bool:
	return int(nombre(d.get("version_format", 1), 1)) > VERSION_FORMAT


static func nombre(v, defaut: float) -> float:
	return float(v) if v is int or v is float else defaut


## S-5 : remet au type attendu chaque champ connu de la sauvegarde (TYPES_SAUVEGARDE). Un champ absent le reste
## (le chargement prend alors sa valeur par défaut) ; un héros qui n'est pas une fiche est écarté ; une position
## qui n'est pas trois nombres est oubliée. Rend la même sauvegarde, corrigée sur place.
static func normaliser(d: Dictionary) -> Dictionary:
	for cle in TYPES_SAUVEGARDE:
		if not d.has(cle):
			continue
		var defaut = TYPES_SAUVEGARDE[cle]
		var v = d[cle]
		var bon: bool
		if defaut is int or defaut is float:
			bon = v is int or v is float
		else:
			bon = typeof(v) == typeof(defaut)
		if not bon:
			d[cle] = defaut.duplicate(true) if defaut is Array or defaut is Dictionary else defaut
	var p: Array = d.get("position", [])
	if not (p.size() == 3 and p.all(func(x): return x is int or x is float)):
		d.erase("position")
	var hs: Dictionary = d.get("heros", {})
	for id in hs.keys():
		if not hs[id] is Dictionary:
			hs.erase(id)
	return d


## Écriture hors du fil principal (S-2, 04/12) : le texte est figé ici, au moment de sauver ; les fichiers
## (.tmp, copies, remplacement, journal) s'écrivent sur un fil à part, pour ne pas figer l'image. Une seule
## écriture à la fois ; si l'on sauve encore pendant qu'elle tourne, seule la plus récente attend son tour.
## « asynchrone » = false : tout se fait tout de suite (outils, tests qui relisent aussitôt).
static var asynchrone := true
static var _verrou := Mutex.new()
static var _attente: Array = []
static var _actif := false
static var _tache := -1


static func lancer_ecriture(cible: String, texte: String, n: int, z: String, t: float) -> void:
	var travail := [cible, texte, n, z, t]
	_resumes.erase(cible)  # S-7 : le résumé gardé pour le menu est périmé (fil principal : pas de partage).
	if not asynchrone:
		_ecrire_et_noter(travail)
		return
	_verrou.lock()
	_attente = travail
	var demarrer := not _actif
	_actif = true
	_verrou.unlock()
	if demarrer:
		if _tache != -1:
			WorkerThreadPool.wait_for_task_completion(_tache)
		_tache = WorkerThreadPool.add_task(_boucle_ecriture, false, "Sauvegarde")


static func _boucle_ecriture() -> void:
	while true:
		_verrou.lock()
		var travail := _attente
		_attente = []
		if travail.is_empty():
			_actif = false
			_verrou.unlock()
			return
		_verrou.unlock()
		_ecrire_et_noter(travail)


static func _ecrire_et_noter(travail: Array) -> void:
	var resultat := ecrire_sauvegarde(travail[0], travail[1])
	noter_sauvegarde(travail[2], travail[3], travail[4], resultat)
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		Plateforme.sauvegarde_ecrite(travail[0])
	else:
		Plateforme.sauvegarde_ecrite.call_deferred(travail[0])


## Attend la fin de l'écriture en cours (avant de relire un emplacement, et en quittant le jeu).
static func attendre_ecritures() -> void:
	if _tache != -1:
		WorkerThreadPool.wait_for_task_completion(_tache)
		_tache = -1
	# Une sauvegarde arrivée juste après la fin de la boucle : écrite ici.
	_verrou.lock()
	var reste := _attente
	_attente = []
	_actif = false
	_verrou.unlock()
	if not reste.is_empty():
		_ecrire_et_noter(reste)


## Numéro d'écriture (S-3) : +1 à chaque sauvegarde d'un emplacement, toujours au-dessus de tous ses fichiers
## (principal, .tmp, copies), même pour une nouvelle partie posée sur un emplacement occupé. C'est lui qui dit
## quel fichier est le plus récent : l'heure locale peut reculer (changement d'heure, horloge remise).
static var _numeros := {}


static func numero_suivant(chemin: String) -> int:
	if not _numeros.has(chemin):
		var plus_haut := 0
		for c in fichiers_emplacement(chemin):
			if FileAccess.file_exists(c):
				var d = JSON.parse_string(FileAccess.get_file_as_string(c))
				if d is Dictionary:
					plus_haut = maxi(plus_haut, int(d.get("numero_ecriture", 0)))
		_numeros[chemin] = plus_haut
	_numeros[chemin] = int(_numeros[chemin]) + 1
	return _numeros[chemin]


## Journal des sauvegardes (03/12, après des copies de secours de l'emplacement 2 inexpliquées faute de
## journal) : une ligne par écriture (heure, emplacement, zone, temps de jeu, résultat), à part des journaux
## du moteur que Godot fait tourner vite. On garde les 2 000 dernières lignes (le fichier peut monter au double
## avant d'être coupé, S-2).
static var journal_sauvegardes := "user://journal_sauvegardes.txt"
static var lignes_journal := 2000


static func noter_sauvegarde(n: int, z: String, t: float, resultat: String) -> void:
	var ligne := "%s | emplacement %d | %s | %.1f s | %s" % [Time.get_datetime_string_from_system(), n, z, t, resultat]
	# S-2 (04/12) : la ligne s'ajoute au bout du fichier ; il n'est réécrit (les « lignes_journal » dernières
	# gardées) que lorsqu'il dépasse le double de la limite, pas à chaque sauvegarde.
	var existe := FileAccess.file_exists(journal_sauvegardes)
	if not _compte_journal.has(journal_sauvegardes):
		var nb_lu := 0
		if existe:
			nb_lu = FileAccess.get_file_as_string(journal_sauvegardes).split("\n", false).size()
		_compte_journal[journal_sauvegardes] = nb_lu
	var f := FileAccess.open(journal_sauvegardes, FileAccess.READ_WRITE if existe else FileAccess.WRITE)
	if f == null:
		return
	f.seek_end()
	f.store_string(ligne + "\n")
	f.close()
	var nb := int(_compte_journal[journal_sauvegardes]) + 1
	if nb > 2 * lignes_journal:
		var lignes: PackedStringArray = FileAccess.get_file_as_string(journal_sauvegardes).split("\n", false)
		lignes = lignes.slice(maxi(0, lignes.size() - lignes_journal))
		var g := FileAccess.open(journal_sauvegardes, FileAccess.WRITE)
		if g:
			g.store_string("\n".join(lignes) + "\n")
			g.close()
		nb = lignes.size()
	_compte_journal[journal_sauvegardes] = nb


## Lignes du journal des sauvegardes, comptées une fois par session (par chemin) puis tenues à jour.
static var _compte_journal := {}


## Nombre d'essais pour remplacer le principal par le .tmp (un antivirus ou un indexeur peut le tenir ouvert
## un instant), avec une courte pause entre deux.
const ESSAIS_REMPLACEMENT := 3


## Écrit une sauvegarde sans jamais perdre la partie (03/12) : d'abord dans <cible>.tmp (une coupure en
## pleine écriture ne casse rien), rotation des copies de secours, puis le .tmp remplace le principal.
## Chaque opération sur les fichiers est vérifiée et chaque échec va au journal. Si le principal ne se
## remplace pas (fichier tenu ouvert…), on réessaie, puis on l'écrit directement ; si même cela échoue,
## la partie reste dans le .tmp, que le chargement sait reprendre. Rend « ok… » ou « échec… ».
static func ecrire_sauvegarde(cible: String, texte: String) -> String:
	var tmp := cible + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		var e := error_string(FileAccess.get_open_error())
		Journal.erreur("Sauvegarde impossible (%s) : %s" % [tmp.get_file(), e])
		return "échec : .tmp non écrit (%s)" % e
	f.store_string(texte)
	f.close()
	var notes: PackedStringArray = _tourner_copies(cible)
	var err := OK
	for essai in ESSAIS_REMPLACEMENT:
		err = OK
		if FileAccess.file_exists(cible):
			err = DirAccess.remove_absolute(cible)
		if err == OK:
			err = DirAccess.rename_absolute(tmp, cible)
		if err == OK:
			return "ok" if notes.is_empty() else "ok (%s)" % ", ".join(notes)
		OS.delay_msec(60)
	Journal.erreur("Sauvegarde : %s ne se remplace pas (%s) ; écriture directe." % [cible.get_file(), error_string(err)])
	var g := FileAccess.open(cible, FileAccess.WRITE)
	if g:
		g.store_string(texte)
		g.close()
		if FileAccess.get_file_as_string(cible) == texte:
			if DirAccess.remove_absolute(tmp) != OK:
				Journal.erreur("Sauvegarde : %s reste en place (sans danger)." % tmp.get_file())
			return "ok, écrite directement (remplacement impossible : %s)" % error_string(err)
	Journal.erreur("Sauvegarde : %s non écrit ; la partie est gardée dans %s." % [cible.get_file(), tmp.get_file()])
	return "échec : partie gardée dans %s (%s)" % [tmp.get_file(), error_string(err)]


## Trois copies de secours (.1 la plus récente, .3 la plus ancienne), espacées d'au moins 5 minutes de jeu
## (S-1). Elles ne servent qu'à relire
## une sauvegarde abîmée : on ne choisit pas d'y revenir (le mode Exigeant reste sans retour).
const NB_COPIES := 3


## Décale les copies (.2 → .3, .1 → .2) et copie le principal en .1. Chaque échec va au journal et dans la
## liste rendue ; il n'arrête pas la sauvegarde (les copies ne sont qu'un filet).
static func _tourner_copies(chemin: String) -> PackedStringArray:
	var notes: PackedStringArray = []
	if not FileAccess.file_exists(chemin):
		return notes
	# S-1 (04/12) : les copies sont espacées d'au moins « ecart_copies » secondes de jeu. Si le principal qu'on
	# va remplacer n'a pas ce temps de plus que la copie .1, les copies restent telles quelles : trois
	# sauvegardes rapprochées (porte, combat, porte) ne chassent plus les copies d'il y a une heure.
	if FileAccess.file_exists(chemin + ".1"):
		var t_principal = _temps_de(chemin)
		var t_copie = _temps_de(chemin + ".1")
		if t_principal != null and t_copie != null and t_principal >= t_copie and t_principal - t_copie < ecart_copies:
			return notes
	for i in range(NB_COPIES, 1, -1):
		var avant := "%s.%d" % [chemin, i - 1]
		var apres := "%s.%d" % [chemin, i]
		if FileAccess.file_exists(avant):
			if FileAccess.file_exists(apres) and DirAccess.remove_absolute(apres) != OK:
				notes.append("%s non effacé" % apres.get_file())
			var e := DirAccess.rename_absolute(avant, apres)
			if e != OK:
				notes.append("%s → %s : %s" % [avant.get_file(), apres.get_file(), error_string(e)])
	var e2 := DirAccess.copy_absolute(chemin, chemin + ".1")
	if e2 != OK:
		notes.append("copie .1 : %s" % error_string(e2))
	for n in notes:
		Journal.erreur("Copies de secours : " + n)
	return notes


## Écart minimal entre deux copies de secours, en secondes de temps de jeu (S-1 : 5 minutes).
static var ecart_copies := 300.0


## Temps de jeu d'un fichier de sauvegarde, null s'il ne se lit pas.
static func _temps_de(c: String):
	var d = JSON.parse_string(FileAccess.get_file_as_string(c))
	if d is Dictionary and d.has("temps_jeu"):
		return float(d.temps_jeu)
	return null


## Les fichiers d'un emplacement : le principal, le .tmp d'une écriture inachevée, puis les copies de secours.
static func fichiers_emplacement(chemin: String) -> Array:
	return [chemin, chemin + ".tmp"] + range(1, NB_COPIES + 1).map(func(i): return "%s.%d" % [chemin, i])


## Contenu d'une sauvegarde : le fichier lisible le PLUS RÉCENT (champ « date », puis temps de jeu) parmi le
## principal, un .tmp resté là (remplacement du principal raté) et les copies de secours. D'habitude c'est le
## principal (les copies sont plus anciennes : on ne revient jamais en arrière, le mode Exigeant reste sans
## retour). Si c'est un autre fichier, le journal le dit. null si rien ne se lit.
static func lire(chemin: String, noter := true):
	attendre_ecritures()
	var meilleur = null
	var source := ""
	for c in fichiers_emplacement(chemin):
		if not FileAccess.file_exists(c):
			continue
		var d = JSON.parse_string(FileAccess.get_file_as_string(c))
		if not d is Dictionary:
			continue
		if meilleur == null or plus_recente(d, meilleur):
			meilleur = d
			source = c
	if noter and meilleur != null and source != chemin:
		var pourquoi := "principal illisible ou absent" if not _lisible(chemin) else "plus récente que le principal"
		Journal.erreur("Sauvegarde : reprise depuis %s (%s)." % [source.get_file(), pourquoi])
	return meilleur


static func _lisible(c: String) -> bool:
	return FileAccess.file_exists(c) and JSON.parse_string(FileAccess.get_file_as_string(c)) is Dictionary


## a est-elle strictement plus récente que b ? Le numéro d'écriture d'abord (S-3 : il ne recule jamais, l'heure
## locale si). Un fichier sans numéro date d'avant ce numéro : il est plus ancien qu'un fichier qui en a un.
## Entre deux fichiers sans numéro : la date d'écriture, puis le temps de jeu à date égale. La date ne sert
## plus qu'à l'affichage pour les nouveaux fichiers.
static func plus_recente(a: Dictionary, b: Dictionary) -> bool:
	var na = a.get("numero_ecriture")
	var nb = b.get("numero_ecriture")
	na = na if na is int or na is float else null  # S-5 : un numéro abîmé compte comme absent.
	nb = nb if nb is int or nb is float else null
	if na != null and nb != null and int(na) != int(nb):
		return int(na) > int(nb)
	if (na == null) != (nb == null):
		return na != null
	var da := str(a.get("date", ""))
	var db := str(b.get("date", ""))
	if da != db:
		return da > db
	return float(a.get("temps_jeu", 0.0)) > float(b.get("temps_jeu", 0.0))


## Convertit une ancienne sauvegarde vers le format actuel.
static func migrer(d: Dictionary) -> Dictionary:
	var v := int(nombre(d.get("version_format", 1), 1))
	if v < 2:
		# Format 1 : seulement zone, position, date.
		d.version_format = 2
	if int(d.version_format) < 3:
		# Format 2 → 3 : ajout des joueurs et de l'état par héros.
		d.joueurs = {"local": {"nom": "Joueur"}}
		d.heros = {}
		d.version_format = 3
	if int(d.version_format) < 4:
		# Format 3 → 4 : alignement en jauge (-100 à +100) au lieu de trois compteurs.
		for id in d.get("heros", {}):
			var h: Dictionary = d.heros[id]
			if h.get("alignement") is Dictionary:
				var a: Dictionary = h.alignement
				h.alignement = clampi(int(a.get("bon", 0)) - int(a.get("chaos", 0)), -100, 100)
		d.version_format = 4
	if int(d.version_format) < 5:
		# Format 4 → 5 : réserve de créatures capturées et bestiaire.
		d.reserve = []
		d.bestiaire = {}
		d.version_format = 5
	return d
