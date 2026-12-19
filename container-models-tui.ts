// opencode interface plugin for 'oc' and 'ocp': /models-browser runs 'models' full screen. Plugins
// cannot set the session's model, so the pick is typed into opencode's own model picker for the
// user to confirm with Enter.
import { spawn } from "node:child_process"
import type { TuiPlugin } from "@opencode-ai/plugin/tui"

type Model = { name: string; status?: string; release_date: string }

// Where 'target' lands in opencode's model picker once its name is typed into the filter. The picker
// keeps the models that fuzzy-match (letters in order, each word on its own, in the model or provider
// name), then orders them newest first and by name. Copied from opencode's dialog-model.tsx.
export function position(models: Model[], providerName: string, target: Model) {
  const has = (text: string, word: string) => {
    let at = 0
    for (const letter of text.toLowerCase()) if (letter === word[at]) at++
    return at === word.length
  }
  const words = target.name.toLowerCase().split(/\s+/).filter(Boolean)
  return models
    .filter((m) => m.status !== "deprecated" && words.every((w) => has(m.name, w) || has(providerName, w)))
    .sort((a, b) => (a.release_date < b.release_date ? 1 : a.release_date > b.release_date ? -1 : a.name < b.name ? -1 : a.name > b.name ? 1 : 0))
    .indexOf(target)
}

const tui: TuiPlugin = async (api) => {
  const sleep = (ms: number) => new Promise((done) => setTimeout(done, ms))

  const browse = async () => {
    // Each wrapper is locked to one provider, so only offer that one.
    const provider = api.state.provider.find((p) => p.id === "openrouter" || p.id === "phala")
    if (!provider) return
    api.ui.dialog.clear()
    let picked = ""
    api.renderer.suspend()
    api.renderer.currentRenderBuffer.clear()
    try {
      await new Promise<void>((resolve, reject) => {
        const child = spawn("models", ["--only", provider.id], { stdio: ["inherit", "pipe", "inherit"] })
        child.stdout.on("data", (data) => (picked += data))
        child.on("error", reject)
        child.on("close", () => resolve())
      })
    } catch (error) {
      api.ui.toast({ variant: "error", message: `Cannot run 'models': ${error}` })
    } finally {
      api.renderer.currentRenderBuffer.clear()
      api.renderer.resume()
      api.renderer.requestRender()
    }

    const id = picked.trim().slice(provider.id.length + 1)
    if (!id) return
    const model = provider.models[id]
    if (!model) {
      api.ui.toast({ variant: "warning", message: `${id} is newer than this image: run 'parrock --rebuild'` })
      return
    }
    api.keymap.dispatchCommand("model.list")
    // The picker's filter box takes focus just after it opens, and filtering resets the highlight.
    await sleep(100)
    api.renderer.currentFocusedEditor?.insertText(model.name)
    await sleep(100)
    const down = position(Object.values(provider.models), provider.name, model)
    for (let i = 0; i < down; i++) api.keymap.dispatchCommand("dialog.select.next")
  }

  api.keymap.registerLayer({
    commands: [
      {
        name: "parrock.models.browse",
        title: "Browse models and prices",
        category: "Agent",
        namespace: "palette",
        slashName: "models-browser",
        run: () => void browse(),
      },
    ],
  })
}

export default { id: "parrock-models", tui }
