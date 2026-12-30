import { registerDevice, packageFor } from "./device.mjs"
import { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js'
import { StdioServerTransport } from '@modelcontextprotocol/sdk/server/stdio.js'
import { z } from 'zod'
import { execFile } from 'node:child_process'
import { promisify } from 'node:util'
import { existsSync, mkdtempSync, readdirSync, readFileSync, realpathSync, rmSync, statSync } from 'node:fs'
import { join, resolve, sep } from 'node:path'
import { tmpdir } from 'node:os'

const [, , project, runtime, compiler] = process.argv
if (!project || !runtime || !compiler) throw Error('Expected project, Blood Native checkout and Blood executable paths')
const root = realpathSync(project)
const cli = realpathSync(join(runtime, 'packages/blood-native/bin/blood-native.mjs'))
const env = { ...process.env, PATH: resolve(realpathSync(compiler), '..') + ':' + process.env.PATH, NO_COLOR: '1' }
const server = new McpServer({ name: 'blood-native-studio', version: '0.1.0' })
const reply = value => ({ content: [{ type: 'text', text: JSON.stringify(value) }] })
function sources() {
  if (realpathSync(join(root, 'src')) !== join(root, 'src')) throw Error('Expected local src directory')
  return readdirSync(join(root, 'src'), { recursive: true, withFileTypes: true })
    .filter(e => e.isFile() && e.name.endsWith('.blood'))
    .map(e => join(e.parentPath, e.name).slice(root.length + 1)).sort()
}
function local(name) {
  const path = join(root, name)
  if (!path.startsWith(root + sep) || realpathSync(path) !== path || !statSync(path).isFile()) throw Error('Expected a local project file')
  return path
}
server.registerTool('project_info', {
  description: 'List saved Blood source files and the optional verify.json expectation for the selected Plasma project.',
  inputSchema: {}, annotations: { readOnlyHint: true }
}, () => reply({ files: sources(), rule: existsSync(join(root,'verify.json')) ? JSON.parse(readFileSync(local('verify.json'), 'utf8')) : null }))
server.registerTool('read_source', {
  description: 'Read a saved Blood source file listed by project_info.',
  inputSchema: { file: z.string() }, annotations: { readOnlyHint: true }
}, ({ file }) => {
  if (!sources().includes(file)) throw Error('Choose a file listed by project_info')
  const path = local(file)
  if (statSync(path).size > 250000) throw Error('Source exceeds 250 KB')
  return reply({ file, source: readFileSync(path, 'utf8') })
})
let busy = false
async function run(args, signal) {
  if (busy) throw Error('A Studio task is already running')
  const temp = mkdtempSync(join(tmpdir(), 'studio-mcp-'))
  busy = true
  try {
    const verify = args[0] === 'verify'
    if (verify) args.push('--out', join(temp,'test.blood'))
    let result
    try {
      result = await promisify(execFile)(process.execPath, [cli, ...args, '--project', root], {
        cwd: root, env, signal, maxBuffer: 4 * 1024 * 1024, timeout: 300000
      })
    } catch (err) {
      if (typeof err.code !== 'number' || err.killed) throw err
      result = err
    }
    const exit = result.code ?? 0
    if (verify) {
      let report
      try { report = JSON.parse(result.stdout) } catch {}
      if (Array.isArray(report?.results)) return reply({ exit, results: report.results })
    }
    return reply({ exit, stdout: result.stdout, stderr: result.stderr })
  } finally {
    busy = false
    rmSync(temp, { recursive: true, force: true })
  }
}
server.registerTool('verify_ui', {
  description: 'Run trusted app code in Blood test environments. Auto uses verify.json when present. Return traces and regression source without installing tests. Exit 2 is inconclusive.',
  inputSchema: { platform: z.enum(['ios','android','both']).default('both'), mode: z.enum(['auto','structure','rule']).default('auto') }
}, ({ platform, mode }, { signal }) => {
  const rule = mode === 'rule' || (mode === 'auto' && existsSync(join(root,'verify.json')))
  if (rule) local('verify.json')
  return run(['verify', ...(rule ? [] : ['--structure']), '--platform', platform], signal)
})
server.registerTool('run_tests', {
  description: 'Execute the trusted project’s saved Blood tests and return exit code and output.',
  inputSchema: {}
}, (_, { signal }) => run(['test'], signal))
if (process.argv.length > 5) registerDevice(server, process.argv[5], process.argv[6], packageFor(root, local))
await server.connect(new StdioServerTransport())
