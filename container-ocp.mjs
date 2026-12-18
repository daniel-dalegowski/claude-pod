#!/usr/bin/env node
// 'ocp': opencode locked to Phala, through Phala's proxy (pap). The proxy verifies the
// gateway's TEE attestation before anything is sent, pins the connection to it, and checks
// the signed receipt of each response after delivery. There is deliberately no way to skip it.
import { spawn } from 'node:child_process'
import { readFileSync } from 'node:fs'
import { createServer } from 'node:http'
import { constants } from 'node:os'
import { createInterface } from 'node:readline'
import { setTimeout as sleep } from 'node:timers/promises'

const say = text => console.error(`ocp: ${text}`)

// Port 0 picks a free port: containers share the host's network, so a fixed one would clash.
// Detached gives the proxy its own process group: Ctrl-C cannot stop it before opencode, and
// the whole group can be killed (npm's 'pap' launcher does not pass signals to the real binary).
const proxy = spawn(
  'pap',
  ['serve', 'https://inference.phala.com', '--listen', '127.0.0.1:0', '--control', '127.0.0.1:0', '--json-events'],
  { detached: true, stdio: ['ignore', 'pipe', 'ignore'] },
)
process.on('exit', () => {
  try {
    process.kill(-proxy.pid)
  } catch {} // already gone
})

let opencode
for (const signal of ['SIGINT', 'SIGTERM', 'SIGHUP']) {
  process.on(signal, () => {
    if (!opencode) process.exit(128 + constants.signals[signal])
    // The terminal already sends Ctrl-C to opencode itself.
    if (signal !== 'SIGINT') opencode.kill(signal)
  })
}

const receipts = new Map() // receipt id -> true, false, or null while the check is pending
const problems = new Set()
let proxyStopped = false
const count = result => [...receipts.values()].filter(r => r === result).length

const proxyUrl = await new Promise(resolve => {
  let fatal = 'the proxy stopped before it was ready'
  createInterface({ input: proxy.stdout }).on('line', line => {
    let event
    try {
      event = JSON.parse(line)
    } catch {
      return // not an event (e.g. a launcher warning); crashing here would orphan opencode
    }
    if (event.type === 'ready') resolve(event.proxy_url)
    if (event.type === 'fatal') fatal = event.message
    if (event.type === 'blocked') problems.add(`request blocked: ${event.detail ?? event.message ?? line}`)
    if (event.type === 'request_complete') {
      if (event.receipt_id) receipts.set(event.receipt_id, event.verified)
      if (event.verified === false) problems.add(event.detail)
    }
  })
  const stopped = () => {
    proxyStopped = true
    // Without the proxy, opencode would retry forever.
    if (opencode) opencode.kill()
    else say(`Phala could not be verified, so opencode was not started: ${fatal}`)
    resolve()
  }
  // 'close' comes after the last output line, unlike 'exit'.
  proxy.on('close', stopped).on('error', error => (fatal = error.message))
})
if (!proxyUrl) process.exit(1)

const config = JSON.parse(readFileSync('/usr/local/share/parrock/ocp.json', 'utf8'))
config.provider.phala.options = { baseURL: `${proxyUrl}/v1` }

// Live counts for the interface plugin (container-ocp-receipts.tsx), which polls this.
const status = createServer((_, res) =>
  res.end(JSON.stringify({ verified: count(true), pending: count(null), problems: [...problems] })),
)
await new Promise(resolve => status.listen(0, '127.0.0.1', resolve))

opencode = spawn('opencode', process.argv.slice(2), {
  stdio: 'inherit',
  env: {
    ...process.env,
    OPENCODE_CONFIG_CONTENT: JSON.stringify(config),
    OPENCODE_TUI_CONFIG: '/usr/local/share/parrock/ocp-tui.json',
    OCP_STATUS_URL: `http://127.0.0.1:${status.address().port}`,
  },
})
const exitCode = await new Promise(resolve => {
  opencode.on('error', error => {
    say(error.message)
    resolve(1)
  })
  opencode.on('exit', (code, signal) => resolve(code ?? 128 + constants.signals[signal]))
})

// Receipts are fetched after each response, so the last ones may still be in progress.
for (let i = 0; i < 50 && count(null) && !proxyStopped; i++) await sleep(100)

if (proxyStopped) say('WARNING: the verifying proxy stopped, so the session was ended; ocp -c resumes it')
for (const problem of problems) say(`WARNING: ${problem}`)
if (count(null)) say(`WARNING: response receipts not checked: ${count(null)}`)
if (count(true)) say(`response receipts verified: ${count(true)}`)
process.exit(exitCode || Number(proxyStopped))
