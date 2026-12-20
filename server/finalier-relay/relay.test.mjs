import {relay} from './relay.mjs'
import test from 'node:test'
import assert from 'node:assert/strict'

async function issue(call, keys, tools, write, now) {
  const {owner,ownerID,productID,roomID,agentID,token}=keys
  const scope={owner:ownerID,product:productID,room:roomID,agent:agentID}
  const permissions=write?['read','preview','execute','result']:['read','result']
  const expires=Math.floor(now/1000)+599
  const body={scope,permissions,tools,exchangeBy:expires,expires}
  const send=payload=>call('POST','v1/invites',owner,payload)
  for(const invalid of [{scope:{...scope,agent:roomID}},{tools:['erase']},{permissions:['record']},{expires:expires+60}])
    assert.equal((await send({...body,...invalid})).status,403)
  const res=await send(body)
  assert.equal(res.status,201)
  assert.equal((await send(body)).status,403)
  assert.equal((await call('GET','app',token)).status,403)
  assert.equal((await call('GET','events?after_seq=0',token)).status,200)
  const {code,handle}=await res.json()
  assert.equal(handle.length,36)
  assert.equal(code.length,43)
  return {owner,invite:code}
}

for (const agent of ['pickle','keyring']) test(agent,async t=>{
  let clock=0
  const server=relay(()=>clock)
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve))
  t.after(()=>server.close())
  const call=(method,path,key,body,headers={})=>fetch('http://127.0.0.1:'+server.address().port+'/'+path,
    {method,headers:{...(key?{Authorization:'Bearer '+key}:{}),...headers},body:JSON.stringify(body)})
  const create=async(scope='write')=>{
    const actions=['play_pause','undo']
    const keys=await (await call('POST','session',null,{agent,scope,actions})).json()
    return issue(call,keys,actions,scope==='write',clock)
  }
  const exchange=code=>call('POST','v1/exchange',null,{code})
  const {owner,invite}=await create()
  const guide=await (await call('GET','v1/invite/'+invite)).json()
  assert.equal(guide.key,undefined)
  assert.equal((await call('GET','app',invite)).status,401)
  const replies=await Promise.all([exchange(invite),exchange(invite)])
  assert.deepEqual(replies.map(r=>r.status).sort(),[200,410])
  const {token:key,expires}=await replies.find(r=>r.ok).json()
  assert.equal((await call('GET','command',key)).status,403)
  assert.equal((await call('POST','command',key,{action:'erase',id:'invalid'})).status,400)
  const rpc=async(k,method,params)=>(await call('POST','mcp',k,{jsonrpc:'2.0',id:1,method,params})).json()
  const read=await (await exchange((await create('read')).invite)).json()
  assert.equal(expires,599)
  assert.notEqual(key,read.token)
  assert.equal((await call('GET','v1/choices',read.token)).status,403)
  const info=await (await call('GET','v1/capabilities',key)).json()
  assert.deepEqual(info.tools,['play_pause','undo'])
  assert.equal((await (await call('GET','app',key)).json()).agent,agent)
  const args={name:'request_edit',arguments:{id:'first',action:'play_pause'}}
  assert.equal((await rpc(read.token,'tools/list')).result.tools.length,3)
  assert.equal((await rpc(read.token,'tools/call',args)).error.code,-32602)
  assert.equal((await call('POST','command',read.token,args.arguments)).status,403)
  assert.equal((await rpc(key,'initialize')).result.serverInfo.name,'finalier-relay')
  assert.equal((await rpc(key,'tools/list')).result.tools.length,4)
  const cmd=JSON.parse((await rpc(key,'tools/call',args)).result.content[0].text)
  assert.equal(cmd.agent,agent)
  assert.equal(cmd.status,'awaiting_approval')
  assert.equal((await call('POST','command',key,args.arguments)).status,200)
  assert.equal((await call('POST','command',key,{action:'undo',id:'first'})).status,409)
  assert.equal((await call('GET','command',(await create()).owner)).status,204)
  assert.deepEqual(await (await call('GET','command',owner)).json(),cmd)
  const page=await (await call('GET','events?after_seq=0',key)).json()
  assert.deepEqual(page,{events:[{seq:1,entity:'command',at:0}],next_cursor:1,last_seq:1,has_more:false})
  assert.equal((await call('GET','events?after_seq=20',key)).status,409)
  const etag=(await call('GET','app',key)).headers.get('etag')
  const refresh=()=>call('GET','app',key,undefined,{'If-None-Match':etag})
  assert.equal((await refresh()).status,304)
  const result={id:cmd.id,status:'dispatched'}
  assert.equal((await call('POST','result',key,result)).status,403)
  assert.equal((await call('POST','result',owner,result)).status,204)
  assert.equal((await call('POST','result',owner,result)).status,409)
  assert.equal((await call('POST','command',key,args.arguments)).status,200)
  assert.equal((await call('GET','command',owner)).status,204)
  assert.deepEqual((await (await refresh()).json()).history,[{...cmd,...result,at:clock,seq:2}])
  assert.equal((await call('DELETE','session',owner)).status,204)
  assert.equal((await call('GET','app',key)).status,401)
  const fresh=await create()
  clock+=600001
  assert.equal((await exchange(fresh.invite)).status,410)
  assert.equal((await call('GET','app',read.token)).status,401)
})

