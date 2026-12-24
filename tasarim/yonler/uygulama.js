{
const S = SAHNE, $ = (s, e = document) => e.querySelector(s), pencere = $('#pencere');
const st = { x: S.ayak[0], y: S.ayak[1], boy: S.boy, ufuk: S.ufuk, h: S.h, guc: 100, sicak: 0, acik: 0, once: false, adim: 1,
  kat: { obje: true, renk: true, temas: true, dusen: true } };
const sikis = (v, a, b) => Math.min(b, Math.max(a, v));
const tr = (v, n = 2) => v.toFixed(n).replace('.', ',');
const UZAK = 40;

// Zemin geometrisi: ufuk + kamera yüksekliği. Ayak noktası her şeyi belirler.
const G = () => { const z = S.f * st.h / (st.y - st.ufuk); return { z, X: (st.x - S.W / 2) * z / S.f, px: st.boy / st.h * (st.y - st.ufuk) }; };
const izd = (X, Z, Y = 0) => [S.W / 2 + S.f * X / Z, st.ufuk + S.f * (st.h - Y) / Z];
const koy = (X, Z) => { Z = sikis(Z, S.f * st.h / (S.H * .985 - st.ufuk), UZAK); const [x, y] = izd(X, Z); st.x = sikis(x, S.W * .03, S.W * .97); st.y = y; };
const sinirla = () => { st.y = sikis(st.y, st.ufuk + S.f * st.h / UZAK, S.H * .985); st.x = sikis(st.x, S.W * .03, S.W * .97); };

// Renk: doğrusal ışıkta kanal çarpanları, bütün objeye aynı.
const carpan = (ds = 0, da = 0) => {
  if (st.once || !st.kat.renk) return [1, 1, 1];
  const t = st.sicak + ds, e = 2 ** ((st.acik + da) * .42);
  return S.kazanc.map((k, i) => k ** (st.guc / 100) * e * 2 ** (t * [.3, 0, -.42][i]));
};
const filtre = (id, k) => {
  let f = $('#' + id);
  if (!f) { $('#filtreler').insertAdjacentHTML('beforeend', `<filter id="${id}" color-interpolation-filters="linearRGB" x="0" y="0" width="1" height="1"><feColorMatrix/></filter>`); f = $('#' + id); }
  f.firstChild.setAttribute('values', `${k[0]} 0 0 0 0 0 ${k[1]} 0 0 0 0 0 ${k[2]} 0 0 0 0 0 1 0`);
};

// Fotoğraf + obje; her yön aynı parçayı kullanır.
function foto(w, sol, ust) {
  const h = w * S.H / S.W;
  return `<div class="foto" style="width:${w}px;height:${h}px;left:${sol}px;top:${ust}px"><img class="bg" src="${S.foto}" alt="Yol fotoğrafı" draggable="false"><img class="dusen" src="${S.obje}" alt=""><div class="golge"></div><svg class="arka" viewBox="0 0 ${S.W} ${S.H}"></svg><button class="adam" aria-label="Figür. Sürükle ya da ok tuşlarıyla taşı."><img src="${S.obje}" alt="" style="filter:url(#ana)"></button><svg class="on" viewBox="0 0 ${S.W} ${S.H}"></svg></div>`;
}
function suruk(el, fn) {
  el.addEventListener('pointerdown', e => {
    e.preventDefault(); el.focus?.({ preventScroll: true }); el.setPointerCapture(e.pointerId); pencere.classList.add('tasi'); st.sabit = el.id === 'kus';
    const git = m => { fn(m, e); ciz(); }; if (fn.anlik) git(e);
    el.addEventListener('pointermove', git);
    el.addEventListener('lostpointercapture', () => { el.removeEventListener('pointermove', git); pencere.classList.remove('tasi'); st.sabit = false; ciz(); }, { once: true });
  });
}
function fotoBagla() {
  const f = $('.foto', pencere), a = $('.adam', f);
  const nokta = e => { const r = f.getBoundingClientRect(); return [(e.clientX - r.left) / r.width * S.W, (e.clientY - r.top) / r.height * S.H]; };
  let fark; a.addEventListener('pointerdown', e => { const [x, y] = nokta(e); fark = [st.x - x, st.y - y]; }, true);
  suruk(a, m => { const [x, y] = nokta(m); st.x = x + fark[0]; st.y = y + fark[1]; sinirla(); });
  a.addEventListener('keydown', e => { const d = { ArrowLeft: [-4, 0], ArrowRight: [4, 0], ArrowUp: [0, -3], ArrowDown: [0, 3] }[e.key]; if (d) { e.preventDefault(); st.x += d[0]; st.y += d[1]; sinirla(); ciz(); } });
  return nokta;
}
function fotoCiz() {
  const { px } = G(), f = $('.foto', pencere), a = $('.adam', f), g = $('.golge', f), w = px * S.objeW / S.objeH;
  const yz = (e, x, y, w, h) => Object.assign(e.style, { left: x / S.W * 100 + '%', top: y / S.H * 100 + '%', width: w / S.W * 100 + '%', height: h / S.H * 100 + '%' });
  yz(a, st.x - w / 2, st.y - px, w, px); a.style.visibility = st.kat.obje ? '' : 'hidden';
  const gw = w * 1.25, gh = px * .075; yz(g, st.x - gw / 2, st.y - gh * .62, gw, gh);
  g.style.background = 'radial-gradient(closest-side,rgba(12,12,15,.9),rgba(12,12,15,.5) 45%,rgba(20,20,24,0))';
  g.style.visibility = st.kat.obje && st.kat.temas && !st.once ? '' : 'hidden';
  const d = $('.dusen', f); yz(d, st.x - w / 2, st.y - px, w, px); d.style.visibility = st.kat.obje && st.kat.dusen && !st.once ? '' : 'hidden';
  filtre('ana', carpan());
}
const basili = b => { const v = d => () => { st.once = d; ciz(); }; b.addEventListener('pointerdown', v(true)); for (const o of ['pointerup', 'pointerleave', 'blur']) b.addEventListener(o, v(false));
  b.addEventListener('keydown', e => e.key === ' ' && v(true)()); b.addEventListener('keyup', v(false)); };
const ust = `<div class="ust"><span class="isik" aria-hidden="true"><i></i><i></i><i></i></span><b>Standin 1.1</b><span>yol.jpg</span><span class="imza">Powered by Feridun Akgüngör</span></div>`;
const uyari = `<div class="uyari"><span>Kamera yüksekliği varsayıldı: 1,60 m.</span><button type="button">Bilinen bir ölçü göster</button></div>`;

const YON = {
  set: {
    ozet: 'Fotoğraf bütün pencereyi kaplar, ayarlar objenin üstündedir. Cetvelin tepesini, ufuk çizgisini ve figürü sürükle. En hızlısı ve en sadesi; sayılar geri planda kalır.',
    kur() {
      const w = Math.max(1440, 860 * S.W / S.H), h = w * S.H / S.W;
      pencere.innerHTML = foto(w, (1440 - w) / 2, (860 - h) * (S.kaydir ?? .5)) + ust + uyari +
        `<div class="serit"><div><small>Boy</small><strong id="boy"></strong><small id="uzak"></small></div>
        <div class="ped"><svg id="ped" viewBox="0 0 96 96" role="img" aria-label="Işık: sağ sıcak, sol soğuk, yukarı açık, aşağı koyu"><defs><linearGradient id="gy"><stop stop-color="#7fa6d6"/><stop offset=".5" stop-color="#a3a3a3"/><stop offset="1" stop-color="#d9a066"/></linearGradient><linearGradient id="gd" x2="0" y2="1"><stop stop-color="#fff" stop-opacity=".45"/><stop offset=".5" stop-color="#888" stop-opacity="0"/><stop offset="1" stop-opacity=".6"/></linearGradient></defs><rect width="96" height="96" fill="url(#gy)"/><rect width="96" height="96" fill="url(#gd)"/><circle r="8" fill="none" stroke="#fff" stroke-width="3"/></svg><div><small>Işık</small><strong id="isikYazi" style="font-size:22px"></strong><small>Yana sıcaklık, yukarı parlaklık</small></div></div>
        <button id="once" type="button"><small>Karşılaştır</small><strong style="font-size:22px">Öncesi</strong><small>Basılı tut</small></button><button class="gonder" type="button">Photoshop'a gönder</button></div>`;
      const nokta = fotoBagla(), ped = $('#ped'); basili($('#once'));
      const p = m => { const r = ped.getBoundingClientRect(); st.sicak = sikis(((m.clientX - r.left) / r.width - .5) * 6, -2.6, 2.6); st.acik = sikis((.5 - (m.clientY - r.top) / r.height) * 6, -2.6, 2.6); if (Math.hypot(st.sicak, st.acik) < .3) st.sicak = st.acik = 0; }; p.anlik = 1; suruk(ped, p);
      $('.on').innerHTML = `<g class="ufuk"><line stroke="#fff" stroke-width="1.2"/><line class="tut dik" stroke="transparent" stroke-width="18"/><text></text></g><g class="cetvel"><path fill="none" stroke="#fff" stroke-width="1.6"/><text></text><circle class="tut dik" r="8" fill="#ff4fa0" stroke="#fff" stroke-width="1.6"/></g>`;
      suruk($('.ufuk .dik'), m => { const z = G().z, X = G().X; st.ufuk = sikis(nokta(m)[1], S.ufuk - 60, S.ufuk + 60); koy(X, z); });
      suruk($('.cetvel .dik'), m => { st.boy = sikis((st.y - nokta(m)[1]) / (st.y - st.ufuk) * st.h, .4, 3.2); });
    },
    ciz() {
      const { z, X, px } = G(), k = S.W / Math.max(1440, 860 * S.W / S.H), pol = a => a.map(p => izd(...p).map(v => v.toFixed(1)).join()).join(' ');
      // Yerdeki işaret: 45 cm yarıçaplı halka, gerçek perspektifte.
      $('.arka').innerHTML = `<polygon points="${pol(Array.from({ length: 48 }, (_, i) => [X + .45 * Math.cos(i * Math.PI / 24), z + .45 * Math.sin(i * Math.PI / 24)]))}" fill="none" stroke="#ff4fa0" stroke-width="${3 * k}"/>`;
      const l = document.querySelectorAll('.ufuk line'); l.forEach(e => { e.setAttribute('x2', S.W); e.setAttribute('y1', st.ufuk); e.setAttribute('y2', st.ufuk); });
      const m = (g, x, y, s, a = 'start') => { const t = $(g + ' text'); t.setAttribute('transform', `translate(${x} ${y}) scale(${k})`); t.setAttribute('text-anchor', a); t.textContent = s; };
      const gor = (S.W - 1440 * k) / 2; m('.ufuk', gor + 24 * k, st.ufuk - 8 * k, 'Ufuk ±%2');
      const cx = st.x + px * S.objeW / S.objeH / 2 + 16 * k, bir = px / st.boy; let d = `M${cx} ${st.y}V${st.y - px}`;
      for (let i = 0; i <= st.boy + .001; i += .1) d += `M${cx} ${st.y - i * bir}h${(Math.round(i * 10) % 5 ? 5 : 11) * k}`;
      $('.cetvel path').setAttribute('d', d); $('.cetvel path').setAttribute('stroke-width', 1.6 * k);
      const c = $('.cetvel circle'); c.setAttribute('cx', cx); c.setAttribute('cy', st.y - px); c.setAttribute('r', 8 * k); c.setAttribute('stroke-width', 2 * k);
      m('.cetvel', cx + 16 * k, st.y - px + 5 * k, tr(st.boy) + ' m');
      $('#boy').textContent = tr(st.boy) + ' m'; $('#uzak').textContent = `${tr(z, 1)} m uzakta`;
      const o = $('#ped circle'); o.setAttribute('cx', 48 + st.sicak * 16); o.setAttribute('cy', 48 - st.acik * 16);
      const y = [Math.abs(st.sicak) > .3 && (st.sicak > 0 ? 'Daha sıcak' : 'Daha soğuk'), Math.abs(st.acik) > .3 && (st.acik > 0 ? 'daha açık' : 'daha koyu')].filter(Boolean).join(', ');
      $('#isikYazi').textContent = y ? y[0].toUpperCase() + y.slice(1) : 'Sahneye uygun';
    }
  },
  plan: {
    ozet: 'Fotoğrafın yanında sahnenin kuş bakışı planı var. Figürü ister fotoğrafta ister planda taşı; metre metre nerede durduğunu görürsün. En ölçülebilir olanı; ekranda daha çok bilgi var.',
    kur() {
      const w = 940, h = w * S.H / S.W;
      pencere.innerHTML = ust + `<div class="sol">${foto(w, 24, Math.max(24, (814 - h) / 2 - 20))}${uyari}</div><aside><h2>Üstten</h2><svg id="kus" viewBox="0 0 408 292"></svg><h2>Yandan</h2><svg id="yan" viewBox="0 0 408 118"></svg>
        <div class="olcu"><label>Boy (m)<input id="gBoy" inputmode="decimal"></label><label>Uzaklık (m)<input id="gUzak" inputmode="decimal"></label><label>Kamera (m)<input id="gKam" inputmode="decimal"></label><label>Hata payı<output id="gHata"></output></label></div>
        <h2>Işık</h2><div class="kaydir"><label for="rGuc">Uyum</label><input id="rGuc" type="range" min="0" max="100"><output id="oGuc"></output><label for="rSicak">Sıcaklık</label><input id="rSicak" type="range" min="-3" max="3" step=".1"><output id="oSicak"></output><label for="rAcik">Pozlama</label><input id="rAcik" type="range" min="-3" max="3" step=".1"><output id="oAcik"></output></div>
        <div class="alt"><button id="once" type="button">Önce</button><button class="gonder" type="button">Photoshop'a gönder</button></div></aside>`;
      const nokta = fotoBagla(); basili($('#once'));
      const sv = (e, id) => { const r = $(id).getBoundingClientRect(), v = $(id).viewBox.baseVal; return [(e.clientX - r.left) / r.width * v.width, (e.clientY - r.top) / r.height * v.height]; };
      const k = m => { const [x, y] = sv(m, '#kus'); koy((x - 204) * st.men / 266, (274 - y) * st.men / 266); }; k.anlik = 1; suruk($('#kus'), k);
      const oku = (id, fn) => $(id).addEventListener('change', e => { const v = parseFloat(e.target.value.replace(',', '.')); if (v > 0) fn(v); ciz(); });
      oku('#gBoy', v => st.boy = sikis(v, .2, 6)); oku('#gUzak', v => koy(G().X, v)); oku('#gKam', v => { st.h = sikis(v, .3, 6); sinirla(); });
      for (const [id, a] of [['#rGuc', 'guc'], ['#rSicak', 'sicak'], ['#rAcik', 'acik']]) $(id).addEventListener('input', e => { st[a] = +e.target.value; ciz(); });
    },
    ciz() {
      const { z, X, px } = G(), c = '#12304c'; if (!st.sabit || !st.men) st.men = sikis(z * 1.7, 9, 44);
      const q = 266 / st.men, P = (X, Z) => [204 + X * q, 274 - Z * q], ad = st.men > 25 ? 10 : st.men > 12 ? 5 : 2;
      let s = ''; for (let i = ad; i < st.men; i += ad) s += `<path d="M0 ${274 - i * q}H408" stroke="${c}" stroke-opacity=".22"/><text x="0" y="${270 - i * q}">${i} m</text>`;
      const ac = S.W / 2 / S.f, [px1, py1] = P(X, z);
      s += `<path d="M204 274L${204 - ac * 268} ${6}H${204 + ac * 268}Z" fill="${c}" fill-opacity=".09"/><path d="M204 274L${204 - ac * 268} ${6}M204 274L${204 + ac * 268} ${6}" stroke="${c}"/>`;
      s += `<path d="M204 274L${px1} ${py1}" stroke="${c}" stroke-dasharray="4 4"/><path d="M195 274h18v14h-18z" fill="${c}"/><circle cx="${px1}" cy="${py1}" r="17" fill="${c}" fill-opacity=".16"/><circle cx="${px1}" cy="${py1}" r="7" fill="#d1372b" style="cursor:grab"/>`;
      const sag = px1 < 300; s += `<text x="${px1 + (sag ? 24 : -24)}" y="${py1 + 5}" text-anchor="${sag ? 'start' : 'end'}" style="font-weight:700">${tr(z, 1)} m</text>`; $('#kus').innerHTML = s;
      const ym = 30, y0 = 104, xz = 22 + z * 370 / st.men; // düşey ölçek büyütülmüş
      $('#yan').innerHTML = `<path d="M0 ${y0}H408" stroke="${c}"/><path d="M22 ${y0 - st.h * ym}H408" stroke="${c}" stroke-dasharray="4 4"/><text x="404" y="${y0 - st.h * ym - 6}" text-anchor="end">Göz hizası, ufuk</text><path d="M22 ${y0}V${y0 - st.h * ym}" stroke="${c}"/><path d="M12 ${y0 - st.h * ym - 6}h20v12h-20z" fill="${c}"/><path d="M${xz} ${y0}V${y0 - st.boy * ym}" stroke="#d1372b" stroke-width="6"/><text x="${xz + 9}" y="${y0 - 8}" style="font-weight:700">${tr(st.boy)} m</text>`;
      // Fotoğraftaki zemin ızgarası, 2 m aralık
      let d = ''; const yk = S.f * st.h / (S.H - st.ufuk); for (let i = -10; i <= 10; i += 2) d += `M${izd(i, yk * .98)}L${izd(i, UZAK)}`; for (let i = 2; i <= UZAK; i += 2) if (i > yk) d += `M${izd(-10, i)}L${izd(10, i)}`;
      $('.arka').innerHTML = `<path d="${d}" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="1"/><path d="M0 ${st.ufuk}H${S.W}" stroke="#d1372b" stroke-width="1.4"/>`;
      const w = px * S.objeW / S.objeH / 2 + 8; $('.on').innerHTML = `<path d="M${st.x - w} ${st.y}v${-px}m-5 0h10m-10 ${px}h10" stroke="#fff" stroke-width="1.6"/>`;
      const yaz = (id, v) => { const e = $(id); if (document.activeElement !== e) e.value = v; };
      yaz('#gBoy', tr(st.boy)); yaz('#gUzak', tr(z, 1)); yaz('#gKam', tr(st.h)); $('#gHata').textContent = '±%' + Math.max(2, Math.round(300 / (st.y - st.ufuk)));
      $('#rGuc').value = st.guc; $('#rSicak').value = st.sicak; $('#rAcik').value = st.acik; const i = v => (v > 0 ? '+' : v < 0 ? '−' : '') + tr(Math.abs(v), 1); $('#oGuc').textContent = '%' + st.guc; $('#oSicak').textContent = i(st.sicak); $('#oAcik').textContent = i(st.acik);
    }
  },
  prova: {
    ozet: 'Renk, matbaa provası gibi gözle seçilir: dokuz denemeden en doğru duranına tıkla, o ortaya geçer. Arayüz bilerek renksiz, gözü yanıltmasın diye. Solda Photoshop\'a gidecek katmanlar var.',
    kur() {
      const w = 780, h = w * S.H / S.W, kl = [['obje', 'Figür'], ['renk', 'Renk ayarı'], ['temas', 'Temas gölgesi'], ['dusen', 'Düşen gölge']];
      pencere.innerHTML = ust + `<div class="katman"><h2>Photoshop katmanları</h2>${kl.map(([k, a]) => `<label><input type="checkbox" data-k="${k}" ${st.kat[k] ? 'checked' : ''}>${a}</label>`).join('')}<label><input type="checkbox" checked disabled>Arka plan, dokunulmaz</label>${uyari}</div>
        <div class="orta">${foto(w, 16, Math.max(18, (740 - h) / 2))}<div class="boy"><label>Boy <input id="pBoy" inputmode="decimal"> m</label><span>Uzaklık <output id="pUzak"></output></span></div></div>
        <div class="sag"><h2>En doğru duranı seç</h2><div class="eksen"><span>Soğuk</span><span>Sıcak</span></div><div class="izgara"></div><div class="eksen"><span>Üst sıra açık, alt sıra koyu</span></div>
        <div class="satir"><button type="button" data-a="1">Kaba adım</button><button type="button" data-a=".45">İnce adım</button></div><div class="satir"><button id="sifir" type="button">Ölçülene dön</button><button id="once" type="button">Önce</button></div><button class="gonder" type="button">Photoshop'a gönder</button></div>`;
      fotoBagla(); basili($('#once'));
      $('.izgara').innerHTML = Array.from({ length: 9 }, (_, i) => `<button type="button" data-i="${i}" aria-label="${['Açık', 'Aynı parlaklık', 'Koyu'][i / 3 | 0]}, ${['soğuk', 'aynı sıcaklık', 'sıcak'][i % 3]}"><img src="${S.foto}" alt="" draggable="false"><img src="${S.obje}" alt="" draggable="false" style="filter:url(#p${i})"></button>`).join('');
      $('.izgara').addEventListener('click', e => { const b = e.target.closest('button'); if (!b) return; const i = +b.dataset.i; st.sicak = sikis(st.sicak + (i % 3 - 1) * st.adim, -4, 4); st.acik = sikis(st.acik + (1 - (i / 3 | 0)) * st.adim, -4, 4); ciz(); });
      pencere.querySelectorAll('[data-k]').forEach(c => c.addEventListener('change', () => { st.kat[c.dataset.k] = c.checked; ciz(); }));
      pencere.querySelectorAll('[data-a]').forEach(b => b.addEventListener('click', () => { st.adim = +b.dataset.a; ciz(); }));
      $('#sifir').addEventListener('click', () => { st.sicak = st.acik = 0; st.guc = 100; ciz(); });
      $('#pBoy').addEventListener('change', e => { const v = parseFloat(e.target.value.replace(',', '.')); if (v > 0) st.boy = sikis(v, .2, 6); ciz(); });
    },
    ciz() {
      const { z, px } = G(), hw = 124, hh = 168, o = hh / (px * .56), w = px * S.objeW / S.objeH;
      pencere.querySelectorAll('.izgara button').forEach((b, i) => { filtre('p' + i, carpan((i % 3 - 1) * st.adim, (1 - (i / 3 | 0)) * st.adim)); const [f, a] = b.children, sol = st.x - hw / 2 / o, ust = st.y - px * 1.05;
        Object.assign(f.style, { width: S.W * o + 'px', height: S.H * o + 'px', left: -sol * o + 'px', top: -ust * o + 'px' }); Object.assign(a.style, { width: w * o + 'px', height: px * o + 'px', left: (st.x - w / 2 - sol) * o + 'px', top: (st.y - px - ust) * o + 'px' }); });
      pencere.querySelectorAll('[data-a]').forEach(b => b.setAttribute('aria-pressed', +b.dataset.a === st.adim));
      const b = $('#pBoy'); if (document.activeElement !== b) b.value = tr(st.boy); $('#pUzak').textContent = tr(z, 1) + ' m';
    }
  }
};
let yon; const ciz = () => { fotoCiz(); YON[yon].ciz(); };
const olcek = () => { const k = Math.max(.5, Math.min(1, $('main').clientWidth ? ($('main').clientWidth - 40) / 1440 : 1)); pencere.style.transform = `scale(${k})`; Object.assign($('#kutu').style, { width: 1440 * k + 'px', height: 860 * k + 'px' }); };
const sec = () => { const y = location.hash.slice(1); yon = YON[y] ? y : 'set'; pencere.className = yon; YON[yon].kur(); $('#ozet').textContent = YON[yon].ozet; document.querySelectorAll('nav a').forEach(a => a.hash === '#' + yon ? a.setAttribute('aria-current', 'page') : a.removeAttribute('aria-current')); ciz(); };
$('#kredi').textContent = 'Taslak: boy hesabı gerçek geometriyle çalışır; ufuk ve ışık bu fotoğraf için elle ayarlandı. "Photoshop\'a gönder" ve "Bilinen bir ölçü göster" henüz bağlı değil. ' + S.kredi;
new ResizeObserver(olcek).observe($('main')); addEventListener('hashchange', sec); olcek(); sec();
}
