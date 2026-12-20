import {formatFor,validArguments,panelOperations,resolvePanel} from './arguments.mjs'
import {mcp} from './mcp.mjs'
import http from 'node:http'
import {randomBytes, randomUUID, createHash} from 'node:crypto'
import {pathToFileURL} from 'node:url'

const secret = () => randomBytes(32).toString('base64url')
const digest = value => createHash('sha256').update(value).digest('hex')
const product = 'FINALiER'
export function relay(now = Date.now) {
  const sessions = new Map()
  const drop = s => {
    for (const k of [s.invite,s.owner,s.feed,s.assistant]) sessions.delete(k)
  }
  const server = http.createServer(async (req,res) => {
    function reply(code,body) {
      res.writeHead(code, {'Content-Type':'application/json','Cache-Control':'no-store',
        'Referrer-Policy':'no-referrer','X-Content-Type-Options':'nosniff'})
      res.end(JSON.stringify(body))
    }
    try {
      if (req.headers.origin) return reply(403)
      const chunks=[]
      let size=0
      for await (const chunk of req) {
        if ((size+=chunk.length)>4096) return reply(413)
        chunks.push(chunk)
      }
      const input=size ? JSON.parse(Buffer.concat(chunks)) : {}
      if (!input || Array.isArray(input) || typeof input!=='object') return reply(400)
      const route=req.method+' '+req.url
      for (const s of sessions.values()) if (s.until<=now()) drop(s)
      if (route==='POST /session') {
        if (sessions.size>=512) return reply(429)
        if (!['pickle','keyring'].includes(input.agent) || !Array.isArray(input.actions) ||
            !input.actions.length || input.actions.length>100 || new Set(input.actions).size!==input.actions.length ||
            !input.actions.every(a=>typeof a==='string' && /^[a-z][a-z0-9_.]{0,63}$/.test(a))) return reply(400)
        const owner=secret(),token=secret()
        const selection=input.selection ?? {selected:0}
        if (!selection || ![0,1].includes(selection.selected) ||
          !Object.entries(selection).every(([key,v])=>['selected','start','end','fpsMilli','canTrim','proposedEnd'].includes(key)&&Number.isSafeInteger(v))) return reply(400)
        const identity={ownerID:randomUUID(),productID:'d45431b3-9897-4869-8ba7-5e3a5795692e',roomID:randomUUID(),agentID:randomUUID()}
        const s={owner:digest(owner),feed:digest(token),...identity,agent:input.agent,
          actions:input.actions,scope:input.scope==='write'?'write':'read',seq:0,history:[],
          fingerprints:new Map(),selection,events:[],until:now()+600000}
        sessions.set(s.owner,s)
        sessions.set(s.feed,s)
        return reply(201,{owner,token,...identity})
      }
      if (/^\/v1\/invite\/[A-Za-z0-9_-]{43}$/.test(req.url)) {
        if(req.method!=='GET') return reply(405)
        return reply(200,{product,instructions:
          'POST /v1/exchange with JSON {code: last path component} once within 10 minutes. Keep token private. Use it as Bearer for /mcp, GET /v1/capabilities or GET /app.'})
      }
      if(route==='POST /v1/exchange'){
        if(typeof input.code!=='string' || Object.keys(input).length!==1) return reply(400)
        const hash=digest(input.code),s=sessions.get(hash)
        if(!s || hash!==s.invite || now()>=s.exchangeBy) return reply(410)
        sessions.delete(hash)
        const token=secret()
        s.assistant=digest(token)
        sessions.set(s.assistant,s)
        return reply(200,{token,expires:s.until/1000})
      }
      const bearer=/^Bearer ([A-Za-z0-9_-]{43})$/.exec(req.headers.authorization||'')?.[1]
      if (!bearer) return reply(401)
      const key=digest(bearer),s=sessions.get(key)
      if (!s || key===s.invite) return reply(401)
      const read=value=>{
        const etag='"'+s.seq+'"'
        res.setHeader('ETag',etag)
        if (req.headers['if-none-match']===etag) return reply(304)
        return value ? reply(200,value) : reply(204)
      }
      if (key===s.owner && route==='POST /v1/invites') {
        const {scope,permissions,tools,exchangeBy,expires}=input
        const same=(a,b)=>Array.isArray(a)&&a.length===b.length&&b.every(x=>a.includes(x))
        const allowed=s.scope==='write'?['read','preview','execute','result']:['read','result']
        if(s.invite || !scope || Object.keys(scope).length!==4 ||
           !['owner','product','room','agent'].every(k=>typeof scope[k]==='string'&&scope[k].toLowerCase()===s[k+'ID']) ||
           !same(permissions,allowed) || !same(tools,s.actions) ||
           !Number.isSafeInteger(exchangeBy)|| !Number.isSafeInteger(expires) ||
           exchangeBy*1000<=now() || exchangeBy>expires || expires*1000>s.until) return reply(403)
        const code=secret()
        s.permissions=allowed
        s.exchangeBy=exchangeBy*1000
        s.until=expires*1000
        s.invite=digest(code)
        sessions.set(s.invite,s)
        return reply(201,{code,handle:randomUUID()})
      }
      if (req.method==='GET' && /^\/(v1\/)?events\?/.test(req.url)) {
        const cursor=Number(new URL(req.url,'https://localhost').searchParams.get('after_seq'))
        if (!Number.isSafeInteger(cursor) || cursor<0 || cursor>s.seq) return reply(409)
        const events=s.events.slice(cursor,cursor+50),next=cursor+events.length
        return read({events,next_cursor:next,last_seq:s.seq,has_more:next<s.seq})
      }
      if (key===s.owner) {
        if (route==='DELETE /session') { drop(s);return reply(204) }
        if (route==='GET /command') return read(s.pending)
        if (route==='POST /result') {
          if (!s.pending || s.pending.id!==input.id ||
              !['dispatched','declined','blocked','applied','no_selection','too_short','unsupported_clip','trim_unavailable','stale'].includes(input.status)) return reply(409)
          const {value: discarded, ...receipt}=s.pending
          s.history.push({...receipt,status:input.status,at:now(),seq:++s.seq})
          s.events.push({seq:s.seq,entity:'result',at:now()})
          if (input.status==='applied' && s.pending.action==='shorten_selected_clip_2s')
            s.selection={...s.selection,end:s.selection.proposedEnd,canTrim:0}
          delete s.pending
          return reply(204)
        }
      } else if (key===s.assistant) {
        const state=()=>({product,agentID:s.agentID,agent:s.agent,scope:s.scope,actions:s.actions,
          panels:panelOperations(s.actions),formats:Object.fromEntries(s.actions.filter(formatFor).map(a=>[a,formatFor(a)])),
          selection:s.selection,seq:s.seq,history:s.history,pending:s.pending})
        const enqueue=(args,fromChoice=false)=>{
          if (s.scope!=='write') return [403]
          if (!args || !s.actions.includes(args.action)) return [400]
          args=resolvePanel(args)
          if(!args) return [400]
          if(!s.actions.includes(args.action)) return [403]
          if (typeof args.id!=='string' ||
              !/^[a-zA-Z0-9_-]{1,64}$/.test(args.id) || !validArguments(args)) return [400]
          const old=s.history.find(c=>c.id===args.id) ?? (args.id===s.pending?.id ? s.pending : null)
          const fingerprint=digest(JSON.stringify([args.action,args.value]))
          if (old) return s.fingerprints.get(args.id)===fingerprint ? [200,old] : [409]
          if (s.pending || (!fromChoice && s.choices?.some(c=>c.command===args.id))) return [409]
          if (s.history.length>=200) return [429]
          s.fingerprints.set(args.id,fingerprint)
          s.pending={...args,id:args.id,agent:s.agent,action:args.action,status:'awaiting_approval',seq:++s.seq}
          s.events.push({seq:s.seq,entity:'command',at:now()})
          return [202,s.pending]
        }
        if(route==='GET /v1/capabilities') return reply(200,{tools:s.actions,permissions:s.permissions})
        if(route==='GET /v1/choices'||route.startsWith('GET /v1/choices?')){
          const offset=route==='GET /v1/choices'?0:route==='GET /v1/choices?offset=50'?50:null
          if(offset===null) return reply(400)
          if(s.scope!=='write') return reply(403)
          if(s.pending) return reply(200,[])
          if(s.choices?.[0]?.revision!==s.seq) {
            const target=randomUUID()
            s.choices=s.actions.filter(a=>!formatFor(a)).map(tool=>({conversation:s.roomID,command:randomUUID(),
              target,options:randomUUID(),revision:s.seq,tool}))
          }
          return reply(200,s.choices.slice(offset,offset+50))
        }
        if(route==='POST /v1/commands'||route.startsWith('GET /v1/commands/')){
          const post=req.method==='POST'
          if(post && s.scope!=='write') return reply(403)
          // Foundation re-encodes UUIDs with uppercase hexadecimal characters.
          if(post) for(const field of ['command','target','conversation','options']){
            if(typeof input[field]!=='string') return reply(400)
            input[field]=input[field].toLowerCase()
          }
          const id=post?input.command:req.url.split('/').at(-1).toLowerCase()
          const proposal=s.proposals?.get(id) ?? s.choices?.find(c=>c.command===id)
          if(!proposal) return reply(post?409:404)
          let record=s.history.find(c=>c.id===id) ?? (s.pending?.id===id?s.pending:null)
          if(post){
            if(Object.keys(input).length!==6 || Object.keys(proposal).some(k=>proposal[k]!==input[k])) return reply(409)
            if(!record){
              if(s.seq!==proposal.revision) return reply(409)
              const [code,item]=enqueue({id,action:proposal.tool},true)
              if(!item) return reply(code)
              s.proposals ??= new Map()
              s.proposals.set(id,proposal)
              record=item
            }
          }
          if(!record || !s.proposals?.has(id)) return reply(404)
          const phase=({awaiting_approval:'pending',declined:'rejected',applied:'completed',
            dispatched:'accepted'})[record.status] ?? 'failed'
          return reply(200,{proposal,phase,progress:phase==='completed'?100:0})
        }
        if (route==='GET /app' || route==='GET /read') return read(state())
        if (route==='POST /command') return reply(...enqueue(input))
        if (route==='POST /mcp') return mcp(s,input,reply,enqueue,state)
        if (req.url==='/mcp') return reply(405)
      }
      return reply(403)
    } catch { return reply(400) }
  })
  return server
}
if (process.argv[1] && import.meta.url===pathToFileURL(process.argv[1]).href)
  relay().listen(8787,'127.0.0.1')
