import json,pathlib,subprocess,sys,time
root=pathlib.Path(__file__).resolve().parents[1]
fixture=pathlib.Path(subprocess.check_output([sys.executable,str(root/'tests/make_gui_fixture.py')],text=True).strip())
report=fixture/'gui-health.json'
app=root/'dist-fixture/ai工作台测试.app'
subprocess.run(['/usr/bin/open','-n',str(app),'--args','--fixture-gui-check',str(fixture),str(report)],check=True)
deadline=time.monotonic()+30
while not report.exists() and time.monotonic()<deadline:time.sleep(.25)
if not report.exists():raise RuntimeError('GUI report did not arrive; graphically interactive macOS session required')
data=json.loads(report.read_text())
assert data['status']=='pass',data
print(json.dumps({'status':'pass','checks':len(data['checks']),'fixture':str(fixture),'hit_diagnostics':data['hit_diagnostics']},ensure_ascii=False))
