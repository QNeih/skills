import { expect, test } from 'claude-code/testing'
import type { On } from 'claude-code'

const BAND = {
  plugin: 'ticket-row',
  component: 'AbovePrompt',
  props: {
    hasSurvey: false,
    isCollapsed: false,
    isWorking: false,
    maxRows: 10,
    bodyColumns: 100,
    scroll: { offset: 0, bodyRows: 10 },
    view: {},
  },
} as const

const TICKET = 'https://github.com/acme/app/issues/142'
const PR = 'https://github.com/acme/app/pull/150'
const PROOF = '/tmp/proof/SKL-142/index.html'

const statusAt = (step: string, index: number, links: object = {}) => ({
  ticket: 'SKL-142',
  step,
  label: step,
  index,
  total: 5,
  steps: ['claim', 'build', 'review', 'send', 'pr'],
  title: `SKL-142 · ${index}/5 ${step}`,
  ticketUrl: TICKET,
  prUrl: '',
  proof: '',
  ...links,
})

const standIn = (on: On, sysname = 'Darwin') => {
  const machine = { file: null as object | null, ran: [] as string[][] }
  on('command.register', () => ({ value: { command: 'open' } }))
  on('session.start', (_, e) => ({ cwd: e.cwd }))
  on('session.id', () => ({ value: 'sess-1' }))
  on('session.machine', () => ({
    value: {
      sysname,
      release: '24.1.0',
      machine: 'arm64',
      packageManagers: [],
      runtimes: [],
    },
  }))
  on('env.get', (_, e) => ({
    value: e.name === 'TICKET_STATUS_DIR' ? '/status' : undefined,
  }))
  on('fs.exists', (_, e) => ({
    value: machine.file !== null && e.path === '/status/sess-1.json',
  }))
  on('fs.read', () => ({ value: JSON.stringify(machine.file) }))
  on('process.run', (_, e) => {
    machine.ran.push([...e.argv])

    return {
      value: {
        exitCode: 0,
        stdout: '',
        stderr: '',
        isStdoutTruncated: false,
        isStderrTruncated: false,
      },
    }
  })
  on('tool.call', () => ({ result: {} }))

  return machine
}

const start = { cwd: '/', surface: 'desktop', isInteractive: true } as const

const typed = (args: string) =>
  ({
    command: 'open',
    args,
    origin: { kind: 'composer' },
    presentation: { isFullscreen: false, columns: 100 },
  }) as const

test('a session without a ticket draws no row', async ($, on) => {
  standIn(on)
  await $.session.start(start)

  for (const surface of ['terminal', 'desktop'] as const) {
    const ui = await $.ui.mount({ ...BAND, surface })
    expect(await ui.find({ type: 'Button' })).toBeUndefined()
    expect(await ui.find({ type: 'Text', text: /claim/ })).toBeUndefined()
    await ui.unmount()
  }
})

test('a ticket session draws the steps and a key for the ticket', async ($, on) => {
  const machine = standIn(on)
  machine.file = statusAt('review', 3)
  await $.session.start(start)

  for (const surface of ['terminal', 'desktop'] as const) {
    const ui = await $.ui.mount({ ...BAND, surface })
    expect((await ui.find({ type: 'Text', text: /SKL-142/ }))?.text).toBe('SKL-142')
    expect((await ui.find({ type: 'Text', text: /build/ }))?.text).toBe('✓ build')
    const current = await ui.find({ type: 'Text', text: /review/ })
    expect(current?.text).toBe('▶ review')
    expect(current?.props.bold).toBe(true)
    expect((await ui.find({ type: 'Text', text: /send/ }))?.text).toBe('· send')
    const ticket = await ui.find({ key: 'ticket' })
    expect(ticket?.props.hotkey).toBe('t')
    expect(ticket?.props.label).toBe(
      surface === 'terminal' ? 'ticket' : 'ticket (t)',
    )
    expect(await ui.find({ key: 'pr' })).toBeUndefined()
    expect(await ui.find({ key: 'proof' })).toBeUndefined()
    await ui.press({ key: 'ticket' })
    await ui.unmount()
  }

  expect(machine.ran).toEqual([
    ['open', TICKET],
    ['open', TICKET],
  ])
})

test('the row follows the status file after the script ran', async ($, on) => {
  const machine = standIn(on)
  machine.file = statusAt('send', 4)
  await $.session.start(start)
  const ui = await $.ui.mount({ ...BAND, surface: 'desktop' })
  expect(await ui.find({ key: 'pr' })).toBeUndefined()

  machine.file = statusAt('pr', 5, { label: 'closed', prUrl: PR, proof: PROOF })
  await $.tool.call({
    tool: 'Bash',
    command: 'bash skills/send/ticket-status.sh set --step pr --pr-url x',
  })

  expect((await ui.find({ type: 'Text', text: /closed/ }))?.text).toBe('▶ closed')
  expect((await ui.find({ key: 'pr' }))?.props.hotkey).toBe('p')
  expect((await ui.find({ key: 'proof' }))?.props.hotkey).toBe('e')
  await ui.press({ key: 'pr' })
  await ui.press({ key: 'proof' })
  expect(machine.ran).toEqual([
    ['open', PR],
    ['open', PROOF],
  ])
  await ui.unmount()
})

test('a proof that is neither a link nor a full path is not run', async ($, on) => {
  const machine = standIn(on)
  machine.file = statusAt('pr', 5, { proof: '-a Calculator' })
  await $.session.start(start)
  const ui = await $.ui.mount({ ...BAND, surface: 'desktop' })

  await ui.press({ key: 'proof' })

  expect(machine.ran).toEqual([])
  await ui.unmount()
})

test('/open opens by letter or name, the ticket when none is given', async ($, on) => {
  const machine = standIn(on, 'Windows_NT')
  machine.file = statusAt('pr', 5, { prUrl: PR })
  await $.session.start(start)

  const opened = await $.command.run(typed('p'))
  const bare = await $.command.run(typed(''))
  const named = await $.command.run(typed('pr'))
  const missing = await $.command.run(typed('proof'))

  expect(machine.ran).toEqual([
    ['rundll32', 'url.dll,FileProtocolHandler', PR],
    ['rundll32', 'url.dll,FileProtocolHandler', TICKET],
    ['rundll32', 'url.dll,FileProtocolHandler', PR],
  ])
  expect(named).toMatchObject({ text: `Opened the pr: ${PR}` })
  expect(opened).toMatchObject({ text: `Opened the pr: ${PR}` })
  expect(bare).toMatchObject({ text: `Opened the ticket: ${TICKET}` })
  expect(missing).toMatchObject({
    text: 'SKL-142 has nothing to open for "proof" yet.',
  })
})

test('a status file that is no status draws no row', async ($, on) => {
  const machine = standIn(on)
  machine.file = { ticket: 'SKL-142' }
  await $.session.start(start)
  const ui = await $.ui.mount({ ...BAND, surface: 'desktop' })

  expect(await ui.find({ type: 'Button' })).toBeUndefined()
  await ui.unmount()
})
