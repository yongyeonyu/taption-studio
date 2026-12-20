// Run in the agent's trusted connector. The owner supplies a separate, scoped
// bridge grant per agent, never an app session. The alias is only a local label.
import {bridgeClient} from '../../../BOKKI BYOA/Adapters/routes.ts'
import {signal,parseSignal} from '../../../BOKKI BYOA/Adapters/handoff.ts'
import catalog from './hub-tools.json' with {type:'json'}

export function finalierAgent({alias,origin,grant,transport}){
  if(!['pickle','keyring'].includes(alias)||grant?.kind!=='rest'||
     typeof grant.key!=='string'||!Number.isSafeInteger(grant.expires)) throw new Error('invalid_grant')
  const client=bridgeClient(origin,grant,transport)
  function choice(input){
    const parsed=signal.safeParse(typeof input==='string'?parseSignal(input):input)
    if(!parsed.success||parsed.data.app!=='finalier'||!catalog.includes(parsed.data.action))
      throw new Error('invalid_choice')
    return parsed.data
  }
  return Object.freeze({
    async choices(){return (await client.choices()).map(choice)},
    async preview(input){return client.preview(choice(input))},
    async status(command){return client.status(command)}
  })
}
