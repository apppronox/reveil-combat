// Récupère la prochaine carte UFC (données UFCalendar) avant la fabrication de l'APK.
// La clé vient des Secrets GitHub et n'est jamais placée dans l'app.
import { mkdir, readFile, writeFile, access } from 'node:fs/promises';
import { execFileSync } from 'node:child_process';

const key = process.env.UFCALENDAR_API_KEY;
const base = process.env.UFCALENDAR_BASE || 'https://api.ufcalendar.com';
const cacheDir = '.cache-card';
const MAX_AGE = 14 * 24 * 3600 * 1000;
if (!key) {
  console.log('Pas de clé UFCALENDAR_API_KEY : carte de démo.');
  process.exit(0);
}
let calls = 0;
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
async function api(path) {
  if (calls++) await wait(Number(process.env.API_WAIT_MS ?? 6500)); // 10 requêtes par minute au plus
  const r = await fetch(base + path, { headers: { Authorization: `Bearer ${key}` } });
  if (!r.ok) throw new Error(`${path} : HTTP ${r.status}`);
  return (await r.json()).data;
}
const exists = (p) => access(p).then(() => true, () => false);
const regions = new Intl.DisplayNames(['fr'], { type: 'region' });
const country = (code, fallback) => {
  try { return /^[A-Za-z]{2}$/.test(code ?? '') ? regions.of(code.toUpperCase()) : fallback ?? null; }
  catch { return fallback ?? null; }
};
const divisions = {
  strawweight: 'Poids pailles', flyweight: 'Poids mouches', bantamweight: 'Poids coqs',
  featherweight: 'Poids plumes', lightweight: 'Poids légers', welterweight: 'Poids mi-moyens',
  middleweight: 'Poids moyens', 'light heavyweight': 'Poids mi-lourds', heavyweight: 'Poids lourds',
};
function category(w) {
  if (!w) return 'Catégorie à confirmer';
  const k = w.toLowerCase().replace(/-/g, ' ');
  if (k.includes('catch')) return 'Poids intermédiaire';
  const name = Object.keys(divisions).sort((a, b) => b.length - a.length).find((d) => k.includes(d));
  return name ? divisions[name] + (k.includes('women') ? ' femmes' : '') : w;
}
// Uniquement des licences qui autorisent l'usage commercial et le recadrage.
const freeLicense = (l) => !!l && /(cc[ -]?by|cc0|public domain)/i.test(l) && !/\b(nc|nd)\b/i.test(l);
const plain = (s) => (s ?? '').replace(/<[^>]*>/g, '').trim();

await mkdir(`${cacheDir}/photos`, { recursive: true });
await mkdir('assets/card/photos', { recursive: true });

async function fighter(ref) {
  const slug = String(ref.slug).replace(/[^a-z0-9-]/gi, '');
  const file = `${cacheDir}/${slug}.json`;
  let d = null;
  if (await exists(file)) {
    const c = JSON.parse(await readFile(file, 'utf8'));
    if (Date.now() - c.at < MAX_AGE) d = c.data;
  }
  if (!d) {
    d = await api(`/v1/fighters/${slug}`);
    await writeFile(file, JSON.stringify({ at: Date.now(), data: d }));
  }
  const out = {
    name: ref.name,
    nickname: ref.nickname ?? d.nickname ?? null,
    country: country(ref.country_code ?? d.country_code, ref.nationality ?? d.nationality),
    code: ref.country_code ?? d.country_code ?? null,
    record: d.records?.pro_mma?.value ?? null,
  };
  const img = (d.images ?? []).find((i) => freeLicense(i.license) && i.url?.startsWith('https://'));
  if (img) {
    const jpg = `${cacheDir}/photos/${slug}.jpg`;
    try {
      if (!(await exists(jpg))) {
        const r = await fetch(img.url, { headers: { 'User-Agent': 'ReveilCombat/0.2 (github.com/apppronox/reveil-combat)' } });
        if (!r.ok) throw new Error(`HTTP ${r.status}`);
        await writeFile(`${cacheDir}/tmp`, Buffer.from(await r.arrayBuffer()));
        execFileSync('convert', [`${cacheDir}/tmp[0]`, '-auto-orient', '-resize', '640x800>', '-strip', '-quality', '82', jpg]);
      }
      await writeFile(`assets/card/photos/${slug}.jpg`, await readFile(jpg));
      out.photo = `assets/card/photos/${slug}.jpg`;
      out.credit = `${plain(img.artist) || 'Auteur non précisé'}, ${img.license}`;
      out.source = img.source_page ?? img.license_url ?? null;
    } catch (e) {
      console.log(`Photo ignorée pour ${ref.name} : ${e.message}`);
    }
  }
  return out;
}

const [next] = await api('/v1/events?org=ufc&limit=1');
if (!next) throw new Error('Aucun événement à venir');
const ev = await api(`/v1/events/${next.slug}`);
const bouts = (ev.card ?? [])
  .filter((b) => b.status !== 'cancelled' && b.fighter_a && b.fighter_b)
  .sort((a, b) => (b.ordering ?? 99) - (a.ordering ?? 99)); // ordre de passage
if (!bouts.length) {
  console.log('Carte pas encore annoncée : carte de démo.');
  process.exit(0);
}
const fights = [];
for (const b of bouts) {
  fights.push({
    id: String(b.id), section: b.card_section ?? 'main', category: category(b.weight_class),
    rounds: b.scheduled_rounds ?? 3, title: !!b.is_title,
    red: await fighter(b.fighter_a), blue: await fighter(b.fighter_b),
  });
}
await writeFile('assets/card/live.json', JSON.stringify({ demo: false, title: ev.title, start: ev.starts_at, fights }));
const photos = fights.flatMap((f) => [f.red, f.blue]).filter((f) => f.photo).length;
console.log(`${ev.title} : ${fights.length} combats, ${photos} photos, ${calls} requêtes.`);
