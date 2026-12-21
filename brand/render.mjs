import { Resvg } from '@resvg/resvg-js';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = dirname(fileURLToPath(import.meta.url));
const out = join(root, 'out');
mkdirSync(out, { recursive: true });

const read = (p) => readFileSync(join(root, p), 'utf8');
const dataUri = (svg) => `data:image/svg+xml;base64,${Buffer.from(svg).toString('base64')}`;

const png = (svg, width, name) => {
  const data = new Resvg(svg, { fitTo: { mode: 'width', value: width } }).render().asPng();
  writeFileSync(join(out, name), data);
  console.log(`out/${name}`);
};

const logo = read('logo.svg');
const ios = read('icon/ios.svg');
const foreground = read('icon/foreground.svg');
const background = read('icon/background.svg');
const wordmarkPath = read('logo-wordmark.svg').match(/<path fill="#14313A"[^>]* d="([^"]+)"/)[1];

png(ios, 1024, 'icon-1024.png');
png(ios, 512, 'icon-play-512.png');
png(logo, 32, 'favicon-32.png');
png(logo, 192, 'favicon-192.png');
png(logo, 512, 'favicon-512.png');
png(foreground, 432, 'adaptive-foreground-432.png');
png(background, 432, 'adaptive-background-432.png');

const feature = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 500" width="1024" height="500">
  <rect width="1024" height="500" fill="#14503F"/>
  <image href="${dataUri(logo)}" x="40" y="90" width="320" height="320"/>
  <path fill="#FBF6E6" transform="translate(400 278) scale(0.92)" d="${wordmarkPath}"/>
</svg>`;
png(feature, 1024, 'feature-graphic-1024x500.png');

const splash = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1152 1152" width="1152" height="1152">
  <rect width="1152" height="1152" fill="#F7E8BE"/>
  <image href="${dataUri(logo)}" x="326" y="326" width="500" height="500"/>
</svg>`;
png(splash, 1152, 'splash-1152.png');