test('preview and decision history retain frame-only state and never trust the sender',async t=>{
  const server=relay()
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve))
  t.after(()=>server.close())
  const call=(method,path,key,body)=>fetch('http://127.0.0.1:'+server.address().port+'/'+path,
    {method,headers:{Authorization:'Bearer '+key},body:JSON.stringify(body)})
  const action='shorten_selected_clip_2s'
  const selection={selected:1,start:0,end:90,proposedEnd:30,fpsMilli:30000,canTrim:1}
  const options={scope:'write',agent:'pickle',actions:[action],selection}
  const setup=()=>call('POST','session','',options)
  const {owner,invite}=await issue(call,await (await setup()).json(),[action],true,Date.now())
  const {token:key}=await (await call('POST','v1/exchange','',{code:invite})).json()
  const [choice]=await (await call('GET','v1/choices',key)).json()
  const submit=p=>call('POST','v1/commands',key,p)
  assert.equal((await submit({...choice,revision:1})).status,409)
  const swiftChoice={...choice}
  for(const k of ['command','options','target','conversation']) swiftChoice[k]=choice[k].toUpperCase()
  assert.equal((await (await submit(swiftChoice)).json()).phase,'pending')
  assert.equal((await call('POST','result',owner,{id:choice.command,status:'declined'})).status,204)
  assert.equal((await (await submit(choice)).json()).phase,'rejected')
  assert.equal((await (await call('GET','v1/commands/'+choice.command,key)).json()).phase,'rejected')
  const preview=async()=>JSON.parse((await (await call('POST','mcp',key,{jsonrpc:'2.0',id:42,
    method:'tools/call',params:{name:'preview_selected_clip'}})).json()).result.content[0].text)
  assert.deepEqual(await preview(),selection)
  assert.equal((await call('POST','command',key,{id:'a',action,sender:'keyring'})).status,400)
  for(const status of ['declined','stale','no_selection','too_short','blocked','applied']){
    const request={id:status,action}
    assert.equal((await call('POST','command',key,request)).status,202)
    assert.deepEqual(await preview(),selection)
    assert.equal((await call('POST','result',owner,{id:status,status})).status,204)
    assert.equal((await call('POST','command',key,request)).status,200)
    assert.equal((await call('GET','command',owner)).status,204)
  }
  assert.equal((await preview()).end,30)
  const page=await (await call('GET','events?after_seq=4',key)).json()
  assert.deepEqual(page.events.map(e=>e.seq),[5,6,7,8,9,10,11,12,13,14])
  const leaked=await call('POST','session','',{...options,selection:{...selection,path:'example'}})
  assert.equal(leaked.status,400)
})

