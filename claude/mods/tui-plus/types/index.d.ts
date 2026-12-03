export type Todo = { content: string; status: 'pending' | 'in_progress' | 'completed' }
export type FileEdit = { path: string; add: number; del: number }

declare module 'claude-code' {
  interface PluginState {
    'tui-plus': {
      todos: Shaped<Todo[]>
      files: Shaped<FileEdit[]>
      agents: Shaped<string[]>
    }
  }
}
