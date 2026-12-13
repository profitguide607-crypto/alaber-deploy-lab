#!/usr/bin/env python3
"""Build-time only pinned Node 24 mobile runtime and existing server payload.
No download or npm execution on the user's device; no user data or authority grant.
"""
import argparse, hashlib, json, os, shutil, subprocess, tempfile, urllib.request, zipfile
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
VERSION = '24.20.0-0'
ASSET = f'https://github.com/digidem/nodejs-mobile/releases/download/v{VERSION}/nodejs-mobile-android-{VERSION}.zip'
ASSET_SHA = 'f5ffbaf4f2679fa9180b0758c637c2f8fc8828300f95129badf213a028fb37bb'
LICENSE = 'https://raw.githubusercontent.com/nodejs/node/v24.20.0/LICENSE'
LICENSE_SHA = '5888dbb9a1d2b18f2c3e6c5f6af1b39de658372b402a0577b002777f14c62ace'
ABIS = ['arm64-v8a', 'armeabi-v7a', 'x86_64']

def digest(path):
    h=hashlib.sha256()
    with path.open('rb') as f:
        for b in iter(lambda:f.read(1024*1024),b''): h.update(b)
    return h.hexdigest()

def fetch(url, destination, checksum):
    with urllib.request.urlopen(url, timeout=120) as source, destination.open('wb') as target:
        shutil.copyfileobj(source,target)
    if digest(destination)!=checksum: raise ValueError('mobile_runtime_download_digest_mismatch')

def safe_name(name):
    return bool(name) and not name.startswith('/') and '\\' not in name and all(x not in ['', '.', '..'] for x in name.split('/'))

def extract_runtime(archive, output, abis):
    if digest(archive)!=ASSET_SHA: raise ValueError('mobile_runtime_digest_mismatch')
    libraries={}
    with zipfile.ZipFile(archive) as z:
        seen=set()
        for info in z.infolist():
            if info.is_dir():continue
            name=info.filename
            if not safe_name(name) or name in seen or ((info.external_attr>>16)&0o170000)==0o120000:raise ValueError('unsafe_runtime_archive')
            seen.add(name)
            if name.startswith('include/') or name in [f'bin/{abi}/libnode.so' for abi in abis]:
                target=output/name;target.parent.mkdir(parents=True,exist_ok=True)
                with z.open(info)as source,target.open('wb')as dest:shutil.copyfileobj(source,dest)
                if name.endswith('libnode.so'):
                    libraries[name.split('/')[1]]={'sha256':digest(target),'bytes':target.stat().st_size}
    if set(libraries)!=set(abis) or not (output/'include/node/node.h').is_file():raise ValueError('incomplete_mobile_runtime')
    return libraries

def build(app, archive, abis, report):
    sha=subprocess.check_output(['git','rev-parse','HEAD'],cwd=ROOT,text=True).strip()
    if subprocess.check_output(['git','status','--porcelain'],cwd=ROOT,text=True).strip():raise ValueError('mobile_host_source_must_be_committed_clean')
    native=app/'android/app/libnode';assets=app/'android/app/src/main/assets/mobile_host'
    if native.exists() or assets.exists():raise ValueError('refuse_to_overwrite_mobile_runtime')
    with tempfile.TemporaryDirectory(prefix='alaber-mobile-package-')as temporary:
        work=Path(temporary)
        if archive is None:
            archive=work/'runtime.zip';fetch(ASSET,archive,ASSET_SHA)
        libraries=extract_runtime(archive,native,abis)
        license_file=work/'NODE-LICENSE.txt';fetch(LICENSE,license_file,LICENSE_SHA)
        subprocess.run(['npx','tsc','--incremental','false'],cwd=ROOT/'server',check=True)
        payload=work/'payload';server=payload/'server';server.mkdir(parents=True)
        for name in ['package.json','package-lock.json']:shutil.copyfile(ROOT/'server'/name,server/name)
        subprocess.run(['npm','ci','--omit=dev','--ignore-scripts','--no-audit','--no-fund','--prefix',str(server)],check=True)
        shutil.rmtree(server/'node_modules/.bin',ignore_errors=True)
        # Dependency tests/examples are not runtime assets; keep LICENSE files.
        for parent, directories, _ in os.walk(server/'node_modules',topdown=True):
            for name in list(directories):
                if name in ['test','tests','__tests__','fixtures','__fixtures__','examples','example','benchmarks','benchmark','.github']:
                    shutil.rmtree(Path(parent)/name);directories.remove(name)
        shutil.copytree(ROOT/'server/dist',server/'dist');shutil.copytree(ROOT/'server/assets',server/'assets')
        (server/'scripts').mkdir();shutil.copyfile(ROOT/'server/scripts/mobile-host-entry.mjs',server/'scripts/mobile-host-entry.mjs')
        shutil.copyfile(license_file,payload/'NODE-LICENSE.txt')
        files={}
        for p in sorted(payload.rglob('*')):
            if p.is_symlink():raise ValueError('mobile_payload_symlink')
            if not p.is_file():continue
            if p.name=='.env' or p.suffix in ['.node','.sqlite','.sqlite3','.db','.key','.pem']:raise ValueError('mobile_payload_has_private_or_unported_native_content')
            files[p.relative_to(payload).as_posix()]={'bytes':p.stat().st_size,'sha256':digest(p)}
        assets.mkdir(parents=True)
        with zipfile.ZipFile(assets/'server.zip','w',zipfile.ZIP_DEFLATED)as z:
            for name in files:z.write(payload/name,name)
        manifest={'schema':1,'sourceCommit':sha,'nodeVersion':'v24.20.0','mobileVersion':VERSION,
          'runtimeSource':ASSET,'runtimeArchiveSha256':ASSET_SHA,'nativeLibraries':libraries,
          'licenseSource':LICENSE,'licenseSha256':LICENSE_SHA,'dependenciesIncluded':True,
          'authorityReady':False,'productionReady':False,'archiveSha256':digest(assets/'server.zip'),'files':files}
        path=assets/'host-manifest.json';path.write_text(json.dumps(manifest,sort_keys=True,indent=2)+'\n')
        result={'source_commit':sha,'manifest_sha256':digest(path),'abis':abis,'node_version':'v24.20.0',
          'archive_sha256':ASSET_SHA,'runtime_execution_verified':False,'production_ready':False,'native_libraries':libraries}
        report.parent.mkdir(parents=True,exist_ok=True);report.write_text(json.dumps(result,indent=2)+'\n')
        print(json.dumps(result,indent=2))

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--app-dir',type=Path,default=ROOT/'app')
    parser.add_argument('--runtime-archive',type=Path)
    parser.add_argument('--abis',nargs='+',choices=ABIS,default=ABIS)
    parser.add_argument('--report',type=Path,required=True)
    args=parser.parse_args();build(args.app_dir.resolve(),args.runtime_archive,args.abis,args.report.resolve())
