"""Check the addon's load list, bindings and Lua syntax without running the game."""
from collections import Counter
from pathlib import Path
import shutil
import subprocess
import xml.etree.ElementTree as ET


ROOT = Path(__file__).resolve().parents[1]


def check_files():
    lines = (ROOT / "Streamline.toc").read_text(encoding="utf-8-sig").splitlines()
    entries = [s.strip().replace("\\", "/") for s in lines
               if s.strip() and not s.lstrip().startswith("#")]
    modules = sorted(p.name for p in ROOT.glob("*.lua"))
    if not modules:
        raise SystemExit("No Lua modules found")
    duplicates = sorted(k for k, n in Counter(entries).items() if n > 1)
    missing = sorted(k for k in entries if not (ROOT / k).is_file())
    omitted = sorted(set(modules) - set(entries))
    if duplicates or missing or omitted:
        raise SystemExit(f"Streamline.toc: duplicates={duplicates}, missing={missing}, "
                         f"unlisted modules={omitted}")
    if entries[0] != "Core.lua":
        raise SystemExit("Core.lua must initialize the addon before the other modules")
    if ET.parse(ROOT / "Bindings.xml").getroot().tag != "Bindings":
        raise SystemExit("Expected a Bindings root element")
    return modules


if __name__ == "__main__":
    modules = check_files()
    luac = shutil.which("luac5.1") or shutil.which("luac")
    if not luac:
        raise SystemExit("Install Lua 5.1 to run syntax checks")
    for module in modules:
        subprocess.run([luac, "-p", str(ROOT / module)], check=True)
    print(f"Checked {len(modules)} Lua modules, Streamline.toc and Bindings.xml")
