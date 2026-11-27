#!/usr/bin/env python3
"""Exercise a real serve process in an isolated copy of a game template."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--rojo', required=True, type=Path)
parser.add_argument('--template', required=True, type=Path)
parser.add_argument('--output', required=True, type=Path)
parser.add_argument('--port', default=34990, type=int)
args = parser.parse_args()
args.output.mkdir(parents=True, exist_ok=True)
rojo = args.rojo.resolve()
version = subprocess.check_output([rojo, '--version'], cwd=args.template, text=True).strip()
project = Path(tempfile.mkdtemp(prefix='rojo-churn-')) / 'project'
shutil.copytree(args.template, project, ignore=shutil.ignore_patterns('.git', '.env', 'build'))
url = f'http://localhost:{args.port}/api/rojo'


def alive():
    return subprocess.run(['curl', '--silent', '--fail', '--max-time', '2', url],
                          stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0


with (args.output / 'wally.log').open('w') as wally_log:
    subprocess.run(['wally', 'install'], cwd=project, stdout=wally_log, stderr=subprocess.STDOUT, check=True)
    # Wally omits this directory when there are no server-only dependencies.
    (project / 'ServerPackages').mkdir(exist_ok=True)
    with (args.output / 'serve.log').open('w') as server_log:
        server = subprocess.Popen([rojo, 'serve', '--port', str(args.port)], cwd=project,
                                  stdout=server_log, stderr=subprocess.STDOUT)
        completed = 0
        try:
            for _ in range(100):
                if alive():
                    break
                if server.poll() is not None:
                    raise RuntimeError('Server failed during startup')
                time.sleep(0.05)
            else:
                raise RuntimeError('Server did not start')
            for iteration in range(10):
                # Wally recreates all package directories in a single install.
                shutil.rmtree(project / 'Packages')
                subprocess.run(['wally', 'install'], cwd=project, stdout=wally_log,
                               stderr=subprocess.STDOUT, check=True)
                (project / 'ServerPackages').mkdir(exist_ok=True)
                # Queue nested create/remove notifications with disappearing parents.
                nested_root = project / 'src/shared/ChurnTree'
                for index in range(60):
                    nested = nested_root / str(index) / 'a/b/c'
                    nested.mkdir(parents=True, exist_ok=True)
                    (nested / 'Probe.luau').write_text('return 1\n')
                time.sleep(0.075)
                shutil.rmtree(nested_root)
                source = project / 'src/shared/ChurnProbe.luau'
                for index in range(150):
                    source.write_text(f'return {iteration * 150 + index}\n')
                    atomic = source.with_suffix('.tmp.luau')
                    atomic.write_text('return 2\n')
                    atomic.replace(source)
                source.unlink()
                completed += 1
                time.sleep(0.15)
                if server.poll() is not None:
                    break
            time.sleep(0.3)
            responding = alive()
            exit_code = server.poll()
        finally:
            if server.poll() is None:
                server.terminate()
            server.wait(timeout=10)
log = (args.output / 'serve.log').read_text()
summary = {'version': version, 'template_copy': str(project), 'port': args.port,
           'cycles': completed, 'alive_before_cleanup': exit_code is None,
           'api_responding': responding, 'exit_before_cleanup': exit_code,
           'panic_in_log': 'panicked at' in log or 'Rojo crashed!' in log}
(args.output / 'summary.json').write_text(json.dumps(summary, indent=2) + '\n')
print(json.dumps(summary, indent=2))
