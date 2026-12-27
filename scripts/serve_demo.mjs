// Local preview for the isolated demo build. Serve regular build files only.
import {createServer} from 'node:http';
import {readFileSync, realpathSync, createReadStream, statSync} from 'node:fs';
import {resolve, sep, extname} from 'node:path';
const root=realpathSync('build/web');
const js=readFileSync(resolve(root,'main.dart.js'),'utf8');
if(js.includes('supabase.co') || !js.includes('demo_player')) throw Error('Verify DEMO_MODE and endpoint before serving');
const types={'.wasm':'application/wasm','.js':'text/javascript','.json':'application/json','.ttf':'font/ttf','.html':'text/html','.css':'text/css','.png':'image/png','.svg':'image/svg+xml'};
createServer((req,res)=>{
 try {
   if(!['GET','HEAD'].includes(req.method)) throw Error();
   const path=decodeURIComponent(new URL(req.url,'http://localhost').pathname);
   const name=path==='/'?'index.html':path.slice(1);
   if(name.split(/[\\/]/).some(x=>x.startsWith('.')||x.includes(':'))) throw Error();
   const file=realpathSync(resolve(root,name));
   if(!file.startsWith(root+sep)||!statSync(file).isFile())throw Error();
   res.writeHead(200,{'Content-Type':types[extname(file)]??'application/octet-stream','Cache-Control':'no-cache','Content-Security-Policy':"connect-src 'self' https://fonts.gstatic.com https://fonts.googleapis.com; object-src 'none'"});
   if(req.method==='HEAD')return res.end();
   createReadStream(file).on('error',()=>res.destroy()).pipe(res);
 }catch{res.writeHead(404);res.end();}
}).listen(8095,'0.0.0.0');
