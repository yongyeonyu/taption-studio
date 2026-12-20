// One bounded argument per request. No paths, generated scripts or media blobs.
const integer=(min,max)=>s=>Number.isSafeInteger(Number(s)) && String(Number(s))===s && +s>=min && +s<=max
const text=s=>s.trim().length>0
const oneOf=(...options)=>s=>options.includes(s)
const point=s=>s.split(',').length===2 && s.split(',').every(n=>/^\d+(\.\d+)?$/.test(n) && +n<=100)
const dimensions=(s,sep,min,max)=>{
  const parts=s.split(sep)
  return parts.length===2 && parts.every(integer(min,max)) && +parts[0]*+parts[1]<=33554432
}
const formats={
  search_subtitle:['text',text],edit_subtitle:['text',text],decor_text:['text',text],decor_bubble:['text',text],
  seek_frame:['frame 0..2147483647',integer(0,2147483647)],jump_chapter:['1..100000',integer(1,100000)],
  translation_target:['language tag or remove:tag',s=>/^(remove:)?[a-z]{2,3}(-[A-Za-z]{2,4})?$/.test(s)],
  font_size:['8..200',integer(8,200)],decor_scale:['5..800%',integer(5,800)],
  decor_rotate:['-360..360 degrees',integer(-360,360)],handwriting_speed:['25..400%',integer(25,400)],
  canvas_ratio:['source|W:H|fit|fill|stretch|actual',s=>oneOf('source','fit','fill','stretch','actual')(s)||dimensions(s,':',1,100)],
  canvas_resolution:['source|480|720|1080|1440|2160|WxH',s=>oneOf('source','480','720','1080','1440','2160')(s)||dimensions(s,'x',16,8192)],
  decor_shape:['star|heart|triangle|arrow|line|sparkle',oneOf('star','heart','triangle','arrow','line','sparkle')],
  decor_move:['x,y percent',point],
  handwriting:['2..128 x,y percent pairs separated by semicolons',s=>{
    const pts=s.split(';')
    return pts.length>=2 && pts.length<=128 && pts.every(point)
  }]
}
export const formatFor=action=>Object.hasOwn(formats,action)?formats[action][0]:undefined
export function validArguments(args){
  if(!formatFor(args.action)) return Object.keys(args).length===2 && args.value===undefined
  const s=args.value
  return Object.keys(args).length===3 && typeof s==='string' && Buffer.byteLength(s)<=1024 &&
    !/[\x00-\x09\x0b-\x1f\x7f-\x9f\p{Bidi_Control}]/u.test(s) && formats[args.action][1](s)
}

// Panel-only calls remain compatible. Operations additionally require the concrete tool.
const panels={
  open_search:{find:'search_subtitle',replace_selected:'edit_subtitle'},
  open_chapters:{add:'add_chapter',jump:'jump_chapter',copy:'copy_chapters'},
  open_auto_caption:{start:'start_captions',stop:'stop_captions'},
  open_voice_activity:{detect:'detect_speech'},
  open_cut_analysis:{analyze:'analyze_cuts'},
  open_speakers:{identify:'identify_speakers'},
  open_translation:{start:'start_translation',cancel:'cancel_translation',add:'translation_target',srt:'export_translation'},
  open_subtitle_style:{size:'font_size',bold:'toggle_bold',restore:'restore_style',typing:'subtitle_typing'},
  open_avatar_packs:{import:'avatar_import'},
  open_media_manager:{copy:'media_copy'},
  open_review_package:{captions:'review_captions',import:'review_import'},
  open_help:{tour:'help_tour'},
  open_export:{video:'export_video',mov:'export_mov',cut:'export_cut',srt:'export_srt',vtt:'export_vtt',
    text:'export_text',markdown:'export_markdown',qc_csv:'export_qc_csv',qc_text:'export_qc_text'}
}
export function panelOperations(actions){
  const allowed = new Set(actions)
  return Object.fromEntries(Object.entries(panels).filter(([panel])=>allowed.has(panel))
    .map(([panel,options])=>[panel,Object.fromEntries(Object.entries(options).filter(([,action])=>allowed.has(action)))]))
}
export function resolvePanel(args){
  if (!Object.hasOwn(panels,args.action) || args.value===undefined) return args
  if(typeof args.value!=='string'||Object.keys(args).length!==3) return null
  const [op,...rest]=args.value.split(' ')
  const operations=panels[args.action]
  if(!Object.hasOwn(operations,op)) return null
  return {id:args.id,action:operations[op],...(rest.length?{value:rest.join(' ')}:{})}
}
