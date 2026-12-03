import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register } from 'claude-code'

import type { FileEdit, Todo } from '../types'

const PANE = 'session'
const todos = atom({ plugin: 'tui-plus', key: 'todos' } as const, [], { shape: 'todos-1' })
const files = atom({ plugin: 'tui-plus', key: 'files' } as const, [], { shape: 'files-1' })
const agents = atom({ plugin: 'tui-plus', key: 'agents' } as const, [], { shape: 'agents-1' })

const lines = (s: string | undefined): number => (s ? s.split('\n').length : 0)
const short = (p: string): string => p.split('/').slice(-3).join('/')
const mmss = (s: number): string => (s >= 60 ? `${Math.floor(s / 60)}m${String(s % 60).padStart(2, '0')}s` : `${s}s`)

// Alt+Z is bound to chat:undo in keybindings.json. The engine has no redo,
// so keep the drafts an undo took away and put one back on Ctrl+Y, Alt+Y or /redo.
let cur = { text: '', cursor: 0 }
const redo: { text: string; cursor: number }[] = []

async function doRedo($: EngineInterface): Promise<boolean> {
  const item = redo.pop()
  if (!item) return false
  await $.prompt.fill({ text: item.text, cursor: item.cursor })
  return true
}

// The CLI's status line input has no prompt_cache here, so hand the cache expiry to
// claude/statusline.sh through a file named by the session id.
async function bridgeCache($: EngineInterface, cache: { ttl: string; expiresAt?: number } | undefined) {
  if (!cache) return
  const base = (await $.env.get('XDG_CACHE_HOME')) ?? `${(await $.env.get('HOME')) ?? ''}/.cache`
  const id = await $.session.id()
  const expires = cache.expiresAt === undefined ? null : Math.floor(cache.expiresAt / 1000)
  await $.fs.write(`${base}/wskit/cache-${id}.json`, JSON.stringify({ ttl: cache.ttl, expires_at: expires }))
}

async function track($: EngineInterface, path: string, add: number, del: number) {
  await update($, files, list => {
    const one = list.find(f => f.path === path)
    return one
      ? list.map(f => (f.path === path ? { ...f, add: f.add + add, del: f.del + del } : f))
      : [...list, { path, add, del } as FileEdit]
  })
}

