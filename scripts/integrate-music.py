"""Run on G3 with python3. Requires running containers and an Aurral admin."""
import getpass
import json
import subprocess
import sys


def run(*args, data=None):
    return subprocess.run(args, input=data, text=True, check=True,
                          stdout=subprocess.PIPE).stdout.strip()


def check():
    if not sys.stdin.isatty():
        sys.exit("Run interactively in an SSH terminal.")
    for name in ("lidarr", "soularr", "slskd", "gluetun", "aurral"):
        if run("docker", "inspect", "-f", "{{.State.Running}}", name) != "true":
            sys.exit(name + " must be running.")
    vpn = run("docker", "inspect", "-f", "{{.Id}}", "gluetun")
    if run("docker", "inspect", "-f", "{{.HostConfig.NetworkMode}}", "slskd") != "container:" + vpn:
        sys.exit("Check slskd network attachment to Gluetun.")
    print("PASS slskd shares Gluetun's network namespace.")
    result = run("docker", "exec", "-i", "soularr", "python", "-", data=r"""
import os, requests, tempfile
s = requests.Session()
s.trust_env = False
for name, endpoint in [('LIDARR','http://lidarr:8686/api/v1/system/status'),
                       ('SLSKD','http://gluetun:5030/api/v0/application')]:
    key = os.environ.get(name + '_API_KEY')
    if not key:
        raise SystemExit(name + ' key missing')
    r = s.get(endpoint, headers={'X-API-Key':key}, timeout=12, allow_redirects=False)
    if r.status_code != 200 or 'json' not in r.headers.get('Content-Type','').lower():
        raise SystemExit(name + ' API check failed: HTTP ' + str(r.status_code))
    r.json()
    print('PASS ' + name + ' API reachable from Soularr')
with tempfile.TemporaryFile(dir='/data') as f:
    f.write(b'check')
print('PASS Soularr state directory writable')
""")
    print(result)
    key = run("docker", "exec", "lidarr", "printenv", "LIDARR__AUTH__APIKEY")
    if not key or key != run("docker", "exec", "soularr", "printenv", "LIDARR_API_KEY"):
        sys.exit("Lidarr and Soularr keys differ. Check Arcane deployment.")
    credentials = dict(username=input("Aurral admin username: ").strip(),
                       password=getpass.getpass("Aurral password: "))
    print(run("docker", "exec", "-i", "aurral", "node", "--input-type=module",
              "-e", NODE, data=json.dumps([credentials, key])))


NODE = r"""
import fs from 'node:fs';
const [credentials,key] = JSON.parse(fs.readFileSync(0,'utf8'));
const url = 'http://lidarr:8686';
let token;
async function api(path, method='GET', body) {
  const res = await fetch('http://127.0.0.1:3001/api'+path, {
    method, redirect:'error', signal:AbortSignal.timeout(45000),
    headers:{'Content-Type':'application/json', ...(token?{Authorization:'Bearer '+token}:{})},
    body:JSON.stringify(body)
  });
  if (!res.ok) throw Error(path+' HTTP '+res.status);
  return res.status === 204 ? {} : res.json();
}
async function plugin() {
  const list = await api('/plugins');
  const p = list.plugins.find(x=>x.id==='lidarr');
  if (list.safeMode || !p?.settings || p.error || p.manifest?.version!=='0.4.1')
    throw Error('Check Aurral safe mode and installed Lidarr plugin 0.4.1');
  return p;
}
try {
  fs.accessSync('/data/music',fs.constants.R_OK | fs.constants.X_OK);
  const res=await fetch(url+'/api/v1/rootfolder',{
    headers:{'X-Api-Key':key},redirect:'error',signal:AbortSignal.timeout(12000)});
  if(!res.ok || !(await res.json()).some(x=>x.path.replace(/\/+$/,'')==='/data/music'))
    throw Error('Check Lidarr API and /data/music root folder');
  token=(await api('/auth/login','POST',credentials)).token;
  if(!token) throw Error('Aurral login did not return a token');
  const old=await plugin();
  const path='/plugins/lidarr';
  const settings={url,apiKey:key,rootFolder:'/data/music'};
  await api(path,'PUT',{enabled:true,settings});
  try {
    const current=await plugin();
    if (!current.enabled || current.settings.url!==url || current.settings.apiKey!==key)
      throw Error('Plugin settings verification failed');
    await api(path+'/test','POST',{});
    console.log('PASS Aurral Lidarr plugin enabled, saved and tested');
  } catch(e) {
    await api(path,'PUT',{enabled:old.enabled,settings:{
      url:old.settings.url??'',apiKey:old.settings.apiKey??'',rootFolder:old.settings.rootFolder??''
    }}).catch(()=>{throw Error('Rollback failed. Check Aurral plugin settings manually')});
    throw Error(e.message+'. Previous plugin settings restored');
  }
} catch(e) {
  console.error('STOP',e.message);
  process.exitCode=1;
} finally {
  if(token) await api('/auth/logout','POST',{}).catch(()=>console.error('Check Aurral session logout'));
}
"""

if __name__ == "__main__":
    try:
        check()
    except subprocess.CalledProcessError:
        sys.exit("Stopped on failed Docker command. Review the error above.")
