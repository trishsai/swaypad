// Bundles site/js into site/app: one file for the sky that shows first, one for everything else. Run it after changing anything in site/js.
// node scripts/site/build.mjs          writes the files
// node scripts/site/build.mjs --check  only says whether they are up to date
import { execFileSync } from 'node:child_process'; import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path'; import { createRequire } from 'node:module';
const VERSION = '0.28.2', root = path.resolve(import.meta.dirname, '../..'), js = path.join(root, 'site/js'), out = path.join(root, 'site/app'), home = path.join(os.tmpdir(), `swaypad-esbuild-${VERSION}`);
if (!fs.existsSync(path.join(home, 'node_modules/esbuild'))) { fs.mkdirSync(home, { recursive: true }); fs.writeFileSync(path.join(home, 'package.json'), '{}'); execFileSync('npm', ['i', '--silent', '--no-audit', '--no-fund', `esbuild@${VERSION}`], { cwd: home, stdio: 'inherit' }); }
const { build } = createRequire(path.join(home, 'x.js'))('esbuild'), base = { bundle: true, minify: true, write: false, legalComments: 'none', target: ['es2022', 'safari16.4'], logLevel: 'warning', absWorkingDir: root };
const worker = { name: 'worker', setup(b) { b.onResolve({ filter: /^worker:/ }, a => ({ path: path.join(js, a.path.slice(7)), namespace: 'worker' })); b.onLoad({ filter: /.*/, namespace: 'worker' }, async a => ({ contents: (await build({ ...base, entryPoints: [a.path], format: 'iife' })).outputFiles[0].text, loader: 'text' })); } };
// three.js stays a file of its own, so a change to the page doesn't make anyone download it again.
const three = { name: 'three', setup(b) { b.onResolve({ filter: /vendor\/three\.js$/ }, () => ({ path: '../vendor/three.js', external: true })); } };
const files = { 'sky.js': await build({ ...base, entryPoints: [path.join(js, 'sky.js')], format: 'iife', plugins: [worker] }), 'app.js': await build({ ...base, entryPoints: [path.join(js, 'app.js')], format: 'esm', plugins: [three] }) };
let stale = 0; if (!process.argv.includes('--check')) fs.mkdirSync(out, { recursive: true });
for (const [name, r] of Object.entries(files)) { const to = path.join(out, name), text = r.outputFiles[0].text; if (process.argv.includes('--check')) { if (!fs.existsSync(to) || fs.readFileSync(to, 'utf8') !== text) { stale++; console.error(`site/app/${name} is out of date. Run node scripts/site/build.mjs`); } } else { fs.writeFileSync(to, text); console.log(`site/app/${name}`, `${(text.length / 1024).toFixed(0)} KB`); } }
process.exit(stale ? 1 : 0);
