// Télécharge les messages publics de soirées passées dans /tmp/rejeu, pour tester le détecteur. Rien n'est gardé dans le dépôt.
import {mkdir,writeFile} from 'node:fs/promises';
const UA={headers:{'User-Agent':'ReveilCombat/0.4 (https://github.com/apppronox/reveil-combat)'}};
const wp=async p=>(await fetch('https://en.wikipedia.org/w/api.php?format=json&formatversion=2&redirects=1&'+new URLSearchParams(p),UA)).json();
const strip=s=>s.replace(/<ref[\s\S]*?(<\/ref>|\/>)/g,'').replace(/\[\[([^\]|]*)\|([^\]]*)\]\]/g,'$2').replace(/\[\[([^\]]*)\]\]/g,'$1').replace(/\{\{[^}]*\}\}/g,'').replace(/\((c|ic)\)/g,'').replace(/\}\}\s*$/,'').trim();
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
async function search(q,a,b){await sleep(350);const r=await fetch('https://api.bsky.app/xrpc/app.bsky.feed.searchPosts?'+new URLSearchParams({q,sort:'latest',limit:'100',...(a?{since:a,until:b}:{})}),UA);if(!r.ok){console.log('HTTP',r.status,q);return[]}return (await r.json()).posts}
const fresh=await search('ufc');const f2=await search('football');
for(const x of [fresh,f2])console.log('Fraîcheur : dernier post il y a',Math.round((Date.now()-Date.parse(x[0]?.record.createdAt))/1000),'s ; indexation',x.slice(0,8).map(o=>Math.round((Date.parse(o.indexedAt)-Date.parse(o.record.createdAt))/1000)).join(' '),'s');
await mkdir('/tmp/rejeu',{recursive:true});
const E=[['UFC 335','2026-12-12T22:00:00Z'],['UFC Fight Night: Adesanya vs. Kopylov','2026-12-05T15:00:00Z'],['UFC Fight Night: Procházka vs. Stirling','2026-11-21T15:00:00Z'],['UFC 334','2026-11-14T22:00:00Z'],['UFC Fight Night: Cortes-Acosta vs. Walker','2026-11-07T21:00:00Z']];
for(const [page,start] of E){
  const t=(await wp({action:'parse',page,prop:'wikitext'})).parse?.wikitext;if(!t){console.log('absent',page);continue}
  const bouts=[...t.matchAll(/\{\{MMAevent bout\s*\|?([\s\S]*?)\n\s*(?=\{\{|\|\}|$)/g)].map(m=>strip(m[1]).split('|').map(x=>x.trim())).map(p=>p[0]===''?p.slice(1):p).filter(p=>p[1]&&p[3]).reverse();
  const s=Date.parse(start),out=[`S\t${s}\t${page}`];
  for(const [i,p] of bouts.entries()){const [m,sec]=(p[6]||'5:00').split(':').map(Number);const d=((+p[5]||3)-1)*360+(m||0)*60+(sec||0);out.push(['B','b'+i,p[1],p[3],d].join('\t'));
    const last=n=>n.normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase().split(' ').filter(x=>!/^(jr\.?|junior|sr|ii|iii)$/.test(x)).pop();
    const seen=new Set();
    for(let h=0;h<3;h++){for(const o of await search(last(p[1])+' '+last(p[3]),new Date(s+h*3*36e5).toISOString(),new Date(s+(h+1)*3*36e5).toISOString())){if(seen.has(o.uri))continue;seen.add(o.uri);out.push(['P',i,Date.parse(o.record.createdAt),(o.record.text??'').replace(/\s+/g,' ')].join('\t'))}}
  }
  await writeFile('/tmp/rejeu/'+start.slice(0,10)+'.tsv',out.join('\n'));
}
