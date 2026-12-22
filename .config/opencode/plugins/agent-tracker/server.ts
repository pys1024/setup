import { Plugin } from "@opencode/plugin"
import { execFile } from "node:child_process"
import { promises as fs } from "node:fs"
import { homedir } from "node:os"
import { join } from "node:path"

const AGENT_BIN = process.env.AGENT_TRACKER_BIN || join(homedir(), ".config", "agent-tracker", "bin", "agent")
const DEBUG = process.env.AGENT_TRACKER_DEBUG === "1"
const LOG_FILE = "/tmp/agent-tracker-plugin.log"

function debug(...parts: unknown[]) {
  if (!DEBUG) return
  const line = `${new Date().toISOString()} ${parts.map(String).join(" ")}\n`
  void fs.appendFile(LOG_FILE, line).catch(() => {})
}

type Registration = {
  sessionID?: string
  directory?: string
  pane?: { paneId?: string }
  heartbeat?: number
  closing?: boolean
}

type Target = {
  sessionID: string
  windowID: string
  paneID: string
  directory?: string
}

function stateRoot() {
  return process.env.XDG_STATE_HOME || join(homedir(), ".local", "state")
}

function registrationPath(sessionID: string) {
  const safe = sessionID.replace(/[^A-Za-z0-9_]/g, "_")
  return join(stateRoot(), "op", `ses_${safe}`)
}

async function readRegistration(sessionID: string): Promise<Registration | undefined> {
  try {
    const raw = await fs.readFile(registrationPath(sessionID), "utf8")
    const reg = JSON.parse(raw) as Registration
    if (reg.closing) return undefined
    if (reg.sessionID && reg.sessionID !== sessionID) return undefined
    if (!reg.pane?.paneId) return undefined
    if (reg.heartbeat && Date.now() - reg.heartbeat > 120_000) return undefined
    return reg
  } catch {
    return undefined
  }
}

function run(cmd: string, args: string[], timeout = 5000): Promise<string | undefined> {
  return new Promise((resolve) => {
    execFile(cmd, args, { timeout }, (error, stdout) => {
      if (error) return resolve(undefined)
      resolve(stdout.trim())
    })
  })
}

async function tmuxTarget(paneID: string): Promise<Target | undefined> {
  const out = await run(
    "tmux",
    ["display-message", "-p", "-t", paneID, "#{session_id}:::#{window_id}:::#{pane_id}:::#{pane_current_path}"],
    3000,
  )
  if (!out) return undefined
  const [sessionID, windowID, resolvedPane, directory] = out.split(":::")
  if (!sessionID || !windowID || !resolvedPane) return undefined
  return { sessionID, windowID, paneID: resolvedPane, directory }
}

async function resolveTarget(sessionID: string): Promise<Target | undefined> {
  // The TUI bridge can write its registration just after execution starts.
  for (let attempt = 0; attempt < 8; attempt++) {
    const reg = await readRegistration(sessionID)
    if (reg?.pane?.paneId) {
      const target = await tmuxTarget(reg.pane.paneId)
      if (target) return target
    }
    await new Promise((resolve) => setTimeout(resolve, 100))
  }
  return undefined
}

function summarize(text: string, max = 500) {
  const flat = text.replace(/\s+/g, " ").trim()
  return flat.length > max ? `${flat.slice(0, max - 1)}…` : flat
}

async function trackerCommand(command: string, target: Target, summary?: string, quiet = false) {
  const args = [
    "tracker",
    "command",
    "-session-id",
    target.sessionID,
    "-window-id",
    target.windowID,
    "-pane",
    target.paneID,
  ]
  if (summary) args.push("-summary", summarize(summary))
  if (quiet) args.push("-quiet")
  args.push(command)
  const result = await run(AGENT_BIN, args, 5000)
  debug(command, target.sessionID, target.windowID, target.paneID, result ?? "exec-failed")
}

