/** @jsxImportSource @opentui/solid */
// opencode interface plugin, loaded only by 'ocp': shows its receipt checks beside the prompt.
import type { TuiPlugin } from "@opencode-ai/plugin/tui"
import { createSignal } from "solid-js"

type Status = { verified: number; pending: number; problems: string[] }

const tui: TuiPlugin = async (api) => {
  const [status, setStatus] = createSignal<Status>()
  let shown = 0

  const timer = setInterval(async () => {
    const next: Status | undefined = await fetch(process.env.OCP_STATUS_URL!)
      .then((res) => res.json())
      .catch(() => undefined)
    setStatus(next)
    for (const message of next?.problems.slice(shown) ?? [])
      api.ui.toast({ variant: "error", title: "Phala verification problem", message, duration: 15_000 })
    shown = Math.max(shown, next?.problems.length ?? 0)
  }, 500)
  api.lifecycle.onDispose(() => clearInterval(timer))

  const text = () => {
    const s = status()
    if (!s) return "receipts: unknown"
    if (s.problems.length) return `✗ receipts: ${s.verified} verified, PROBLEMS: ${s.problems.length}`
    if (s.pending) return `… receipts: ${s.verified} verified, checking ${s.pending}`
    return s.verified ? `✓ receipts: ${s.verified} verified` : "✓ Phala gateway verified"
  }
  const color = () => {
    const s = status()
    if (s?.problems.length) return api.theme.current.error
    return !s || s.pending ? api.theme.current.textMuted : api.theme.current.success
  }
  const view = () => <text fg={color()}>{text()}</text>
  api.slots.register({ slots: { home_prompt_right: view, session_prompt_right: view } })
}

export default { id: "ocp-receipts", tui }
