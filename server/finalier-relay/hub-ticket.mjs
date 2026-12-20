// Mount only on the authenticated FINALiER product service. No anonymous relay fallback.
import {createTicketIssuer} from '../../../BOKKI BYOA/Adapters/ticketIssuer.ts'
import catalog from './hub-tools.json' with {type:'json'}

const headers={'Cache-Control':'no-store','Referrer-Policy':'no-referrer'}
const deny=status=>new Response(null,{status,headers})
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
export function productTicketEndpoint({authenticateInstallation,hubOrigin,issuer,signingKey,publicKey}={}){
  let service
  return async request=>{
    if(request.method!=='POST') return deny(405)
    const url=new URL(request.url)
    if(url.pathname!=='/v1/finalier/agent-ticket' || url.search || request.body ||
       request.headers.has('origin') || request.headers.has('cookie')) return deny(400)
    if(typeof authenticateInstallation!=='function' || !issuer || !signingKey || !publicKey ||
       !/^https:\/\/[a-z0-9.-]+$/.test(hubOrigin) || new URL(hubOrigin).origin!==hubOrigin) return deny(503)
    if(!/^Bearer \S+$/.test(request.headers.get('authorization')??'')) return deny(401)
    try{
      const principal=await authenticateInstallation(request)
      if(!principal) return deny(401)
      const {owner,device,product,installationVerified,byoaEnabled}=principal
      if(product!=='finalier'||installationVerified!==true||byoaEnabled!==true||
        !uuid.test(owner)||!uuid.test(device)) return deny(403)
      service ??= createTicketIssuer({origin:hubOrigin,issuer,product:'finalier',tools:catalog},
        {privateKey:signingKey,publicKey},async grant=>grant)
      const tools=principal.tools
      const ticket=await (await service).issue({owner,device,tools})
      if(!ticket) return deny(403)
      return Response.json({ticket,account:owner,product:'finalier',tools:catalog.filter(t=>tools.includes(t))},{headers})
    }catch{return deny(503)}
  }
}

import {jwtVerify} from 'jose'
// The product login service must return only active sessions and recheck device
// ownership and consent on each lookup. It owns the access-token verification key.
export function installationAuthenticator({issuer,publicKey,lookup}){
  if(!issuer || !publicKey || typeof lookup!=='function') throw new Error('missing_session_provider')
  return async request=>{
    const token=request.headers.get('authorization')?.match(/^Bearer ([^ ]{1,8192})$/)?.[1]
    if(!token) return null
    let claims
    try{
      claims=(await jwtVerify(token,publicKey,{issuer,audience:'finalier',typ:'at+jwt',
        algorithms:['ES256'],requiredClaims:['sub','jti','device','exp','iat'],maxTokenAge:'15m'})).payload
    }catch{return null}
    if(![claims.sub,claims.jti,claims.device].every(v=>typeof v==='string'&&uuid.test(v))) return null
    const active=await lookup(claims.jti)
    return active && active.owner===claims.sub && active.device===claims.device ? active : null
  }
}
