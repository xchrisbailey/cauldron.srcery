import { cp, mkdir, rm, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';

const root = new URL('../', import.meta.url);
const output = new URL('_site/', root);
await rm(output, { recursive: true, force: true });
await mkdir(new URL('assets/', output), { recursive: true });

for (const name of ['index.html', 'style.css', 'main.js']) {
  await cp(new URL(`site/${name}`, root), new URL(name, output));
}
// Screenshots, found pictures and their credits.
await cp(new URL('site/assets/', root), new URL('assets/', output), { recursive: true });

// Publish the app's own Simmer icon rather than keeping a second copy.
const icons = new URL('apple/Cauldron/Assets.xcassets/AppIcon.appiconset/', root);
await cp(new URL('mac-32@2x.png', icons), new URL('assets/icon-64.png', output));
await cp(new URL('mac-256@2x.png', icons), new URL('assets/icon-512.png', output));
for (const name of ['Geist-Variable.ttf', 'GeistMono-Variable.ttf', 'OFL.txt']) {
  await cp(new URL(`apple/Cauldron/Fonts/${name}`, root), new URL(`assets/${name}`, output));
}
await writeFile(new URL('.nojekyll', output), '');

console.log(`Built ${fileURLToPath(output)}`);
