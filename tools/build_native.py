"""1.00: builds the infected's native step (native/horde -> game/bin/horde.windows.template_release.x86_64.dll).

    python -I tools/build_native.py            # godot-cpp and SCons fetched once into .local/, then an incremental build
    python -I tools/build_native.py --clean    # a full rebuild of the extension (godot-cpp's own library is kept)

Needs Visual Studio's C++ tools (MSVC 14.x) on Windows. godot-cpp is pinned to the commit 1.00 was built and checked
with, and targets Godot 4.7's API (api_version=4.7). Android has no build (no NDK here): the game uses its GDScript
path there, and wherever the library is missing or `--no-native` is given.
"""
import os, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LOCAL = os.path.join(ROOT, '.local')
GODOT_CPP = os.path.join(LOCAL, 'godot-cpp')
GODOT_CPP_URL = 'https://github.com/godotengine/godot-cpp'
GODOT_CPP_COMMIT = '8f5fd84de8d5f533c5f72bb438e9e5cb8b029137'
VENV = os.path.join(LOCAL, 'tools', 'scons-venv')
SCONS = os.path.join(VENV, 'Scripts', 'scons.exe')


def run(args, **kw):
    print('>', ' '.join(args), flush=True)
    subprocess.run(args, check=True, **kw)


def main():
    if not os.path.isdir(os.path.join(GODOT_CPP, '.git')):
        run(['git', 'clone', GODOT_CPP_URL, GODOT_CPP])
    head = subprocess.run(['git', '-C', GODOT_CPP, 'rev-parse', 'HEAD'], capture_output=True, text=True).stdout.strip()
    if head != GODOT_CPP_COMMIT:
        run(['git', '-C', GODOT_CPP, 'fetch', '--depth', '1', 'origin', GODOT_CPP_COMMIT])
        run(['git', '-C', GODOT_CPP, 'checkout', '--detach', GODOT_CPP_COMMIT])
    if not os.path.exists(SCONS):
        run([sys.executable, '-m', 'venv', VENV])
        run([os.path.join(VENV, 'Scripts', 'python.exe'), '-m', 'pip', 'install', '-q', 'scons'])
    args = [SCONS, 'platform=windows', 'target=template_release', 'api_version=4.7', 'arch=x86_64', '-j8']
    if '--clean' in sys.argv:
        run(args + ['-c'], cwd=os.path.join(ROOT, 'native', 'horde'))
    run(args, cwd=os.path.join(ROOT, 'native', 'horde'), env=dict(os.environ, GODOT_CPP=GODOT_CPP))
    # (The linker's import library and exports file are of no use to Godot: only the DLL stays in game/bin.)
    for ext in ('.lib', '.exp'):
        f = os.path.join(ROOT, 'game', 'bin', 'horde.windows.template_release.x86_64' + ext)
        if os.path.exists(f): os.remove(f)


if __name__ == '__main__':
    main()
