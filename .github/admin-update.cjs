const {readFileSync}=require('node:fs'), {createHash}=require('node:crypto');
const sha = b=>createHash('sha1').update(b).digest('hex');
const project=process.env.VERCEL_PROJECT_ID;
async function api(path,data){
 const u=new URL('https://api.vercel.com/'+path);
 u.searchParams.set('teamId',process.env.VERCEL_ORG_ID);
 const r=await fetch(u,{method:data?'POST':'GET',headers:{Authorization:'Bearer '+process.env.VERCEL_TOKEN,'Content-Type':'application/json'},body:data?JSON.stringify(data):undefined});
 const j=await r.json();
 if(!r.ok)throw Error(path.split('/')[0]+' '+r.status+' '+j.error?.code+' '+j.error?.message?.slice(0,180));
 return j;
}
const assert=require('node:assert/strict');
const live=()=>api('v13/deployments/www.expencircle.com');
async function files(id){
 const list=await api('v6/deployments/'+id+'/files');
 const result={};
 function add(items,prefix){
  for(const item of items){
   const file=prefix+item.name;
   if(item.type==='directory') add(item.children,file+'/');
   else {assert.equal(item.type,'file');assert.match(item.uid,/^[a-f0-9]{40}$/);result[file]=item.uid;}
  }
 }
 add(list,'');
 const anchor=Object.keys(result).find(f=>f.endsWith('/console/app.js'));
 console.log('Source layout',Object.keys(result).slice(0,3),anchor);
 if(!anchor)return result;
 const prefix=anchor.slice(0,-'console/app.js'.length);
 assert.ok(Object.keys(result).every(f=>f.startsWith(prefix)));
 return Object.fromEntries(Object.entries(result).map(([f,h])=>[f.slice(prefix.length),h]));
}
(async()=>{
 const old=await live();
 assert.equal(old.projectId,project);assert.equal(old.readyState,'READY');
 const tree=await files(old.id);
 console.log('Source files',Object.keys(tree).length, Object.keys(tree).filter(f=>!f.includes('/')).slice(0,12));
 assert.equal(tree['console/app.js'],'0d34ad8f648a0d931b867d7d2f004e5ea3621e88');
 assert.ok(tree['app/main.dart.js'] && tree['discover/index.html'] && tree['console/index.html']);
 const config=readFileSync('vercel.json');
 assert.equal(tree['vercel.json'],sha(config));
 const js=readFileSync('web/console/app.js');
 const paths=Object.entries(tree).map(([file,hash])=>file==='console/app.js'?{file,data:js.toString('base64'),encoding:'base64'}:{file,sha:hash});
 const proj=await api('v9/projects/'+project);
 console.log('static settings',proj.framework,!!proj.buildCommand,!!proj.installCommand,proj.outputDirectory);
 assert.ok(!proj.framework&&!proj.buildCommand&&!proj.installCommand&&!proj.rootDirectory);
 const preview={id:'dpl_2RASQ6LbyrLEt7JXDqvobBSFZjED'};
 console.log('Staged admin change',preview.id);
 let staged;
 for(let i=0;i<55;i++){
  await new Promise(resolve=>setTimeout(resolve,2000));
  staged=await api('v13/deployments/'+preview.id);
  if(staged.readyState==='READY')break;
  if(['ERROR','CANCELED'].includes(staged.readyState))throw Error(staged.errorMessage||staged.readyState);
 }
 assert.equal(staged.readyState,'READY');
 tree['console/app.js']=sha(js);
 const actual=await files(staged.id);
 assert.equal(Object.keys(actual).length,Object.keys(tree).length);
 for(const [f,h] of Object.entries(tree))assert.equal(actual[f],h,f);
 console.log('Staged file comparison passed, only console/app.js changed');
 assert.equal((await live()).id,old.id);
 const prod=await api('v13/deployments',{name:proj.name,project,target:'production',files:paths,meta:{change:'Admin update messages only'}});
 console.log('Production deployment',prod.id);
 console.log('Promotion requested');
})().catch(e=>{console.error(e.message.slice(0,450));process.exitCode=1});

