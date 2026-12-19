// Shared by the image build (container-models.mjs) and the 'models' browser (container-browse.mjs).

export async function getJson(url) {
  const res = await fetch(url, { signal: AbortSignal.timeout(60_000) })
  if (!res.ok) throw new Error(`${url}: HTTP ${res.status}`)
  return res.json()
}

// opencode needs tool calls and text output. Models that also output images, audio or video are media
// generators, except OpenRouter's own routers, which list whatever the models behind them can do.
// ':batch' models only work through OpenRouter's batch API.
export const usable = m =>
  m.supported_parameters?.includes('tools') &&
  (m.id.startsWith('openrouter/') || (m.architecture ?? m).output_modalities.every(x => x === 'text')) &&
  !m.id.endsWith(':batch')
