// Commun à toutes les pages : rubrique en cours dans le menu, état de la carte graphique et de la file (GET
// /api/sante, qui ne compte pas comme une activité), et les icônes des choses qu'on peut créer.
(function () {
  const ici = location.pathname.split('/')[1] || 'accueil';
  const rubrique = {tout_en_un: 'galerie', comparaison: 'galerie', voir: 'galerie', document: 'aide'}[ici] || ici;
  document.querySelectorAll('#am a[data-p]').forEach(a => { if (a.dataset.p === rubrique) { a.setAttribute('aria-current', 'page'); if (a.closest('details')) a.closest('details').open = true; } });
  const voyant = document.getElementById('am-voyant'), texte = document.getElementById('am-carte-texte'), compte = document.getElementById('am-compte');
  async function sante() {
    try {
      const s = await (await fetch('/api/sante')).json(), sur = s.sur_la_carte, n = (s.en_attente || 0) + (s.travaux_en_cours || []).length;
      voyant.className = 'am-voyant' + (s.pause ? ' pause' : sur ? ' occupe' : '');
      texte.textContent = s.pause ? 'File en pause' + (s.en_attente ? ` · ${s.en_attente} en attente` : '') : 'Carte graphique ' + (sur ? 'occupée' : 'libre') + (s.en_attente ? ` · ${s.en_attente} en attente` : '');
      compte.hidden = !n; compte.textContent = n;
    } catch (e) { voyant.className = 'am-voyant muet'; texte.textContent = 'L\'Atelier ne répond pas'; }
  }
  if (voyant) { sante(); setInterval(() => { if (!document.hidden) sante(); }, 5000); }
})();
const ICONES = (() => {
  const s = d => `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`;
  return {
    personnage: s('<circle cx="12" cy="7.5" r="3.5"/><path d="M5 20c0-4 3-6.5 7-6.5s7 2.5 7 6.5"/>'),
    creature: s('<circle cx="6.5" cy="10" r="1.7"/><circle cx="10" cy="6.2" r="1.7"/><circle cx="14" cy="6.2" r="1.7"/><circle cx="17.5" cy="10" r="1.7"/><path d="M7.8 17.2c0-2.6 1.9-4.7 4.2-4.7s4.2 2.1 4.2 4.7c0 1.5-1.2 2.4-2.6 2.1-1.1-.3-2.1-.3-3.2 0-1.4.3-2.6-.6-2.6-2.1z"/>'),
    objet: s('<path d="M4 8l8-4 8 4v8l-8 4-8-4z"/><path d="M4 8l8 4 8-4M12 12v8"/>'),
    icone: s('<rect x="4" y="4" width="16" height="16" rx="4"/><path d="M12 7.8l1.3 2.7 2.9.4-2.1 2 .5 2.9-2.6-1.4-2.6 1.4.5-2.9-2.1-2 2.9-.4z"/>'),
    sol: s('<rect x="4" y="4" width="16" height="16" rx="2"/><path d="M4 9.3h16M4 14.7h16M9.3 4v5.3M14.7 9.3v5.4M9.3 14.7V20"/>'),
    musique: s('<path d="M9 18V6l10-2v12"/><circle cx="6.5" cy="18" r="2.5"/><circle cx="16.5" cy="16" r="2.5"/>'),
    bruitage: s('<path d="M4 10v4h3l5 4V6L7 10z"/><path d="M15.5 9a4 4 0 010 6M18 6.5a8 8 0 010 11"/>'),
    image: s('<rect x="3.5" y="5" width="17" height="14" rx="2"/><circle cx="9" cy="10" r="1.5"/><path d="M4 17l5-4 3 2.5 3.5-4L20 16"/>'),
    modele3d: s('<circle cx="12" cy="12" r="8"/><ellipse cx="12" cy="12" rx="3.5" ry="8"/><path d="M4 12h16"/>'),
  };
})();
