import { execFile } from 'node:child_process'
import { promisify } from 'node:util'
import { z } from 'zod'
import { createHash } from 'node:crypto'
import { existsSync, readFileSync } from 'node:fs'
import { join } from 'node:path'

export function packageFor(root, local) {
  if (!existsSync(join(root,'plasma.name'))) {
    return 'dev.bloodnative.local.app' + createHash('sha256').update(root).digest('hex').slice(0,20)
  }
  const name = readFileSync(local('plasma.name'),'utf8').replace(/\n+$/, '')
  if (!/^[a-z][a-z0-9]{0,39}$/.test(name)) throw Error('Invalid plasma.name')
  return 'dev.bloodnative.plasma.' + name
}

export function registerDevice(server, adb, serial, pkg) {
  if (!adb.startsWith('/') || !/^[a-zA-Z0-9_-]+$/.test(serial)) throw Error('Choose one Android test device')
  let last, busy = false
  async function perform(point, signal) {
    if (busy) throw Error('Device is busy')
    busy = true
    const run = async (...args) => (await promisify(execFile)(adb, ['-s',serial,...args], {
      encoding:'buffer', signal, timeout:10000, maxBuffer:16*1024*1024
    })).stdout
    async function foreground() {
      const focus = (await run('shell','dumpsys','window')).toString().match(/mCurrentFocus=Window\{\S+ u\d+ ([^/\s]+)\//)
      if (focus?.[1] !== pkg) throw Error('Open ' + pkg + ' on the selected device first.')
    }
    try {
      const frame = last
      last = undefined
      await foreground()
      if (point) {
        if (!frame || Date.now()-frame.when > 30000 || point.x >= frame.width || point.y >= frame.height)
          throw Error('Capture a fresh device screen and use its pixel coordinates.')
        await run('shell','input','tap',String(point.x),String(point.y))
        await new Promise(resolve => setTimeout(resolve,350))
        await foreground()
      }
      const png = await run('exec-out','screencap','-p')
      await foreground()
      if (png.length < 24 || png.readUInt32BE(0) !== 0x89504e47) throw Error('No PNG from device')
      const width = png.readUInt32BE(16), height = png.readUInt32BE(20)
      last = {width,height,when:Date.now()}
      return {content:[
        {type:'text',text:JSON.stringify({package:pkg,width,height})},
        {type:'image',mimeType:'image/png',data:png.toString('base64')}
      ]}
    } finally { busy = false }
  }
  server.registerTool('device_screen', {
    description:'Capture the selected Android test display with the project in front. May include private overlays.',
    inputSchema:{}
  }, (_, {signal}) => perform(null,signal))
  server.registerTool('device_tap', {
    description:'Tap one pixel coordinate from a device_screen taken within 30 seconds and return the new display. Can change app state.',
    inputSchema:{x:z.number().int().nonnegative(),y:z.number().int().nonnegative()}
  }, (point,{signal}) => perform(point,signal))
}
