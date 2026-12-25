(() => {
  // Le site refuse d'être affiché dans la page de quelqu'un d'autre
  if (window.top !== window.self) { document.documentElement.hidden = true; return; }
  const C = window.NEBULA, d = document, $ = (s, r = d) => r.querySelector(s), $$ = (s, r = d) => [...r.querySelectorAll(s)];
  const calme = matchMedia("(prefers-reduced-motion: reduce)");
  d.documentElement.classList.add("js");

  // Navigation
  const nav = $(".nav"), menu = $(".menu"), liens = $(".nav nav");
  const pose = () => nav.classList.toggle("pose", scrollY > 20);
  addEventListener("scroll", pose, { passive: true }); pose();
  const ouvrir = o => { menu.setAttribute("aria-expanded", o); liens.classList.toggle("ouvert", o); nav.classList.toggle("pose", o || scrollY > 20); };
  menu.addEventListener("click", () => ouvrir(menu.getAttribute("aria-expanded") !== "true"));
  liens.addEventListener("click", e => e.target.closest("a") && ouvrir(false));
  addEventListener("keydown", e => { if (e.key === "Escape" && liens.classList.contains("ouvert")) { ouvrir(false); menu.focus(); } });

  // Boutons de téléchargement, réglés par config.js
  const heure = Date.parse(C.ouverture || "") || 0;
  let ecart = 0; // écart entre l'horloge du visiteur et celle du serveur
  const ferme = () => Date.now() + ecart < heure;
  const attente = () => {
    const s = Math.max(0, Math.ceil((heure - Date.now() - ecart) / 1000)), n = v => String(v).padStart(2, "0");
    return `Ouverture dans ${n(Math.floor(s / 3600))}:${n(Math.floor(s / 60) % 60)}:${n(s % 60)}`;
  };
  const quand = () => "Disponible à " + new Date(heure).toLocaleTimeString("fr-FR", { hour: "2-digit", minute: "2-digit" }).replace(":", "h");
  const bouton = f => {
    const bloque = f.url && ferme();
    const a = d.createElement("a"); a.className = "touche";
    a.innerHTML = `<span class="ombre"></span><span class="tranche"></span><span class="dessus"><span class="rond"><svg viewBox="0 0 24 24" aria-hidden="true"><path class="fleche" d="M12 4v11m-4.5-4.5L12 15l4.5-4.5"/><path d="M4.5 19.5h15"/></svg></span><span><b></b><small></small></span></span>`;
    $("b", a).textContent = bloque ? quand() : f.url ? "Télécharger .exe" : "Téléchargement indisponible";
    $("small", a).textContent = bloque ? attente() : f.url ? `${f.nom}, ${f.taille}` : "Le fichier n'est pas encore en ligne";
    if (bloque) $("small", a).dataset.attente = "";
    if (f.url && !bloque) a.href = f.url; else { a.setAttribute("role", "link"); a.setAttribute("aria-disabled", "true"); a.tabIndex = 0; }
    return a;
  };
  // Avant l'ouverture, rien sur le site ne mène au dépôt : on y trouve aussi le fichier
  const ouvrirDepot = () => {
    $$("[data-depot]").forEach(e => e.href = C.depot + e.dataset.depot);
    $$("[data-source]").forEach(e => e.href = C.source);
    $$("[data-clone]").forEach(e => e.textContent = C.depot);
    $$("[data-ouvert]").forEach(e => e.hidden = false);
  };
  const poser = () => {
    const envoi = $("#candidature form button[type=submit], #candidature form button:not([type])");
    if (envoi) {
      envoi.dataset.texte ||= envoi.textContent;
      envoi.disabled = ferme(); envoi.textContent = ferme() ? quand() : envoi.dataset.texte;
    }
    if (!ferme()) ouvrirDepot();
    $$("[data-bouton]").forEach(e => e.replaceChildren(bouton(C.telechargements[0])));
    $$(".fichier > .touche").forEach((e, i) => e.replaceWith(bouton(C.telechargements[i])));
  };
  poser();
  $$("[data-version]").forEach(e => e.textContent = C.version);
  const liste = $("[data-fichiers]");
  if (liste) liste.replaceChildren(...C.telechargements.map(f => {
    const art = d.createElement("article"); art.className = "fichier";
    art.innerHTML = `<div><h3></h3><p></p><dl class="fiche"></dl></div>`;
    $("h3", art).textContent = f.nom; $("p", art).textContent = f.description;
    for (const [k, v] of [["Version", f.version], ["Taille", f.taille], ["Système", f.systeme], ["Fichier", f.fichier]]) if (v) {
      const g = d.createElement("div"); g.append(Object.assign(d.createElement("dt"), { textContent: k }), Object.assign(d.createElement("dd"), { textContent: v })); $("dl", art).append(g);
    }
    art.append(bouton(f));
    if (f.sha256) { const e = d.createElement("div"); e.className = "empreinte"; e.append("Empreinte SHA-256, pour vérifier que ton fichier est le bon", Object.assign(d.createElement("code"), { textContent: f.sha256 })); art.append(e); }
    return art;
  }));

  // Compte à rebours, puis ouverture sans recharger la page
  if (heure) {
    const battre = () => {
      if (ferme()) { $$("[data-attente]").forEach(e => e.textContent = attente()); setTimeout(battre, 1000); }
      else if ($("[data-attente]") || $("[data-ouvert][hidden]")) poser();
    };
    battre();
    fetch("config.js", { method: "HEAD", cache: "no-store" }).then(x => {
      const t = Date.parse(x.headers.get("date") || ""), avant = ferme();
      if (!t || Math.abs(t - Date.now()) < 5000) return;
      ecart = t - Date.now();
      if (avant !== ferme()) { poser(); battre(); }
    }).catch(() => {});
  }

  // Visite du launcher
  const onglets = $$(".onglets button"), vue = $("#vue"), legende = $(".legende");
  const montrer = b => {
    const v = C.captures[b.dataset.vue];
    onglets.forEach(o => { const oui = o === b; o.setAttribute("aria-selected", oui); o.tabIndex = oui ? 0 : -1; });
    vue.srcset = `${v.image}-900.webp 900w, ${v.image}.webp 1800w`; vue.src = `${v.image}.webp`;
    vue.alt = `Page ${b.textContent.trim()} de Nebula Launcher`; legende.textContent = v.legende;
    $(".ecran").setAttribute("aria-labelledby", b.id);
    vue.classList.remove("entre"); void vue.offsetWidth; vue.classList.add("entre");
  };
  onglets.forEach((b, i) => {
    b.addEventListener("click", () => montrer(b));
    b.addEventListener("keydown", e => {
      const n = { ArrowDown: 1, ArrowRight: 1, ArrowUp: -1, ArrowLeft: -1 }[e.key]; if (!n) return;
      e.preventDefault(); const c = onglets[(i + n + onglets.length) % onglets.length]; c.focus(); montrer(c);
    });
  });

  // Apparitions au défilement
  const oeil = new IntersectionObserver(l => l.forEach(x => { if (x.isIntersecting) { x.target.classList.add("vu"); oeil.unobserve(x.target); } }), { rootMargin: "0px 0px -8% 0px" });
  $$(".monte").forEach(e => oeil.observe(e));

  // La fenêtre suit doucement le curseur ; la boucle s'arrête dès qu'elle est en place
  const objet = $(".objet"), ciel = $(".ciel");
  if (objet && matchMedia("(hover:hover)").matches) {
    let bx = 0, by = 0, x = 0, y = 0, tourne = 0;
    const pas = () => {
      x += (bx - x) * .07; y += (by - y) * .07;
      objet.style.setProperty("--ry", `${x * 7}deg`); objet.style.setProperty("--rx", `${-y * 4.5}deg`);
      ciel.style.transform = `translate3d(${-x * 16}px,${-y * 11}px,0)`;
      tourne = Math.abs(bx - x) + Math.abs(by - y) > .002 ? requestAnimationFrame(pas) : 0;
    };
    $(".hero").addEventListener("pointermove", e => { if (calme.matches) return; bx = e.clientX / innerWidth * 2 - 1; by = e.clientY / innerHeight * 2 - 1; tourne ||= requestAnimationFrame(pas); });
  }

  // Candidature : prépare un message GitHub, que la personne relit et envoie elle-même
  const f = $("#candidature form");
  if (f) {
    $$(".choisir").forEach(b => b.addEventListener("click", () => { f.poste.value = b.dataset.poste; $("#candidature").scrollIntoView(); f.fait.focus({ preventScroll: true }); }));
    f.addEventListener("submit", e => {
      e.preventDefault(); if (ferme()) return;
      const corps = `### Poste\n${f.poste.value}\n\n### Ce que je sais faire\n${f.fait.value}\n\n### Mon travail\n${f.lien.value || "Aucun lien pour le moment"}`;
      open(`${C.depot}/issues/new?title=${encodeURIComponent("Candidature : " + f.poste.value)}&body=${encodeURIComponent(corps)}`, "_blank", "noopener");
    });
  }
})();
