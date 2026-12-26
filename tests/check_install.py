"""Public packaging is deliberately manual: no installed app or settings accessed."""
from pathlib import Path
import subprocess
root=Path(__file__).resolve().parents[1]
paths=['scripts/install-downloaded-app.command','scripts/install-downloaded-plugin.command','install-personal.command','plugin/scripts/control.command']
for name in paths:
    p=root/name
    subprocess.run(['/bin/zsh','-n',str(p)],check=True)
    text=p.read_text()
    assert not any(x in text for x in ['--install-app','pkill','rm -rf','tccutil','shutil.rmtree','marketplace.json'])
print('PASS: manual public installation script syntax, no silent overwrite/deletion/permission reset/marketplace changes')
