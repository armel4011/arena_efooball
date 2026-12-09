// ARENA — interactions du site (sans framework).
//  1) i18n : traduit les nœuds de texte vers la langue choisie (auto = langue
//     du navigateur, repli FR). Le HTML garde le design d'origine.
//  2) sélecteur de langue.
//  3) mouvement : entrée dans l'arène, galerie en perspective, boucles vidéo.
//  4) téléchargement plus rapide : détection d'appareil (build le plus léger).
//  5) vidéo d'installation : une vidéo par langue, lue DANS le site.
(function () {
  'use strict';
  var SUPPORTED = ['fr', 'en', 'es', 'pt'];
  var STORE = 'arena_lang';
  var MAP = window.I18N_MAP || { en: {}, es: {}, pt: {} };

  /* ---------- i18n : traduction des nœuds de texte ---------- */
  var nodes = []; // { node, fr, lead, trail }

  function collect() {
    var walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT, {
      acceptNode: function (n) {
        var p = n.parentNode;
        while (p && p.nodeName) {
          var t = p.nodeName.toUpperCase();
          if (t === 'SCRIPT' || t === 'STYLE' || t === 'NOSCRIPT') return NodeFilter.FILTER_REJECT;
          p = p.parentNode;
        }
        return n.nodeValue && n.nodeValue.trim() ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_REJECT;
      }
    });
    var n;
    while ((n = walker.nextNode())) {
      var v = n.nodeValue;
      var lead = (v.match(/^\s*/) || [''])[0];
      var trail = (v.match(/\s*$/) || [''])[0];
      var fr = v.trim().replace(/\s+/g, ' ');
      nodes.push({ node: n, fr: fr, lead: lead, trail: trail });
    }
  }

  function translate(lang) {
    var dict = (lang === 'fr') ? null : (MAP[lang] || {});
    for (var i = 0; i < nodes.length; i++) {
      var e = nodes[i];
      var txt = dict ? (dict[e.fr] != null ? dict[e.fr] : e.fr) : e.fr;
      e.node.nodeValue = e.lead + txt + e.trail;
    }
    document.documentElement.setAttribute('lang', lang);
  }

  function pickLang() {
    try { var s = localStorage.getItem(STORE); if (s && SUPPORTED.indexOf(s) > -1) return s; } catch (e) {}
    var navs = (navigator.languages && navigator.languages.length) ? navigator.languages : [navigator.language || 'fr'];
    for (var i = 0; i < navs.length; i++) {
      var c = String(navs[i]).toLowerCase().split(/[-_]/)[0];
      if (SUPPORTED.indexOf(c) > -1) return c;
    }
    return 'fr';
  }

  function setLang(lang) {
    translate(lang);
    window.__arenaLang = lang;
    try { localStorage.setItem(STORE, lang); } catch (e) {}
    var cur = document.getElementById('langCur');
    var names = { fr: 'Français', en: 'English', es: 'Español', pt: 'Português' };
    if (cur) cur.textContent = names[lang] || lang.toUpperCase();
    refreshVideoLang();
    drawReco();
  }

  /* ---------- sélecteur de langue ---------- */
  function setupLangMenu() {
    var btn = document.getElementById('langBtn');
    var menu = document.getElementById('langMenu');
    if (!btn || !menu) return;
    btn.addEventListener('click', function (e) {
      e.stopPropagation();
      btn.setAttribute('aria-expanded', String(!menu.classList.toggle('hidden')));
    });
    document.addEventListener('click', function () { menu.classList.add('hidden'); });
    menu.addEventListener('click', function (e) { e.stopPropagation(); });
    var items = menu.querySelectorAll('[data-set-lang]');
    for (var i = 0; i < items.length; i++) {
      items[i].addEventListener('click', function () { setLang(this.getAttribute('data-set-lang')); menu.classList.add('hidden'); });
    }
  }

  /* ---------- vidéo d'installation : chargée au clic, une par langue ---------- */
  var playing = false;
  function refreshVideoLang() {
    var wrap = document.getElementById('videoWrap');
    if (!wrap || !playing) return;
    var lang = window.__arenaLang || 'fr';
    var id = wrap.getAttribute('data-video-' + lang) || wrap.getAttribute('data-video-fr');
    var old = wrap.querySelector('iframe');
    if (old && old.getAttribute('data-vid') === id) return;
    var f = document.createElement('iframe');
    f.src = 'https://www.youtube-nocookie.com/embed/' + encodeURIComponent(id) + '?autoplay=1&rel=0&playsinline=1&hl=' + lang;
    f.title = 'ARENA';
    f.allow = 'accelerometer; autoplay; encrypted-media; gyroscope; picture-in-picture; fullscreen';
    f.setAttribute('allowfullscreen', '');
    f.setAttribute('referrerpolicy', 'strict-origin-when-cross-origin');
    f.setAttribute('data-vid', id);
    wrap.replaceChildren(f);
  }
  function setupVideo() {
    var b = document.querySelector('.play');
    if (b) b.addEventListener('click', function () { playing = true; refreshVideoLang(); });
  }

  /* ---------- téléchargement : reconnaît l'appareil ---------- */
  var detected = null;
  function drawReco() {
    var reco = document.getElementById('dl-reco');
    if (!reco || !detected) return;
    var l = window.__arenaLang || 'fr';
    var T = function (fr) { return (l !== 'fr' && MAP[l] && MAP[l][fr]) || fr; };
    var d = {
      pc: ['Ouvre cette page depuis ton téléphone Android : le bon build se télécharge en un clic.'],
      old: ['Détecté : appareil 32 bits. Voici le build adapté — le plus léger.', 'ancien', '74 Mo'],
      modern: ['Détecté : téléphone 64 bits. Build recommandé — le plus léger et rapide à installer.', 'moderne', '94 Mo']
    }[detected];
    reco.className = 'reco' + (d[1] ? ' ok' : '');
    var t = document.createElement('span');
    t.textContent = T(d[0]);
    reco.replaceChildren(t);
    if (d[1]) {
      var a = document.createElement('a');
      a.className = 'btn'; a.href = '/downloads/arena-android-' + d[1] + '.apk?v=4081';
      a.setAttribute('download', '');
      a.textContent = T('Télécharger') + ' (' + d[2] + ')';
      reco.appendChild(a);
    }
  }
  function setupDownload() {
    if (!document.getElementById('dl-reco')) return;
    var ua = navigator.userAgent || '';
    function decide(bits) { detected = !/Android/i.test(ua) ? 'pc' : bits === '32' ? 'old' : 'modern'; drawReco(); }
    var is32 = /(armv7|armeabi)/i.test(ua) && !/(arm64|aarch64|x86_64)/i.test(ua);
    if (navigator.userAgentData && navigator.userAgentData.getHighEntropyValues) {
      navigator.userAgentData.getHighEntropyValues(['bitness']).then(function (d) { decide(d.bitness); }, function () { decide(''); });
    } else decide(is32 ? '32' : '');
    document.querySelectorAll('.build').forEach(function (c) {
      c.addEventListener('pointermove', function (e) {
        var r = c.getBoundingClientRect();
        c.style.setProperty('--mx', e.clientX - r.left + 'px');
        c.style.setProperty('--my', e.clientY - r.top + 'px');
      });
    });
  }

  /* ---------- mouvement ---------- */
  var calm = matchMedia('(prefers-reduced-motion: reduce)').matches;
  function setupScroll() {
    var gate = document.querySelector('.gate'), top = document.querySelector('.top'), steps = document.querySelector('.steps');
    var queued = false;
    function run() {
      queued = false;
      var vh = innerHeight;
      if (top) top.classList.toggle('on', scrollY > 40);
      if (gate) {
        var p = Math.max(0, Math.min(1, -gate.getBoundingClientRect().top / (gate.offsetHeight - vh)));
        if (calm) p = p > 0.3 ? 1 : 0;
        // Les téléphones sont posés aux 3/4 : le dernier quart laisse le temps de lire.
        p = Math.min(1, p / 0.8);
        gate.style.setProperty('--p', p.toFixed(4));
        gate.classList.toggle('gone', p > 0.3);
      }
      if (steps && !calm) {
        var r = steps.getBoundingClientRect();
        steps.style.setProperty('--s', Math.max(0, Math.min(1, (vh * 0.85 - r.top) / (vh * 0.5))).toFixed(3));
      }
    }
    function ask() { if (!queued) { queued = true; requestAnimationFrame(run); } }
    addEventListener('scroll', ask, { passive: true });
    addEventListener('resize', ask);
    run();
  }
  function setupLoops() {
    var c = navigator.connection;
    // Pas de vidéo d'ambiance si animations réduites ou économie de données.
    if (calm || (c && (c.saveData || /2g/.test(c.effectiveType || '')))) return;
    var paused = false, vids = [].slice.call(document.querySelectorAll('video[data-src]'));
    if (!vids.length) return;
    var io = new IntersectionObserver(function (es) {
      es.forEach(function (e) {
        var v = e.target;
        v.__on = e.isIntersecting;
        if (v.__on && !paused) { if (!v.src) v.src = v.getAttribute('data-src'); var p = v.play(); if (p) p.catch(function () {}); } else v.pause();
      });
    }, { rootMargin: '100px' });
    vids.forEach(function (v) { io.observe(v); });
    var b = document.createElement('button');
    b.type = 'button'; b.className = 'snd'; b.textContent = '❚❚';
    function name() { var l = window.__arenaLang, k = paused ? "Relancer l'animation" : "Mettre l'animation en pause"; b.setAttribute('aria-label', (MAP[l] && MAP[l][k]) || k); }
    b.addEventListener('click', function () {
      paused = !paused; b.textContent = paused ? '▶' : '❚❚'; name();
      vids.forEach(function (v) { if (paused) v.pause(); else if (v.__on) v.play(); });
      document.querySelector('.strip div').style.animationPlayState = paused ? 'paused' : '';
    });
    name();
    var st = document.querySelector('.stage'); if (st) st.appendChild(b);
  }
  /* Galerie en perspective : même mouvement que l'app. */
  function setupGallery() {
    var g = document.getElementById('gal');
    if (!g) return;
    var cards = [].slice.call(g.children), n = cards.length, active = 0, pos = 0, raf = 0, drag = null;
    var prev = document.getElementById('prev'), next = document.getElementById('next'), out = document.getElementById('gpos');
    function draw() {
      var w = cards[0].offsetWidth;
      cards.forEach(function (el, i) {
        var d = i - pos, a = Math.min(Math.abs(d), 3);
        el.style.transform = 'translate3d(' + d * w * 0.74 + 'px,0,' + -a * 110 + 'px) rotateY(' + Math.max(-1, Math.min(1, -d)) * Math.min(a, 1.4) * 38 + 'deg) scale(' + (1 - a * 0.04) + ')';
        el.style.zIndex = 100 - Math.round(a * 10);
        el.style.filter = 'brightness(' + (1 - Math.min(a * 0.22, 0.6)) + ')';
      });
    }
    function tick() {
      raf = 0;
      pos += (active - pos) * (calm ? 1 : 0.12);
      if (Math.abs(active - pos) < 0.001) pos = active;
      draw();
      if (pos !== active && !drag) raf = requestAnimationFrame(tick);
    }
    function go(i) {
      active = Math.max(0, Math.min(n - 1, i));
      out.textContent = active + 1 + ' / ' + n;
      prev.disabled = active === 0; next.disabled = active === n - 1;
      if (!raf) raf = requestAnimationFrame(tick);
    }
    prev.addEventListener('click', function () { go(active - 1); });
    next.addEventListener('click', function () { go(active + 1); });
    g.addEventListener('keydown', function (e) { if (e.key === 'ArrowRight') go(active + 1); if (e.key === 'ArrowLeft') go(active - 1); });
    g.addEventListener('pointerdown', function (e) { drag = { x: e.clientX, p: pos, card: cards.indexOf(e.target.closest('.game')), moved: 0 }; g.setPointerCapture(e.pointerId); g.classList.add('drag'); });
    g.addEventListener('pointermove', function (e) {
      if (!drag) return;
      var dx = e.clientX - drag.x; drag.moved = Math.max(drag.moved, Math.abs(dx));
      pos = Math.max(-0.35, Math.min(n - 0.65, drag.p - dx / (cards[0].offsetWidth * 0.74))); draw();
    });
    function end(e) {
      if (!drag) return;
      var d = drag; drag = null; g.classList.remove('drag');
      if (d.moved < 6) { if (d.card >= 0 && e.type === 'pointerup') go(d.card); return; }
      var delta = pos - d.p;
      go(Math.abs(delta) > 0.18 && Math.round(pos) === Math.round(d.p) ? Math.round(d.p) + (delta > 0 ? 1 : -1) : Math.round(pos));
    }
    g.addEventListener('pointerup', end); g.addEventListener('pointercancel', end);
    addEventListener('resize', draw);
    pos = active = 1; go(1); draw();
  }

  /* ---------- boot ---------- */
  function boot() {
    collect();
    var lang = pickLang();
    window.__arenaLang = lang;
    setLang(lang);
    setupLangMenu();
    setupScroll();
    setupLoops();
    setupGallery();
    setupVideo();
    setupDownload();
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot);
  else boot();
})();
