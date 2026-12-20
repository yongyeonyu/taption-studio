// An agent token is supplied through stdin, never a command line URL or argument.
import {readFileSync} from 'node:fs'
const [, , origin, operation, action, id] = process.argv
const base=new URL(origin)
if (base.protocol!=='https:' || base.username || base.password || base.search || base.hash ||
    base.pathname!=='/' || !['list_actions','request_edit','get_command_results'].includes(operation))
  throw Error('Expected an HTTPS origin and a FINALiER operation')
const [key,...lines]=readFileSync(0,'utf8').trimEnd().split('\n')
const value=lines.length?lines.join('\n'):undefined
if (!/^[A-Za-z0-9_-]{43}$/.test(key)) throw Error('Supply one session key on stdin')
const write=operation==='request_edit'
if (write && (!action || !id)) throw Error('An action and a stable request ID are required')
const res=await fetch(new URL(write?'/command':'/app',base),{
  method:write?'POST':'GET',redirect:'error',signal:AbortSignal.timeout(10000),
  headers:{Authorization:'Bearer '+key,'Content-Type':'application/json'},
  body:write?JSON.stringify({action,id,value}):undefined
})
if(!res.ok) throw Error('Relay HTTP '+res.status)
const state=await res.json()
console.log(JSON.stringify(operation==='list_actions'?{actions:state.actions,formats:state.formats,panels:state.panels}:state))
