"""Create a corresponding-source ZIP, excluding generated builds and host paths."""
from pathlib import Path
import hashlib
import json
import sys
import zipfile

project = Path(__file__).resolve().parents[1]
output = Path(sys.argv[1]).resolve()
excluded = {'.dart_tool', '.gradle', '.kotlin', '.cxx', '.idea', '.git', 'build', 'ephemeral', '__pycache__'}
def included(path):
    relative = path.relative_to(project)
    name = path.name.lower()
    if (path.is_symlink() or path.resolve() == output or any(parent.is_symlink() for parent in path.parents)
            or any(part.lower() in {'signing', 'node_modules'} for part in relative.parts)
            or name in {'key.properties', 'keystore.properties', 'signing.properties', 'local.properties', '.env', 'generatedpluginregistrant.java'}
            or (name.startswith('.env.') and name != '.env.example')
            or (relative.parts[0] == 'validation' and name.endswith('.png'))
            or '-build-environment-' in name):
        return False
    return (not any(part in excluded for part in relative.parts)
            and path.name not in {'local.properties', 'Files.wxs', '.flutter-plugins-dependencies', 'SOURCE_FILES.json'}
            and path.suffix.lower() not in {'.pyc', '.keystore', '.jks', '.p12', '.pfx', '.pkcs12', '.key', '.pem', '.pk8', '.apk', '.aab', '.msi', '.idsig'})
files = sorted(path for path in project.rglob('*') if path.is_file() and included(path))
manifest = {'format': 1, 'version': '0.2.47+49', 'files': {
    str(path.relative_to(project)): hashlib.sha256(path.read_bytes()).hexdigest() for path in files}}
index = project / 'SOURCE_FILES.json'
index.write_text(json.dumps(manifest, indent=2) + '\n')
output.parent.mkdir(parents=True, exist_ok=True)
with zipfile.ZipFile(output, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
    for path in files + [index]:
        archive.write(path, 'device_controller/' + str(path.relative_to(project)))
with zipfile.ZipFile(output) as archive:
    assert archive.testzip() is None
print(f'{output}: {len(files) + 1} files, {output.stat().st_size} bytes')