export const register: Register = on => {
  // ---- redo: Ctrl+Y / Alt+Y ----------------------------------------------
  on('session.start', async ($, e, next) => {
    cur = await $.prompt.read()
    await $.command.register({ name: 'panel', description: 'Open the Session panel: edited files, todos, background agents' })
    await $.command.register({ name: 'redo', description: 'Redo the change last undone in the prompt (Ctrl+Y / Alt+Y)' })
    return next(e)
  })

  on('prompt.edit', async ($, e, next) => {
    const r = await next(e)
    cur = { text: r.text, cursor: r.cursor }
    redo.length = 0 // a new edit drops the redo branch, as in any editor
    return r
  })

  on('prompt.change', ($, e, next) => {
    const k = e.origin
    if (k.kind === 'undo') redo.push(cur)
    else if (!(k.kind === 'plugin' && k.name === $.plugin.name)) redo.length = 0
    cur = { text: e.text, cursor: e.cursor }
    return next(e)
  })

  on('ui.key', { component: 'Prompt', key: 'y' }, async ($, e, next) => {
    if (!e.ctrl && !e.meta) return next(e)
    await doRedo($)
    return {}
  })

  on('command.run', { command: 'redo' }, async $ => ({ text: (await doRedo($)) ? 'Redone.' : 'Nothing to redo.' }))

  // ---- collect: todos, edited files, background agents -------------------
  on('tool.call', { tool: 'TodoWrite' }, async ($, e, next) => {
    const ran = await next(e)
    if (ran.deny === undefined && ran.isError !== true) {
      const list: Todo[] = e.todos.map(t => ({ content: t.content, status: t.status }))
      await update($, todos, () => list)
    }
    return ran
  })

  on('tool.call', { tool: 'Edit' }, async ($, e, next) => {
    const ran = await next(e)
    if (ran.deny === undefined && ran.isError !== true) await track($, e.file_path, lines(e.new_string), lines(e.old_string))
    return ran
  })
  on('tool.call', { tool: 'Write' }, async ($, e, next) => {
    const ran = await next(e)
    if (ran.deny === undefined && ran.isError !== true) await track($, e.file_path, lines(e.content), 0)
    return ran
  })

  on('agent.spawn', async ($, e, next) => {
    const r = await next(e)
    if (r.deny === undefined && r.agentId) await update($, agents, list => [...list, r.agentId as string])
    return r
  })
  on('agent.report', async ($, e, next) => {
    await update($, agents, list => list.filter(id => id !== e.agentId))
    return next(e)
  })

  // ---- toast after a long turn -------------------------------------------
  let startedAt = 0
  on('prompt.submit', async ($, e, next) => {
    startedAt = await $.clock.now()
    return next(e)
  })
  on('turn.complete', async ($, e, next) => {
    const seconds = Math.round(((await $.clock.now()) - startedAt) / 1000)
    if (startedAt > 0 && seconds >= 60) $.ui.toast(`Turn finished · ${mmss(seconds)}`)
    return next(e)
  })

  // ---- band above the prompt ---------------------------------------------
  on('ui.render', { component: 'AbovePrompt' }, async ($, e, next) => {
    const [t, f, a] = [await read($, todos), await read($, files), await read($, agents)]
    if (e.props.hasSurvey || (t.length === 0 && f.length === 0 && a.length === 0)) return next(e)
    const { Box, Text, Button } = $.ui.resolve(e)
    const done = t.filter(x => x.status === 'completed').length
    const add = f.reduce((n, x) => n + x.add, 0)
    const del = f.reduce((n, x) => n + x.del, 0)

    return (
      <Box>
        {t.length > 0 && <Text>Todo {done}/{t.length} · </Text>}
        <Text>{f.length} {f.length === 1 ? 'file' : 'files'} edited </Text>
        <Text color="green">+{add}</Text>
        <Text> </Text>
        <Text color="red">−{del}</Text>
        {a.length > 0 && <Text> · {a.length} background {a.length === 1 ? 'agent' : 'agents'}</Text>}
        <Text> </Text>
        <Button key="open" label="Open panel" onPress={() => $.ui.open({ id: PANE, title: 'Session' })} />
      </Box>
    )
  })

  // ---- context cell beside the prompt (fullscreen only); cache bridge -----
  let pct: number | undefined
  on('session.measure', async ($, e, next) => {
    pct = e.context.percent
    if (e.changed.includes('promptCache')) await bridgeCache($, e.promptCache)
    return next(e)
  })
  on('ui.render', { component: 'BesidePrompt' }, ($, e, next) => {
    if (pct === undefined || e.props.maxColumns < 16) return next(e)
    const { Box, Text } = $.ui.resolve(e)
    const f = Math.min(10, Math.floor(pct / 10))
    const color = pct >= 90 ? 'red' : pct >= 70 ? 'yellow' : 'green'
    return (
      <Box>
        <Text color={color}>{'█'.repeat(f)}</Text>
        <Text dimColor>{'░'.repeat(10 - f)}</Text>
        <Text> {pct}%</Text>
      </Box>
    )
  })

  // ---- Session panel -----------------------------------------------------
  on('command.run', { command: 'panel' }, async $ => {
    await $.ui.open({ id: PANE, title: 'Session' })
    return { text: 'Session panel opened.' }
  })

  on('ui.render', { component: 'Pane', requestId: PANE }, async ($, e) => {
    const { Box, Text } = $.ui.resolve(e)
    const [t, f, a] = [await read($, todos), await read($, files), await read($, agents)]
    const mark = { completed: '✓', in_progress: '◐', pending: '○' } as const
    const width = Math.max(20, e.props.bodyColumns - 12)

    return (
      <Box flexDirection="column" gap={1}>
        <Box flexDirection="column">
          <Text dimColor>Edited this session · {f.length} {f.length === 1 ? 'file' : 'files'}</Text>
          {f.length === 0 && <Text dimColor>none yet</Text>}
          {f.map(x => (
            <Text>
              {short(x.path).slice(-width)} <Text color="green">+{x.add}</Text> <Text color="red">−{x.del}</Text>
            </Text>
          ))}
        </Box>
        <Box flexDirection="column">
          <Text dimColor>Todo · {t.filter(x => x.status === 'completed').length}/{t.length}</Text>
          {t.length === 0 && <Text dimColor>none yet</Text>}
          {t.map(x => (
            <Text dimColor={x.status === 'completed'}>{mark[x.status]} {x.content}</Text>
          ))}
        </Box>
        <Box flexDirection="column">
          <Text dimColor>Background agents · {a.length}</Text>
          {a.length === 0 && <Text dimColor>none</Text>}
        </Box>
      </Box>
    )
  })
}
