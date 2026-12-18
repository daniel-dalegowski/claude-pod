// Run at image build: adds the providers' current model lists to oc.json and ocp.json.
// opencode takes model details from models.dev, so they are only spelled out for models missing there.
import assert from 'node:assert/strict'
import { readFileSync, writeFileSync } from 'node:fs'

const dir = process.argv[2]

async function getJson(url) {
  const res = await fetch(url, { signal: AbortSignal.timeout(60_000) })
  if (!res.ok) throw new Error(`${url}: HTTP ${res.status}`)
  return res.json()
}

const [catalog, openrouter, phala] = await Promise.all([
  getJson('https://models.dev/api.json'),
  getJson('https://openrouter.ai/api/v1/models'),
  getJson('https://inference.phala.com/v1/models'),
])

// opencode needs tool calls and text output. Models that also output images, audio or video are media
// generators, except OpenRouter's own routers, which list whatever the models behind them can do.
// ':batch' models only work through OpenRouter's batch API.
const usable = m =>
  m.supported_parameters?.includes('tools') &&
  (m.id.startsWith('openrouter/') || (m.architecture ?? m).output_modalities.every(x => x === 'text')) &&
  !m.id.endsWith(':batch')

// API prices are dollars per token (-1 when a router picks the model); opencode wants dollars per million.
const price = p => Math.max(0, Number(p ?? 0) * 1e6)

function describe(m) {
  const input = (m.architecture ?? m).input_modalities.map(x => (x === 'file' ? 'pdf' : x))
  return {
    name: m.name,
    tool_call: true,
    reasoning: m.supported_parameters.includes('reasoning'),
    temperature: m.supported_parameters.includes('temperature'),
    attachment: input.some(x => x !== 'text'),
    modalities: { input, output: ['text'] },
    limit: {
      context: m.context_length,
      output: m.max_output_length ?? m.top_provider?.max_completion_tokens ?? 32_000,
    },
    cost: {
      input: price(m.pricing.prompt),
      output: price(m.pricing.completion),
      cache_read: price(m.pricing.input_cache_read),
      cache_write: price(m.pricing.input_cache_write),
    },
  }
}

function addToConfig(file, provider, offered, settings) {
  const config = JSON.parse(readFileSync(`${dir}/${file}`, 'utf8'))
  // Fail the build rather than ship a command whose default model is gone.
  assert(offered.some(m => `${provider}/${m.id}` === config.model), `${config.model} is no longer offered`)
  config.provider = { [provider]: settings }
  writeFileSync(`${dir}/${file}`, JSON.stringify(config, null, 2) + '\n')
  console.log(`${file}: ${offered.length} usable models`)
}

const orModels = openrouter.data.filter(usable)
addToConfig('oc.json', 'openrouter', orModels, {
  whitelist: orModels.map(m => m.id),
  models: Object.fromEntries(
    orModels.filter(m => !catalog.openrouter.models[m.id]).map(m => [m.id, describe(m)]),
  ),
})

// zdr can only be set per model, so the whitelist hides any model that lacks it.
const phalaModels = phala.data.filter(usable)
addToConfig('ocp.json', 'phala', phalaModels, {
  whitelist: phalaModels.map(m => m.id),
  models: Object.fromEntries(
    phalaModels.map(m => [
      m.id,
      {
        ...(!catalog.phala.models[m.id] && {
          ...describe(m),
          // As models.dev has it for Phala's reasoning models: send earlier reasoning back in this field.
          ...(m.supported_parameters.includes('reasoning') && { interleaved: { field: 'reasoning_content' } }),
        }),
        options: { provider: { zdr: true } },
      },
    ]),
  ),
})
