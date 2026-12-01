// Choix de l'animation des model-viewer (pages Tout-en-un, comparaison, visionneuse) : model-viewer jouerait sinon
// la PREMIÈRE animation du fichier, souvent « Death » (bête couchée). Règle commune à toute l'Atelier :
// Idle d'abord, sinon la première animation qui n'est ni mort, ni chute, ni coup reçu.
(function () {
  const NOMS = [[/idle|repos|breath/i, 'Repos'], [/walk|marche/i, 'Marche'], [/run|gallop|trot|course/i, 'Course'],
    [/attack|bite|headbutt|claw|strike|attaque/i, 'Attaque'], [/jump|leap|saut/i, 'Saut'], [/hit|damage|hurt/i, 'Touché'],
    [/death|die|dead|mort/i, 'Mort'], [/eat|graze/i, 'Manger'], [/sit/i, 'Assis'], [/fly/i, 'Vol'], [/swim/i, 'Nage'],
    [/fall/i, 'Chute'], [/spin|turn/i, 'Tour'], [/sleep/i, 'Sommeil']];
  const INTERDITES = /death|die|dead|fall|hit|damage/i;
  const court = a => a.split('|').pop();
  window.traduireAnimation = a => { const t = NOMS.find(([re]) => re.test(court(a))); return t ? `${t[1]} (${court(a)})` : court(a); };
  window.choisirAnimation = (liste, voulue) => {
    if (!liste || !liste.length) return null;
    if (voulue) {
      const exacte = liste.find(a => court(a).toLowerCase() === court(voulue).toLowerCase());
      if (exacte) return exacte;
    }
    return liste.find(a => /^idle$/i.test(court(a))) || liste.find(a => /idle/i.test(a))
      || liste.find(a => !INTERDITES.test(a)) || liste[0];
  };
  // Tout model-viewer de la page : au chargement, on choisit l'animation de repos et on la joue.
  document.addEventListener('load', e => {
    const mv = e.target;
    if (!mv || mv.tagName !== 'MODEL-VIEWER' || mv.dataset.animationLibre) return;
    const a = window.choisirAnimation(mv.availableAnimations || []);
    if (a) { mv.animationName = a; mv.play(); }
  }, true);
})();