const editorActions = [
  'play_pause','step_frame_previous','step_frame_next','move_subtitle_start','move_subtitle_end',
  'slice_subtitle','merge_previous','merge_next','delete_subtitle','adjust_start_pull',
  'adjust_start_push','adjust_end_pull','adjust_end_push','toggle_marker','jump_previous_marker',
  'jump_next_marker','split_clip','trim_clip_leading','trim_clip_trailing','move_clip_previous',
  'move_clip_next','undo','redo','shorten_selected_clip_2s','open_export','open_search',
  'open_chapters','open_auto_caption','open_voice_activity','open_cut_analysis','open_speakers',
  'open_translation','open_subtitle_style','open_avatar_packs','open_media_manager',
  'open_review_package','open_help'
]
for(const agent of ['pickle','keyring']) test(agent+' 37 proposals require independent editor decisions',async t=>{
  const server=relay()
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve))
  t.after(()=>server.close())
  const call=(method,path,key,body)=>fetch('http://127.0.0.1:'+server.address().port+'/'+path,
    {method,headers:key?{Authorization:'Bearer '+key}:{},body:JSON.stringify(body)})
  const keys=await (await call('POST','session',null,{agent,scope:'write',actions:editorActions})).json()
  const {invite,owner}=await issue(call,keys,editorActions,true,Date.now())
  const {token}=await (await call('POST','v1/exchange',null,{code:invite})).json()
  const send=p=>call('POST','v1/commands',token,p)
  for(const action of editorActions){
    const choices=await (await call('GET','v1/choices',token)).json()
    const proposal=choices.find(c=>c.tool===action)
    assert.equal((await (await send(proposal)).json()).phase,'pending')
    assert.equal((await send(choices.find(c=>c!==proposal))).status,409)
    const pending=await (await call('GET','command',owner)).json()
    assert.equal(pending.action,action)
    assert.equal(pending.id,proposal.command)
    assert.equal((await call('POST','result',owner,{id:pending.id,status:'declined'})).status,204)
    assert.equal((await (await send(proposal)).json()).phase,'rejected')
    assert.equal((await call('GET','command',owner)).status,204)
  }
  assert.equal((await call('DELETE','session',owner)).status,204)
  assert.equal((await call('GET','events?after_seq=0',keys.token)).status,401)
})

const extraActions=['search_subtitle', 'edit_subtitle', 'seek_frame', 'add_chapter', 'jump_chapter', 'copy_chapters', 'start_captions', 'stop_captions', 'detect_speech', 'analyze_cuts', 'identify_speakers', 'start_translation', 'cancel_translation', 'translation_target', 'export_translation', 'font_size', 'toggle_bold', 'restore_style', 'avatar_import', 'media_copy', 'review_import', 'review_captions', 'help_tour', 'export_video', 'export_mov', 'export_cut', 'export_srt', 'export_vtt', 'export_text', 'export_markdown', 'export_qc_csv', 'export_qc_text', 'save_project', 'open_files', 'open_video', 'open_project', 'export_project', 'fcpxml_ipad', 'fcpxml_mac', 'fcpxml_no_video', 'export_luma', 'voice_input', 'pencil_mode', 'tab_timing', 'erase_target', 'slice_target', 'canvas_ratio', 'canvas_resolution', 'canvas_all', 'canvas_restore', 'decor_text', 'decor_bubble', 'decor_shape', 'decor_move', 'decor_scale', 'decor_rotate', 'decor_duplicate', 'decor_delete', 'decor_caption', 'handwriting', 'handwriting_speed', 'subtitle_typing', 'check_subtitles']
const samples = {
  search_subtitle:'두 번째',edit_subtitle:'한국어 자막',seek_frame:'30',jump_chapter:'2',
  translation_target:'en',font_size:'40',canvas_ratio:'16:9',canvas_resolution:'1080',
  decor_text:'안녕하세요',decor_bubble:'말풍선',decor_shape:'star',decor_move:'37.5,80',
  decor_scale:'150',decor_rotate:'-45',handwriting:'1,5;20,30;75,90',handwriting_speed:'125'
}
for(const agent of ['pickle','keyring']) test(agent+' full catalog, argument binding, approval and retry',async t=>{
  const server=relay()
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve))
  t.after(()=>server.close())
  const call=(method,path,key,body)=>fetch('http://127.0.0.1:'+server.address().port+'/'+path,
    {method,headers:key?{Authorization:'Bearer '+key}:{},body:JSON.stringify(body)})
  const actions=[...extraActions,...editorActions]
  assert.equal(new Set(actions).size,100)
  const session=await call('POST','session',null,{agent,scope:'write',actions})
  assert.equal(session.status,201)
  const {invite,owner}=await issue(call,await session.json(),actions,true,Date.now())
  const {token}=await (await call('POST','v1/exchange',null,{code:invite})).json()
  const send=body=>call('POST','command',token,body)
  for(const [action,value] of [['decor_move','1,101'],['decor_rotate','NaN'],['decor_shape','url'],['handwriting','1,2'],['edit_subtitle',' '],['edit_subtitle','x'.repeat(1025)],['edit_subtitle','a\u202eb'],['save_project','yes'],['seek_frame','-1'],['canvas_ratio','bad']]){
    assert.equal((await send({action,value,id:'bad'})).status,400)
  }
  const options=await (await call('GET','v1/choices',token)).json()
  assert.ok(options.length<=50 && !options.some(p=>p.tool in samples))
  const more=await (await call('GET','v1/choices?offset=50',token)).json()
  assert.equal(more.length,34)
  assert.deepEqual([...options,...more].map(p=>p.tool),actions.filter(a=>!(a in samples)))
  assert.equal((await call('GET','v1/choices?offset=-1',token)).status,400)
  for(const [index,action] of actions.entries()){
    const request={id:'job'+index,action,value:samples[action]}
    const rpc=await (await call('POST','mcp',token,{jsonrpc:'2.0',id:index,method:'tools/call',
      params:{name:'request_edit',arguments:request}})).json()
    assert.equal(rpc.result.isError,false,action)
    const pending=await (await call('GET','command',owner)).json()
    assert.equal(pending.status,'awaiting_approval')
    assert.equal(pending.value,request.value)
    assert.equal(pending.agent,agent)
    if(action==='edit_subtitle') assert.equal((await send({...request,value:'교체'})).status,409)
    assert.equal((await call('POST','result',token,{id:pending.id,status:'applied'})).status,403)
    assert.equal((await call('POST','result',owner,{id:pending.id,status:'dispatched'})).status,204)
    assert.equal((await send(request)).status,200)
    assert.equal((await call('GET','command',owner)).status,204)
  }
  const state=await (await call('GET','app',token)).json()
  assert.equal(state.history.length,100)
  assert.equal(JSON.stringify(state).includes('한국어 자막'),false)
})

