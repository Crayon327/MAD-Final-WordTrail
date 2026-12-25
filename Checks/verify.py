"""Run on a Mac with Xcode 16+ or test only the portable Swift / local browser code.
python3 Checks/verify.py --ios --web
"""
from __future__ import annotations
import argparse, hashlib, json, os, plistlib, re, subprocess, sys, threading, time
from http.server import ThreadingHTTPServer
from pathlib import Path
from xml.etree import ElementTree as ET

ROOT=Path(__file__).absolute().parents[1]
# Some Windows SwiftPM builds do not open manifests below a non-ASCII prefix.
# When a short alias already exists, pass it explicitly. This changes no system setting.
if os.name=='nt' and not str(ROOT).isascii():
    import ctypes
    short=ctypes.create_unicode_buffer(32768)
    length=ctypes.windll.kernel32.GetShortPathNameW(str(ROOT),short,len(short))
    if 0<length<len(short) and short.value.isascii():ROOT=Path(short.value)
sys.path.insert(0,str(ROOT/'Lessons'))
from server import ReadingHandler as Handler

def check_files():
    app=ROOT/'WordTrail'
    project=ROOT/'WordTrail.xcodeproj'
    text=(project/'project.pbxproj').read_text(encoding='utf-8')
    ids=set(re.findall(r'^\s*([0-9A-F]{24}) = \{isa = ',text,flags=re.M))
    assert ids and set(re.findall(r'\b[0-9A-F]{24}\b',text))==ids, 'Xcode object reference'
    scheme=ET.parse(project/'xcshareddata/xcschemes/WordTrail.xcscheme')
    assert {ref.attrib['BlueprintName'] for ref in scheme.iter('BuildableReference')}=={'WordTrail','WordTrailTests','WordTrailUITests'}
    assert all(ref.attrib['BlueprintIdentifier'] in ids for ref in scheme.iter('BuildableReference'))
    count=0
    for folder in [app,ROOT/'Tests',ROOT/'UITests']:
        for f in folder.rglob('*.swift'):
            assert text.count('path = "'+f.name+'";')==1,f
            count+=1
    assert text.count("isa = PBXNativeTarget;")==3
    for r in ['Assets.xcassets','PrivacyInfo.xcprivacy','Words.json','Passage.png']:
        assert (app/r).exists() and ('path = "'+r+'";') in text
    for path in [app/'Info.plist',app/'PrivacyInfo.xcprivacy']:
        plistlib.loads(path.read_bytes())
    for file in (app/'Assets.xcassets').rglob('Contents.json'):json.loads(file.read_text(encoding='utf-8'))
    icon=(app/'Assets.xcassets/AppIcon.appiconset/AppIcon.png').read_bytes()
    assert icon[:4]==b'\x89PNG' and icon[25]==2 and int.from_bytes(icon[16:20],'big')==int.from_bytes(icon[20:24],'big')==1024
    words=json.loads((app/'Words.json').read_text(encoding='utf8'))
    ids=[w['term'] for w in words]
    terms=[s for w in words for s in [w['term']]+w['forms']]
    topics={w['topic'] for w in words}
    assert len(ids)==len(set(ids))==120 and len(terms)==len(set(terms))==262
    assert len(topics)==8 and all(sum(w['topic']==t for w in words)==15 for t in topics)
    for w in words:
        assert len(re.findall(r'\b'+w['term']+r'\b',w['example'].lower()))==1
        assert all(w[k] for k in ['ipa','meaning','phrase','translation'])
    privacy=plistlib.loads((app/'Info.plist').read_bytes())
    assert all(privacy.get(k) for k in ['NSCameraUsageDescription','NSMotionUsageDescription','NSLocalNetworkUsageDescription'])
    bundle=(ROOT/'Web/offline-ocr.js').read_bytes().replace(b'\r\n',b'\n')
    assert hashlib.sha256(bundle).hexdigest()=='0a85a69e68b0e42ba44e24b9567f03929aa918491668ba010416bf4c6f986163'
    subprocess.run([sys.executable,'-B','Web/build.py','--check'],cwd=ROOT,check=True)
    print('PASS 3 targets, %d Swift files, shared scheme, property lists, camera and motion keys, RGB icon, 120 cards, offline OCR integrity'%count,flush=True)

def run(args,env):
    print('Running',args[0],args[1],flush=True)
    subprocess.run(args,cwd=ROOT,env=env,check=True)

def ios(env):
    data=json.loads(subprocess.check_output(['xcrun','simctl','list','devices','available','-j']))
    phones=[]
    for runtime,devices in data['devices'].items():
        m=re.search(r'\.iOS-(\d+)-(\d+)',runtime)
        if not m or int(m[1])<17:continue
        for device in devices:
            if device.get('isAvailable') and device['name'].startswith('iPhone'):
                phones.append(((int(m[1]),int(m[2]),device['name']),device['udid']))
    if not phones:raise SystemExit('Install an iOS 17+ iPhone Simulator runtime in Xcode.')
    name,udid=max(phones)
    print('Testing on simulator',name,flush=True)
    output=ROOT/'.test-output'/time.strftime('%Y%m%d-%H%M%S')
    output.mkdir(parents=True,exist_ok=True)
    args=['xcodebuild','test','-project','WordTrail.xcodeproj','-scheme','WordTrail',
          '-destination','platform=iOS Simulator,id='+udid,'-parallel-testing-enabled','NO',
          '-derivedDataPath',str(ROOT/'.test-output'/'DerivedData'),
          '-resultBundlePath',str(output/'WordTrail.xcresult'),'CODE_SIGNING_ALLOWED=NO']
    with (output/'xcode.log').open('w',encoding='utf-8') as log:
        with subprocess.Popen(args,cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,env=env,text=True,errors='replace') as task:
            for line in task.stdout:
                print(line,end='');log.write(line)
            code=task.wait()
            if code:raise SystemExit(code)

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--ios',action='store_true',help='Also run Xcode unit and UI tests on an installed iPhone simulator')
    parser.add_argument('--web',action='store_true',help='Also run the offline UI and networking checks (requires playwright-core and Chrome)')
    parser.add_argument('--static',action='store_true',help='Run Python structural checks only')
    args=parser.parse_args()
    check_files()
    if args.static:return
    env=os.environ.copy()
    with ThreadingHTTPServer(('127.0.0.1',0),Handler) as server:
        helper=threading.Thread(target=server.serve_forever,daemon=True);helper.start()
        env['WORDTRAIL_TEST_SERVER']='http://127.0.0.1:%d/reading.json'%server.server_port
        try:
            sources=[str(f.relative_to(ROOT)) for folder in ('WordTrail','Tests','UITests') for f in (ROOT/folder).rglob('*.swift')]
            run(['swiftc','-frontend','-parse','-swift-version','6']+sources,env)
            run(['swift','test','--package-path',str(ROOT),'-j','3'],env)
            if args.web:
                run(['node','Checks/browser.cjs'],env)
            if args.ios:ios(env)
        finally:server.shutdown();helper.join(5)
if __name__=='__main__':main()
