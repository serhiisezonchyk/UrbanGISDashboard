"""Local-only web interface for the OpenModelica engine; Python standard library only."""
import csv
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
from http.server import ThreadingHTTPServer, SimpleHTTPRequestHandler

ROOT = Path(__file__).resolve().parent
PARAMETERS = {
    'baseInput': (0, 20), 'peakExtra': (0, 30),
    'validationCapacity': (2, 35), 'analysisCapacity': (2, 35),
    'maxExtraCapacity': (0, 2), 'queueThreshold': (1, 100),
    'responseTime': (1, 30),
}
COLUMNS = ['time','incoming','queueGIS','queueAccessibility','validationRate',
           'analysisRate','processedObjects','accessibilityIndex',
           'utilizationValidation','utilizationAnalysis','resourceBoost']


def run_simulation(parameters):
    omc = shutil.which('omc') or os.environ.get('OMC_PATH')
    if not omc:
        raise RuntimeError('OpenModelica compiler (omc) not found. Install OpenModelica or set OMC_PATH to omc.exe.')
    choices = []
    for name, (low, high) in PARAMETERS.items():
        try:
            value = float(parameters[name])
        except (TypeError, ValueError, KeyError):
            raise ValueError('Missing or invalid parameter: ' + name)
        if not (low <= value <= high):
            raise ValueError('Out-of-range parameter: ' + name)
        choices.append(f'{name}={value}')
    adaptive = parameters.get('adaptiveControl', True)
    if not isinstance(adaptive, bool):
        raise ValueError('adaptiveControl must be a boolean')
    choices.append('adaptiveControl=' + str(adaptive).lower())
    with tempfile.TemporaryDirectory(prefix='urban_gis_') as tmp:
        folder = Path(tmp)
        shutil.copy2(ROOT / 'UrbanGISDashboard.mo', folder / 'UrbanGISDashboard.mo')
        # The first argument of simulate() must be a class name, not a modified class.
        wrapper = (
            'within;\n'
            'model UrbanGISRun\n'
            '  extends UrbanGISDashboard.Dashboard(' + ','.join(choices) + ');\n'
            'end UrbanGISRun;\n'
        )
        (folder / 'UrbanGISRun.mo').write_text(wrapper, encoding='utf-8')
        mos = (
            'loadModel(Modelica);\n'
            'loadFile("UrbanGISDashboard.mo");\n'
            'loadFile("UrbanGISRun.mo");\n'
            'checkModel(UrbanGISRun);\n'
            'simulate(UrbanGISRun, startTime=0, stopTime=180, '
            'numberOfIntervals=720, outputFormat="csv");\n'
            'getErrorString();\n'
        )
        (folder / 'run.mos').write_text(mos, encoding='utf-8')
        result = subprocess.run([str(omc), 'run.mos'], cwd=folder, capture_output=True,
                                text=True, timeout=100)
        candidates = list(folder.glob('*_res.csv'))
        if result.returncode != 0 or not candidates:
            raise RuntimeError('OMC simulation failed. ' + (result.stdout + '\n' + result.stderr)[-1800:])
        with candidates[0].open(encoding='utf-8-sig', newline='') as file:
            reader = csv.DictReader(file)
            if not reader.fieldnames:
                raise RuntimeError('OpenModelica produced an empty CSV file.')
            mapping = {key: next((f for f in reader.fieldnames if f.strip().strip('"').split('.')[-1] == key), None)
                       for key in COLUMNS}
            required = [n for n in COLUMNS if n not in ('incoming','resourceBoost')]
            missing = [n for n in required if not mapping[n]]
            if missing:
                raise RuntimeError('Missing expected OpenModelica outputs: ' + ', '.join(missing))
            rows = []
            for rec in reader:
                rows.append({n: float(rec[mapping[n]]) if mapping[n] else 0 for n in COLUMNS})
            if len(rows) < 2:
                raise RuntimeError('OpenModelica returned fewer than two simulation samples.')
            return rows


class Handler(SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(ROOT), **kwargs)

    def do_POST(self):
        if self.path != '/api/simulate':
            self.send_error(404)
            return
        try:
            length = int(self.headers.get('Content-Length', '0'))
            if length < 1 or length > 10000:
                raise ValueError('Invalid request size')
            args = json.loads(self.rfile.read(length))
            if not isinstance(args, dict):
                raise ValueError('Expected a JSON object')
            payload = {'rows': run_simulation(args)}
            status = 200
        except (RuntimeError, ValueError, subprocess.TimeoutExpired, OSError) as exc:
            payload = {'error': str(exc)}
            status = 400
        body = json.dumps(payload).encode('utf-8')
        self.send_response(status)
        self.send_header('Content-Type', 'application/json; charset=utf-8')
        self.send_header('Cache-Control', 'no-store')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

if __name__ == '__main__':
    address = ('127.0.0.1', 8765)
    print('UrbanGIS dashboard: http://127.0.0.1:8765')
    print('OpenModelica engine requires omc to be installed.')
    ThreadingHTTPServer(address, Handler).serve_forever()
