import test from 'node:test'
import assert from 'node:assert/strict'
import {appClient} from '../../../BOKKI BYOA/Adapters/client.ts'
import {fixtureDB} from '../../../BOKKI BYOA/Adapters/testingDB.ts'
import {issueBridge,handleBridge,revokeBridge} from '../../../BOKKI BYOA/Adapters/bridge.ts'
import {publish,advance} from '../../../BOKKI BYOA/Adapters/inbox.ts'
import {finalierAgent} from './agent-bridge.mjs'

test('two isolated FINALiER agents preview, wait for approval, reconnect and revoke',async()=>{
  const {app,db,sqlite}=fixtureDB()
  try {
    const {record,token}=await app('finalier')
    record.tools=JSON.stringify(['save_project','export_video'])
    sqlite.prepare('UPDATE hub_apps SET tools=? WHERE id=?').run(record.tools,record.id)
    const offers=JSON.parse(record.tools).map(tool=>({tool,command:crypto.randomUUID(),options:crypto.randomUUID(),
      target:crypto.randomUUID(),conversation:crypto.randomUUID(),revision:1}))
    const origin='https://hub.invalid'
    const transport=(url,init)=>{
      const req=new Request(url,init)
      if(new URL(url).pathname.startsWith('/v1/app/')){
        if(req.headers.get('authorization')!=='Bearer '+token) return new Response(null,{status:401})
        const path=new URL(url).pathname
        if(path==='/v1/app/bridges') return req.json().then(body=>issueBridge(db,record,body))
        if(path==='/v1/app/choices') return req.json().then(body=>publish(db,record,body))
        return new Response(null,{status:404})
      }
      return handleBridge(db,req,new URL(url).pathname,async()=>new Uint8Array(await req.arrayBuffer()))
    }
    const owner=appClient(origin,{origin,token,expires:record.expires},transport)
    const clients=[]
    for(const [index,alias] of ['pickle','keyring'].entries()){
      const grant=await owner.issueBridge('rest',JSON.parse(record.tools),300)
      assert.throws(()=>finalierAgent({alias,origin:'https://other.invalid',grant,transport}),/untrusted_context/)
      await owner.publishFor(grant.id,[offers[index]])
      const client=()=>finalierAgent({alias,origin,grant,transport})
      const choices=await client().choices()
      if(index===1){
        assert.deepEqual(await clients[0].client().choices(),clients[0].choices)
        await assert.rejects(client().preview(clients[0].choices[0]),/409/)
        await assert.rejects(clients[0].client().preview(choices[0]),/409/)
      }
      assert.equal(choices.length,1)
      assert.equal(choices[0].action,offers[index].tool)
      await assert.rejects(client().preview({...choices[0],text:'private'}))
      const result=await client().preview(index===0?choices[0]:
        'BOKKI/1 finalier '+choices[0].action+' '+choices[0].choice)
      assert.equal(result.phase,'accepted')
      const step=(phase,extra={})=>advance(db,record,{proposal:offers[index],phase,progress:0,...extra})
      assert.equal((await step('running')).status,409)
      assert.equal((await step('pending')).status,200)
      if(index===0){
        assert.equal((await step('running')).status,200)
        assert.equal((await step('completed',{result:crypto.randomUUID(),progress:100})).status,200)
      }else assert.equal((await step('rejected')).status,200)
      assert.equal((await client().status(result.command)).phase,index===0?'completed':'rejected')
      clients.push({client,grant,result,choices})
    }
    for(const [i,{client,grant}] of clients.entries()){
      await assert.rejects(client().status(clients[1-i].result.command),/404/)
      await revokeBridge(db,record,grant.id)
      await assert.rejects(client().choices(),/401/)
    }
  }finally{sqlite.close()}
})
