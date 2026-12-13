// READ ONLY. Run through authorized access ON the actual existing host. No SSH,
// route, deployment, secrets, key contents, process cmdline/env, or provisioning.
// Supplying a PID is NOT proof of server identity; tie output to trusted host
// inventory and service PID/starttime outside this collector before acceptance.
import {readFile,lstat,realpath} from 'node:fs/promises';
import {isAbsolute} from 'node:path';
const [pid,...roots]=process.argv.slice(2);
if(!/^[1-9][0-9]*$/.test(pid??'')||roots.length<3||roots.some(p=>!isAbsolute(p))){
  process.stderr.write('usage: node witness-host-readonly-audit.mjs PID WITNESS_ROOT ANCHOR_ROOT KEY_ROOT [FORBIDDEN_ROOTS...]\n');
  process.exit(2);
}
const text=await readFile(`/proc/${pid}/status`,'utf8');
const allow=['Uid','Gid','Groups','CapEff','NoNewPrivs'];
const credentials=Object.fromEntries(text.split('\n').map(l=>l.split(':')).filter(([k])=>allow.includes(k)).map(([k,v])=>[k,v.trim()]));
const stat=await readFile(`/proc/${pid}/stat`,'utf8');
const startTicks=stat.slice(stat.lastIndexOf(')')+2).trim().split(/\s+/)[19];
const paths=[];
for(const path of roots){
  try{
    const s=await lstat(path),canonical=await realpath(path);
    paths.push({path,canonical,symlink:s.isSymbolicLink(),directory:s.isDirectory(),uid:s.uid,gid:s.gid,mode:(s.mode&0o777).toString(8),private_posix_bits:(s.mode&0o077)===0});
  }catch{paths.push({path,available:false});}
}
const overlaps=[];
for(let i=0;i<paths.length;i++)for(let j=i+1;j<paths.length;j++){
  const a=paths[i].canonical,b=paths[j].canonical;
  if(a&&b&&(a===b||a.startsWith(b+'/')||b.startsWith(a+'/')))overlaps.push([i,j]);
}
process.stdout.write(JSON.stringify({context:'READ_ONLY_HOST_METADATA_NOT_AUTOMATIC_ACCEPTANCE',pid:Number(pid),start_ticks:startTicks,credentials,paths,overlaps,
  deployed_host_identity_verified:false,service_identity_verified:false,acl_and_effective_access_verified:false,keys_inspected:false,
  caution:'POSIX bits alone do not prove isolation against root, ACLs, extra groups, shared UID, mount namespaces or service compromise. Pin host/service identity separately. No content or secrets read.'},null,2)+'\n');
