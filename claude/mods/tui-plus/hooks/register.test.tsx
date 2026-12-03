import { expect, test } from 'claude-code/testing'

const redo = ($: Parameters<Parameters<typeof test>[1]>[0]) => $.command.run({ command: 'redo', args: '' })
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
  await $.prompt.edit(edit('', 'abc'))
  await $.prompt.change({ text: '', cursor: 0, origin: { kind: 'undo' } }) // ctrl+z
  await redo($) // ctrl+y
  expect(filled).toEqual(['abc'])

  await redo($) // nothing left to redo
  expect(filled).toEqual(['abc'])

  await $.prompt.change({ text: 'ab', cursor: 2, origin: { kind: 'undo' } })
  await $.prompt.edit(edit('ab', 'x')) // a new edit drops the redo branch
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
    props: { hasSurvey: false },
  })
  expect((await ui.find({ type: 'Text', text: /Todo 1\/2/ }))?.text).toBeDefined()
  expect((await ui.find({ type: 'Text', text: /\+2/ }))?.text).toBe('+2')
  await ui.unmount()
})
