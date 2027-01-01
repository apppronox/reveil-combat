// Construit le calendrier à partir de Wikipédia, Wikidata et Wikimedia Commons (gratuit).
// Usage : node tool/calendrier.mjs <dossier de sortie> [dossier précédent]
import { mkdir, readFile, writeFile, access, copyFile } from 'node:fs/promises';

const [out = 'sortie', prev = ''] = process.argv.slice(2);
const UA = { headers: { 'User-Agent': 'ReveilCombat/0.3 (https://github.com/apppronox/reveil-combat)' } };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const exists = (p) => access(p).then(() => true, () => false);
async function get(url) {
  for (let i = 0; ; i++) {
    const r = await fetch(url, UA);
    if (r.ok) return r;
    if (i === 3 || (r.status !== 429 && r.status < 500)) throw new Error(`${url} : HTTP ${r.status}`);
    await sleep((Number(r.headers.get('retry-after')) || 5 * (i + 1)) * 1000);
  }
}
async function api(host, params) {
  await sleep(150);
  const q = new URLSearchParams({ format: 'json', formatversion: '2', ...params });
  for (let i = 0; ; i++) {
    const j = await (await get(`https://${host}/w/api.php?${q}`)).json();
    if (!j.error) return j;
    if (i === 3 || !/maxlag|ratelimited|internal/.test(j.error.code)) throw new Error(`${host} ${params.action} : ${j.error.code} ${j.error.info}`);
    await sleep(5000 * (i + 1));
  }
}
const chunks = (a, n) => Array.from({ length: Math.ceil(a.length / n) }, (_, i) => a.slice(i * n, i * n + n));
const slug = (s) => s.normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[łŁ]/g, 'l').replace(/[øØ]/g, 'o')
  .toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
