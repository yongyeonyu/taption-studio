// Stateless Streamable HTTP. Sessions are provisioned and revoked only by the editor.
export function mcp(s, request, reply, enqueue, state) {
  const {id,method,params} = request
  const error = (code,message) => reply(200,{jsonrpc:'2.0',id:id??null,error:{code,message}})
  const ok = result => reply(200,{jsonrpc:'2.0',id,result})
  if (request.jsonrpc !== '2.0' || typeof method !== 'string') return error(-32600,'Invalid request')
  if (id === undefined) return reply(202)
  if (method === 'initialize') return ok({protocolVersion:'2025-06-18',capabilities:{tools:{}},
    serverInfo:{name:'finalier-relay',version:'1.0.0'}})
  if (method === 'ping') return ok({})
  const empty = {type:'object',properties:{},additionalProperties:false}
  const tools = [
    {name:'preview_selected_clip',description:'Read numeric selection and proposed two-second end trim in project frames at session start.',inputSchema:empty},
    {name:'list_actions',description:'List available editor commands.',inputSchema:empty},
    {name:'get_command_results',description:'Get pending ID and last decision. Dispatch does not guarantee completion.',inputSchema:empty}
  ]
  if (s.scope === 'write') tools.push({name:'request_edit',description:'Ask for one editor decision. Use list_actions for formats. Panel value is an optional operation followed by a space and its argument if required.',
    inputSchema:{...empty,properties:{value:{type:'string',maxLength:1024},action:{type:'string',enum:s.actions},id:{type:'string',pattern:'^[a-zA-Z0-9_-]{1,64}$'}},required:['action','id']}})
  if (method === 'tools/list') return ok({tools})
  if (method !== 'tools/call') return error(-32601,'Method not found')
  if (!tools.some(t=>t.name===params?.name)) return error(-32602,'Unknown or unavailable tool')
  const content = (data,isError=false) => ok({isError,content:[{type:'text',text:JSON.stringify(data)}]})
  if (params.name === 'preview_selected_clip') return content(state().selection)
  if (params.name === 'list_actions') return content({actions:s.actions,scope:s.scope,formats:state().formats,panels:state().panels})
  if (params.name === 'get_command_results') return content(state())
  const [status,body] = enqueue(params.arguments)
  return content(body ?? {error:status},status>=400)
}
