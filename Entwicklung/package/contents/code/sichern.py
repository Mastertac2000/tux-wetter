#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 R.Bruns
# SPDX-License-Identifier: GPL-3.0-or-later
"""Schreibt eine vorbereitete Einstellungs-Sicherung aus der lokalen Tux-Wetter-SQLite-DB
atomar in eine Zieldatei. So gelangen weder API-Schlüssel noch grosse JSON-Daten in die
Prozess-Kommandozeile (/proc/<pid>/cmdline) oder an das Linux-ARG_MAX-Limit.

Aufruf: sichern.py <export_id> <zielpfad> <geheim:0|1>
"""

from __future__ import annotations

import hashlib
import os
import pathlib
import sqlite3
import sys
import tempfile


def datenbanken_finden() -> list[pathlib.Path]:
    dateiname = hashlib.md5(b"TuxWetter").hexdigest() + ".sqlite"
    basen: list[pathlib.Path] = []
    xdg = os.environ.get("XDG_DATA_HOME")
    if xdg:
        basen.append(pathlib.Path(xdg))
    home_share = pathlib.Path.home() / ".local" / "share"
    if home_share not in basen:
        basen.append(home_share)

    treffer: list[pathlib.Path] = []
    for basis in basen:
        if not basis.is_dir():
            continue
        # Zuerst plasmashell, dann weitere Qt/Plasma-Hosts (z. B. plasmawindowed)
        direkt = basis / "plasmashell" / "QML" / "OfflineStorage" / "Databases" / dateiname
        if direkt.is_file():
            treffer.append(direkt)
        for p in sorted(basis.glob(f"*/QML/OfflineStorage/Databases/{dateiname}")):
            if p.is_file() and p not in treffer:
                treffer.append(p)
    return treffer


def inhalt_holen(export_id: str) -> str | None:
    for db_pfad in datenbanken_finden():
        try:
            con = sqlite3.connect(str(db_pfad), timeout=5.0)
            try:
                cur = con.execute("SELECT inhalt FROM export_tmp WHERE id = ?", (export_id,))
                zeile = cur.fetchone()
                if zeile is not None:
                    con.execute("DELETE FROM export_tmp WHERE id = ?", (export_id,))
                    con.commit()
                    return str(zeile[0])
            except sqlite3.OperationalError:
                pass
            finally:
                con.close()
        except sqlite3.Error:
            continue
    return None


def main() -> int:
    if len(sys.argv) != 4:
        print("Ungültige Argumente", file=sys.stderr)
        return 2

    export_id, ziel_str, geheim_flag = sys.argv[1], sys.argv[2], sys.argv[3]
    geheim = geheim_flag == "1"
    if geheim:
        os.umask(0o077)

    inhalt = inhalt_holen(export_id)
    if inhalt is None:
        print("Exportdaten im lokalen Speicher nicht gefunden.", file=sys.stderr)
        return 1

    ziel = pathlib.Path(ziel_str)
    ordner = ziel.parent
    if not ordner.is_dir():
        print(f"Zielordner existiert nicht: {ordner}", file=sys.stderr)
        return 1

    tmp_pfad: pathlib.Path | None = None
    try:
        fd, name = tempfile.mkstemp(prefix=".tux-sicherung-", dir=str(ordner))
        tmp_pfad = pathlib.Path(name)
        fd_offen = True
        try:
            if geheim:
                os.fchmod(fd, 0o600)
            f = os.fdopen(fd, "w", encoding="utf-8")
            fd_offen = False
            with f:
                f.write(inhalt)
                f.flush()
                os.fsync(f.fileno())
        except Exception:
            if fd_offen:
                try:
                    os.close(fd)
                except OSError:
                    pass
            raise
        if geheim:
            os.chmod(tmp_pfad, 0o600)
        os.replace(tmp_pfad, ziel)
        tmp_pfad = None
    except Exception as exc:
        if tmp_pfad is not None:
            try:
                tmp_pfad.unlink()
            except OSError:
                pass
        print(str(exc), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
