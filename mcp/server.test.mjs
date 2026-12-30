import test from 'node:test'
import assert from 'node:assert/strict'
import { Client } from '@modelcontextprotocol/sdk/client/index.js'
import { StdioClientTransport } from '@modelcontextprotocol/sdk/client/stdio.js'
import { cpSync, existsSync, mkdtempSync, mkdirSync, readFileSync, rmSync, symlinkSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'

const runtime = process.env.BLOOD_NATIVE
async function open(t, root, checkout, compiler) {
  const client = new Client({ name:'studio-test', version:'1' })
  await client.connect(new StdioClientTransport({ command: process.execPath, args: [fileURLToPath(new URL('./server.mjs',import.meta.url)),root,checkout,compiler] }))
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