const clean = (s) => (s ?? '')
  .replace(/<!--[\s\S]*?-->/g, '').replace(/<ref[^>]*\/>/g, '').replace(/<ref[\s\S]*?<\/ref>/g, '')
  .replace(/\[\[(?:[^\]|]*\|)?([^\]]*)\]\]/g, '$1').replace(/\{\{[^{}]*\}\}/g, '').replace(/<br\s*\/?>/gi, ', ')
  .replace(/<[^>]+>/g, '').replace(/&nbsp;/g, ' ').replace(/&amp;/g, '&').replace(/&#0?39;/g, "'")
  .replace(/'{2,}/g, '').replace(/\s+/g, ' ').trim();

// Coupe sur les « | » qui ne sont ni dans un lien ni dans un modèle imbriqué.
function split(t) {
  const res = []; let depth = 0, cur = '';
  for (let i = 0; i < t.length; i++) {
    const two = t.slice(i, i + 2);
    if (two === '[[' || two === '{{') { depth++; cur += two; i++; }
    else if (two === ']]' || two === '}}') { depth--; cur += two; i++; }
    else if (t[i] === '|' && depth === 0) { res.push(cur); cur = ''; }
    else cur += t[i];
  }
  return [...res, cur];
}
function templates(t, name) {
  const res = [];
  let i = -1;
  while ((i = t.indexOf('{{' + name, i + 1)) >= 0) {
    let depth = 0, j = i;
    for (; j < t.length; j++) {
      const two = t.slice(j, j + 2);
      if (two === '{{') { depth++; j++; } else if (two === '}}') { depth--; j++; if (!depth) break; }
    }
    res.push({ at: i, parts: split(t.slice(i + 2, j - 1)) });
  }
  return res;
}
const person = (raw) => {
  const t = raw.replace(/<!--[\s\S]*?-->/g, '').replace(/<ref[\s\S]*?(<\/ref>|\/>)/g, '');
  const link = t.match(/\[\[([^\]|]+)/);
  return { name: clean(t).replace(/\s*\((c|ic|champion)\)/gi, '').trim(), page: link ? link[1].trim() : null };
};
const divisions = [
  ['light heavyweight', 'Poids mi-lourds'], ['strawweight', 'Poids pailles'], ['flyweight', 'Poids mouches'],
  ['bantamweight', 'Poids coqs'], ['featherweight', 'Poids plumes'], ['lightweight', 'Poids légers'],
  ['welterweight', 'Poids mi-moyens'], ['middleweight', 'Poids moyens'], ['heavyweight', 'Poids lourds'],
];
function category(w) {
  const k = clean(w).toLowerCase();
  if (k.includes('catch')) return 'Poids intermédiaire';
  const d = divisions.find(([en]) => k.includes(en));
  return d ? d[1] + (k.includes('women') ? ' femmes' : '') : 'Catégorie à confirmer';
}

// --- 1. Liste des soirées
const today = new Date();
const day = (n) => new Date(Date.now() + n * 864e5).toISOString().slice(0, 10);
const from = day(-2), to = day(153);
const list = (await api('en.wikipedia.org', { action: 'parse', page: 'List of UFC events', prop: 'wikitext' })).parse.wikitext;
const rows = list.slice(list.search(/==\s*Scheduled events/i)).split(/\n\|-/).slice(0, 60);
const months = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];
const events = [];
for (const r of rows) {
  const d = r.match(/\{\{dts\|(\d{4})\|(\w+)\|(\d+)/i);
  if (!d) continue; // mois pas encore annoncé
  const m = /^\d+$/.test(d[2]) ? Number(d[2]) : months.indexOf(d[2].slice(0, 3).toLowerCase()) + 1;
  const date = `${d[1]}-${String(m).padStart(2, '0')}-${d[3].padStart(2, '0')}`;
  if (date < from || date > to || events.some((e) => e.date === date)) continue;
  const cells = r.split(/\n\|/).map((c) => c.trim()).filter(Boolean);
  const cell = cells.find((c) => /UFC/.test(c) && !/^rowspan|dts\|/.test(c)) ?? '';
  const link = cell.match(/\[\[([^\]|]+)/);
  const after = cells.slice(cells.findIndex((c) => /\{\{dts/i.test(c)) + 1).map((c) => c.replace(/^rowspan\s*=\s*"?\d+"?\s*\|/, ''));
  events.push({
    page: link ? link[1].trim() : null, title: clean(cell), date,
    venue: link ? null : clean(after[0]), city: link ? null : clean(after[1]), fights: [],
  });
}
events.sort((a, b) => a.date.localeCompare(b.date));
if (!events.length) throw new Error('Aucune soirée trouvée : la page Wikipédia a peut-être changé de forme.');

// --- 2. Cartes
for (const e of events) {
  if (!e.page) continue;
  const p = await api('en.wikipedia.org', { action: 'parse', page: e.page, prop: 'wikitext', redirects: '1' });
  const t = p.parse?.wikitext ?? '';
  const field = (k) => clean((t.match(new RegExp(`\\|\\s*${k}\\s*=([^\\n]*)`)) ?? [])[1]);
  e.venue = field('venue') || e.venue;
  e.city = field('city') || e.city;
  e.title = field('name') || e.title;
  let section = 'main';
  const marks = [...templates(t, 'MMAevent card').map((x) => ({ ...x, card: true })), ...templates(t, 'MMAevent bout')]
    .sort((a, b) => a.at - b.at);
  const found = [];
  for (const m of marks) {
    if (m.card) {
      const h = (m.parts[1] ?? '').toLowerCase();
      section = h.includes('early') ? 'early_prelims' : h.includes('prelim') ? 'prelims' : 'main';
      continue;
    }
    const [, w, a, verb, b, , , , notes] = m.parts.map((x) => x ?? '');
    found.push({ section, w, a, b, done: !/^\s*vs\.?\s*$/i.test(clean(verb)), notes: clean(notes) });
  }
  found.reverse(); // ordre de passage
  const ann = t.match(/==+\s*Announced bouts\s*==+([\s\S]*?)(?=\n==|$)/i);
  const announced = [];
  for (const line of ann ? ann[1].split('\n') : []) {
    const x = line.replace(/<ref[\s\S]*?(<\/ref>|\/>)/g, '').match(/^\*\s*(.*?)\s*bout\s*(?:for[^:]*)?:\s*(.+?)\s+vs\.?\s+(.+)$/i);
    if (x) announced.push({ section: 'announced', w: x[1], a: x[2], b: x[3], done: false, notes: '' });
  }
  const all = [...announced, ...found];
  const last = found.length - 1;
  e.fights = all.map((f, i) => {
    const red = person(f.a), blue = person(f.b);
    const title = /^for (the|a|an) .*championship/i.test(f.notes);
    return {
      id: `${e.date}-${[slug(red.name), slug(blue.name)].sort().join('-')}`,
      section: f.section, category: category(f.w), title, done: f.done,
      rounds: title || (found.length && i === announced.length + last) ? 5 : 3, red, blue,
    };
  }).filter((f) => f.red.name && f.blue.name && ![f.red.name, f.blue.name].some((n) => /^(tba|tbd|tbc|opponent.*)$/i.test(n)));
}

// --- 3. Combattants
const people = new Map();
for (const e of events) for (const f of e.fights) for (const c of ['red', 'blue']) {
  const k = f[c].page ?? f[c].name;
  if (!people.has(k)) people.set(k, { ...f[c] });
  f[c] = k;
}
const all = [...people.values()];
for (const c of chunks(all.filter((p) => p.page), 40)) {
  const r = await api('en.wikipedia.org', {
    action: 'query', redirects: '1', titles: c.map((p) => p.page).join('|'),
    prop: 'pageprops|revisions', ppprop: 'wikibase_item', rvprop: 'content', rvslots: 'main',
  });
  const alias = new Map([...(r.query.normalized ?? []), ...(r.query.redirects ?? [])].map((x) => [x.from, x.to]));
  const pages = new Map(r.query.pages.map((p) => [p.title, p]));
  for (const p of c) {
    let t = p.page;
    for (let i = 0; i < 3 && alias.has(t); i++) t = alias.get(t);
    const pg = pages.get(t);
    if (!pg || pg.missing) continue;
    const w = pg.revisions?.[0]?.slots?.main?.content ?? '';
    if (!/infobox martial artist/i.test(w)) continue; // redirection vers autre chose qu'un combattant
    p.qid = pg.pageprops?.wikibase_item;
    const num = (k) => Number((w.match(new RegExp(`\\|\\s*${k}\\s*=\\s*(\\d+)`)) ?? [])[1] ?? 0);
    const sum = (s) => ['ko', 'sub', 'dec', 'dq', 'other'].reduce((n, k) => n + num(`mma_${k}_?${s}`), 0);
    const [win, loss, draw] = [sum('win'), sum('loss'), num('mma_draw')];
    if (win + loss) p.record = `${win}-${loss}-${draw}`;
    const pic = clean((w.match(/\|\s*image\s*=([^\n]*)/) ?? [])[1]).replace(/^(File|Image):/i, '');
    if (/\.(jpe?g|png|webp)$/i.test(pic)) p.pic = pic;
    const nick = (w.match(/\|\s*(?:nickname|other_names)\s*=([^\n]*)/) ?? [])[1];
    p.nickname = clean((nick ?? '').split(/<br|\{\{/i)[0]).split(/[,(]/)[0].replace(/["“”]/g, '').trim() || null;
    if (p.nickname?.length > 28) p.nickname = null;
  }
}
// Liste de l'effectif : drapeau, surnom et palmarès, même sans article.
const iso = {
  AFG: 'AF', ALB: 'AL', ALG: 'DZ', DZA: 'DZ', AND: 'AD', ANG: 'AO', AGO: 'AO', ARG: 'AR', ARM: 'AM', AUS: 'AU', AUT: 'AT', AZE: 'AZ',
  BEL: 'BE', BHR: 'BH', BIH: 'BA', BLR: 'BY', BOL: 'BO', BRA: 'BR', BUL: 'BG', BGR: 'BG', CAN: 'CA', CHI: 'CL', CHL: 'CL', CHN: 'CN',
  CIV: 'CI', CMR: 'CM', COD: 'CD', COL: 'CO', CPV: 'CV', CRC: 'CR', CRI: 'CR', CRO: 'HR', HRV: 'HR', CUB: 'CU', CYP: 'CY', CZE: 'CZ', DEN: 'DK',
  DNK: 'DK', DOM: 'DO', ECU: 'EC', EGY: 'EG', ENG: 'GB', ESA: 'SV', SLV: 'SV', ESP: 'ES', EST: 'EE', FIN: 'FI', FRA: 'FR', GBR: 'GB', GEO: 'GE',
  GER: 'DE', DEU: 'DE', GHA: 'GH', GRE: 'GR', GRC: 'GR', GUA: 'GT', GTM: 'GT', GUM: 'GU', GUY: 'GY', HAI: 'HT', HTI: 'HT', HKG: 'HK', HON: 'HN', HND: 'HN', HUN: 'HU',
  INA: 'ID', IDN: 'ID', IND: 'IN', IRI: 'IR', IRN: 'IR', IRL: 'IE', IRQ: 'IQ', ISL: 'IS', ISR: 'IL', ITA: 'IT', JAM: 'JM', JOR: 'JO', JPN: 'JP', KAZ: 'KZ',
  KGZ: 'KG', KOR: 'KR', KOS: 'XK', LBN: 'LB', LTU: 'LT', LAT: 'LV', LVA: 'LV', MAR: 'MA', MDA: 'MD', MEX: 'MX', MGL: 'MN', MNG: 'MN', MKD: 'MK', MNE: 'ME',
  MYA: 'MM', MMR: 'MM', NED: 'NL', NLD: 'NL', NCA: 'NI', NIC: 'NI', NGR: 'NG', NGA: 'NG', NIR: 'GB', NOR: 'NO', NZL: 'NZ', PAK: 'PK', PAN: 'PA', PAR: 'PY', PRY: 'PY',
  PER: 'PE', PHI: 'PH', PHL: 'PH', PLE: 'PS', POL: 'PL', POR: 'PT', PRT: 'PT', PUR: 'PR', PRI: 'PR', ROU: 'RO', RSA: 'ZA', ZAF: 'ZA', RUS: 'RU', SCO: 'GB',
  SEN: 'SN', SGP: 'SG', SLO: 'SI', SVN: 'SI', SRB: 'RS', SUI: 'CH', CHE: 'CH', SUR: 'SR', SVK: 'SK', SWE: 'SE', SYR: 'SY', THA: 'TH', TJK: 'TJ', TKM: 'TM',
  TPE: 'TW', TWN: 'TW', TRI: 'TT', TTO: 'TT', TUN: 'TN', TUR: 'TR', UAE: 'AE', ARE: 'AE', UGA: 'UG', UKR: 'UA', URU: 'UY', URY: 'UY', USA: 'US', UZB: 'UZ',
  VEN: 'VE', VIE: 'VN', VNM: 'VN', WAL: 'GB', ZIM: 'ZW', ZWE: 'ZW', ASM: 'AS', SAM: 'WS', WSM: 'WS', TGA: 'TO', TON: 'TO', KSA: 'SA', IRE: 'IE', NEP: 'NP', ARU: 'AW', ABW: 'AW', DRC: 'CD', PSE: 'PS', LIT: 'LT', Myanmar: 'MM', SAU: 'SA', KUW: 'KW',
};
const regions = new Intl.DisplayNames(['fr'], { type: 'region' });
const roster = (await api('en.wikipedia.org', { action: 'parse', page: 'List of current UFC fighters', prop: 'wikitext' })).parse.wikitext;
const known = new Map(); const odd = new Set();
for (const row of roster.split(/\n\|-/)) {
  const flag = (row.match(/\{\{(?:#invoke:flag\|icon|flagicon|flag icon)\|([^|}]+)/i) ?? [])[1]?.trim();
  if (!flag) continue;
  const rest = row.slice(row.indexOf(flag));
  const cells = rest.split(/\n\s*\|/).slice(1).map((c) => c.trim());
  const sort = (cells[0] ?? '').match(/\{\{sortname\|([^|}]+)\|([^|}]+)/i);
  const name = sort ? `${sort[1].trim()} ${sort[2].trim()}` : clean(cells[0]);
  const rec = [...rest.replace(/\{\{ntsh[^}]*\}\}/g, '').matchAll(/\n\s*\|\s*(\d+)[–-](\d+)(?:[–-](\d+))?/g)].at(-1);
  const nick = cells.slice(1, 5).map((c) => c.match(/^''+([^']+(?:'[^']+)*)''+/)).find(Boolean);
  if (!iso[flag] && !/^[A-Z]{2}$/.test(flag)) odd.add(flag);
  const entry = { code: iso[flag] ?? (/^[A-Z]{2}$/.test(flag) ? flag : null), record: rec ? `${rec[1]}-${rec[2]}-${rec[3] ?? 0}` : null, nickname: nick ? clean(nick[1]) : null };
  known.set(slug(name), known.has(slug(name)) ? null : entry); // homonymes : on s'abstient
}
console.log(`Effectif : ${known.size} combattants. Drapeaux non reconnus : ${[...odd].join(', ') || 'aucun'}`);
const entities = {};
async function load(ids, props) {
  for (const c of chunks([...new Set(ids)].filter((i) => i && !entities[i]), 50)) {
    Object.assign(entities, (await api('www.wikidata.org', { action: 'wbgetentities', ids: c.join('|'), props, languages: 'fr|en' })).entities);
  }
}
const claims = (id, prop) => {
  const c = (entities[id]?.claims?.[prop] ?? []).filter((x) => x.rank !== 'deprecated' && !x.qualifiers?.P582);
  const best = c.filter((x) => x.rank === 'preferred');
  return (best.length ? best : c).map((x) => x.mainsnak.datavalue?.value).filter(Boolean);
};
await load(all.map((p) => p.qid), 'claims');
const nations = (p) => [...claims(p.qid, 'P1532'), ...claims(p.qid, 'P27')].map((v) => v.id);
await load(all.flatMap(nations), 'claims|labels');
const bad = /mug.?shot|booking|arrest|sheriff|police|jail|county/i;
const uk = new Set(['Q21', 'Q22', 'Q25', 'Q26']);
for (const p of all) {
  for (const n of nations(p)) {
    const code = uk.has(n) ? 'GB' : claims(n, 'P297')[0];
    if (!code) continue;
    p.code = code;
    p.country = entities[n].labels?.fr?.value ?? entities[n].labels?.en?.value ?? null;
    p.country = p.country && p.country[0].toUpperCase() + p.country.slice(1);
    break;
  }
  const r = known.get(slug(p.name));
  if (r) {
    if (r.code) { p.code = r.code; p.country = regions.of(r.code); }
    p.record = r.record ?? p.record;
    p.nickname = r.nickname ?? p.nickname;
  }
  p.file = [claims(p.qid, 'P18')[0], p.pic].find((f) => f && !bad.test(f));
}

// --- 4. Photos sous licence libre (usage commercial et recadrage permis), avec crédit
const free = (l) => /^(cc[ -]?by|cc0|public domain|pd\b)/i.test(l) && !/\b(nc|nd)\b/i.test(l);
await mkdir(`${out}/photos`, { recursive: true });
await mkdir(`${out}/a-recadrer`, { recursive: true });
for (const c of chunks(all.filter((p) => p.file), 40)) {
  const r = await api('commons.wikimedia.org', {
    action: 'query', titles: c.map((p) => `File:${p.file}`).join('|'),
    prop: 'imageinfo', iiprop: 'url|extmetadata|mime', iiurlwidth: '960',
  });
  const norm = new Map((r.query.normalized ?? []).map((x) => [x.from, x.to]));
  const pages = new Map(r.query.pages.map((p) => [p.title, p]));
  for (const p of c) {
    const t = `File:${p.file}`;
    const info = pages.get(norm.get(t) ?? t)?.imageinfo?.[0];
    const meta = info?.extmetadata ?? {};
    const license = clean(meta.LicenseShortName?.value);
    if (!info || !free(license) || bad.test(`${clean(meta.Categories?.value)} ${clean(meta.ImageDescription?.value)}`)) continue;
    const name = `${slug(p.file).slice(0, 90)}.jpg`;
    try {
      if (prev && (await exists(`${prev}/photos/${name}`))) {
        await copyFile(`${prev}/photos/${name}`, `${out}/photos/${name}`);
      } else {
        await sleep(400);
        await writeFile(`${out}/a-recadrer/${name}`, Buffer.from(await (await get(info.thumburl ?? info.url)).arrayBuffer()));
      }
      p.photo = `photos/${name}`;
      p.credit = `${clean(meta.Artist?.value).slice(0, 80) || 'Auteur non précisé'}, ${license}`;
      p.source = info.descriptionurl;
    } catch (e) { console.log(`Photo ignorée, ${p.name} : ${e.message}`); }
  }
}

// --- 5. Horaires
const table = JSON.parse(await readFile('data/horaires.json', 'utf8'));
function utc(date, time, tz) {
  const guess = Date.parse(`${date}T${time}:00Z`);
  const local = (t) => Date.parse(new Date(t).toLocaleString('sv-SE', { timeZone: tz }).replace(' ', 'T') + 'Z');
  let t = guess - (local(guess) - guess);
  t = guess - (local(t) - t);
  return new Date(t).toISOString();
}
const america = /United States|U\.S\.|Canada|Mexico|Brazil|Argentina|Chile|Puerto Rico/i;
function times(e) {
  const given = table[e.page] ?? table[e.title];
  const rule = given ?? (america.test(e.city ?? '')
    ? /^UFC \d+/.test(e.title)
      ? { early_prelims: '16:00', prelims: '18:00', main: '20:00' }
      : { prelims: '17:00', main: '20:00' }
    : null);
  if (!rule) return { times: null, confirmed: false };
  const o = {};
  for (const k of ['early_prelims', 'prelims', 'main']) if (rule[k]) o[k] = utc(e.date, rule[k], rule.tz ?? 'America/New_York');
  return { times: o, confirmed: !!rule.confirme };
}
const fr = (s) => clean(s).replace('Enterprise, Nevada', 'Las Vegas, Nevada').replace(/United States|U\.S\./, 'États-Unis').replace('England', 'Angleterre').replace('Japan', 'Japon')
  .replace('Australia', 'Australie').replace('Saudi Arabia', 'Arabie saoudite').replace('Brazil', 'Brésil').replace('Mexico City, Mexico', 'Mexico, Mexique');
const pick = (k) => {
  const { name, nickname = null, country = null, code = null, record = null, photo = null, credit = null, source = null } = people.get(k);
  return { name, nickname, country, code, record, photo, credit, source };
};
const result = {
  generated: today.toISOString(),
  events: events.map((e) => ({
    id: e.date, title: e.title, date: e.date, venue: e.venue, city: fr(e.city), ...times(e),
    fights: e.fights.map((f) => ({ ...f, red: pick(f.red), blue: pick(f.blue) })),
  })),
};
await writeFile(`${out}/calendar.json`, JSON.stringify(result));
for (const e of result.events) console.log(e.date, '|', e.title, '|', e.city, '|', e.fights.length, 'combats |', JSON.stringify(e.times));
if (process.env.DETAIL) console.log(all.filter((p) => p.photo).map((p) => `${p.name} = ${p.file}`).join('\n'));
console.log('Sans pays :', all.filter((p) => !p.country).map((p) => p.name).join(', '));
const has = (k) => all.filter((p) => p[k]).length;
console.log(`${all.length} combattants : ${has('country')} pays, ${has('record')} palmarès, ${has('nickname')} surnoms, ${has('photo')} photos`);
