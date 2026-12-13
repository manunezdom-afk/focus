// Íconos web de Focus derivados del ícono de la app iOS.
//
// Fuente de verdad única: el AppIcon orbital de iOS (sept 2026, ver
// docs/focus-2/APP_ICON.md). Es un PNG 1024×1024 opaco generado como imagen,
// no un dibujo vectorial: la web NO lo redibuja, lo reescala. Así el favicon,
// el ícono de la PWA, el apple-touch-icon y la og:image son siempre el mismo
// ícono que se ve en el home screen del iPhone.
//
// Uso:
//   npm run build:icons
//
// Si cambia el AppIcon de iOS: correr este script y bumpear `?v=N` en
// index.html, public/manifest.json, public/*.html y src/components
// (BootSplash, TopAppBar, InstallGate) para forzar cache-bust del browser.

import { existsSync, mkdirSync } from 'node:fs'
import { dirname, resolve } from 'node:path'
import sharp from 'sharp'

const SOURCE = resolve('ios-native/Focus/Assets.xcassets/AppIcon.appiconset/AppIcon.png')
const OUT_DIR = resolve('public/icons')
const PREVIEW = resolve('docs/assets/focus-app-icon-preview.png')

if (!existsSync(SOURCE)) {
  console.error(`No existe ${SOURCE}.`)
  process.exit(1)
}

const meta = await sharp(SOURCE).metadata()
if (meta.width !== meta.height) {
  console.error(`El AppIcon debe ser cuadrado (es ${meta.width}×${meta.height}).`)
  process.exit(1)
}

// Radio de esquina tipo iOS (~22.4 % del lado). Solo para los íconos "any":
// navegadores y escritorio los muestran tal cual, sin máscara propia.
const CORNER_RATIO = 0.2237

function roundedMask(size) {
  const r = Math.round(size * CORNER_RATIO)
  return Buffer.from(
    `<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}">` +
      `<rect width="${size}" height="${size}" rx="${r}" ry="${r}" fill="#fff"/>` +
    `</svg>`,
  )
}

async function writeIcon({ size, file, rounded }) {
  mkdirSync(dirname(file), { recursive: true })
  let img = sharp(SOURCE).resize(size, size, { kernel: 'lanczos3' })
  if (rounded) {
    const square = await img.ensureAlpha().png().toBuffer()
    img = sharp(square).composite([{ input: roundedMask(size), blend: 'dest-in' }])
  } else {
    img = img.removeAlpha()
  }
  await img.png({ compressionLevel: 9 }).toFile(file)
  console.log(`✓ ${file.replace(resolve('.') + '/', '')} (${size}×${size}${rounded ? ', esquinas redondeadas' : ', cuadrado opaco'})`)
}

const targets = [
  // iOS/Safari aplica su propia máscara → cuadrado opaco, sin transparencia.
  { size: 180, file: resolve(OUT_DIR, 'apple-touch-icon.png'), rounded: false },
  // Android/Chrome recorta los maskable a su forma → full-bleed opaco.
  { size: 512, file: resolve(OUT_DIR, 'icon-maskable-512.png'), rounded: false },
  // Pestañas, escritorio, splash, og:image → con esquinas ya redondeadas.
  { size: 32, file: resolve(OUT_DIR, 'favicon-32.png'), rounded: true },
  { size: 192, file: resolve(OUT_DIR, 'icon-192.png'), rounded: true },
  { size: 512, file: resolve(OUT_DIR, 'icon-512.png'), rounded: true },
  { size: 512, file: PREVIEW, rounded: true },
]

for (const target of targets) {
  await writeIcon(target)
}
