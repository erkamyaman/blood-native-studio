import test from 'node:test'
import assert from 'node:assert/strict'
import { Client } from '@modelcontextprotocol/sdk/client/index.js'
import { StdioClientTransport } from '@modelcontextprotocol/sdk/client/stdio.js'
import { cpSync, existsSync, mkdtempSync, mkdirSync, readFileSync, rmSync, symlinkSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'

const runtime = process.env.BLOOD_NATIVE
async function open(t, root, checkout, compiler, extra=[]) {
  const client = new Client({ name:'studio-test', version:'1' })
  await client.connect(new StdioClientTransport({ command: process.env.STUDIO_SERVER ?? fileURLToPath(new URL('../dist/Blood Native Studio.app/Contents/Resources/studio-mcp',import.meta.url)), args: [root,checkout,compiler,process.execPath,...extra] }))
  t.after(() => client.close())
  return (name, args={}) => client.callTool({ name, arguments: args },undefined,{timeout:310000})
}
function scratch(t) {
  const dir = mkdtempSync(join(tmpdir(),'Studio project '))
  t.after(() => rmSync(dir,{ recursive:true, force:true }))
  return dir
}
const data = response => JSON.parse(response.content[0].text)
test('real MCP transport, local files, arguments and result handling', async t => {
  const root = scratch(t)
  mkdirSync(join(root,'src'))
  writeFileSync(join(root,'src/main.blood'),'namespace app')
  symlinkSync('/etc/hosts',join(root,'src/link.blood'))
  const bin = join(root,'packages/blood-native/bin')
  mkdirSync(bin,{recursive:true})
  writeFileSync(join(bin,'blood-native.mjs'), 'console.log(JSON.stringify({results:[process.argv.slice(2,6)]}));process.exitCode=2')
  const call = await open(t,root,root,process.execPath)
  assert.deepEqual(data(await call('project_info')).files,['src/main.blood'])
  assert.equal(data(await call('read_source',{file:'src/main.blood'})).source,'namespace app')
  for(const file of ['src/link.blood','../other.blood','/etc/hosts']) assert.equal((await call('read_source',{file})).isError,true)
  assert.equal((await call('verify_ui',{platform:'wrong'})).isError,true)
  assert.deepEqual(data(await call('verify_ui')),{exit:2,results:[['verify','--structure','--platform','both']]})
  assert.equal(data(await call('run_tests')).exit,2)
})
test('Inbox failure, generated regression and repaired app', {skip: !runtime}, async t => {
  const root = scratch(t)
  cpSync(join(runtime,'packages/blood-native/tests/verify-navigation'),root,{recursive:true})
  const call = await open(t,root,runtime,process.env.BLOOD_BIN)
  const failure = data(await call('verify_ui'))
  assert.equal(failure.exit,1,JSON.stringify(failure))
  assert.equal(failure.results.length,2)
  for (const r of failure.results) {
    assert.deepEqual(r.trace.steps,[['tap','screen/open'],['tap','screen/back']])
    assert.match(r.test,/recorded mobile regression/)
  }
  const regression = join(root,'src/verified_regression_tests.blood')
  assert.ok(!existsSync(regression))
  writeFileSync(regression,failure.results.map((r,i)=>i?r.test.replace(/^namespace app/,''):r.test).join('\n'))
  assert.notEqual(data(await call('run_tests')).exit,0)
  const file = join(root,'src/main.blood')
  writeFileSync(file,readFileSync(file,'utf8').replace('s.screen = 2','s.screen = 0'))
  assert.equal(data(await call('verify_ui')).exit,0)
  const tests = data(await call('run_tests'))
  assert.equal(tests.exit,0,JSON.stringify(tests))
})

test('device access is explicit, scoped to this app and uses fresh screen coordinates', async t => {
  const root = scratch(t)
  const bin = join(root,'packages/blood-native/bin')
  mkdirSync(bin,{recursive:true})
  writeFileSync(join(bin,'blood-native.mjs'),'')
  writeFileSync(join(root,'plasma.name'),'demo')
  const adb = join(root,'adb')
  writeFileSync(adb, `#!/bin/bash
set -eu
[[ "$1" == -s && "$2" == testdevice ]]
shift 2
case "$*" in
"shell dumpsys window") echo "mCurrentFocus=Window{abc u0 dev.bloodnative.plasma.$(cat "$0.focus")/Main}" ;;
"exec-out screencap -p") printf '\\211PNG\\r\\n\\032\\n\\0\\0\\0\\015IHDR\\0\\0\\0\\144\\0\\0\\0\\310' ;;
"shell input tap 10 20") touch "$0.tapped" ;;
*) exit 1 ;;
esac`,{mode:0o755})
  const plain = await open(t,root,root,process.execPath)
  await assert.rejects(plain('device_screen'), {code: -32602, message: /unknown tool: device_screen/})
  const call = await open(t,root,root,process.execPath,[adb,'testdevice'])
  const tap = () => call('device_tap',{x:10,y:20})
  writeFileSync(adb+'.focus','demo')
  assert.equal((await tap()).isError,true)
  assert.equal(data(await call('device_screen')).width,100)
  assert.equal((await call('device_tap',{x:100,y:20})).isError,true)
  await call('device_screen')
  writeFileSync(adb+'.focus','other')
  assert.equal((await tap()).isError,true)
  assert.equal(existsSync(adb+'.tapped'),false)
  writeFileSync(adb+'.focus','demo')
  await call('device_screen')
  assert.equal((await tap()).content[1].type,'image')
  assert.ok(existsSync(adb+'.tapped'))
})
