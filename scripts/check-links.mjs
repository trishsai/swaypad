// Checks that every local link, image and #anchor in the Markdown files and the website points at something real.
import fs from 'node:fs'; import path from 'node:path';
const root = path.resolve(import.meta.dirname, '..'), bad = []; let count = 0;
const walk = d => fs.readdirSync(d, { withFileTypes: true }).flatMap(e => e.name.startsWith('.') || e.name === 'node_modules' ? [] : e.isDirectory() ? walk(path.join(d, e.name)) : [path.join(d, e.name)]);
const slug = t => t.toLowerCase().replace(/[`*]/g, '').replace(/[^\p{L}\p{N}\s_-]/gu, '').trim().replace(/\s/g, '-');
function anchors(file) {
  const t = fs.readFileSync(file, 'utf8');
  return file.endsWith('.md') ? [...t.matchAll(/^#+\s+(.+)$/gm)].map(m => slug(m[1])) : [...t.matchAll(/\bid="([^"]+)"/g)].map(m => m[1]);
}
for (const file of walk(root).filter(f => /\.(md|html)$/.test(f))) {
  const rel = path.relative(root, file); if (rel === 'str.html') continue;
  const text = fs.readFileSync(file, 'utf8').replace(file.endsWith('.md') ? /```[\s\S]*?```|`[^`\n]*`/g : /$^/, '');
  const links = [...text.matchAll(/\]\(([^)\s]+)\)|(?:src|href)="([^"]+)"/g)].map(m => m[1] ?? m[2]);
  for (const link of links) {
    if (/^(https?:|mailto:|data:|\.\.\/\.\.\/(releases|issues|actions|security))/.test(link)) continue;
    count++;
    const [p, hash] = decodeURI(link).split('#');
    let target = p.startsWith('/') ? path.join(root, 'site', p) : p ? path.resolve(path.dirname(file), p) : file;
    if (fs.existsSync(target) && fs.statSync(target).isDirectory() && file.endsWith('.html')) target = path.join(target, 'index.html');
    if (!fs.existsSync(target)) bad.push(`${rel}: ${link}`);
    else if (hash && /\.(md|html)$/.test(target) && !anchors(target).includes(hash)) bad.push(`${rel}: ${link} (no such heading)`);
  }
}
console.log(bad.length ? `Broken:\n${bad.join('\n')}` : `${count} local links and images are fine.`);
process.exit(bad.length ? 1 : 0);
