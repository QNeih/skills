export type TicketStatus = {
  ticket: string
  step: string
  label: string
  index: number
  steps: string[]
  title: string
  ticketUrl: string
  prUrl: string
  proof: string
}

declare module 'claude-code' {
  interface PluginState {
    'ticket-row': { status: Shaped<TicketStatus | null> }
  }
}
