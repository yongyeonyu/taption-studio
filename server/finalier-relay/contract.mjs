import {relay} from './relay.mjs'
import {spawn} from 'node:child_process'
import {once} from 'node:events'
const server=relay()
await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve))
try {
  const child=spawn(process.argv[2],[String(server.address().port)],{stdio:'inherit'})
  const [code]=await once(child,'exit')
  process.exitCode=code??1
} finally {
  server.close()
}
