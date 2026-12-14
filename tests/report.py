"""Exercise the report using synthetic counts in a temporary directory."""
import datetime
import json
import subprocess
import sys
import tempfile
from pathlib import Path

with tempfile.TemporaryDirectory() as folder:
    today = datetime.date.today()
    path = Path(folder) / f"{today:%Y-%m}.json"
    path.write_text(json.dumps({f"{today}|home|share|direct": 3,
                                f"{today}|probe|view|direct": 8}))
    cmd = [sys.executable, "scripts/sharing-report.py", "--stats-dir", folder]
    if "3 counted events," not in subprocess.check_output(cmd, text=True):
        sys.exit("Unexpected totals or probe counted")
    path.write_text("broken")
    if subprocess.run(cmd, capture_output=True).returncode == 0:
        sys.exit("Invalid JSON accepted")
    print("Report totals and corrupt file handling passed")
