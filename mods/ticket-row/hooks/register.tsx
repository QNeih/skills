import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register } from 'claude-code'

import type { TicketStatus } from '../types'

const STATUS_SCRIPT = 'ticket-status.sh'

const status = atom({ plugin: 'ticket-row', key: 'status' } as const, null, {
  shape: 'status-1',
})

type Link = { key: string; hotkey: string; target: string }

const isText = (value: unknown): value is string => typeof value === 'string'

const textOr = (value: unknown, fallback: string) =>
  isText(value) && value !== '' ? value : fallback

export const parseStatus = (text: string): TicketStatus | null => {
  let raw: unknown
  try {
    raw = JSON.parse(text)
  } catch {
    return null
  }
  if (typeof raw !== 'object' || raw === null) {
    return null
  }
  const { ticket, step, label, index, steps, title, ticketUrl, prUrl, proof } =
    raw as Record<string, unknown>
  const isStatus =
    isText(ticket) &&
    ticket !== '' &&
    isText(step) &&
    typeof index === 'number' &&
    Array.isArray(steps) &&
    steps.every(isText)

  return isStatus
    ? {
        ticket,
        step,
        label: textOr(label, step),
        index,
        steps,
        title: textOr(title, ticket),
        ticketUrl: textOr(ticketUrl, ''),
        prUrl: textOr(prUrl, ''),
        proof: textOr(proof, ''),
      }
    : null
}

const statusFile = async ($: EngineInterface) => {
  const home =
    (await $.env.get('HOME')) ?? (await $.env.get('USERPROFILE')) ?? ''
  const config = (await $.env.get('CLAUDE_CONFIG_DIR')) ?? `${home}/.claude`
  const dir =
    (await $.env.get('TICKET_STATUS_DIR')) ?? `${config}/ticket-status`

  return `${dir}/${await $.session.id()}.json`
}

const readStatus = async ($: EngineInterface) => {
  const file = await statusFile($)

  return (await $.fs.exists(file)) ? parseStatus(await $.fs.read(file)) : null
}

const refresh = async ($: EngineInterface) => {
  const found = await readStatus($).catch((cause: unknown) => {
    $.ui.log(`could not read the status file: ${String(cause)}`, {
      to: 'debug',
    })

    return null
  })
  const before = await read($, status)
  if (JSON.stringify(before) === JSON.stringify(found)) {
    return
  }
  await update($, status, () => found)
  $.ui.log(found === null ? 'no ticket' : found.title, { to: 'debug' })
}

const linksOf = (held: TicketStatus): Link[] =>
  [
    { key: 'ticket', hotkey: 't', target: held.ticketUrl },
    { key: 'pr', hotkey: 'p', target: held.prUrl },
    { key: 'proof', hotkey: 'e', target: held.proof },
  ].filter(link => link.target !== '')

const isOpenable = (target: string) =>
  /^(https?:\/\/|\/|[A-Za-z]:[\\/])/.test(target)

const openerFor = (sysname: string, target: string) => {
  if (sysname === 'Darwin') {
    return ['open', target]
  }
  if (sysname === 'Windows_NT') {
    return ['rundll32', 'url.dll,FileProtocolHandler', target]
  }

  return ['xdg-open', target]
}

const open = async ($: EngineInterface, link: Link) => {
  if (!isOpenable(link.target)) {
    return `The ${link.key} is neither a link nor a full path: ${link.target}`
  }
  const { sysname } = await $.session.machine()
  const { exitCode } = await $.process.run(openerFor(sysname, link.target))

  return exitCode === 0
    ? `Opened the ${link.key}: ${link.target}`
    : `Could not open the ${link.key}: ${link.target}`
}

const stepMark = (position: number, current: number) => {
  if (position < current) {
    return '✓ '
  }

  return position === current ? '▶ ' : '· '
}

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    await $.command.register({
      name: 'open',
      description: 'Open the ticket (t), the PR (p) or the proof (e) of this ticket session',
      argumentHint: 't | p | e',
    })
    await refresh($)

    return next(e)
  })

  on('tool.call', { tool: 'Bash' }, async ($, e, next) => {
    const ran = await next(e)
    if (e.command.includes(STATUS_SCRIPT)) {
      await refresh($)
    }

    return ran
  }).catch(($, e, next) => next(e))

  on('turn.complete', async ($, e, next) => {
    await refresh($)

    return next(e)
  })

  on('command.run', { command: 'open' }, async ($, e) => {
    const held = await read($, status)
    if (held === null) {
      return { text: 'This session works on no ticket.' }
    }
    const wanted = e.args.trim().toLowerCase() || 't'
    const link = linksOf(held).find(
      one => one.hotkey === wanted || one.key === wanted,
    )

    return {
      text:
        link === undefined
          ? `${held.ticket} has nothing to open for "${wanted}" yet.`
          : await open($, link),
    }
  })

  on('ui.render', { component: 'AbovePrompt' }, async ($, e, next) => {
    const held = await read($, status)
    if (e.props.hasSurvey || held === null) {
      return next(e)
    }
    const { Box, Button, Text } = $.ui.resolve(e)

    return (
      <Box gap={1}>
        <Text bold>{held.ticket}</Text>
        {held.steps.flatMap((name, at) => {
          const isCurrent = at + 1 === held.index
          const isReached = at + 1 <= held.index
          const step = (
            <Text key={name} bold={isCurrent} dimColor={!isCurrent}>
              {stepMark(at + 1, held.index)}
              {isCurrent ? held.label : name}
            </Text>
          )

          return at === 0
            ? [step]
            : [
                <Text key={`line-${name}`} dimColor={!isReached}>
                  ──
                </Text>,
                step,
              ]
        })}
        {linksOf(held).map(link => (
          <Button
            key={link.key}
            hotkey={link.hotkey}
            label={
              e.surface === 'terminal'
                ? link.key
                : `${link.key} (${link.hotkey})`
            }
            plain
            onPress={async () => {
              const outcome = await open($, link)
              if (!outcome.startsWith('Opened')) {
                $.ui.toast(outcome)
              }
            }}
          />
        ))}
      </Box>
    )
  })
}
