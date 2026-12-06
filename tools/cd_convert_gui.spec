# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# PyInstaller spec for the NeoMillieCD Converter window: run "pyinstaller --noconfirm tools/cd_convert_gui.spec" from
# the repository root. One file on Windows and Linux, the .app on macOS, with icon.ico or icon.icns from the current
# directory when tools/make_logo.py made one. It leaves out the parts of Python and Tcl the converter never loads,
# which were about a third of the program.
import os
import sys

NAME = 'NeoMillieCD Converter'
TOOLS = SPECPATH

# Modules the converter never imports that PyInstaller still collects: OpenSSL (libcrypto, the largest), the
# Unicode database, decimal, the bz2 and lzma compressors (shutil imports them only when present), and pure Python
# modules only reached through functions the converter does not call, such as shutil's archives.
EXCLUDES = ['_ssl', 'ssl', '_hashlib', 'unicodedata', '_decimal', '_pydecimal', 'decimal',
            '_bz2', 'bz2', '_lzma', 'lzma', 'email', 'tarfile', 'gzip', 'logging', 'pickle',
            'statistics', 'fractions', 'datetime', '_strptime', 'calendar', 'pprint', 'csv', 'tracemalloc']

# Tcl's time zones and clock translations: only Tcl's clock command reads them, and the window never calls it.
DROP_DATA = ('_tcl_data/tzdata/', '_tcl_data/msgs/')

a = Analysis([os.path.join(TOOLS, 'cd_convert_gui.py')], pathex=[TOOLS], excludes=EXCLUDES)
a.datas = [d for d in a.datas if not d[0].replace('\\', '/').startswith(DROP_DATA)]
pyz = PYZ(a.pure)

mac = sys.platform == 'darwin'
icon = os.path.abspath('icon.icns' if mac else 'icon.ico')
icon = icon if os.path.exists(icon) else None
strip = sys.platform.startswith('linux')  # debug symbols in the Linux libraries; Windows and macOS ones carry none

if mac:
    exe = EXE(pyz, a.scripts, [], exclude_binaries=True, name=NAME, console=False, strip=strip, upx=False,
              icon=icon)
    coll = COLLECT(exe, a.binaries, a.datas, strip=strip, upx=False, name=NAME)
    app = BUNDLE(coll, name=NAME + '.app', icon=icon)
else:
    exe = EXE(pyz, a.scripts, a.binaries, a.datas, [], name=NAME, console=False, strip=strip, upx=False,
              icon=icon)
