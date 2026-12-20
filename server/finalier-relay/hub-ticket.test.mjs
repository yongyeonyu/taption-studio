import test from 'node:test'
import assert from 'node:assert/strict'
import {exportSPKI,generateKeyPair,jwtVerify} from 'jose'
import {fixtureDB} from '../../../BOKKI BYOA/Adapters/testingDB.ts'
import {connect} from '../../../BOKKI BYOA/Adapters/appIdentity.ts'
import {publish,inbox,linkedProducts,advance} from '../../../BOKKI BYOA/Adapters/inbox.ts'
import {productTicketEndpoint} from './hub-ticket.mjs'
import catalog from './hub-tools.json' with {type:'json'}

const hubOrigin='https://hub.invalid', issuer='https://login.invalid'
const path=issuer+'/v1/finalier/agent-ticket'
const request=(options={})=>new Request(path,{method:'POST',headers:{authorization:'Bearer synthetic'},...options})
const principal={tools:catalog,owner:crypto.randomUUID(),device:crypto.randomUUID(),product:'finalier',installationVerified:true,byoaEnabled:true}
const {privateKey:signingKey,publicKey}=await generateKeyPair('ES256')
const endpoint=subject=>productTicketEndpoint({hubOrigin,issuer,signingKey,publicKey,authenticateInstallation:async()=>subject})
test('no unverified identity, browser input, body or client-chosen scope',async()=>{
  assert.equal((await productTicketEndpoint()(request())).status,503)
  assert.equal((await endpoint(null)(request())).status,401)
  for(const change of [{byoaEnabled:false},{installationVerified:false},{product:'plan'},{owner:'x'}]){
    assert.equal((await endpoint({...principal,...change})(request())).status,403)
  }
  const send=endpoint(principal)
  assert.equal((await send(request({method:'GET'}))).status,405)
  assert.equal((await send(request({body:'{"tools":["admin"]}'}))).status,400)
  assert.equal((await send(request({headers:{origin:issuer}}))).status,400)
  assert.equal((await send(request({headers:{}}))).status,401)
})
for(const alias of ['pickle','keyring']) test(alias+' local signed ticket and hub job lifecycle', async()=>{
  const {sqlite,db}=fixtureDB()
  try{
    const res=await endpoint(principal)(request())
    assert.equal(res.status,200)
    assert.equal(res.headers.get('cache-control'),'no-store')
    const {ticket,account}=await res.json()
    assert.equal(account,principal.owner)
    const {payload}=await jwtVerify(ticket,publicKey,{issuer,audience:hubOrigin+'/v1/app/connect',algorithms:['ES256']})
    assert.equal(payload.exp-payload.iat,90)
    assert.deepEqual(payload.purposes??[],[])
    assert.equal(payload.tools.length,100)
    assert.deepEqual(payload.tools,catalog)
    assert.equal((await connect(db,ticket,hubOrigin)).status,401)
    sqlite.prepare("INSERT INTO hub_issuers(issuer,product,public_key,expires) VALUES(?,?,?,unixepoch()+1200)").run(issuer,'finalier',await exportSPKI(publicKey))
    const grants=await Promise.all([connect(db,ticket,hubOrigin),connect(db,ticket,hubOrigin)])
    assert.deepEqual(grants.map(r=>r.status).sort(),[201,409])
    const app=sqlite.prepare('SELECT * FROM hub_apps').get()
    const get=(sub,jti)=>linkedProducts(db,{sub,jti},new Set(['finalier']),new Map([['finalier',app.id]]))
    assert.equal(await get(crypto.randomUUID(),alias),null)
    const [product]=await get(account,alias)
    const [other]=await get(account,'other')
    const proposals=catalog.map(tool=>({tool,revision:1,command:crypto.randomUUID(),options:crypto.randomUUID(),
      target:crypto.randomUUID(),conversation:crypto.randomUUID()}))
    assert.equal((await publish(db,app,proposals)).status,400)
    assert.equal((await publish(db,app,[{...proposals[0],tool:'admin'}])).status,403)
    for(let i=0;i<100;i+=50){
      const batch=proposals.slice(i,i+50)
      assert.equal((await publish(db,app,batch)).status,200)
      const listed=await product.choices()
      assert.equal(listed.length,50)
      for(const proposal of listed){
        const first=await product.submit(proposal)
        assert.equal(first.phase,'accepted')
        assert.equal(await other.status(proposal.command),null)
        const set=(phase,extra={})=>advance(db,app,{proposal,phase,progress:0,...extra})
        assert.equal((await set('running')).status,409)
        assert.equal((await set('pending')).status,200)
        if(proposal.tool==='shorten_selected_clip_2s'){
          assert.equal((await set('running')).status,200)
          assert.equal((await set('running')).status,409)
          assert.equal((await set('completed',{progress:100,result:crypto.randomUUID()})).status,200)
        }else assert.equal((await set('rejected')).status,200)
        assert.notEqual((await product.submit(proposal)).phase,'accepted')
      }
    }
    assert.deepEqual(await (await inbox(db,app)).json(),[])
  }finally{sqlite.close()}
})

test('revoked issuer and altered signed payload never create product sessions',async()=>{
  const {sqlite,db}=fixtureDB()
  try{
    const {ticket}=await (await endpoint(principal)(request())).json()
    const segments=ticket.split('.')
    const claims=JSON.parse(Buffer.from(segments[1],'base64url').toString())
    segments[1]=Buffer.from(JSON.stringify({...claims,tools:['admin']})).toString('base64url')
    sqlite.prepare("INSERT INTO hub_issuers(issuer,product,public_key,expires) VALUES(?,?,?,unixepoch()+1200)").run(issuer,'finalier',await exportSPKI(publicKey))
    assert.equal((await connect(db,segments.join('.'),hubOrigin)).status,401)
    sqlite.prepare("UPDATE hub_issuers SET revoked=1").run()
    assert.equal((await connect(db,ticket,hubOrigin)).status,401)
    assert.equal(sqlite.prepare('SELECT count(*) AS n FROM hub_apps').get().n,0)
  }finally{sqlite.close()}
})

test('server session binds active device, account and least privilege',async()=>{
  const {installationAuthenticator}=await import('./hub-ticket.mjs')
  const {SignJWT}=await import('jose')
  const session=crypto.randomUUID()
  const sign=(device,exp='1m')=>new SignJWT({device}).setIssuer(issuer).setAudience('finalier')
    .setSubject(principal.owner).setJti(session).setIssuedAt().setExpirationTime(exp)
    .setProtectedHeader({alg:'ES256',typ:'at+jwt'}).sign(signingKey)
  let active=true
  const auth=installationAuthenticator({issuer,publicKey,lookup:async id=>id===session&&active?
    {...principal,tools:[catalog[0],'admin']}:null})
  const send=productTicketEndpoint({issuer,hubOrigin,signingKey,publicKey,authenticateInstallation:auth})
  const run=token=>send(request({headers:{authorization:'Bearer '+token}}))
  const token=await sign(principal.device)
  const reply=await run(token)
  assert.equal(reply.status,200)
  assert.deepEqual((await jwtVerify((await reply.json()).ticket,publicKey)).payload.tools,[catalog[0]])
  assert.equal((await run(await sign(crypto.randomUUID()))).status,401)
  assert.equal((await run(await sign(principal.device,1))).status,401)
  active=false
  assert.equal((await run(token)).status,401)
})
