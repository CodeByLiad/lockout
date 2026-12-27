import { chromium } from 'playwright-core'
import fs from 'fs'
import { execFileSync } from 'child_process'
const ids = process.argv[2].split(',')
const outDir = process.argv[3]
const SIZE = 360, FPS = 15
fs.mkdirSync(outDir, { recursive: true })
const b = await chromium.launch({ channel: 'chrome', args: ['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist'] })
const pg = await b.newPage({ viewport: { width: 480, height: 480 }, deviceScaleFactor: SIZE/480 })
await pg.goto('http://localhost:5199/capture.html')
await pg.waitForFunction('window.ready')
const cat = JSON.parse(fs.readFileSync('../repo/data/catalog.json'))
for (const id of ids) {
  const dest = `${outDir}/${id}.webp`
  if (fs.existsSync(dest)) continue
  const c = cat.find(x => x.id === id)
  const tmp = `${outDir}/_${id}`
  fs.mkdirSync(tmp, { recursive: true })
  await pg.evaluate(([i, sh]) => window.p.load(i, 'male', sh), [id, c.muscles.map(m => m.share)])
  const { frames, fps } = await pg.evaluate(() => { window.p.pause(); return { frames: window.p.frames, fps: window.p.fps } })
  const step = Math.max(1, Math.round(fps / FPS))
  let n = 0
  for (let f = 0; f < frames; f += step) {
    await pg.evaluate(f => window.p.seek(f), f)
    await pg.waitForTimeout(25)
    await pg.screenshot({ path: `${tmp}/${String(n++).padStart(4,'0')}.png`, omitBackground: true })
  }
  execFileSync('ffmpeg', ['-y','-loglevel','error','-framerate', String(fps/step),'-i',`${tmp}/%04d.png`,'-c:v','libwebp_anim','-lossless','0','-quality','50','-compression_level','6','-loop','0',dest])
  fs.rmSync(tmp, { recursive: true })
  console.log(id, frames, n, (fs.statSync(dest).size/1024).toFixed(0)+'KB')
}
await b.close()
