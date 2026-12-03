import { expect, test } from 'claude-code/testing'

// Events the typed `$` does not list (prompt.edit, prompt.change) are raised through this view.
type Call = (e: unknown) => Promise<unknown>
type Raw = { prompt: { edit: Call; change: Call }; command: { run: Call }; session: { measure: Call } }
const raw = ($: unknown) => $ as Raw
const redo = ($: unknown) =>
  raw($).command.run({ command: 'redo', args: '', origin: { kind: 'composer' }, presentation: { isFullscreen: false, columns: 80 } })
const edit = (text: string, inputText: string) =>
  ({ origin: { kind: 'composer' }, text, cursor: text.length, start: text.length, end: text.length, inputText }) as const

test('ctrl+y puts back what ctrl+z took away, and a new edit forgets it', async ($, on) => {
  const filled: string[] = []
  on('session.start', (_, e) => ({ cwd: e.cwd }))
  on('command.register', () => ({ value: { command: 'panel' } }))
  on('prompt.read', () => ({ value: { text: '', cursor: 0 } }))
  on('prompt.change', (_, e) => ({ text: e.text }))
  on('prompt.edit', (_, e) => ({ text: e.text + e.inputText, cursor: e.text.length + e.inputText.length }))
  on('prompt.fill', (_, e) => {
    filled.push(e.text)
    return { isFilled: true, text: e.text, cursor: e.text.length }
  })

  await $.session.start({ cwd: '/', surface: 'terminal', isInteractive: true })
  await raw($).prompt.edit(edit('', 'abc'))
  await raw($).prompt.change({ text: '', cursor: 0, origin: { kind: 'undo' } }) // ctrl+z
  await redo($) // ctrl+y
  expect(filled).toEqual(['abc'])

  await redo($) // nothing left to redo
  expect(filled).toEqual(['abc'])

  await raw($).prompt.change({ text: 'ab', cursor: 2, origin: { kind: 'undo' } })
  await raw($).prompt.edit(edit('ab', 'x')) // a new edit drops the redo branch
  await redo($)
  expect(filled).toEqual(['abc'])
})

test('the band counts edited files and done todos', async ($, on) => {
  on('session.start', (_, e) => ({ cwd: e.cwd }))
  on('command.register', () => ({ value: { command: 'panel' } }))
  on('prompt.read', () => ({ value: { text: '', cursor: 0 } }))
  on('tool.call', () => ({ result: {} }))

  await $.session.start({ cwd: '/', surface: 'terminal', isInteractive: true })
  await $.tool.call({ tool: 'Edit', file_path: '/r/a.ts', old_string: 'x', new_string: 'x\ny' })
  await $.tool.call({
    tool: 'TodoWrite',
    todos: [
      { content: 'one', status: 'completed', activeForm: 'one' },
      { content: 'two', status: 'pending', activeForm: 'two' },
    ],
  })

  const ui = await $.ui.mount({
    plugin: 'tui-plus', component: 'AbovePrompt', requestId: 'band', surface: 'terminal',
    props: { hasSurvey: false } as never, // the other props are the engine's
  })
  expect((await ui.find({ type: 'Text', text: /Todo 1\/2/ }))?.text).toBeDefined()
  expect((await ui.find({ type: 'Text', text: /\+2/ }))?.text).toBe('+2')
  await ui.unmount()
})

test('the prompt cache expiry is written for the status line', async ($, on) => {
  const written: { path: string; text: string }[] = []
  on('env.get', (_, e) => ({ value: e.name === 'HOME' ? '/home/u' : undefined }))
  on('session.id', () => ({ value: 's1' }))
  on('fs.write', (_, e) => {
    written.push({ path: e.path, text: e.text })
    return { value: { isSet: true, version: 1 } }
  })
  on('session.measure', (_, e) => ({ changed: e.changed }))

  await raw($).session.measure({
    context: { window: 1000000, percent: 38 },
    rateLimits: [],
    changed: ['promptCache'],
    promptCache: { isWarm: true, ttl: '1h', expiresAt: 1_800_000_000_000 },
  })

  expect(written).toEqual([
    { path: '/home/u/.cache/wskit/cache-s1.json', text: '{"ttl":"1h","expires_at":1800000000}' },
  ])
})
