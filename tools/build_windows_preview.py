"""Build the Windows preview with the matching Flutter engine, following PhoneCam Link 1.1.30.

Usage: python3 tools/build_windows_preview.py TOOLCHAIN_DIR OUTPUT_DIR
First assemble debug_bundle_windows-x64_assets. Native Windows releases use
flutter build windows --release. The preview intentionally uses the debug engine.
"""
from pathlib import Path
import os
import shutil
import subprocess
import sys

project = Path(__file__).resolve().parents[1]
tools = Path(sys.argv[1]).resolve()
output = Path(sys.argv[2]).resolve()
bundle = output / 'bundle'
bundle.mkdir(parents=True, exist_ok=True)
engine = tools / 'flutter-sdk/flutter/bin/cache/artifacts/engine/windows-x64'
wrapper = engine / 'cpp_client_wrapper'
runner = project / 'windows/runner'
compiler = tools / 'host/usr/bin/x86_64-w64-mingw32-g++-posix'
windres = tools / 'host/usr/bin/x86_64-w64-mingw32-windres'
definitions = ['-DNOMINMAX', '-DUNICODE', '-D_UNICODE', '-D_WIN32_WINNT=0x0A00', '-DWINVER=0x0A00',
               '-DFLUTTER_VERSION_MAJOR=0', '-DFLUTTER_VERSION_MINOR=2', '-DFLUTTER_VERSION_PATCH=47', '-DFLUTTER_VERSION_BUILD=49']
env = dict(os.environ)
env['PATH'] = str(tools / 'host/usr/bin') + ':' + env['PATH']
env['LD_LIBRARY_PATH'] = str(tools / 'host/usr/lib/x86_64-linux-gnu') + ':' + env.get('LD_LIBRARY_PATH', '')
subprocess.run([str(windres), '--preprocessor='+str(tools/'host/usr/bin/x86_64-w64-mingw32-gcc-posix'), '--preprocessor-arg=-E', '--preprocessor-arg=-xc', '--preprocessor-arg=-DRC_INVOKED', *definitions, '-I', str(runner), str(runner / 'Runner.rc'), '-O', 'coff', '-o', str(output / 'runner.o')], check=True, env=env)
sources = [runner / name for name in ['main.cpp','flutter_window.cpp','controller_bridge.cpp','utils.cpp','win32_window.cpp']]
sources += [wrapper / name for name in ['core_implementations.cc','standard_codec.cc','flutter_engine.cc','flutter_view_controller.cc']]
sources += [project / 'windows/flutter/generated_plugin_registrant.cc']
subprocess.run([str(compiler), '-std=c++17','-O2','-mwindows','-municode','-static-libgcc','-static-libstdc++',
    *definitions, '-I'+str(project/'windows'), '-I'+str(engine), '-I'+str(wrapper/'include'),
    *map(str,sources), str(output/'runner.o'), str(engine/'flutter_windows.dll.lib'),
    '-ldwmapi','-lole32','-loleaut32','-lshell32','-ladvapi32','-luuid', '-o',str(bundle/'KumaKeys.exe')],check=True,env=env)
shutil.copyfile(engine/'flutter_windows.dll',bundle/'flutter_windows.dll')
(bundle/'data').mkdir(exist_ok=True)
shutil.copyfile(engine/'icudtl.dat',bundle/'data/icudtl.dat')
assets = Path(sys.argv[3]).resolve() if len(sys.argv) > 3 else project/'build/flutter_assets'
shutil.copytree(assets,bundle/'data/flutter_assets',dirs_exist_ok=True)
for f in ['BluetoothKeyboard.cs','bluetooth_keyboard.ps1']:
    shutil.copyfile(runner/f,bundle/f)
for dll in (tools/'host/usr').rglob('libwinpthread-1.dll'):
    shutil.copyfile(dll,bundle/dll.name)
    break
for name in ['README.md','BUILDING.md','VALIDATION.md','LICENSE','THIRD_PARTY_NOTICES.md','MPL-2.0.txt','DEJAVU-LICENSE.txt','EDITOR_SOURCE_AUDIT.md','CONTROL_WIRING_AUDIT.md','MOUSE_FEASIBILITY.md','PC_TEST_CHECKLIST.md','NEXT_VERSION.md','UI_BASELINE.md','CHANGES-0.2.7.md','CHANGES-0.2.11.md','CHANGES-0.2.12.md','BLUETOOTH_COEXISTENCE.md','CHANGES-0.2.18.md','CHANGES-0.2.19.md','CHANGES-0.2.20.md','CHANGES-0.2.21.md','CHANGES-0.2.22.md','CHANGES-0.2.23.md','CHANGES-0.2.24.md','CHANGES-0.2.25.md','CHANGES-0.2.26.md','CHANGES-0.2.27.md','CHANGES-0.2.28.md','CHANGES-0.2.29.md','CHANGES-0.2.30.md','CHANGES-0.2.31.md','CHANGES-0.2.32.md','CHANGES-0.2.37.md','CHANGES-0.2.38.md','CHANGES-0.2.45.md','CHANGES-0.2.47.md','EDEN_PC_INPUT_AUDIT.md']:
    if (project/name).exists(): shutil.copyfile(project/name,bundle/name)
(bundle/'licenses').mkdir(exist_ok=True)
for name in ['LICENSE.windows_flutter.md','LICENSE.artifacts.md','LICENSE.client_wrapper_archive.md']:
    shutil.copyfile(engine/name,bundle/'licenses'/name)
for package in ['mingw-w64-common','mingw-w64-x86-64-dev','gcc-mingw-w64-base']:
    notice = tools / 'host/usr/share/doc' / package / 'copyright'
    if notice.exists():
        shutil.copyfile(notice, bundle / 'licenses' / ('LICENSE.' + package + '.txt'))
print(bundle)