async function sessionInfo(ctx: any, sessionID: string) {
  try {
    return await ctx.session.get({ sessionID })
  } catch {
    return undefined
  }
}

async function messages(ctx: any, sessionID: string): Promise<any[]> {
  try {
    const result = await ctx.session.context({ sessionID })
    if (Array.isArray(result)) return result
    if (Array.isArray(result?.data)) return result.data
    return []
  } catch {
    return []
  }
}

function lastUserText(items: any[]) {
  for (let i = items.length - 1; i >= 0; i--) {
    const item = items[i]
    if (item?.type === "user" && typeof item.text === "string" && item.text.trim()) {
      return item.text
    }
  }
  return ""
}

function lastAssistantText(items: any[]) {
  for (let i = items.length - 1; i >= 0; i--) {
    const item = items[i]
    if (item?.type !== "assistant") continue
    const content = Array.isArray(item.content) ? item.content : []
    const text = content
      .filter((part: any) => part?.type === "text" && typeof part.text === "string")
      .map((part: any) => part.text)
      .join("\n")
      .trim()
    if (text) return text
  }
  return ""
}

function errorText(error: any) {
  if (!error) return "execution failed"
  if (typeof error === "string") return error
  return String(error.message || error.name || error.type || "execution failed")
}

function eventType(event: any) {
  return event?.type || "unknown"
}

export default Plugin.define({
  id: "agent-tracker",
  async setup(ctx: any) {
    const controller = new AbortController()
    const seen = new Set<string>()

    const once = (key: string) => {
      if (seen.has(key)) return false
      seen.add(key)
      if (seen.size > 2048) {
        const first = seen.values().next().value
        if (first) seen.delete(first)
      }
      return true
    }

    const handle = async (event: any) => {
      const type = event?.type
      const sessionID = event?.data?.sessionID
      if (!type || !sessionID) return
      if (event?.location?.directory && ctx?.location?.directory && event.location.directory !== ctx.location.directory) {
        return
      }

      const session = await sessionInfo(ctx, sessionID)
      if (session?.parentID) return

      if (type === "session.execution.started") {
        const target = await resolveTarget(sessionID)
        if (!target) return
        const text = lastUserText(await messages(ctx, sessionID))
        await trackerCommand("start_task", target, text || "opencode turn")
        return
      }

      if (type === "session.execution.succeeded") {
        if (!once(`ok:${event.id || sessionID}`)) return
        const target = await resolveTarget(sessionID)
        if (!target) return
        const text = lastAssistantText(await messages(ctx, sessionID))
        await trackerCommand("finish_task", target, text || "Done", true)
        return
      }

      if (type === "session.execution.failed") {
        if (!once(`fail:${event.id || sessionID}`)) return
        const target = await resolveTarget(sessionID)
        if (!target) return
        await trackerCommand("finish_task", target, `failed: ${errorText(event.data.error)}`, true)
        return
      }

      if (type === "session.execution.interrupted") {
        if (!once(`stop:${event.id || sessionID}`)) return
        const target = await resolveTarget(sessionID)
        if (!target) return
        if (event.data.reason === "user") {
          await trackerCommand("delete_task", target)
        } else {
          await trackerCommand("finish_task", target, "interrupted", true)
        }
      }
    }

    const task = (async () => {
      for await (const event of ctx.event.subscribe({
        signal: controller.signal,
        types: [
          "session.execution.started",
          "session.execution.succeeded",
          "session.execution.failed",
          "session.execution.interrupted",
        ],
      })) {
        try {
          await handle(event)
        } catch (error) {
          debug("event handler failed", eventType(event), errorText(error))
        }
      }
    })().catch((error: unknown) => debug("event stream failed", errorText(error)))

    debug("plugin loaded", ctx?.app?.version || "", AGENT_BIN)

    return async () => {
      controller.abort()
      await task
      debug("plugin unloaded")
    }
  },
})