test('all thirteen panels have an explicit operation and cannot broaden their grant',async t=>{
  const server=relay()
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve))
  t.after(()=>server.close())
  const call=(method,path,key,body)=>fetch('http://127.0.0.1:'+server.address().port+'/'+path,
    {method,headers:key?{Authorization:'Bearer '+key}:{},body:JSON.stringify(body)})
  const begin=async actions=>{
    const session=await (await call('POST','session',null,{agent:'pickle',scope:'write',actions})).json()
    const {invite,owner}=await issue(call,session,actions,true,Date.now())
    const {token}=await (await call('POST','v1/exchange',null,{code:invite})).json()
    return {owner,token}
  }
  const {owner,token}=await begin([...extraActions,...editorActions])
  const pairs={
    open_search:['find 첫 장면','search_subtitle','첫 장면'], open_chapters:['add','add_chapter'],
    open_auto_caption:['start','start_captions'],open_voice_activity:['detect','detect_speech'],
    open_cut_analysis:['analyze','analyze_cuts'],open_speakers:['identify','identify_speakers'],
    open_translation:['start','start_translation'],open_subtitle_style:['size 34','font_size','34'],
    open_avatar_packs:['import','avatar_import'],open_media_manager:['copy','media_copy'],
    open_review_package:['captions','review_captions'],open_help:['tour','help_tour'],
    open_export:['video','export_video']
  }
  assert.equal(Object.keys(pairs).length,13)
  for(const [action,[value,tool,arg]] of Object.entries(pairs)){
    const request={id:action,action,value}
    const sent=await call('POST','command',token,request)
    assert.equal(sent.status,202,action)
    const pending=await (await call('GET','command',owner)).json()
    assert.equal(pending.action,tool)
    assert.equal(pending.value,arg)
    assert.equal((await call('POST','result',owner,{id:action,status:'declined'})).status,204)
    assert.equal((await call('POST','command',token,request)).status,200)
  }
  const limited=await begin(['open_export'])
  const send=fields=>call('POST','command',limited.token,{action:'open_export',id:'x',...fields})
  assert.equal((await send({value:'video'})).status,403)
  assert.equal((await send({value:'unknown'})).status,400)
  assert.equal((await send({value:'video',sender:'pickle'})).status,400)
  assert.equal((await send({})).status,202)
})

test('custom canvas and translation operations stay bounded',async()=>{
  const {validArguments}=await import('./arguments.mjs')
  const ok=(action,value)=>validArguments({action,value,id:'local'})
  for(const [action,value] of [['canvas_ratio','5:4'],['canvas_ratio','fill'],['canvas_resolution','1280x828'],['translation_target','remove:ko']]) assert.ok(ok(action,value))
  for(const [action,value] of [['canvas_ratio','0:4'],['canvas_resolution','9000x1'],['translation_target','remove:*']]) assert.ok(!ok(action,value))
})
